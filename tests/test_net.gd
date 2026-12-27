extends SceneTree
## Online play over loopback: a host and two clients in one process, each a
## full game with scripted "players". Checks that every machine's sim agrees
## on every tick, through a late join, a new map, a player leaving and a
## mismatched build being turned away; and that the lobby handles names,
## teams, team sizes, bot difficulty, a full room, readying up, and the vote
## to play again or come back after a match. Runs in real
## time, about 45 s; each section prints how long it took.
##   godot --headless --path . --script tests/test_net.gd

const Main = preload("res://scripts/main.gd")
const Sim = preload("res://scripts/sim/sim.gd")
const RelayClient = preload("res://relay/relay_client.gd")
const RP = preload("res://relay/relay_protocol.gd")
const LocalInput = preload("res://scripts/input/local_input.gd")
const InputFrame = preload("res://scripts/sim/input_frame.gd")
const Watchdog = preload("res://tests/watchdog.gd")
const Settings = preload("res://scripts/settings.gd")
const Bot = preload("res://scripts/sim/bot.gd")
const Cfg = preload("res://scripts/sim/config.gd")

## Fails the run, saying where it was, if it takes longer than this; a normal
## run takes 44 s, nearly all of it real games running at real speed.
const TIME_LIMIT := 60

## The relay server isn't part of this repo, only its client is (relay/). The
## relay tests play through the real one: tools/update_relay.sh fetches it from
## game-relay, at the tag in relay/VERSION, into this folder, which git ignores.
const RELAY_SERVER_DIR := "res://tests/relay_server"



## Runs a relay server inside the test, polled every physics frame.
class RelayNode extends Node:
	var relay: RefCounted # game-relay's relay_server.gd

	func _physics_process(_delta: float) -> void:
		relay.poll()


## Plays kb1 like a restless human: a new random move and buttons every few ticks.
class ScriptedInput extends LocalInput:
	var rng := RandomNumberGenerator.new()
	var held := {}
	var n := 0

	func _init(p_seed: int) -> void:
		super()
		rng.seed = p_seed

	func poll() -> void:
		n += 1
		super()

	func _read(device: String) -> Dictionary:
		var s := _blank()
		if device != "kb1":
			return s
		if n % 9 == 0 or held.is_empty():
			held = {
				"move": Vector2(rng.randi_range(-1, 1), rng.randi_range(-1, 1)),
				"jump": rng.randf() < 0.3, "action": rng.randf() < 0.4, "beam": rng.randf() < 0.3, "shield": rng.randf() < 0.3,
			}
		s.merge(held, true)
		return s


## kb2 holds right + jump + Enter; nothing else is pressed.
class TwoDevices extends LocalInput:
	func _read(device: String) -> Dictionary:
		var s := _blank()
		if device == "kb2":
			s.merge({"move": Vector2.RIGHT, "jump": true, "join": true}, true)
		return s


var _failed := 0
var _current := ""
var _port := 0 # first of 4 free UDP ports; see _free_ports()
var _started := 0 # msec, when the run began
var _section_from := 0 # msec, when the current section began
var _watchdog: Watchdog
var _relay_server: GDScript
var _scratch := "" # settings file for this run, so it leaves the player's alone


func _initialize() -> void:
	_scratch = "user://test_net_settings_%d.cfg" % OS.get_process_id()
	Settings.path = _scratch
	_relay_server = _load_relay_server()
	if _relay_server == null:
		printerr("test_net needs the relay server from game-relay %s in tests/relay_server/.\nFetch it with: tools/update_relay.sh --server" % _relay_tag("res://relay"))
		quit(1)
		return
	_port = _free_ports(4)
	_started = Time.get_ticks_msec()
	_section_from = _started
	_watchdog = Watchdog.new(TIME_LIMIT, func() -> String: return _current)
	_run.call_deferred()


## game-relay's server script at the tag relay/ was copied at, fetching it if
## it's missing or from another tag. Null if it can't be had.
func _load_relay_server() -> GDScript:
	var path := RELAY_SERVER_DIR + "/relay_server.gd"
	var want := _relay_tag("res://relay")
	if _relay_tag(RELAY_SERVER_DIR) != want or not FileAccess.file_exists(path):
		var out := []
		var script := ProjectSettings.globalize_path("res://tools/update_relay.sh")
		if OS.execute("bash", [script, "--server"], out, true) != 0:
			printerr("tools/update_relay.sh --server failed:\n%s" % "\n".join(out))
			return null
	if _relay_tag(RELAY_SERVER_DIR) != want or not FileAccess.file_exists(path):
		return null
	return load(path) as GDScript


## The game-relay tag written in a folder's VERSION file, "" if it has none.
static func _relay_tag(dir: String) -> String:
	var path := dir + "/VERSION"
	return FileAccess.get_file_as_string(path).strip_edges() if FileAccess.file_exists(path) else ""


## The first of `count` consecutive UDP ports nothing is using, picked at
## random, so two runs at once (say, in two worktrees) don't collide.
static func _free_ports(count: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for attempt in 50:
		var base := rng.randi_range(20000, 40000)
		var socks: Array[PacketPeerUDP] = []
		for i in count:
			var u := PacketPeerUDP.new()
			if u.bind(base + i) != OK:
				break
			socks.append(u)
		for u in socks:
			u.close()
		if socks.size() == count:
			return base
	return 24690


func _run() -> void:
	_current = "starts at the menus, local play from there"
	var solo := _game(7)
	await physics_frame
	_check(not solo.in_match and solo._menu.page() == "home", "the game should open on the home screen (%s)" % solo._menu.page())
	solo.start_local(2)
	await _settle()
	_check(solo.in_match and solo.sim.greys_per_team == 2 and not solo._menu.is_open(), "Play local should start a 3v3 with the menus out of the way")
	_check(solo.humans.size() == 1, "player 1 should have a seat")
	_report()

	_current = "more players off: every device drives player 1"
	var two := TwoDevices.new()
	two.poll()
	var U := InputFrame.UNIT_BYTES
	var both := two.packet(false)
	_check(both[U + 4] & InputFrame.JOIN != 0 and both.decode_s8(U) == 127, "with more players allowed, kb2 sends its own input and can join")
	var one := two.packet(true)
	_check(one.decode_s8(0) == 127 and one[4] & InputFrame.JUMP != 0, "solo, kb2's move and jump should drive player 1")
	var joins := false
	for i in range(1, LocalInput.DEVICES.size()):
		joins = joins or one[i * U + 4] != 0 or one.decode_s8(i * U) != 0
	_check(not joins, "solo, no other device should send input or a join")
	_check(one[4] & InputFrame.JOIN == 0, "kb2's Enter shouldn't turn into a join for player 1")
	_report()

	_current = "offline win: banner, score, next map"
	await physics_frame # so the win lands right before the game's own tick
	solo.sim._win(0, Sim.Win.ECONOMIC)
	await physics_frame
	_check(solo.win_confirmed and solo.map_wins == [1, 0], "a win should count at once offline (%s)" % [solo.map_wins])
	_check(solo.map_results == [[0, Sim.Win.ECONOMIC]], "and say how it was won, for the win screen (%s)" % [solo.map_results])
	var solo_epoch: int = solo._epoch
	_check(await _until(func() -> bool: return solo._epoch > solo_epoch, 4.0), "a press after the banner starts the next map")
	_check(not solo.win_confirmed and solo.map_wins == [1, 0], "the next map starts clean, score kept")
	_report()

	_current = "offline match won: vote to play again, or back to the local menu"
	solo.set("_input", LocalInput.new()) # nobody presses anything from here on (Node has an _input method too)
	var solo_seats: Dictionary = solo.humans.duplicate(true)
	solo.sim._win(0, Sim.Win.MILITARY)
	await physics_frame
	_check(solo.match_winner == 0, "a second map win takes the match")
	solo.vote(true)
	_check(solo.match_winner == 0, "a vote in the banner's first second doesn't count")
	await _frames(Main.BANNER_HOLD)
	_check(solo.in_match and solo.match_winner == 0, "the banner waits for a vote")
	var rematch_from: int = solo._epoch
	solo.vote(true)
	_check(solo.in_match and solo.match_winner < 0 and solo.map_wins == [0, 0] and solo._epoch > rematch_from,
			"voting to play again starts the match over (%s)" % [solo.map_wins])
	_check(solo.humans == solo_seats, "with the same seats")
	for i in 2:
		await physics_frame
		solo.sim._win(1, Sim.Win.TRACTOR)
		await physics_frame
		if i == 0:
			solo._advance_map()
	_check(solo.match_winner == 1, "the rematch is decided too")
	solo._win_ticks = Main.BACK_TO_LOBBY - 3
	_check(await _until(func() -> bool: return not solo.in_match, 1.0), "with no vote, the banner times out and ends the match")
	await _settle()
	_check(solo._menu.page() == "local", "and goes back to local setup (%s)" % solo._menu.page())
	_report()

	_current = "offline match length: a single map, or best of 5"
	_check(solo.maps_to_win == 2, "matches start as best of 3")
	_check(solo.set_maps_to_win(1) == "" and solo.maps_to_win == 1 and Settings.value("maps_to_win") == 1, "a single map can be picked, and is saved")
	solo.start_local(1)
	await _settle()
	_check(solo.set_maps_to_win(3) != "" and solo.maps_to_win == 1, "the match length can't change mid-match")
	_check(solo.notice.contains("Single round"), "the match says it's a single map as it starts (%s)" % solo.notice)
	await physics_frame
	solo.sim._win(1, Sim.Win.ECONOMIC)
	await physics_frame
	_check(solo.match_winner == 1 and solo.map_wins == [0, 1], "one map win takes a single-map match")
	solo.end_match()
	_check(solo.set_maps_to_win(3) == "" and solo.maps_to_win == 3, "best of 5 can be picked between matches")
	solo.start_local(1)
	await _settle()
	_check(solo.notice.contains("best of 5"), "the match says it's best of 5 (%s)" % solo.notice)
	for i in 3:
		await physics_frame
		solo.sim._win(0, Sim.Win.TRACTOR)
		await physics_frame
		if i < 2:
			_check(solo.match_winner < 0, "%d map wins don't take a best of 5" % (i + 1))
			if i == 0:
				# Nobody presses anything: the next round starts on its own.
				var ep: int = solo._epoch
				solo._win_ticks = Main.NEXT_ROUND - 3
				_check(await _until(func() -> bool: return solo._epoch > ep and not solo.win_confirmed, 1.0),
						"with no press, the next round starts after NEXT_ROUND ticks")
			else:
				solo._advance_map()
			await physics_frame
	_check(solo.match_winner == 0 and solo.map_wins == [3, 0], "three do (%s)" % [solo.map_wins])
	solo.end_match()
	solo.set_maps_to_win(2)

	_current = "offline: rounds take turns between the tractor and the bull, or stick to one"
	_check(solo.objectives == Main.Objectives.TAKE_TURNS, "rounds start out taking turns")
	solo.start_local(1)
	await _settle()
	var first: int = solo.sim.objective
	_check(solo.notice.begins_with(Sim.OBJECTIVE_NAMES[first] + " round."), "the round says which it is as it starts (%s)" % solo.notice)
	var seen := [first]
	for i in 3:
		solo._advance_map()
		await physics_frame
		seen.append(solo.sim.objective)
	_check(seen == [first, 1 - first, first, 1 - first], "each round swaps (%s)" % [seen])
	solo.end_match()
	solo.start_local(1)
	await _settle()
	_check(solo.sim.objective == first, "and the next match carries on the turns (%d after %s)" % [solo.sim.objective, seen])
	_check(solo.set_objectives(Main.Objectives.BULL) == "" and Settings.value("objectives") == Main.Objectives.BULL, "the bull can be picked for every round, and is saved")
	seen = []
	for i in 3:
		solo._advance_map()
		await physics_frame
		seen.append(solo.sim.objective)
	_check(seen == [Sim.Objective.BULL, Sim.Objective.BULL, Sim.Objective.BULL], "then every round is a bull round (%s)" % [seen])
	solo.set_objectives(Main.Objectives.TRACTOR)
	solo._advance_map()
	await physics_frame
	_check(solo.sim.objective == Sim.Objective.TRACTOR and solo.sim.bull.pos == solo.sim.map.bull_start, "or a tractor round")
	solo.sim._win(0, Sim.Win.BULL)
	solo.end_match()
	solo.set_objectives(Main.Objectives.TAKE_TURNS)
	solo.queue_free()
	_report()

	var host := _game(1, "Hana")
	var c1 := _game(2, "Cleo")
	await physics_frame
	_check(host.host_lan(_port) == "", "host should start")
	_check(c1.join("127.0.0.1:%d" % _port) == "", "client should start connecting")

	_current = "client joins the lobby, host starts, they play"
	_check(await _until(func() -> bool: return c1.in_lobby and c1.lobby.size() == 2, 8.0), "client should reach the lobby within 8 s")
	_check(not c1.in_match and not host.in_match, "nobody plays until the host starts")
	_check(host._name_of(c1.net.id()) == "Cleo" and c1._name_of(1) == "Hana", "both should see each other's names")
	await _settle()
	_check(c1._menu.page() == "lobby" and host._menu.page() == "lobby", "both should be looking at the lobby")
	host.start_match()
	_check(await _until(func() -> bool: return c1._started and c1.sim.tick > 240, 8.0), "client should be playing within 8 s")
	var key1 := "%d:kb1" % c1.net.id()
	_check(host.humans.has(key1), "the client's keyboard should have a seat")
	_check(c1.you == "Cleo", "the client's unit should carry its name (%s)" % c1.you)
	var unit_id: int = host._unit_of(key1).id
	_check(await _until(func() -> bool: return host.sim.units[unit_id].in_move != Vector2.ZERO, 2.0),
			"the client's input should drive its unit on the host")
	_check_sync(host, c1, 200)
	_report()

	_current = "second client joins mid-map"
	var c2 := _game(3, "Dax")
	await physics_frame
	c2.join("127.0.0.1:%d" % _port)
	_check(await _until(func() -> bool: return c2._started, 8.0), "late joiner should get the match")
	var joined_at: int = c2.sim.tick
	_check(joined_at > 200, "and start from the host's snapshot, not tick 0 (%d)" % joined_at)
	_check(await _until(func() -> bool: return c2.sim.tick > joined_at + 180, 8.0), "late joiner should be playing")
	_check_sync(host, c2, 150)
	_check_sync(host, c1, 400)
	_check(host.waiting_t < 30, "host shouldn't be stuck waiting")
	_report()

	_current = "new map for everyone"
	host.map_wins = [1, 0]
	host.map_results = [[0, Sim.Win.TRACTOR]] # as if the host's last map had been won that way
	host._new_map()
	var ep: int = host._epoch
	_check(await _until(func() -> bool: return c1._epoch == ep and c2._epoch == ep and c1.sim.tick > 120 and c2.sim.tick > 120, 5.0), "clients should follow to the new map")
	_check(c1._seed == host._seed and c2._seed == host._seed, "same seed everywhere")
	_check(c1.map_results == [[0, Sim.Win.TRACTOR]] and c2.map_wins == [1, 0], "and the match so far, for the win screen (%s)" % [c1.map_results])
	_check_sync(host, c1, 100)
	_check_sync(host, c2, 100)
	_report()

	_current = "a player leaves"
	var tick_before: int = host.sim.tick
	c1.leave()
	_check(await _until(func() -> bool: return not host.humans.has(key1), 5.0), "host should free the leaver's seat")
	_check(c1.role == Main.Role.OFFLINE and not c1.in_match, "the leaver is back at the menus")
	_check(host._name_of(int(key1.get_slice(":", 0))) == "" and host.lobby.size() == 2, "and out of the host's lobby (%d)" % host.lobby.size())
	_check(await _until(func() -> bool: return host.sim.tick > tick_before + 120, 5.0), "host keeps going without them")
	_check_sync(host, c2, 200)
	_report()

	_current = "a desynced client is put back in step"
	# Corrupt it, rollback history included, so a rewind can't quietly undo it.
	c2.sim.silo[0] += 5
	var scratch := Sim.new(1, c2.greys_per_team)
	for k: int in c2._states:
		scratch.load_state(c2._states[k])
		scratch.silo[0] += 5
		c2._states[k] = scratch.save_state()
	scratch.dispose()
	var fixes: int = host.resyncs
	_check(await _until(func() -> bool: return host.resyncs > fixes, 3.0), "host should spot the bad checksum")
	_check(await _until(func() -> bool: return c2.sim.silo == host.sim.silo, 2.0), "client should get the host's state back")
	c2.sums_log.clear()
	var t_fix: int = c2.sim.tick
	_check(await _until(func() -> bool: return c2.sim.tick > t_fix + 120, 4.0), "and carry on")
	_check_sync(host, c2, 100)
	_check(host.resyncs == fixes + 1, "one resync should be enough (%d)" % (host.resyncs - fixes))
	_report()

	_current = "mismatched build is turned away"
	var c3 := _game(4)
	c3.fingerprint = 12345
	await physics_frame
	c3.join("127.0.0.1:%d" % _port)
	_check(await _until(func() -> bool: return c3.role == Main.Role.OFFLINE, 5.0), "a different build should be rejected")
	_check(c3.notice.contains("same version"), "and told why (%s)" % c3.notice)
	_check(host.waiting_t < 30, "a rejected client mustn't stall the host")
	_report()

	_current = "host leaves"
	host.leave()
	_check(await _until(func() -> bool: return c2.role == Main.Role.OFFLINE, 8.0), "client should notice the host is gone")
	_report()

	_current = "60 ms each way: predicts, rolls back, stays in step"
	var h2 := _game(5)
	var c4 := _game(6)
	h2.fake_lag_ms = 60
	c4.fake_lag_ms = 60
	await physics_frame
	h2.host_lan(_port + 1)
	c4.join("127.0.0.1:%d" % (_port + 1))
	_check(await _until(func() -> bool: return c4.in_lobby and h2.lobby.size() == 2, 8.0), "client should reach the lobby")
	h2.start_match()
	_check(await _until(func() -> bool: return c4._started, 8.0), "client should get the match")
	var t0: int = h2.sim.tick
	var f0 := Engine.get_physics_frames()
	var most_ahead := 0
	var stalled := 0
	var frames := 0
	var end := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < end:
		await physics_frame
		frames += 1
		most_ahead = maxi(most_ahead, c4.sim.tick - c4._confirmed)
		if h2.waiting_t > 0 or c4.waiting_t > 0:
			stalled += 1
	var pace := float(h2.sim.tick - t0) / float(Engine.get_physics_frames() - f0)
	print("      pace %.2f ticks/frame, client up to %d ticks ahead of confirmed, %d rollbacks, stalled %d of %d frames" % [
			pace, most_ahead, c4.rollbacks, stalled, frames])
	_check(pace > 0.9, "the game should keep real-time pace, not wait on the network (%.2f)" % pace)
	_check(most_ahead >= 3, "the client should be predicting ahead of confirmed frames (%d)" % most_ahead)
	_check(c4.rollbacks > 10, "wrong guesses should have been rolled back (%d)" % c4.rollbacks)
	_check(stalled < frames / 10, "stalls should be rare (%d of %d frames)" % [stalled, frames])
	_check_sync(h2, c4, 250)
	_check(h2.resyncs == 0, "no desyncs (%d resyncs)" % h2.resyncs)
	_report()

	for g in [host, c1, c2, c3, h2, c4]:
		g.queue_free()
	await process_frame

	await _lobby_tests()

	_current = "relay: host gets a room code, a friend joins with it"
	var relay_node := RelayNode.new()
	relay_node.relay = _relay_server.new()
	relay_node.relay.quiet = true
	_check(relay_node.relay.start(_port + 2, "127.0.0.1") == OK, "relay should start")
	root.add_child(relay_node)
	var relay_at := "127.0.0.1:%d" % (_port + 2)
	var rh := _game(8)
	var rc := _game(9)
	for g in [rh, rc]:
		g.relay_address = relay_at
		g.fake_lag_ms = 30
	await physics_frame
	_check(rh.host() == "", "hosting through the relay should start")
	_check(await _until(func() -> bool: return rh.room_code.length() == 5, 4.0), "host should get a room code (%s)" % rh.room_code)
	_check(rc.join(rh.room_code.to_lower()) == "", "joining by code should start (any case)")
	_check(await _until(func() -> bool: return rc.in_lobby and rc.lobby.size() == 2, 8.0), "friend should reach the lobby")
	_check(rc.room_code == rh.room_code, "and know the room code to show")
	rh.start_match()
	_check(await _until(func() -> bool: return rc._started and rc.sim.tick > 300, 8.0), "friend should be playing through the relay")
	_check(rh.humans.has("%d:kb1" % rc.net.id()), "friend should have a seat")
	_check(rc.ping_ms >= 60, "ping should be the real round trip through the relay, fake lag included (%d ms)" % rc.ping_ms)
	_check(rc.net_status.contains(rh.room_code), "friend's status names the room (%s)" % rc.net_status)
	_check(rh.net_status.contains("1 joined"), "host's status counts the friend (%s)" % rh.net_status)
	_check_sync(rh, rc, 250)
	_check(rh.resyncs == 0, "no desyncs through the relay")
	_report()

	_current = "relay: wrong code is refused"
	var rx := _game(10)
	rx.relay_address = relay_at
	await physics_frame
	rx.join("ZZZZZ")
	_check(await _until(func() -> bool: return rx.role == Main.Role.OFFLINE, 4.0), "a wrong code should be turned down")
	_check(rx.notice.contains("No game with the code ZZZZZ"), "and say so (%s)" % rx.notice)
	_report()

	_current = "relay: host leaving ends the room"
	rh.leave()
	_check(await _until(func() -> bool: return rc.role == Main.Role.OFFLINE, 4.0), "the friend should be sent home")
	_check(rc.notice.contains("host closed"), "and told why (%s)" % rc.notice)
	_check(await _until(func() -> bool: return relay_node.relay.room_count() == 0, 2.0), "the relay should drop the room")
	_report()

	_current = "relay: another game shares it, with its own room size and channels"
	var at := "127.0.0.1"
	var rport := _port + 2
	var oh := RelayClient.new()
	var o1 := RelayClient.new()
	var o2 := RelayClient.new()
	var o3 := RelayClient.new()
	var ss := RelayClient.new()
	var logs := {}
	for c in [oh, o1, o2, o3, ss]:
		logs[c] = []
	var pump := func() -> void:
		for c: RelayClient in logs:
			logs[c].append_array(c.poll())
	_check(oh.host(at, rport, "", 2) == ERR_INVALID_PARAMETER, "an empty game id is turned down before connecting")
	_check(oh.host(at, rport, "other-game", 2, 3) == OK, "another game should start hosting")
	_check(await _until(func() -> bool: pump.call(); return oh.room_code != "", 4.0), "and get a room")
	_check(oh.room_clients == 2 and oh.my_id == RP.HOST_ID, "for the size it asked for (%d), as id 1" % oh.room_clients)
	ss.join(at, rport, Main.RelayLink.GAME_ID, oh.room_code)
	_check(await _until(func() -> bool: pump.call(); return _event(logs[ss], "refused") != [], 4.0), "Saucer Showdown can't join another game's room")
	_check(_event(logs[ss], "refused").slice(1, 2) == [RP.Refusal.NO_SUCH_ROOM], "it's told there's no such room (%s)" % [_event(logs[ss], "refused")])
	o1.join(at, rport, "other-game", oh.room_code, 3)
	o2.join(at, rport, "other-game", oh.room_code.to_lower(), 3)
	_check(await _until(func() -> bool: pump.call(); return o1.is_linked() and o2.is_linked() and logs[oh].filter(func(e: Array) -> bool: return e[0] == "peer_in").size() == 2, 4.0), "two players join it")
	o3.join(at, rport, "other-game", oh.room_code, 3)
	_check(await _until(func() -> bool: pump.call(); return _event(logs[o3], "refused") != [], 4.0), "a third doesn't fit")
	_check(_event(logs[o3], "refused").slice(1, 2) == [RP.Refusal.ROOM_FULL], "because the room is full (%s)" % [_event(logs[o3], "refused")])
	oh.send(0, PackedByteArray([7, 7]), 2, 0)
	oh.send(o2.my_id, PackedByteArray([9]), 1, ENetPacketPeer.FLAG_UNSEQUENCED)
	o1.send(RP.HOST_ID, PackedByteArray([1, 2, 3]), 2)
	_check(await _until(func() -> bool:
		pump.call()
		return _event(logs[o1], "data") != [] and _event(logs[oh], "data") != [] and logs[o2].filter(func(e: Array) -> bool: return e[0] == "data").size() == 2, 4.0), "packets get through")
	_check(_event(logs[o1], "data") == ["data", RP.HOST_ID, PackedByteArray([7, 7]), 2], "host to everyone, unreliable, on channel 2 (%s)" % [_event(logs[o1], "data")])
	var o2_got: Array = logs[o2].filter(func(e: Array) -> bool: return e[0] == "data")
	_check(o2_got.has(["data", RP.HOST_ID, PackedByteArray([9]), 1]), "host to one player, unsequenced, on channel 1 (%s)" % [o2_got])
	_check(_event(logs[oh], "data") == ["data", o1.my_id, PackedByteArray([1, 2, 3]), 2], "player to host on channel 2 (%s)" % [_event(logs[oh], "data")])
	oh.close()
	_check(await _until(func() -> bool: pump.call(); return _event(logs[o1], "closed") != [] and _event(logs[o2], "closed") != [], 4.0), "the host leaving sends both players home")
	_report()

	_current = "relay: malformed and outdated requests are refused"
	var bad_id := RelayClient.new()
	var old := RelayClient.new()
	var blogs := {bad_id: [], old: []}
	bad_id.host(at, rport, "x", 2)
	bad_id._hello = RP.with_version(RP.HOST) + PackedByteArray([2]) + "has space".to_ascii_buffer()
	old.host(at, rport, "x", 2)
	old._hello = PackedByteArray([RP.HOST, 1, 0]) # what the first relay protocol sent
	_check(await _until(func() -> bool:
		for c: RelayClient in blogs:
			blogs[c].append_array(c.poll())
		return _event(blogs[bad_id], "refused") != [] and _event(blogs[old], "refused") != [], 4.0), "both should be refused")
	_check(_event(blogs[bad_id], "refused").slice(1, 2) == [RP.Refusal.BAD_REQUEST], "a bad game id is a bad request (%s)" % [_event(blogs[bad_id], "refused")])
	_check(_event(blogs[old], "refused").slice(1, 2) == [RP.Refusal.OUTDATED], "an old client is told it's outdated (%s)" % [_event(blogs[old], "refused")])
	_check(await _until(func() -> bool: return relay_node.relay.room_count() == 0, 2.0), "no rooms are left open")
	_report()

	_current = "relay: unreachable relay"
	var rz := _game(11)
	rz.relay_address = "127.0.0.1:%d" % (_port + 3) # nothing listens here
	await physics_frame
	rz.host()
	_check(await _until(func() -> bool: return rz.role == Main.Role.OFFLINE, 12.0), "hosting should give up")
	_check(rz.notice.contains("relay server"), "and say the relay is unreachable (%s)" % rz.notice)
	_report()

	for g in [rh, rc, rx, rz]:
		g.queue_free()
	relay_node.relay.stop()
	relay_node.queue_free()
	await process_frame
	print("\n%s in %.1f s" % ["ALL TESTS PASSED" if _failed == 0 else "%d TEST(S) FAILED" % _failed,
			(Time.get_ticks_msec() - _started) / 1000.0])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_scratch))
	_watchdog.stop()
	quit(1 if _failed > 0 else 0)


func _lobby_tests() -> void:
	_current = "lobby: joiners are spread over the teams"
	var lh := _game(20, "Host")
	var la := _game(21, "Ann")
	var lb := _game(22, "Bo")
	await physics_frame
	lh.host_lan(_port + 4)
	var at := "127.0.0.1:%d" % (_port + 4)
	la.join(at)
	_check(await _until(func() -> bool: return la.in_lobby, 6.0), "Ann should get in")
	lb.join(at)
	_check(await _until(func() -> bool: return lb.in_lobby and la.lobby.size() == 3, 6.0), "Bo should get in, and Ann should see him")
	_check(_teams(lh) == [0, 1, 0], "teams should alternate as people join (%s)" % [_teams(lh)])
	_check(_teams(la) == _teams(lh) and _teams(lb) == _teams(lh), "everyone sees the same teams")
	_check(_roles(lh) == [Main.OVERLORD, Main.OVERLORD, Main.GREY], "each team's first player gets its Overlord, the next a Grey (%s)" % [_roles(lh)])
	_check(_roles(la) == _roles(lh) and _roles(lb) == _roles(lh), "everyone sees the same roles")
	_report()

	_current = "lobby: players pick teams, a full team says no"
	_check(la.pick_team(0).contains("full"), "2v2: a third player can't join a team of two")
	lb.pick_team(1)
	_check(await _until(func() -> bool: return _teams(la) == [0, 1, 1], 3.0), "Bo's switch should reach everyone (%s)" % [_teams(la)])
	lh.pick_team(1)
	await _frames(20)
	_check(_teams(lh) == [0, 1, 1], "the host can't overfill a team either (%s)" % [_teams(lh)])
	lb.set_player_name("Bobo", false)
	_check(await _until(func() -> bool: return la._name_of(lb.net.id()) == "Bobo", 3.0), "a rename should reach everyone")
	_report()

	_current = "lobby: players pick their role"
	_check(_seats(lh) == [[0, 0], [1, 0], [1, 1]], "Bo kept his Grey role when he switched teams (%s)" % [_seats(lh)])
	_check(lb.pick_seat(0, Main.OVERLORD).contains("taken"), "a taken Overlord seat says no")
	la.pick_seat(1, Main.GREY)
	await _frames(20)
	_check(_seats(lh) == [[0, 0], [1, 0], [1, 1]], "a 2v2 has one Grey seat a team, so Ann can't take Bo's (%s)" % [_seats(lh)])
	lh.pick_seat(0, Main.GREY)
	_check(await _until(func() -> bool: return _seats(la) == [[0, 1], [1, 0], [1, 1]], 3.0), "the host moves to Grey and everyone sees it (%s)" % [_seats(la)])
	lb.pick_seat(0, Main.OVERLORD)
	_check(await _until(func() -> bool: return _seats(la) == [[0, 1], [1, 0], [0, 0]], 3.0), "Bo crosses over to fly Zeta's saucer (%s)" % [_seats(la)])
	lb.pick_team(1)
	_check(await _until(func() -> bool: return _seats(la) == [[0, 1], [1, 0], [1, 1]], 3.0), "a team switch takes the role that's free (%s)" % [_seats(la)])
	lh.pick_seat(0, Main.OVERLORD)
	_check(await _until(func() -> bool: return _seats(la) == [[0, 0], [1, 0], [1, 1]], 3.0), "and the host takes the saucer back (%s)" % [_seats(la)])
	_report()

	_current = "lobby: the room fills up and says so"
	var lc := _game(23, "Cy")
	var ld := _game(24, "Di")
	await physics_frame
	lc.join(at)
	_check(await _until(func() -> bool: return lc.in_lobby and lh.lobby.size() == 4, 6.0), "a fourth player fits a 2v2")
	ld.join(at)
	_check(await _until(func() -> bool: return ld.role == Main.Role.OFFLINE, 6.0), "a fifth is turned away")
	_check(ld.notice.contains("full"), "and told the room is full (%s)" % ld.notice)
	_check(lh.lobby.size() == 4, "the room still holds four")
	_report()

	_current = "lobby: in a full room, players swap seats"
	var seated := _seats(lh)
	_check(la.pick_team(0).contains("full") and lb.pick_seat(1, Main.OVERLORD).contains("taken"), "every seat is taken, so no one can just move")
	la.ask_swap(lb.net.id())
	_check(await _until(func() -> bool: return _wants(lb, la) == lb.net.id(), 3.0), "Bo sees that Ann asked to swap")
	_check(_seats(lh) == seated, "and nothing moves until Bo says yes")
	la.ask_swap(0)
	_check(await _until(func() -> bool: return _wants(lb, la) == 0, 3.0), "Ann can take her ask back")
	la.ask_swap(lb.net.id())
	await _until(func() -> bool: return _wants(lh, la) == lb.net.id(), 3.0)
	lb.ask_swap(la.net.id())
	var swapped := [seated[0], seated[2], seated[1], seated[3]]
	_check(await _until(func() -> bool: return _seats(lc) == swapped, 3.0), "when Bo asks for Ann's seat too, they swap (%s)" % [_seats(lc)])
	_check(_wants(lh, la) == 0 and _wants(lh, lb) == 0, "and their asks are done with")
	lh.ask_swap(lc.net.id())
	lc.ask_swap(lh.net.id())
	_check(await _until(func() -> bool: return _seats(la) == [swapped[3], swapped[1], swapped[2], swapped[0]], 3.0), "the host swaps too (%s)" % [_seats(la)])
	lc.ask_swap(lh.net.id())
	await _until(func() -> bool: return _wants(lh, lc) == lh.net.id(), 3.0)
	lh.ask_swap(lc.net.id())
	lb.ask_swap(la.net.id())
	await _until(func() -> bool: return _wants(lh, lb) == la.net.id(), 3.0)
	la.ask_swap(lb.net.id())
	_check(await _until(func() -> bool: return _seats(lc) == seated and _seats(lh) == seated, 3.0), "and everyone swaps back (%s)" % [_seats(lc)])
	_report()

	_current = "lobby: the host picks the team size"
	_check(la.set_team_size(2) == "" and la.greys_per_team == 1, "only the host can change it")
	_check(lh.set_team_size(2) == "", "4 players fit a 3v3")
	_check(await _until(func() -> bool: return la.greys_per_team == 2 and lc.greys_per_team == 2, 3.0), "everyone sees 3v3")
	lc.pick_seat(1, Main.GREY)
	_check(await _until(func() -> bool: return _role_count(lh, 1, Main.GREY) == 2, 3.0), "3v3 has two Grey seats a team")
	_check(lh.set_team_size(1) == "", "4 players fit back in a 2v2")
	_check(_role_count(lh, 1, Main.GREY) == 1 and _role_count(lh, 0, Main.GREY) == 1 and _role_count(lh, 0, Main.OVERLORD) == 1,
			"shrinking moves the newest extra Grey to a free seat (%s)" % [_seats(lh)])
	_check(await _until(func() -> bool: return _seats(lc) == _seats(lh), 3.0), "and everyone sees where they went")
	_check(lh.set_team_size(2) == "", "and back to 3v3")
	ld.join(at)
	_check(await _until(func() -> bool: return ld.in_lobby and lh.lobby.size() == 5, 6.0), "now a fifth fits")
	_check(lh.set_team_size(1).contains("won't fit"), "and the host can't shrink below five players")
	_check(lh.greys_per_team == 2, "so it stays 3v3")
	_check(lh.bot_skill == Bot.Skill.NORMAL, "bots start on Normal")
	_check(la.set_bot_skill(Bot.Skill.HARD) != "" and la.bot_skill == Bot.Skill.NORMAL, "only the host picks the bot difficulty")
	_check(lh.set_bot_skill(Bot.Skill.HARD) == "", "the host makes them Hard")
	_check(await _until(func() -> bool: return [la, lb, lc, ld].all(func(g) -> bool: return g.bot_skill == Bot.Skill.HARD), 3.0),
			"and everyone sees it")
	_check(la.set_maps_to_win(3) != "" and la.maps_to_win == 2, "only the host picks the match length")
	_check(lh.set_maps_to_win(3) == "", "the host makes it best of 5")
	_check(await _until(func() -> bool: return [la, lb, lc, ld].all(func(g) -> bool: return g.maps_to_win == 3), 3.0),
			"and everyone sees it")
	lh.set_maps_to_win(2)
	_check(await _until(func() -> bool: return [la, lb, lc, ld].all(func(g) -> bool: return g.maps_to_win == 2), 3.0),
			"and back to best of 3")
	_check(la.set_objectives(Main.Objectives.BULL) != "" and la.objectives == Main.Objectives.TAKE_TURNS, "only the host picks between the tractor and the bull")
	_check(lh.set_objectives(Main.Objectives.BULL) == "", "the host makes every round a bull round")
	_check(await _until(func() -> bool: return [la, lb, lc, ld].all(func(g) -> bool: return g.objectives == Main.Objectives.BULL), 3.0),
			"and everyone sees it")
	_report()

	_current = "lobby: the match starts when everyone is ready"
	var all := [la, lb, lc, ld]
	for g in all:
		g.set_ready(true)
	_check(await _until(func() -> bool: return _ready_count(lh) == 4 and _ready_count(lc) == 4, 3.0), "everyone sees who's ready")
	await _frames(10)
	_check(not lh.in_match, "but the match waits for the host")
	lh.set_bot_skill(Bot.Skill.EASY)
	_check(await _until(func() -> bool: return _ready_count(la) == 0, 3.0), "a change of settings asks everyone again")
	lh.set_bot_skill(Bot.Skill.HARD)
	for g in [lh, la, lb, lc]:
		g.set_ready(true)
	la.set_ready(false)
	_check(await _until(func() -> bool: return _ready_count(ld) == 3, 3.0), "Ann can take hers back (%d)" % _ready_count(ld))
	la.set_ready(true)
	_check(await _until(func() -> bool: return _ready_count(ld) == 4, 3.0), "and say it again")
	await _frames(10)
	_check(not lh.in_match, "the match still waits for Di")
	ld.set_ready(true)
	_report()

	_current = "lobby: the match uses the lobby's teams"
	_check(await _until(func() -> bool: return all.all(func(g) -> bool: return g._started and g.sim.tick > 60), 6.0), "everyone should be in the match")
	_check(lh.sim.greys_per_team == 2 and la.sim.greys_per_team == 2, "it should be a 3v3")
	_check(all.all(func(g) -> bool: return g.sim.skill == Bot.Skill.HARD) and lh.sim.skill == Bot.Skill.HARD,
			"with Hard bots on every machine")
	var teams_ok := true
	for e: Dictionary in lh.lobby:
		var key := "%d:kb1" % e["id"]
		if not lh.humans.has(key) or lh.humans[key]["team"] != e["team"] \
				or (lh.humans[key]["idx"] == 0) != (e["role"] == Main.OVERLORD):
			teams_ok = false
	_check(teams_ok, "everyone plays the team and role they picked")
	await _settle()
	_check(la._menu.page() == "", "the lobby gets out of the way")
	var before: Array = _teams(lh)
	lh.map_wins = [0, 1]
	# A rollback can undo a win written straight into the sim, so keep writing it.
	_check(await _until(func() -> bool:
		if lh.sim.winner < 0:
			lh.sim._win(1, Sim.Win.TRACTOR)
		return lh.match_winner == 1, 3.0), "the host's win should decide the match")
	_report()

	_current = "lobby: everyone votes to play again, or one vote takes them back"
	var everyone := [lh] + all
	for g in everyone:
		g.set("_input", LocalInput.new()) # only votes cast here count
	for g in all:
		_show_decided(g, 1)
	_check(await _until(func() -> bool: return lh._win_ticks > Main.BANNER_HOLD, 3.0), "the host's banner is up")
	for g in [lh, la, lb, lc]:
		g.vote(true)
	_check(await _until(func() -> bool: return ld.replay_votes.size() == 4, 3.0), "everyone sees who wants a rematch (%s)" % [ld.replay_votes])
	_check(lh.match_winner == 1, "but it waits for the last vote")
	var ep: int = lh._epoch
	ld.vote(true)
	_check(await _until(func() -> bool: return everyone.all(func(g) -> bool: return g.in_match and g._epoch > ep and g.match_winner < 0 \
			and g.map_wins == [0, 0] and g.replay_votes.is_empty() and g.sim.tick > 30), 4.0), "when all vote, the match starts over for everyone")
	_check(_teams(lh) == before and _ready_count(lh) == 0, "with the same teams")
	lh.map_wins = [1, 0]
	_check(await _until(func() -> bool:
		if lh.sim.winner < 0:
			lh.sim._win(0, Sim.Win.MILITARY)
		return lh.match_winner == 0, 3.0), "the rematch is decided")
	for g in all:
		_show_decided(g, 0)
	lb.vote(true)
	la.vote(false)
	_check(await _until(func() -> bool: return not lh.in_match and all.all(func(g) -> bool: return not g.in_match and g.in_lobby), 4.0),
			"one vote for the lobby takes everyone back")
	await _settle()
	_check(all.all(func(g) -> bool: return g._menu.page() == "lobby"), "and sees it")
	_check(_teams(lh) == before and lh.lobby.size() == 5, "with the same players on the same teams")
	_check(_ready_count(lh) == 0 and _ready_count(la) == 0, "nobody is ready yet")
	for g in everyone:
		g.set_ready(true)
	_check(await _until(func() -> bool: return all.all(func(g) -> bool: return g._started and g.sim.tick > 60), 6.0), "and once they are, the next match starts")
	_check_sync(lh, la, 40)
	_report()

	_current = "lobby: someone leaves mid-match, then the host closes the room"
	var left: int = lc.net.id()
	lc.leave()
	_check(await _until(func() -> bool: return la.lobby.size() == 4 and la._name_of(left) == "", 4.0), "the leaver should drop off everyone's lobby")
	lh.leave()
	_check(await _until(func() -> bool: return all.all(func(g) -> bool: return g.role == Main.Role.OFFLINE), 6.0), "closing the room sends everyone home")
	await _settle()
	_check(la._menu.page() == "online", "back on the Play online page (%s)" % la._menu.page())
	_report()
	for g in [lh, la, lb, lc, ld]:
		g.queue_free()
	await process_frame


## A win written into the host's sim never reaches a client's (it plays the
## host's inputs, which don't win), so show the client the decided match as
## if its own sim had got there, banner time and all.
func _show_decided(g: Node, team: int) -> void:
	g.map_wins[team] = g.maps_to_win
	g.match_winner = team
	g.win_confirmed = true
	g._win_ticks = Main.BANNER_HOLD + 1


func _ready_count(g: Node) -> int:
	return g.lobby.filter(func(e: Dictionary) -> bool: return e["ready"]).size()


func _roles(g: Node) -> Array:
	var out := []
	for e: Dictionary in g.lobby:
		out.append(e["role"])
	return out


## Everyone's [team, role], in join order.
func _seats(g: Node) -> Array:
	var out := []
	for e: Dictionary in g.lobby:
		out.append([e["team"], e["role"]])
	return out


func _role_count(g: Node, team: int, r: int) -> int:
	var n := 0
	for e: Dictionary in g.lobby:
		if e["team"] == team and e["role"] == r:
			n += 1
	return n


## Who `who` has asked to swap seats with, as `g` sees it (0 for no one).
func _wants(g: Node, who: Node) -> int:
	for e: Dictionary in g.lobby:
		if e["id"] == who.net.id():
			return e["wants"]
	return -1


func _teams(g: Node) -> Array:
	var out := []
	for e: Dictionary in g.lobby:
		out.append(e["team"])
	return out


## Let the menus catch up: several physics steps can run before one _process.
func _settle() -> void:
	for i in 3:
		await process_frame


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _game(p_seed: int, name := "") -> Node:
	var g = load("res://main.tscn").instantiate()
	root.add_child(g)
	g._input = ScriptedInput.new(p_seed)
	g.record_sums = true
	g.show_help = false
	if name != "":
		g.player_name = name
	return g


## The first event of this kind in `log`, or [].
func _event(log: Array, kind: String) -> Array:
	for e: Array in log:
		if e[0] == kind:
			return e
	return []


## Wait (in real time) until `cond` holds, up to `timeout` seconds.
func _until(cond: Callable, timeout: float) -> bool:
	var end := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await physics_frame
	return cond.call()


## Every tick both games simulated in this epoch must have the same checksum.
func _check_sync(a: Node, b: Node, at_least: int) -> void:
	var common := 0
	var bad := ""
	var prefix := "%d:" % a._epoch
	for k: String in b.sums_log:
		if k.begins_with(prefix) and a.sums_log.has(k):
			common += 1
			if a.sums_log[k] != b.sums_log[k] and bad == "":
				bad = k
	_check(bad == "", "sims disagree at epoch:tick %s" % bad)
	_check(common >= at_least, "only %d ticks to compare, wanted %d" % [common, at_least])


var _ok_before := 0
func _report() -> void:
	var now := Time.get_ticks_msec()
	print("%s  %5.1f s  %s" % ["ok  " if _failed == _ok_before else "FAIL", (now - _section_from) / 1000.0, _current])
	_ok_before = _failed
	_section_from = now


func _check(cond: bool, what: String) -> void:
	if not cond:
		_failed += 1
		print("      %s: %s" % [_current, what])
