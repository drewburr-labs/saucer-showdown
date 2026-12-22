extends SceneTree
## Headless tests for the Discord presence: what it says for each state of the
## game, and the IPC itself, against a fake Discord on a Unix socket: the
## handshake, updates, Discord going away and coming back, and clearing on exit.
## The Windows named pipe can't be tested here.
## Run: godot --headless --path . --script tests/test_discord.gd

const Watchdog = preload("res://tests/watchdog.gd")
const Presence = preload("res://scripts/discord/presence.gd")
const Settings = preload("res://scripts/settings.gd")

## A normal run takes about 3 seconds.
const TIME_LIMIT := 30

var _failed := 0
var _last := ""
var _watchdog: Watchdog


## Stands in for main.gd: just the state the presence reads.
class FakeGame:
	var role := 0
	var in_match := false
	var in_lobby := false
	var greys_per_team := 1
	var lobby: Array = []
	var room_code := ""
	var maps_to_win := 2
	var map_wins := [0, 0]
	var match_winner := -1
	var entry := {}

	func my_entry() -> Dictionary:
		return entry

	func room_size() -> int:
		return 2 * (1 + greys_per_team)


## A fake Discord: answers the handshake and every SET_ACTIVITY, and keeps
## the activities it was sent.
class FakeDiscord:
	var server := UDSServer.new()
	var peer: StreamPeerUDS
	var buf := PackedByteArray()
	var client_id := ""
	var activities: Array = [] # each SET_ACTIVITY's activity, or null when cleared
	var connections := 0

	func listen(path: String) -> bool:
		return server.listen(path) == OK

	func poll() -> void:
		if server.is_connection_available():
			peer = server.take_connection()
			buf.clear()
			connections += 1
		if peer == null:
			return
		peer.poll()
		var n := peer.get_available_bytes()
		if n > 0:
			buf.append_array(peer.get_data(n)[1])
		while buf.size() >= 8 and buf.size() >= 8 + buf.decode_u32(4):
			var op := buf.decode_u32(0)
			var len := buf.decode_u32(4)
			var body: Dictionary = JSON.parse_string(buf.slice(8, 8 + len).get_string_from_utf8())
			buf = buf.slice(8 + len)
			if op == 0:
				client_id = body["client_id"]
				peer.put_data(Presence.frame(1, {"cmd": "DISPATCH", "evt": "READY", "data": {"v": 1}}))
			elif op == 1 and body["cmd"] == "SET_ACTIVITY":
				activities.append(body["args"].get("activity"))
				peer.put_data(Presence.frame(1, {"cmd": "SET_ACTIVITY", "data": {}, "nonce": body["nonce"]}))

	## Drop the client, like Discord quitting.
	func hang_up() -> void:
		if peer != null:
			peer.disconnect_from_host()
			peer = null

	func stop() -> void:
		hang_up()
		server.stop()


func _init() -> void:
	_watchdog = Watchdog.new(TIME_LIMIT, func() -> String: return "after the check \"%s\"" % _last)
	Settings.path = "user://test_discord_settings.cfg"
	DirAccess.remove_absolute(Settings.path)
	_test_activities()
	await _test_ipc()
	DirAccess.remove_absolute(Settings.path)
	_watchdog.stop()
	print("FAILED: %d" % _failed if _failed else "All Discord presence tests passed.")
	quit(1 if _failed else 0)


func _check(ok: bool, what: String) -> void:
	_last = what
	if not ok:
		_failed += 1
		printerr("FAIL: " + what)


func _state(over: Dictionary) -> Dictionary:
	var s := {"in_match": false, "online": false, "in_lobby": false, "role": 0, "greys": 1,
			"players": 0, "room_size": 4, "room": "", "maps_to_win": 2, "mine": 0, "theirs": 0,
			"winner": -1, "start": 0}
	s.merge(over, true)
	return s


func _test_activities() -> void:
	var a := Presence.activity_for(_state({}))
	_check(a["details"] == "In the menus" and not a.has("state") and not a.has("party"), "menus")
	_check(not a.has("assets"), "no picture of our own, so Discord shows the app's icon")

	a = Presence.activity_for(_state({"online": true, "in_lobby": true, "greys": 2, "players": 3, "room_size": 6, "room": "ABCD"}))
	_check(a["details"] == "In an online lobby" and a["state"] == "3v3, waiting for players", "lobby text")
	_check(a["party"]["size"] == [3, 6], "lobby party size")
	_check(not str(a["party"]["id"]).contains("ABCD"), "room code isn't handed to Discord")

	a = Presence.activity_for(_state({"in_match": true, "mine": 1, "theirs": 0, "start": 1000}))
	_check(a["details"] == "Overlord · 2v2 vs bots", "offline match details: %s" % a["details"])
	_check(a["state"] == "Round 2 of 3 · 1–0", "round and score: %s" % a["state"])
	_check(a["timestamps"]["start"] == 1000, "match start time")

	a = Presence.activity_for(_state({"in_match": true, "online": true, "in_lobby": true, "role": 1, "greys": 3, "maps_to_win": 1, "players": 8, "room_size": 8}))
	_check(a["details"] == "Grey · 4v4 online" and a["state"] == "Single round", "online single round")
	_check(a["party"]["size"] == [8, 8], "party in an online match")

	a = Presence.activity_for(_state({"in_match": true, "mine": 1, "theirs": 2, "winner": 1}))
	_check(a["state"] == "Lost the match 1–2", "lost: %s" % a["state"])
	a = Presence.activity_for(_state({"in_match": true, "mine": 2, "theirs": 0, "winner": 0}))
	_check(a["state"] == "Won the match 2–0", "won: %s" % a["state"])


func _wait_for(what: String, discord: FakeDiscord, cond: Callable, seconds := 5.0) -> bool:
	_last = what
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		discord.poll()
		if cond.call():
			return true
		await process_frame
	_check(false, what)
	return false


func _test_ipc() -> void:
	var dir := OS.get_cache_dir().path_join("saucer-discord-test-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("discord-ipc-0")
	DirAccess.remove_absolute(path)
	var discord := FakeDiscord.new()
	_check(discord.listen(path), "fake Discord listens at " + path)
	# Discord isn't on the first path we try, so it has to look further.
	Presence.paths_override = PackedStringArray([dir.path_join("missing-0"), path])

	var game := FakeGame.new()
	var p := Presence.new()
	p.game = game
	p.app_id = "1234"
	p.min_gap = 0.0
	p.retry_every = 0.2
	root.add_child(p) # _ready leaves it off when headless
	p.start()

	if await _wait_for("handshake and the menus", discord, func() -> bool: return discord.activities.size() >= 1):
		_check(discord.client_id == "1234", "handshake carries the app id")
		_check(discord.activities[0]["details"] == "In the menus", "menus sent")

	game.in_match = true
	game.map_wins = [1, 1]
	if await _wait_for("a match", discord, func() -> bool: return discord.activities.size() >= 2):
		var act: Dictionary = discord.activities[-1]
		_check(act["state"] == "Round 3 of 3 · 1–1", "match sent: %s" % act.get("state"))
		_check(int(act["timestamps"]["start"]) > 0, "match start time sent")
	var n := discord.activities.size()
	for i in 90:
		discord.poll()
		await process_frame
	_check(discord.activities.size() == n, "nothing re-sent while nothing changes")

	# Discord quits and comes back: the presence finds it again and re-sends.
	discord.hang_up()
	game.in_match = false
	if await _wait_for("reconnect", discord, func() -> bool: return discord.connections >= 2 and discord.activities.size() > n):
		_check(discord.activities[-1]["details"] == "In the menus", "re-sent after reconnecting")

	# Turned off in settings: cleared.
	Settings.set_value("discord", false)
	if await _wait_for("cleared when turned off", discord, func() -> bool: return discord.activities[-1] == null):
		pass
	Settings.set_value("discord", true)
	await _wait_for("back on", discord, func() -> bool: return discord.activities[-1] != null)

	# Quitting clears it too.
	p.stop()
	await _wait_for("cleared on exit", discord, func() -> bool: return discord.activities[-1] == null)
	p.queue_free()
	discord.stop()
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(dir)
	Presence.paths_override = PackedStringArray()
