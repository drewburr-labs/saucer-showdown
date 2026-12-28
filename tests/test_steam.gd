extends SceneTree
## Headless tests for the Steam side, in the real game against a fake Steam:
## the player's name, invites out and in, and the profile's status. When
## GodotSteam has been fetched, also that it has every call the game makes.
## Uses a scratch settings file. Reaching a real Steam can't be tested here.
## Run: godot --headless --path . --script tests/test_steam.gd

const Watchdog = preload("res://tests/watchdog.gd")
const SteamLink = preload("res://scripts/steam/steam.gd")
const Settings = preload("res://scripts/settings.gd")

const SCRATCH := "user://test_steam_settings.cfg"
## A normal run takes about 2 seconds.
const TIME_LIMIT := 15

## The calls steam.gd makes, and how many arguments each is given.
const CALLS := {"steamInitEx": 1, "steamShutdown": 0, "run_callbacks": 0, "getPersonaName": 0,
		"getLaunchCommandLine": 0, "setRichPresence": 2, "activateGameOverlayInviteDialogConnectString": 1}
const SIGNALS := {"join_game_requested": 2, "new_launch_url_parameters": 0}

var _failed := 0
var _last := ""
var _watchdog: Watchdog


class FakeSteam:
	signal join_game_requested(user: int, connect: String)
	signal new_launch_url_parameters()
	var status := 0
	var persona := "Zorp"
	var launch := ""
	var invites: Array = []
	var presence := {}
	var pumped := 0
	var closed := false

	func steamInitEx(_app_id: int) -> Dictionary:
		return {"status": status, "verbal": "Steam isn't running"}

	func steamShutdown() -> void:
		closed = true

	func run_callbacks() -> void:
		pumped += 1

	func getPersonaName() -> String:
		return persona

	func getLaunchCommandLine() -> String:
		return launch

	func activateGameOverlayInviteDialogConnectString(text: String) -> void:
		invites.append(text)

	func setRichPresence(key: String, text: String) -> bool:
		presence[key] = text
		return true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_watchdog = Watchdog.new(TIME_LIMIT, func() -> String: return "after the check \"%s\"" % _last)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	Settings.path = SCRATCH
	Settings._cfg = null
	Settings._keys.clear()
	_test_calls(FakeSteam.new(), "the fake")
	if Engine.has_singleton("Steam"):
		_test_calls(Engine.get_singleton("Steam"), "GodotSteam")
	elif OS.get_environment("NEED_GODOTSTEAM") != "":
		_check(false, "GodotSteam is loaded")
	_test_codes()

	var g: Node = load("res://main.tscn").instantiate()
	# A relay nobody answers at: joining starts, and that's all this needs.
	g.relay_address = "127.0.0.1:9"
	root.add_child(g)
	await _frames(2)

	# Without Steam: the real link found none, and nothing is different.
	if not g.steam.on:
		_check(g.player_name == "Player", "no Steam: the name is Player")
		g.room_code = "KX4PZ"
		_check(not g.steam.can_invite(), "no Steam: no invites")
		g.room_code = ""
	g.steam.queue_free()
	var off := FakeSteam.new()
	off.status = 2
	var link: SteamLink = _link(g, off)
	_check(not link.on and not link.is_processing(), "Steam not running: stays off")
	_check(Settings.player_name() == "Player", "Steam not running: the name is Player")
	link.free()
	_check(not off.closed, "Steam not running: nothing to shut down")

	var fake := FakeSteam.new()
	fake.persona = "  Zorp the\nMagnificent Conqueror "
	link = _link(g, fake)
	g.steam = link
	_check(link.on, "Steam running: on")
	_check(Settings.player_name() == "Zorp theMagnific", "the Steam name, made safe and cut to 16")
	g.set_player_name("")
	_check(g.player_name == "Zorp theMagnific", "an empty name is the Steam one")
	g.set_player_name("Zorp theMagnific")
	_check(Settings.value("name") == "", "the Steam name isn't saved as a picked one")
	g.set_player_name("Bo")
	_check(g.player_name == "Bo" and Settings.value("name") == "Bo", "a picked name wins, and is saved")
	await _frames(2)
	_check(fake.pumped > 0, "Steam's callbacks run")
	_check(fake.presence.get("status") == "In the menus", "status in the menus")

	link.invite()
	_check(fake.invites.is_empty(), "no invites without a room")
	g.room_code = "KX4PZ"
	_check(link.can_invite(), "can invite once there's a room")
	link.invite()
	_check(fake.invites == ["-- --join=KX4PZ"], "an invite carries the room code")
	link._show_presence()
	_check(not str(fake.presence).contains("KX4PZ"), "the room code isn't on the profile")

	fake.join_game_requested.emit(7, "-- --join=KX4PZ")
	_check(g.role == g.Role.OFFLINE, "an invite to the room we're in does nothing")
	g.room_code = ""
	fake.join_game_requested.emit(7, "-- --join=10.0.0.1 --relay=example.test")
	_check(g.role == g.Role.OFFLINE and g.relay_address == "127.0.0.1:9", "an invite can't point the game at an address")

	# An invite accepted in the middle of a local match leaves it and joins.
	g.start_local(1)
	await _frames(2)
	_check(g.in_match, "in a local match")
	fake.join_game_requested.emit(7, "-- --join=kx4pz")
	_check(g.role == g.Role.CLIENT and g.room_code == "KX4PZ" and not g.in_match, "accepting an invite joins its room")
	await _frames(2)
	_check(g._menu.page() == "online", "and shows how joining is going")
	g.leave()
	await _frames(2)

	# Steam started the game to join a room.
	link.join_launch_room()
	_check(g.role == g.Role.OFFLINE, "started without an invite: joins nothing")
	fake.launch = "-- --join=KX4PZ"
	link.join_launch_room()
	_check(g.role == g.Role.CLIENT and g.room_code == "KX4PZ", "started by an invite: joins its room")
	g.leave()

	g.queue_free()
	await _frames(2)
	_check(fake.closed, "Steam is shut down with the game")
	Settings.default_name = "Player"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	print("All Steam tests passed." if _failed == 0 else "%d STEAM TESTS FAILED" % _failed)
	_watchdog.stop()
	quit(1 if _failed > 0 else 0)


func _link(g: Node, fake: FakeSteam) -> SteamLink:
	var link := SteamLink.new()
	link.game = g
	link.api = fake
	g.add_child(link)
	return link


func _test_calls(api: Object, who: String) -> void:
	var methods := {}
	for m in api.get_method_list():
		methods[m["name"]] = m
	for name: String in CALLS:
		_check(methods.has(name), "%s has %s" % [who, name])
		if methods.has(name):
			var most: int = methods[name]["args"].size()
			var least: int = most - methods[name]["default_args"].size()
			_check(CALLS[name] >= least and CALLS[name] <= most, "%s's %s takes %d" % [who, name, CALLS[name]])
	var signals := {}
	for s in api.get_signal_list():
		signals[s["name"]] = s["args"].size()
	for name: String in SIGNALS:
		_check(signals.get(name, -1) == SIGNALS[name], "%s's signal %s has %d" % [who, name, SIGNALS[name]])


func _test_codes() -> void:
	_check(SteamLink.code_in(SteamLink.connect_string("KX4PZ")) == "KX4PZ", "an invite reads back")
	for bad: String in ["", "KX4PZ", "--join=", "--join=KX4", "--join=KX4PZQ", "--join=../..", "--join=1.2.3.4:5"]:
		_check(SteamLink.code_in(bad) == "", "no code in \"%s\"" % bad)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _check(ok: bool, what: String) -> void:
	_last = what
	if not ok:
		_failed += 1
		printerr("FAILED: ", what)
