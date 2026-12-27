extends SceneTree
## A match played through the relay carries on when the relay restarts under
## it: stopped properly (nothing lost, no resync) and crashed (the host sends
## everyone the match again). Two full games and a relay in one process, in
## real time, about 15 s.
##   godot --headless --path . --script tests/test_relay_restart.gd

const Main = preload("res://scripts/main.gd")
const TestNet = preload("res://tests/test_net.gd")
const Watchdog = preload("res://tests/watchdog.gd")
const Settings = preload("res://scripts/settings.gd")

## Fails the run, saying where it was, if it takes longer than this.
const TIME_LIMIT := 40

## Same on every relay that takes over, or the rooms can't move.
var KEY := "the relay key for this test run".to_utf8_buffer()

var _failed := 0
var _current := ""
var _port := 0
var _relay_server: GDScript
var _node: TestNet.RelayNode
var _watchdog: Watchdog
var _started := 0
var _section_from := 0
var _scratch := ""


func _initialize() -> void:
	_scratch = "user://test_relay_restart_settings_%d.cfg" % OS.get_process_id()
	Settings.path = _scratch
	_relay_server = _load_relay_server()
	if _relay_server == null:
		printerr("needs the relay server in tests/relay_server/. Fetch it with: tools/update_relay.sh --server")
		quit(1)
		return
	_port = TestNet._free_ports(1)
	_started = Time.get_ticks_msec()
	_section_from = _started
	_watchdog = Watchdog.new(TIME_LIMIT, func() -> String: return _current)
	_run.call_deferred()


func _run() -> void:
	_current = "a match through the relay"
	_node = TestNet.RelayNode.new()
	root.add_child(_node)
	_start_relay()
	var host := _game(8, "Hana")
	var friend := _game(9, "Cleo")
	await physics_frame
	_check(host.host() == "", "hosting through the relay should start")
	_check(await _until(func() -> bool: return host.room_code.length() == 5, 4.0), "host should get a room code")
	friend.join(host.room_code)
	_check(await _until(func() -> bool: return friend.in_lobby and friend.lobby.size() == 2, 8.0), "friend should reach the lobby")
	host.start_match()
	_check(await _until(func() -> bool: return friend._started and friend.sim.tick > 240, 8.0), "friend should be playing")
	_report()

	_current = "the relay restarts properly mid-match"
	var code: String = host.room_code
	var tick: int = host.sim.tick
	var old: RefCounted = _node.relay
	old.begin_stop()
	_check(await _until(func() -> bool: return old.is_stopped(), 7.0), "the relay should finish stopping")
	old.stop()
	_check(host.notice.contains("Reconnecting") and friend.notice.contains("Reconnecting"), "both say they're reconnecting (%s / %s)" % [host.notice, friend.notice])
	_start_relay()
	_check(await _until(func() -> bool: return host.notice == "Reconnected." and friend.notice == "Reconnected.", 6.0), "both get back in (%s / %s)" % [host.notice, friend.notice])
	_check(await _until(func() -> bool: return friend.sim.tick > tick + 240, 8.0), "and play on")
	_check(host.role == Main.Role.HOST and friend.role == Main.Role.CLIENT and host.room_code == code, "in the same room")
	_check(host.humans.has("%d:kb1" % friend.net.id()), "with the friend still in their seat")
	_check(host.resyncs == 0, "nothing was lost, so nothing needed sending again (%d)" % host.resyncs)
	_check_sync(host, friend, 400)
	_report()

	_current = "the relay crashes mid-match"
	# Notice the silence in 1 to 2 s rather than the real 20 to 30.
	for g: Node in [host, friend]:
		g.net._relay._server.set_timeout(32, 1000, 2000)
	tick = friend.sim.tick
	# Still "Reconnected." from the last section, which mustn't count as this one's.
	host.notice = ""
	friend.notice = ""
	_node.relay.conn.destroy() # not a word to anyone
	_node.relay.conn = null
	_start_relay()
	var back := ["Reconnected.", "Back in step with the host."] # the second can follow at once
	_check(await _until(func() -> bool: return host.notice in back and friend.notice in back, 10.0), "both get back in (%s / %s)" % [host.notice, friend.notice])
	_check(await _until(func() -> bool: return host.resyncs > 0, 3.0), "the friend asks for the match again")
	_check(await _until(func() -> bool: return friend.sim.tick > tick + 240, 8.0), "and plays on")
	_check(host.waiting_t < 30, "the host isn't stuck waiting for lost input")
	_check_sync(host, friend, 150)
	_report()

	for g: Node in [host, friend]:
		g.leave()
		g.queue_free()
	_node.relay.stop()
	_node.queue_free()
	for i in 10: # let the games' sounds stop before quitting
		await process_frame
	print("\n%s in %.1f s" % ["ALL TESTS PASSED" if _failed == 0 else "%d TEST(S) FAILED" % _failed,
			(Time.get_ticks_msec() - _started) / 1000.0])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_scratch))
	_watchdog.stop()
	quit(1 if _failed > 0 else 0)


## The relay server test_net plays through, at the tag relay/ was copied at,
## fetched if it's missing or from another tag. Null if it can't be had.
func _load_relay_server() -> GDScript:
	var path := TestNet.RELAY_SERVER_DIR + "/relay_server.gd"
	var want := TestNet._relay_tag("res://relay")
	if TestNet._relay_tag(TestNet.RELAY_SERVER_DIR) != want or not FileAccess.file_exists(path):
		var out := []
		if OS.execute("bash", [ProjectSettings.globalize_path("res://tools/update_relay.sh"), "--server"], out, true) != 0:
			printerr("tools/update_relay.sh --server failed:\n%s" % "\n".join(out))
			return null
	if TestNet._relay_tag(TestNet.RELAY_SERVER_DIR) != want or not FileAccess.file_exists(path):
		return null
	return load(path) as GDScript


## A new relay on the usual port, with the usual key.
func _start_relay() -> void:
	var relay: RefCounted = _relay_server.new()
	relay.quiet = true
	relay.key = KEY
	_check(relay.start(_port, "127.0.0.1") == OK, "a relay should start")
	_node.relay = relay


func _game(p_seed: int, name: String) -> Node:
	var g = load("res://main.tscn").instantiate()
	root.add_child(g)
	g._input = TestNet.ScriptedInput.new(p_seed)
	g.record_sums = true
	g.show_help = false
	g.player_name = name
	g.relay_address = "127.0.0.1:%d" % _port
	return g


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
