extends RefCounted
## Phones as controllers. While this exists the game is in "play with phones"
## mode: a local game whose players are in main.gd's lobby list like an online
## room's, each on a phone's browser instead of a machine of their own. This
## keeps track of which phone is which player, passes on what they press as
## input packets, and tells every phone what to show.
##
## A phone says (JSON): hello {token, name}, name {name}, seat {team, role},
## swap {id}, ready {on}, pause {on}, next, vote {again}, leave. And while it's
## open, at least every half second, 3 bytes: stick x and y (signed, -127 to
## 127) and InputFrame's buttons. It hears one thing: its whole state as JSON,
## whenever that changes.

const Cfg = preload("res://scripts/sim/config.gd")
const E = preload("res://scripts/sim/entities.gd")
const InputFrame = preload("res://scripts/sim/input_frame.gd")
const Settings = preload("res://scripts/settings.gd")
const NetPeer = preload("res://scripts/net/net_peer.gd")
const PhoneServer = preload("res://scripts/phone/phone_server.gd")

## Phones' places in an input packet, after LocalInput's own devices.
const DEVICES := ["phone0", "phone1", "phone2", "phone3", "phone4", "phone5", "phone6", "phone7"]
const FIRST_ID := 100 # phone n is player FIRST_ID + n in the lobby; peers never get there offline
const QUIET_MSEC := 1000 # with nothing heard for this long, a phone's player stands still
const LOST_MSEC := 4000 # and after this it has dropped out
const KEPT_MSEC := 20000 # a dropped phone keeps its place in the lobby this long
const HELLO_MSEC := 5000 # a phone that doesn't say who it is by then is hung up on
const COUNTDOWN := 300 # ticks from everyone being ready to the match
const TELL_EVERY := 3 # ticks between looks at what has changed for the phones
const MAX_QUEUE := 8 # input messages waiting; more than this means they came in a burst

var game # Main
var server := PhoneServer.new()
var countdown := -1 # ticks until the match starts, or -1
var paused_by := "" # who paused the match from their phone
var address := 0 # which of this machine's addresses to show

var _addresses := PackedStringArray()
var _slots: Array = [] # per DEVICES: null, or {"token", "client" (0: dropped out), "lost": msec, "queue", "cur": [x, y, buttons]}
var _clients := {} # socket id -> {"slot": -1 until it says hello, "born", "heard": msec, "told": String, "full": bool}
var _ticks := 0


func _init() -> void:
	_slots.resize(DEVICES.size())


func start() -> String:
	_addresses = NetPeer.lan_addresses()
	if _addresses.is_empty():
		return "This machine isn't on a network, so phones can't reach it."
	return server.start()


func stop() -> void:
	server.stop()


# --- For the TV ----------------------------------------------------------

## Where phones go, without the http://.
func host() -> String:
	return "%s:%d" % [_addresses[address], server.port]


func url() -> String:
	return "http://%s/" % host()


func address_count() -> int:
	return _addresses.size()


## Show another of this machine's addresses: the first may be a VPN's.
func next_address() -> void:
	address = (address + 1) % _addresses.size()


## Phones connected now.
func count() -> int:
	return _slots.filter(func(s) -> bool: return s != null and s["client"] != 0).size()


static func id_of(slot: int) -> int:
	return FIRST_ID + slot


## The humans key of player `id`.
func key_of(id: int) -> String:
	return game._key(game.LOCAL, DEVICES[id - FIRST_ID])


## Whether the player `id`'s phone is connected.
func here(id: int) -> bool:
	var s = _slots[id - FIRST_ID]
	return s != null and s["client"] != 0


# --- Each tick -----------------------------------------------------------

func poll() -> void:
	for ev: Array in server.poll():
		var c: Dictionary = _clients.get(ev[1], {})
		match ev[0]:
			"open":
				var now := Time.get_ticks_msec()
				_clients[ev[1]] = {"slot": -1, "born": now, "heard": now, "told": "", "full": false}
			"close":
				_lost(ev[1])
			"bytes":
				if not c.is_empty():
					_heard_input(c, ev[2])
			"text":
				if not c.is_empty():
					c["heard"] = Time.get_ticks_msec()
					var json := JSON.new() # (parse_string would log whatever isn't JSON)
					if json.parse(ev[2]) == OK and json.data is Dictionary and json.data.get("t") is String:
						_heard(ev[1], c, json.data)
	_check_times()
	_count_down()
	_ticks += 1
	if _ticks % TELL_EVERY == 0:
		tell()


func _check_times() -> void:
	var now := Time.get_ticks_msec()
	for id: int in _clients.keys():
		var c: Dictionary = _clients[id]
		if now - c["heard"] > LOST_MSEC or (c["slot"] < 0 and not c["full"] and now - c["born"] > HELLO_MSEC):
			server.drop(id)
			_lost(id)
		elif c["slot"] >= 0 and now - c["heard"] > QUIET_MSEC:
			_still(_slots[c["slot"]])
		if c["full"] and _clients.has(id) and _slots.has(null):
			_hello(id, c, c["token"], c["name"])
	if not game.in_match:
		for i in _slots.size():
			if _slots[i] != null and _slots[i]["client"] == 0 and now - _slots[i]["lost"] > KEPT_MSEC:
				_forget(i)


## Once every phone is ready the match is moments away: long enough for someone
## still scanning the code to get in, which calls it off until they're ready.
func _count_down() -> void:
	var ready: bool = not game.in_match and count() > 0 and game.phones_page_open()
	for e: Dictionary in game.lobby:
		if here(e["id"]) and not e["ready"]:
			ready = false
	if not ready:
		countdown = -1
	elif countdown < 0:
		countdown = COUNTDOWN
	else:
		countdown -= 1
		if countdown <= 0:
			countdown = -1
			game.start_phones()


## This tick's input from every phone, laid out like LocalInput's packets.
func packet() -> PackedByteArray:
	var p := PackedByteArray()
	p.resize(_slots.size() * InputFrame.UNIT_BYTES)
	for i in _slots.size():
		var s = _slots[i]
		if s == null:
			continue
		_take(s)
		var o := i * InputFrame.UNIT_BYTES
		p.encode_s8(o, s["cur"][0])
		p.encode_s8(o + 1, s["cur"][1])
		p[o + 4] = s["cur"][2]
	return p


## Catch up with what the phone has sent, but stop at the second change of
## buttons: a tap whose press and release arrive together still counts.
func _take(s: Dictionary) -> void:
	var changed := false
	while not s["queue"].is_empty():
		var next: Array = s["queue"][0]
		if next[2] != s["cur"][2]:
			if changed:
				return
			changed = true
		s["cur"] = next
		s["queue"].pop_front()


func _still(s: Dictionary) -> void:
	s["queue"].clear()
	s["cur"] = [0, 0, 0]


# --- What phones say -----------------------------------------------------

func _heard_input(c: Dictionary, p: PackedByteArray) -> void:
	if p.size() != 3:
		return
	c["heard"] = Time.get_ticks_msec()
	if c["slot"] < 0:
		return
	var s: Dictionary = _slots[c["slot"]]
	var now := [maxi(p.decode_s8(0), -127), maxi(p.decode_s8(1), -127), p[2] & InputFrame.PLAY_BUTTONS]
	if not game.in_match or game.paused or game.menu_open():
		s["queue"].clear() # nobody is taking them
	if s["queue"].size() >= MAX_QUEUE:
		s["queue"].clear()
	s["queue"].append(now)


func _heard(client: int, c: Dictionary, m: Dictionary) -> void:
	var type: String = m["t"]
	if type == "hello":
		if c["slot"] < 0 and m.get("token") is String and m["token"].length() >= 8 and m["token"].length() <= 64:
			_hello(client, c, m["token"], m["name"] if m.get("name") is String else "")
		return
	if c["slot"] < 0:
		return
	var id := id_of(c["slot"])
	match type:
		"name":
			if m.get("name") is String:
				game._rename(id, m["name"])
		"seat":
			var team := _int(m.get("team"))
			var role := _int(m.get("role"))
			if team in [0, 1] and role in [game.OVERLORD, game.GREY]:
				if not game.in_match:
					game._set_seat(id, team, role)
				elif not game.humans.has(key_of(id)):
					game.sit_phone(id, team, role)
		"swap":
			var other := _int(m.get("id"))
			if other == 0 or (other != id and _entry(other).size() > 0 and here(other)):
				game._ask_swap(id, other)
		"ready":
			if m.get("on") is bool:
				game._set_ready(id, m["on"])
		"pause":
			if m.get("on") is bool:
				game.pause_from_phone(_entry(id).get("name", ""), m["on"])
		"next":
			game.next_from_phone()
		"vote":
			if m.get("again") is bool and id in game.voters():
				game.vote_from_phone(id, m["again"])
		"leave":
			var name: String = _entry(id).get("name", "")
			_clients.erase(client)
			server.send(client, JSON.stringify({"phase": "left"}))
			server.drop(client)
			_forget(c["slot"])
			game._say("%s left." % name)


## JSON's numbers are all floats. -1 if it isn't one.
static func _int(v) -> int:
	return int(v) if v is float and absf(v) < 1e6 else -1


func _entry(id: int) -> Dictionary:
	for e: Dictionary in game.lobby:
		if e["id"] == id:
			return e
	return {}


## A phone says who it is. One we know gets its place back; a new one gets a
## place and, before a match, a seat.
func _hello(client: int, c: Dictionary, token: String, name: String) -> void:
	for i in _slots.size():
		if _slots[i] != null and _slots[i]["token"] == token:
			var s: Dictionary = _slots[i]
			var old: int = s["client"]
			if old != 0: # the same browser, open twice or reconnecting before we noticed
				server.send(old, JSON.stringify({"phase": "elsewhere"}))
				server.drop(old)
				_clients.erase(old)
			s["client"] = client
			_still(s)
			c["slot"] = i
			var e := _entry(id_of(i))
			if game.in_match and not game.humans.has(key_of(id_of(i))) and e["team"] >= 0:
				game.sit_phone(id_of(i), e["team"], e["role"], true)
				game._say("%s is back." % e["name"])
			return
	var at := _slots.find(null)
	if at < 0: # someone who dropped out gives up their place first
		for i in _slots.size():
			if at < 0 and _slots[i]["client"] == 0:
				_forget(i)
				at = i
	if at < 0:
		c["full"] = true # told so, and let in when there's room
		c["token"] = token
		c["name"] = name
		return
	c["full"] = false
	c["slot"] = at
	_slots[at] = {"token": token, "client": client, "lost": 0, "queue": [], "cur": [0, 0, 0]}
	name = Settings.clean_name(name)
	game.add_phone(id_of(at), name if name != "" else "Player %d" % (at + 1))


## A phone's connection is gone. Its player keeps their place for a while, and
## a bot takes over in the match.
func _lost(client: int) -> void:
	var c: Dictionary = _clients.get(client, {})
	_clients.erase(client)
	if c.is_empty() or c["slot"] < 0:
		return
	var s: Dictionary = _slots[c["slot"]]
	s["client"] = 0
	s["lost"] = Time.get_ticks_msec()
	_still(s)
	var id := id_of(c["slot"])
	_entry(id)["ready"] = false
	game.unsit_phone(id)


## Player `i` is gone for good.
func _forget(i: int) -> void:
	_slots[i] = null
	game.remove_phone(id_of(i))


# --- What phones are told ------------------------------------------------

## Send each phone its state if that has changed.
func tell() -> void:
	var shared := {}
	for client: int in _clients:
		var c: Dictionary = _clients[client]
		if c["slot"] < 0 and not c["full"]:
			continue
		if shared.is_empty():
			shared = _shared_state()
		var text := JSON.stringify({"phase": "full", "build": server.build} if c["full"] else _state(shared, id_of(c["slot"])))
		if text != c["told"]:
			c["told"] = text
			server.send(client, text)


func _shared_state() -> Dictionary:
	var players := []
	for e: Dictionary in game.lobby:
		players.append({"id": e["id"], "name": e["name"], "team": e["team"], "role": e["role"],
				"ready": e["ready"], "wants": e["wants"], "here": here(e["id"])})
	var out := {
		"build": server.build, "phase": "lobby", "teams": Cfg.TEAM_NAMES, "greys": game.greys_per_team,
		"players": players, "count": ceili(countdown / 60.0) if countdown >= 0 else -1,
	}
	if not game.in_match:
		return out
	out["phase"] = "match"
	out["paused"] = game.paused or game.menu_open()
	out["by"] = paused_by
	if game.win_confirmed and game._win_ticks > game.BANNER_HOLD:
		out["phase"] = "over"
		out["decided"] = game.match_winner >= 0
		out["winner"] = game.sim.winner
		out["score"] = game.map_wins
		out["votes"] = game.replay_votes.size()
		out["voters"] = game.voters().size()
	return out


func _state(shared: Dictionary, id: int) -> Dictionary:
	var out := shared.duplicate()
	out["me"] = id
	if not game.in_match:
		return out
	var key := key_of(id)
	out["kind"] = ""
	if game.humans.has(key):
		var u: E.Unit = game._unit_of(key)
		out["kind"] = "overlord" if u.kind == E.Kind.OVERLORD else ("warrior" if u.warrior else "grey")
		out["alive"] = u.alive
	else:
		out["open"] = game.open_seats()
	out["voted"] = id in game.replay_votes
	return out
