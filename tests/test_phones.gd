extends SceneTree
## Playing with phones, end to end over real sockets: the page is served, the
## QR code is right, phones join, pick seats and swap, ready up and play their
## own unit, get their seat back after dropping out, pause for everyone, vote,
## and leave; and nonsense from the network is shrugged off. Uses a scratch
## settings file, so the player's own settings are never touched.
##   godot --headless --path . --script tests/test_phones.gd

const Watchdog = preload("res://tests/watchdog.gd")
const Settings = preload("res://scripts/settings.gd")
const Phones = preload("res://scripts/phone/phones.gd")
const Qr = preload("res://scripts/phone/qr.gd")
const Sim = preload("res://scripts/sim/sim.gd")

const SCRATCH := "user://test_phones_settings.cfg"
const JUMP := 1
const ACTION := 2
## Fails the run, saying where it was, if it takes longer than this; a normal
## run takes about 25 s, most of it the win pop-ups.
const TIME_LIMIT := 60


## A phone, as the page behaves: it keeps its token, sends its input often,
## and holds the last state it was told.
class Phone extends RefCounted:
	var ws: WebSocketPeer
	var token := ""
	var name := ""
	var device = null # what it says it is; not always a String
	var state := {}
	var input := [0, 0, 0]
	var quiet := false # stop talking without hanging up, like a phone out of range
	var _said := false

	func _init(n: String) -> void:
		name = n
		token = "token-of-" + n

	func connect_to(port: int) -> void:
		ws = WebSocketPeer.new()
		ws.connect_to_url("ws://127.0.0.1:%d" % (port + 1))
		_said = false
		state = {}

	func poll() -> void:
		ws.poll()
		while ws.get_available_packet_count() > 0: # (the last may come with the goodbye)
			state = JSON.parse_string(ws.get_packet().get_string_from_utf8())
		if ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
			return
		if not _said:
			_said = true
			say({"t": "hello", "token": token, "name": name} if device == null else {"t": "hello", "token": token, "name": name, "device": device})
		if not quiet:
			send_input()

	func send_input() -> void:
		var p := PackedByteArray([0, 0, input[2]])
		p.encode_s8(0, input[0])
		p.encode_s8(1, input[1])
		ws.send(p)

	func say(m: Dictionary) -> void:
		ws.send_text(JSON.stringify(m))

	func me() -> Dictionary:
		for p: Dictionary in state.get("players", []):
			if p["id"] == state["me"]:
				return p
		return {}


var _failed := 0
var _last := ""
var _watchdog: Watchdog
var _phones: Array[Phone] = []
var g: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_watchdog = Watchdog.new(TIME_LIMIT, func() -> String: return "after the check \"%s\"" % _last)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	Settings.path = SCRATCH
	Settings._cfg = null
	Settings._keys.clear()
	g = load("res://main.tscn").instantiate()
	root.add_child(g)
	await _frames(3)

	print("the QR code")
	# Checked against an independent reader when this was written.
	var rows := PackedStringArray()
	for row: Array in Qr.matrix("http://192.168.1.20:24680/"):
		rows.append("".join(row))
	_check(rows.size() == 25 and "\n".join(rows).md5_text() == QR_MD5, "reads as the address (%s)" % "\n".join(rows).md5_text())
	_check(Qr.matrix("http://192.168.100.200:24680/").size() == 29, "a longer address takes a bigger one")
	_check(Qr.matrix("x".repeat(43)).is_empty(), "and one too long gives none")

	print("the page")
	g._menu.show_page("local")
	_check(g.open_local() == "" and g.phones == null, "Play local doesn't let phones in by itself")
	_check(g.open_phones() == "" and g.phones != null, "phones can be let in")
	g.leave_seat() # (Player 1 comes back later)
	var port: int = g.phones.server.port
	var page := await _fetch(port, "GET / HTTP/1.1\r\nHost: x\r\n\r\n")
	_check(page.begins_with("HTTP/1.1 200 OK") and page.contains("Saucer Showdown"), "is served")
	_check(page.contains("WS_PORT = \"%d\"" % (port + 1)) and not page.contains("{{"), "knows where to connect")
	_check((await _fetch(port, "GET /grey21.png HTTP/1.1\r\n\r\n")).contains("image/png"), "with its sprites")
	_check((await _fetch(port, "GET /../project.godot HTTP/1.1\r\n\r\n")).begins_with("HTTP/1.1 404"), "and nothing else")
	_check((await _fetch(port, "POST / HTTP/1.1\r\n\r\n")).begins_with("HTTP/1.1 405"), "to GET only")
	_check((await _fetch(port, "\r\n\r\n")).begins_with("HTTP/1.1 4"), "an empty request is refused")

	print("the lobby")
	var ann := await _join("Ann", "iPhone")
	var bo := await _join("Bo", "Pixel 99 Pro Fold\nUltra " + "x".repeat(300))
	var cy := await _join("Cy", 7)
	_check(g.lobby.size() == 3 and ann.me()["name"] == "Ann", "three phones are in (%s)" % [g.lobby])
	var called: Array = g.lobby.map(func(e: Dictionary) -> String: return g.device_label(e["id"]))
	_check(called == ["iPhone", "Pixel 99 Pro…", "phone"], "the TV says what each phone is, cut short, and shrugs off nonsense (%s)" % [called])
	_check(ann.me()["role"] == 0 and bo.me()["role"] == 0 and ann.me()["team"] != bo.me()["team"], "the first two fly the saucers")
	_check(cy.me()["role"] == 1, "the third is a Grey")
	cy.say({"t": "name", "name": "Cyd"})
	await _frames(8)
	_check(ann.state["players"][2]["name"] == "Cyd", "a new name shows on every phone")
	cy.say({"t": "seat", "team": 1, "role": 1, "slot": 0})
	await _frames(8)
	_check(cy.me()["team"] == 1 and cy.me()["role"] == 1, "Cyd moves to an open seat")
	cy.say({"t": "seat", "team": 0, "role": 0, "slot": 0})
	await _frames(8)
	_check(cy.me()["team"] == 1, "but not into a taken one")
	cy.say({"t": "swap", "id": ann.state["me"]})
	await _frames(8)
	ann.say({"t": "swap", "id": cy.state["me"]})
	await _frames(8)
	_check(cy.me()["role"] == 0 and ann.me()["role"] == 1, "two who ask for each other's seats swap")
	ann.say({"t": "swap", "id": cy.state["me"]})
	await _frames(8)
	cy.say({"t": "swap", "id": ann.state["me"]})
	await _frames(8)

	ann.say({"t": "swap", "id": cy.state["me"]})
	await _frames(8)
	_check(int(cy.state["asker"]) == int(ann.state["me"]) and int(bo.state["asker"]) == 0, "a phone hears who wants its seat")
	cy.say({"t": "answer", "id": ann.state["me"], "yes": false})
	await _frames(8)
	_check(ann.me()["wants"] == 0 and int(cy.state["asker"]) == 0, "it can say no")
	var was: Array = [ann.me()["role"], cy.me()["role"]]
	cy.say({"t": "answer", "id": ann.state["me"], "yes": true})
	await _frames(8)
	_check([ann.me()["role"], cy.me()["role"]] == was and cy.me()["wants"] == 0, "but not yes to someone who isn't asking any more")
	ann.say({"t": "swap", "id": cy.state["me"]})
	await _frames(8)
	cy.say({"t": "answer", "id": ann.state["me"], "yes": true})
	await _frames(8)
	_check([cy.me()["role"], ann.me()["role"]] == was, "and yes swaps them")
	cy.say({"t": "swap", "id": ann.state["me"]})
	await _frames(8)
	ann.say({"t": "answer", "id": cy.state["me"], "yes": true})
	await _frames(8)

	print("nonsense")
	for text: String in ["", "{", "[]", "{\"t\":5}", "{\"t\":\"seat\"}", "{\"t\":\"seat\",\"team\":\"x\",\"role\":[]}",
			"{\"t\":\"swap\",\"id\":-1e300}", "{\"t\":\"name\",\"name\":{}}", "{\"t\":\"ready\",\"on\":1}", "{\"t\":\"vote\",\"again\":true}",
			"{\"t\":\"next\"}", "{\"t\":\"answer\",\"id\":{},\"yes\":true}", "{\"t\":\"answer\",\"id\":-1e300,\"yes\":1}", "{\"t\":\"pause\",\"on\":true}", "x".repeat(900)]:
		bo.ws.send_text(text)
	bo.ws.send(PackedByteArray([1]))
	bo.ws.send(PackedByteArray([1, 2, 3, 4, 5, 6]))
	await _frames(8)
	_check(g.lobby.size() == 3 and not g.in_match and bo.me()["name"] == "Bo", "changes nothing")

	print("starting")
	for p: Phone in [ann, bo]:
		p.say({"t": "ready", "on": true})
	await _frames(8)
	cy.say({"t": "ready", "on": true})
	await _frames(20)
	_check(not g.in_match and g._menu._local_ready.text == "3 / 3 ready", "ready only says so (%s)" % g._menu._local_ready.text)
	g.pick_seat(1, 1)
	await _frames(8)
	var tv: Dictionary = g._entry(1)
	_check(g.lobby.size() == 4 and tv["team"] == 1, "Player 1 takes a seat at the TV")
	bo.say({"t": "swap", "id": 1})
	cy.say({"t": "seat", "team": 0, "role": 1, "slot": 0})
	g.ask_swap(int(bo.state["me"]))
	await _frames(8)
	_check(g.lobby.all(func(e: Dictionary) -> bool: return e["wants"] == 0) and cy.me()["team"] == 1, "nobody ready can ask, be asked or move")
	_check(not ann.state["players"].filter(func(p: Dictionary) -> bool: return p["id"] == bo.state["me"])[0]["swaps"], "and the phones know it")
	bo.say({"t": "ready", "on": false})
	bo.say({"t": "swap", "id": 1})
	await _frames(8)
	_check(tv["role"] == 1 and g._entry(int(bo.state["me"]))["wants"] == 1, "a phone can ask Player 1 to swap")
	g.ask_swap(int(bo.state["me"]))
	await _frames(8)
	_check(tv["role"] == 0 and bo.me()["role"] == 1, "and they do when Player 1 agrees")
	g.leave_seat()
	await _frames(4)
	bo.say({"t": "seat", "team": 1, "role": 0, "slot": 0})
	await _frames(8)
	_check(g.start_local_match() == "", "Player 1 starts it, playing or not")
	await _frames(8)
	_check(g.in_match and g.humans.size() == 3 and g._menu.page() == "", "the match starts with three players")
	var names: Array = g._view.labels.values()
	names.sort()
	_check(names == ["Ann", "Bo", "Cyd"], "labelled by name (%s)" % [names])
	_check(ann.state["kind"] == "overlord" and cy.state["kind"] == "grey", "each phone knows what it plays")

	print("playing")
	for p: Phone in [ann, bo, cy]:
		p.input = [127, 0, 0]
		await _frames(8)
		var moving := []
		for u in g.sim.units:
			if u.id in g._view.labels and u.in_move.x > 0.9:
				moving.append(g._view.labels[u.id])
		_check(moving == [p.me()["name"]], "%s's stick moves only %s (%s)" % [p.name, p.name, moving])
		p.input = [0, 0, 0]
		await _frames(8)
	# A press and release that arrive in the same tick.
	var presses := [0]
	for i in 3:
		cy.input = [0, 0, JUMP]
		cy.send_input()
		cy.input = [0, 0, 0]
		cy.send_input()
		for k in 8:
			await physics_frame
			if _unit(cy).in_jump:
				presses[0] += 1
	_check(presses[0] == 3, "a tap too quick for a tick still presses jump for one (%d of 3)" % presses[0])
	_unit(cy).warrior = true
	await _frames(8)
	_check(cy.state["kind"] == "warrior", "a warrior's phone is told")

	print("pausing")
	bo.say({"t": "pause", "on": true})
	await _frames(8)
	_check(g.paused and g._menu.page() == "pause" and g._menu._pause_note.text.contains("Paused by Bo"), "a phone pauses the TV, which says who did")
	_check(ann.state["paused"] and ann.state["by"] == "Bo", "and so do the other phones")
	var tick: int = g.sim.tick
	await _frames(5)
	_check(g.sim.tick == tick, "nothing moves")
	ann.say({"t": "pause", "on": false})
	await _frames(8)
	_check(not g.paused and g._menu.page() == "" and not bo.state["paused"], "another phone carries on")

	print("dropping out")
	var seat: Dictionary = g.humans[g.seat_key(int(bo.state["me"]))]
	bo.ws.close()
	await _frames(12)
	_check(g.humans.size() == 2 and g.notice.contains("Bo"), "a bot takes over (%s)" % g.notice)
	bo.connect_to(port)
	await _until(func() -> bool: return bo.state.has("me"))
	_check(g.humans.get(g.seat_key(int(bo.state["me"]))) == seat and g.humans.size() == 3, "coming back gets the same seat")
	bo.input = [127, 0, 0]
	await _frames(8)
	bo.quiet = true
	OS.delay_msec(Phones.QUIET_MSEC + 100)
	for p: Phone in [ann, cy]:
		p.send_input()
	await _frames(4)
	_check(_unit(bo).in_move == Vector2.ZERO, "a phone gone quiet lets go of the stick")
	bo.quiet = false
	bo.input = [0, 0, 0]
	await _frames(4)

	print("joining mid-match")
	var di := await _join("Di")
	_check(di.state["phase"] == "match" and di.state["kind"] == "" and di.state["open"].size() == 3, "Di is offered each of the bots' seats (%s)" % [di.state.get("open")])
	di.say({"t": "seat", "team": 0, "role": 1, "slot": 0})
	await _frames(8)
	_check(di.state["kind"] == "grey" and g.humans.size() == 4, "and takes one")
	di.say({"t": "leave"})
	await _frames(8)
	_check(g.humans.size() == 3 and g.lobby.size() == 3 and di.state["phase"] == "left", "leaving hands it back (%d, %d, %s)" % [g.humans.size(), g.lobby.size(), di.state["phase"]])
	_phones.erase(di)

	print("a keyboard beside the phones")
	await _press(KEY_SPACE)
	_check(g.humans.size() == 4 and "P1" in g._view.labels.values(), "joins with jump, since nobody started alone (%s)" % [g._view.labels.values()])
	_check(g.voters().size() == 4, "and gets a vote")
	g.remove_player(1)

	print("winning")
	g.sim.winner = 0
	g.sim.win_reason = Sim.Win.ECONOMIC
	await _until(func() -> bool: return ann.state["phase"] == "over")
	_check(ann.state["phase"] == "over" and not ann.state["decided"], "phones show the round is over")
	cy.say({"t": "next"})
	await _frames(8)
	_check(g.sim.winner < 0 and ann.state["phase"] == "match" and g.humans.size() == 3, "any of them starts the next")
	g.sim.winner = 0
	g.sim.win_reason = Sim.Win.ECONOMIC
	await _until(func() -> bool: return ann.state["phase"] == "over")
	_check(ann.state["decided"] and ann.state["voters"] == 3, "the match is decided, and all three vote")
	ann.say({"t": "vote", "again": true})
	ann.say({"t": "vote", "again": true})
	bo.say({"t": "vote", "again": true})
	await _frames(8)
	_check(cy.state["votes"] == 2 and ann.state["voted"], "two want a rematch")
	cy.say({"t": "vote", "again": true})
	await _frames(8)
	_check(g.in_match and g.map_wins == [0, 0] and g.humans.size() == 3, "all three get one")
	g.end_match()
	await _frames(8)
	_check(ann.state["phase"] == "lobby" and g.phones != null and g._menu.page() == "local", "ending it goes back to the lobby")
	_check(g.lobby.size() == 3 and not ann.me()["ready"], "with everyone still there")

	print("a full house")
	for n: String in ["Ed", "Flo", "Gus", "Hal", "Ivy"]:
		await _join(n)
	_check(g.lobby.size() == 8 and g.greys_per_team == 3, "eight phones make it a 4v4")
	var seats := {}
	for e: Dictionary in g.lobby:
		seats["%d %d" % [e["team"], e["role"]]] = seats.get("%d %d" % [e["team"], e["role"]], 0) + 1
	_check(seats == {"0 0": 1, "1 0": 1, "0 1": 3, "1 1": 3}, "in a seat each (%s)" % [seats])
	var jo := Phone.new("Jo")
	jo.connect_to(port)
	_phones.append(jo)
	await _until(func() -> bool: return jo.state.has("phase"))
	_check(jo.state["phase"] == "full", "a ninth is told it's full")
	bo.say({"t": "leave"})
	await _until(func() -> bool: return jo.state["phase"] == "lobby")
	_check(jo.state["phase"] == "lobby" and g.lobby.size() == 8, "and gets in when someone leaves")
	_phones.erase(bo)

	print("closing")
	g.start_local(1)
	await _frames(8)
	_check(g.phones == null and g.humans.size() == 1 and g.lobby.size() == 1, "a new game sends the phones home")
	_check(ann.ws.get_ready_state() != WebSocketPeer.STATE_OPEN, "and hangs up on them")
	_check((await _fetch(port, "GET / HTTP/1.1\r\n\r\n")) == "", "nothing is listening any more")

	print("ALL TESTS PASSED" if _failed == 0 else "%d FAILED" % _failed)
	_watchdog.stop()
	g.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	quit(1 if _failed > 0 else 0)


const QR_MD5 := "982b2ea1a4737e54de03d617aeec2b6c"


func _unit(p: Phone):
	return g._unit_of(g.seat_key(int(p.state["me"])))


func _join(name: String, device = null) -> Phone:
	var p := Phone.new(name)
	p.device = device
	p.connect_to(g.phones.server.port)
	_phones.append(p)
	await _until(func() -> bool: return p.state.has("me"))
	return p


func _press(k: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(4)


func _until(done: Callable) -> void:
	for i in 300:
		if done.call():
			return
		await _frames(1)


## Everything the server answers `request` with, until it hangs up.
func _fetch(port: int, request: String) -> String:
	var c := StreamPeerTCP.new()
	c.connect_to_host("127.0.0.1", port)
	var got := PackedByteArray()
	var sent := false
	for i in 200:
		await _frames(1)
		c.poll()
		if c.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			if not sent:
				sent = true
				c.put_data(request.to_ascii_buffer())
			if c.get_available_bytes() > 0:
				got.append_array(c.get_data(c.get_available_bytes())[1])
		elif c.get_status() != StreamPeerTCP.STATUS_CONNECTING:
			break
		var text := got.get_string_from_utf8()
		var at := text.find("\r\n\r\n")
		if at > 0 and got.size() >= at + 4 + int(text.get_slice("Content-Length: ", 1)):
			break
	c.disconnect_from_host()
	return got.get_string_from_utf8()


func _frames(n: int) -> void:
	for i in n:
		for p in _phones:
			p.poll()
		await physics_frame


func _check(cond: bool, what: String) -> void:
	_last = what
	print("  %s  %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_failed += 1
