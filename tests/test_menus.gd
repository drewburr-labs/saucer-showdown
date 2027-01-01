extends SceneTree
## The menus with nothing but a gamepad: every enabled control on every page
## can be reached by moving focus, pages open and close with A, B and Start,
## LB / RB switch settings tabs, the on-screen keyboard types into text
## fields, and lost focus comes back on the next press. Uses a scratch
## settings file, so the player's own settings are never touched.
##   godot --headless --path . --script tests/test_menus.gd

const Watchdog = preload("res://tests/watchdog.gd")
const Settings = preload("res://scripts/settings.gd")
const Updater = preload("res://scripts/update/updater.gd")
const SteamLink = preload("res://scripts/steam/steam.gd")

const SCRATCH := "user://test_menus_settings.cfg"
const SIDES := [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]


## An updater that says it's on, so the home screen shows its button.
class FakeUpdater extends Updater:
	func enabled() -> bool:
		return true


## Steam, running and with a room to invite friends to.
class FakeSteam extends SteamLink:
	var invited := 0

	func can_invite() -> bool:
		return true

	func invite() -> void:
		invited += 1


## Fails the run, saying where it was, if it takes longer than this; a normal
## run takes about 8 s.
const TIME_LIMIT := 15

var _failed := 0
var _last := "" # the last check, for the watchdog to name
var _watchdog: Watchdog
var g: Node
var m: Node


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
	m = g._menu
	await _frames(3)

	print("window shapes")
	await _window_shapes()

	print("home")
	_check(m.page() == "home" and _focus_text() == "Play online", "opens on Play online")
	_reachable("home")
	var fake := FakeUpdater.new()
	fake.state = Updater.State.AVAILABLE
	fake.latest = "v9.9.9"
	var real = g.updater
	g.updater = fake
	await _frames(2)
	_check(m._update_btn.visible and m._update_btn.text == "Install update v9.9.9", "update button offers the update")
	_reachable("home", "with the update button")
	g.updater = real
	fake.free()
	await _frames(2)
	_check(not m._update_btn.visible, "and isn't there in a dev build")

	print("play local")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	_check(m.page() == "local", "A on Play local opens it")
	_check(m.get_viewport().gui_get_focus_owner() == m._local_lists[0].get_child(0), "focus starts on an open seat")
	_reachable("local")
	_check(g.my_entry().is_empty(), "you start on neutral ground")
	m._local_start.grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(not g.in_match and g.notice == "Pick a side first.", "so there's nobody to start a match (%s)" % g.notice)
	var grey: Button = _open_seats(0)[1]
	grey.grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(g.my_entry()["role"] == g.GREY and Settings.value("role") == g.GREY, "A on an open Grey takes it, and saves it")
	_check(_focus_text() == "Start match", "and Start match is next")
	_reachable("local", "as a Grey")
	_row(0, "Player 1").grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(g.lobby.is_empty(), "A on your own seat steps back")
	_open_seats(0)[1].grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(g.my_entry()["role"] == g.GREY, "and A on an open one steps in again")
	await _pad(JOY_BUTTON_B)
	_check(g.lobby.is_empty() and m.page() == "local", "B steps back too, and stays in the lobby")
	_check(m.get_viewport().gui_get_focus_owner() == _open_seats(0)[1], "on the seat you left")
	await _pad(JOY_BUTTON_A)
	_check(g.my_entry()["role"] == g.GREY, "so A takes it again")
	m._local_match_btn.grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(m.page() == "match", "match settings open from it")
	_reachable("match", "for a local game")
	m._size_btns[0].grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(g.greys_per_team == 1 and Settings.value("team_size") == 1, "A on 2v2 picks it, and saves it")
	_check(m._skill_btns[1].button_pressed and g.bot_skill == 1, "bots start on Normal")
	m._skill_btns[2].grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(Settings.value("bot_skill") == 2 and g.bot_skill == 2 and m._skill_btns[2].button_pressed
			and not m._skill_btns[1].button_pressed, "A on Hard picks it, and saves it")
	_check(m._length_btns[1].button_pressed and g.maps_to_win == 2, "matches start as best of 3")
	m._length_btns[2].grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(Settings.value("maps_to_win") == 3 and g.maps_to_win == 3 and m._length_btns[2].button_pressed
			and not m._length_btns[1].button_pressed, "A on Best of 5 picks it, and saves it")
	await _pad(JOY_BUTTON_B)
	_check(m.page() == "local" and m._local_summary.text == "2v2  ·  Hard bots  ·  Best of 5", "B goes back, and the lobby shows them (%s)" % m._local_summary.text)
	m._phones_btn.grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(g.phones != null and m._phones_on.is_visible_in_tree() and Settings.value("phones"), "A on Let phones join shows the code")
	_reachable("local", "with phones let in")
	await _pad(JOY_BUTTON_B)
	_check(g.phones != null and g.local_lobby and g.my_entry().is_empty(), "B with a side only steps back")
	await _pad(JOY_BUTTON_B)
	_check(g.phones == null and not g.local_lobby, "leaving closes the door to phones")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	_check(g.phones != null and g.my_entry().is_empty() and g.greys_per_team == 1, "coming back finds the settings as they were, and nobody on a side")
	m._phones_stop.grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(g.phones == null and not Settings.value("phones"), "phones can be stopped again")
	await _pad(JOY_BUTTON_B)
	_check(m.page() == "home" and _focus_text() == "Play online", "B goes home")

	print("play online, and the on-screen keyboard")
	await _pad(JOY_BUTTON_A)
	_check(m.page() == "online", "A on Play online opens it")
	_reachable("online")
	m._online_name.grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(m._keyboard.is_open(), "A on the name field opens the keyboard")
	_check(m._keyboard._title.text == "YOUR NAME", "headed YOUR NAME")
	_reachable_keyboard()
	await _pad(JOY_BUTTON_A) # Q
	await _pad(JOY_BUTTON_Y) # lower case
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	await _pad(JOY_BUTTON_A) # w
	await _pad(JOY_BUTTON_A) # w
	await _pad(JOY_BUTTON_X) # delete
	_check(m._online_name.text == "Qw", "typed Qw (got %s)" % m._online_name.text)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	_check(_focus_text() == "Space", "down to the bottom row, then right, reaches Space")
	await _pad(JOY_BUTTON_A)
	_check(m._online_name.text == "Qw ", "Space types a space")
	await _pad(JOY_BUTTON_X)
	_check(g.player_name == "Qw", "the name follows as it's typed")
	await _pad(JOY_BUTTON_START)
	_check(not m._keyboard.is_open(), "Start finishes")
	_check(m.page() == "online", "and stays on the page")
	_check(m.get_viewport().gui_get_focus_owner() == m._online_name, "focus goes back to the field")
	m._code.grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(m._keyboard.is_open() and m._keyboard._title.text == "ROOM CODE", "the code field opens it as ROOM CODE")
	await _pad(JOY_BUTTON_A)
	_check(m._code.text == "Q", "typed into the code")
	await _pad(JOY_BUTTON_B)
	_check(not m._keyboard.is_open() and m._code.text == "", "B cancels and puts the text back")
	_check(m.page() == "online", "B on the keyboard doesn't also leave the page")
	await _pad(JOY_BUTTON_B)
	_check(m.page() == "home", "a second B goes home")

	print("how to play")
	for i in 2:
		await _pad(JOY_BUTTON_DPAD_DOWN)
	_check(_focus_text() == "How to play", "How to play is after Play local")
	await _pad(JOY_BUTTON_A)
	_check(m.page() == "howto", "A on How to play opens it")
	var h = m._howto
	_check(h.current == 0 and m.get_viewport().gui_get_focus_owner() == h._buttons[0], "it opens on the first section, focused")
	_reachable("howto", h.section_name(0))
	await _pad(JOY_BUTTON_DPAD_DOWN)
	_check(h.current == 1, "down on the list shows the next section")
	await _pad(JOY_BUTTON_DPAD_UP)
	for i in h.section_count():
		_check(h.current == i and h._sections[i].visible, "on section %d (%s), and only it shows" % [i, h.section_name(i)])
		_reachable("howto", h.section_name(i))
		await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	_check(h.current == 0, "RB wraps round to the first section")
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	_check(h.current == h.section_count() - 1, "LB goes back")
	_check(not h._rules[0][0].text.contains("{"), "the rules name their controls")
	_check(m._howto._keys.get_child_count() == 28, "the controls tab lists every binding")
	await _pad(JOY_BUTTON_B)
	_check(m.page() == "home" and _focus_text() == "Play online", "B goes home")

	print("settings")
	for i in 3:
		await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	_check(m.page() == "settings", "A on Settings opens it")
	var tabs: TabContainer = m._settings._tabs
	for i in tabs.get_tab_count():
		_check(tabs.current_tab == i, "on tab %d" % i)
		_reachable("settings", tabs.get_tab_title(i))
		await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	_check(tabs.current_tab == 0, "RB wraps round to the first tab")
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	_check(tabs.current_tab == tabs.get_tab_count() - 1, "LB goes back")
	_check(m.get_viewport().gui_get_focus_owner() == tabs.get_tab_bar(), "the tab bar has focus after a switch")
	tabs.current_tab = 1
	m._settings._song_checks["hoedown"].grab_focus()
	_check(m._settings._song_checks["hoedown"].button_pressed, "songs start on")
	await _pad(JOY_BUTTON_A)
	_check(not Settings.song_on("hoedown") and Settings.song_on("showdown"), "A turns a song off, and only it")
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	await _pad(JOY_BUTTON_A)
	await _frames(2)
	_check(g.listening() == "hoedown" and _focus_text() == "Stop", "A on Listen plays it, and the button says Stop")
	await _pad(JOY_BUTTON_A)
	await _frames(2)
	_check(g.listening() == "" and _focus_text() == "Listen", "A again stops it")
	await _pad(JOY_BUTTON_A)
	_check(g.listening() == "hoedown", "and plays it again")
	await _pad(JOY_BUTTON_B)
	_check(m.page() == "home", "B leaves settings")
	_check(g.listening() == "" and g._sound._track == "menu", "which stops the song, and the menus' music is back")

	print("30 fps in menus")
	_check(Settings.value("menu_fps_cap") == false, "it's off to start with")
	Settings.set_value("max_fps", 144)
	Settings.apply_display()
	await _ticks()
	_check(Engine.max_fps == 144, "so the menus run at the player's own limit (got %d)" % Engine.max_fps)
	m.show_page("settings")
	tabs.current_tab = m._settings._menu_fps.get_parent().get_index()
	await _frames(2)
	m._settings._menu_fps.grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(Settings.value("menu_fps_cap") == true, "A on it turns it on, and saves it")
	_check(Engine.max_fps == 30, "and it takes effect at once (got %d)" % Engine.max_fps)
	Settings.set_value("max_fps", 0)
	Settings.apply_display()
	_check(Engine.max_fps == 30, "it caps an unlimited frame rate too (got %d)" % Engine.max_fps)
	g.start_local(1)
	await _ticks()
	_check(Engine.max_fps == 0, "a match runs at the player's own limit (got %d)" % Engine.max_fps)
	await _pad(JOY_BUTTON_START)
	await _ticks()
	_check(m.page() == "pause" and Engine.max_fps == 30, "the in-game menu is capped (got %d)" % Engine.max_fps)
	await _pad(JOY_BUTTON_B)
	await _ticks()
	_check(m.page() == "" and Engine.max_fps == 0, "and resuming lifts it (got %d)" % Engine.max_fps)
	g.close_local()
	Settings.set_value("menu_fps_cap", false)
	Settings.apply_display()
	await _ticks()
	_check(Engine.max_fps == 0, "turned off, nothing is capped (got %d)" % Engine.max_fps)
	m.show_page("home")
	await _frames(2)

	print("lost focus comes back")
	m.get_viewport().gui_release_focus()
	await _pad(JOY_BUTTON_DPAD_DOWN)
	_check(_focus_text() == "Play online", "first press refocuses the page instead of being lost")

	print("in-game menu")
	g.start_local(1)
	await _frames(3)
	_check(g.humans["1:kb1"]["idx"] == 1, "the match puts you on a Grey, as picked")
	await _pad(JOY_BUTTON_START)
	_check(m.page() == "pause" and _focus_text() == "Resume", "Start opens it on Resume")
	_reachable("pause")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	_check(_focus_text() == "Show controls", "Show controls is after Restart")
	await _pad(JOY_BUTTON_A)
	_check(m.page() == "" and g.show_help, "it shows the controls and resumes")
	await _pad(JOY_BUTTON_START)
	_check(m._pause_btns["help"].text == "Hide controls", "then offers to hide them")
	m._pause_btns["howto"].grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(m.page() == "howto" and g.paused, "How to play opens from the menu, still paused")
	await _pad(JOY_BUTTON_B)
	_check(m.page() == "pause", "and B goes back to the menu")
	await _pad(JOY_BUTTON_B)
	_check(m.page() == "", "B resumes")
	g.end_match()
	await _frames(3)

	await _rebind_by_label()
	await _eight_players()

	print("lobby")
	g.host_lan(_free_port())
	await _frames(3)
	_check(m.page() == "lobby", "hosting opens the lobby")
	_check(g.my_entry().get("team") == -1 and m._ready_btn.disabled, "the host starts on neutral ground, and can't be ready there")
	_reachable("lobby")
	_check(m._match_btn.visible and m._match_summary.text.contains("Best of 5"), "the host sees the match summary and a Match settings button (%s)" % m._match_summary.text)
	m._match_btn.grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(m.page() == "match", "A on Match settings opens it")
	_reachable("match")
	var bo3: Button = m._length_btns.filter(func(b: Button) -> bool: return b.is_visible_in_tree() and b.get_meta("maps") == 2)[0]
	bo3.grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(g.maps_to_win == 2, "A on Best of 3 picks it")
	await _frames(2)
	_check(m._match_length_blurb.text.contains("first to win 2"), "the page says what best of 3 means")
	await _pad(JOY_BUTTON_B)
	_check(m.page() == "lobby" and m._match_summary.text.contains("Best of 3"), "B goes back to the lobby, which shows the change")
	g.room_code = "KX4PZ"
	await _frames(2)
	_reachable("lobby", "with a room code")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	m._room_code.gui_input.emit(click)
	await _frames(2)
	_check(m._room_hint.text.begins_with("Copied"), "clicking the room code copies it")
	_check(not m._invite_btn.visible, "no Invite friends without Steam")
	var steam := FakeSteam.new()
	var no_steam = g.steam
	g.steam = steam
	await _frames(2)
	_check(m._invite_btn.visible and not m._invite_btn.disabled, "Invite friends shows with Steam")
	_reachable("lobby", "with Invite friends")
	m._invite_btn.grab_focus()
	await _pad(JOY_BUTTON_A)
	_check(steam.invited == 1, "A on Invite friends opens Steam's list")
	g.steam = no_steam
	steam.free()
	g.room_code = ""
	await _frames(2)
	var seat: Button = _first_seat(1)
	_check(seat != null and seat.get_meta("seat") == [1, g.OVERLORD, 0, 0], "Kepler's open Overlord seat is a button")
	seat.grab_focus()
	await _pad(JOY_BUTTON_A)
	await _frames(2)
	_check(g.my_entry().get("team") == 1 and g.my_entry().get("role") == g.OVERLORD, "A on it takes it")
	_check(m.get_viewport().gui_get_focus_owner() == m._ready_btn and not m._ready_btn.disabled, "and Ready is next")
	m._team_lists[1].get_child(0).grab_focus()
	await _pad(JOY_BUTTON_A)
	await _frames(2)
	_check(g.my_entry().get("team") == -1, "A on your own seat steps back")
	_reachable("lobby", "back on neutral ground")
	m._team_lists[1].get_child(1).grab_focus()
	await _pad(JOY_BUTTON_A)
	await _frames(2)
	_check(g.my_entry().get("team") == 1 and g.my_entry().get("role") == g.GREY, "and A on an open Grey takes that")
	_reachable("lobby", "after moving")
	await _pad(JOY_BUTTON_B)
	await _frames(2)
	_check(g.my_entry().get("team") == -1 and m.page() == "lobby", "B steps back too")
	_check(m.get_viewport().gui_get_focus_owner() == m._team_lists[1].get_child(1), "onto the seat you left")
	await _pad(JOY_BUTTON_B)
	await _frames(2)
	_check(m.page() == "lobby" and g.in_lobby, "and once more doesn't leave the room")
	await _pad(JOY_BUTTON_A)
	await _frames(2)
	_check(g.my_entry().get("team") == 1 and g.my_entry().get("role") == g.GREY, "A takes the seat again")
	g.lobby.append({"id": 99, "name": "Guest", "team": -1, "role": g.GREY, "slot": 0, "ready": false}) # (so Ready doesn't start it)
	m._ready_btn.grab_focus()
	await _pad(JOY_BUTTON_A)
	await _frames(2)
	_check(g.my_entry()["ready"] and not g.in_match, "ready, waiting for someone")
	await _pad(JOY_BUTTON_B)
	await _frames(2)
	_check(not g.my_entry()["ready"] and g.my_entry()["team"] == 1, "B takes back ready first, and keeps the seat")
	var guest: Dictionary = g.lobby.back()
	var cursor := func() -> Control: return m.get_viewport().gui_get_focus_owner()
	m._team_lists[0].get_child(1).grab_focus()
	guest["team"] = 1
	guest["role"] = g.OVERLORD
	await _frames(3)
	_check(cursor.call() == m._team_lists[0].get_child(1), "someone else's pick leaves the cursor where it was, with a seat")
	g.step_back()
	await _frames(3)
	m._team_lists[0].get_child(1).grab_focus()
	guest["team"] = -1
	guest["role"] = g.GREY
	await _frames(3)
	_check(cursor.call() == m._team_lists[0].get_child(1), "and without one")
	guest["team"] = 0
	await _frames(3)
	_check(cursor.call() is Button and m._team_lists[0].is_ancestor_of(cursor.call()), "if they take the seat it's on, it goes to one beside it")
	g.lobby.pop_back()
	g.pick_seat(1, g.GREY)
	await _frames(3)
	m._lobby_name.grab_focus()
	await _pad(JOY_BUTTON_A)
	await _pad(JOY_BUTTON_A) # Q
	await _pad(JOY_BUTTON_START)
	_check(g.player_name == "QwQ", "lobby name typed and kept (got %s)" % g.player_name)
	_check(m.get_viewport().gui_get_focus_owner() == m._lobby_name, "focus stays on the field after Done")
	_check(m._ready_btn.text == "Ready" and not g.in_match, "the host isn't ready yet")
	m._ready_btn.grab_focus()
	await _pad(JOY_BUTTON_A)
	await _frames(3)
	_check(g.in_match, "A on Ready, alone in the room, starts the match")
	g.end_match()
	await _frames(3)
	_check(m.page() == "lobby" and g.my_entry()["team"] == -1 and not g.my_entry()["ready"], "after the match the host is back in the lobby, on neutral ground")
	g.leave()
	await _frames(3)

	g.queue_free()
	await _frames(2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	print("ALL TESTS PASSED" if _failed == 0 else "%d FAILED" % _failed)
	_watchdog.stop()
	quit(1 if _failed > 0 else 0)


## Long enough for the game loop to notice a menu opening or closing.
## The picture widens with the window, to 32:9 at most, and the arena stays in
## the middle of it.
func _window_shapes() -> void:
	var was := root.size
	# Each only changes the width, which Godot's size_changed can miss.
	for c in [[1280, 1280], [1720, 1720], [2560, 2560], [3000, 2560], [960, 1280], [1280, 1280]]:
		root.size = Vector2i(c[0], 720)
		await _frames(2)
		_check(root.content_scale_size == Vector2i(c[1], 720)
				and root.canvas_transform.origin == Vector2((c[1] - 1280) * 0.5, 0.0),
				"a %d x 720 window shows %d across" % c)
	root.size = was
	await _frames(2)


func _ticks() -> void:
	for i in 3:
		await physics_frame


## The first open seat button in a lobby team's list.
func _first_seat(team: int) -> Button:
	for c in m._team_lists[team].get_children():
		if c is Button:
			return c
	return null


## The open seats' buttons on a local team.
func _open_seats(team: int) -> Array:
	return m._local_lists[team].get_children().filter(func(c: Node) -> bool: return c.get_meta("seat")[2] == 0)


## The row of the player called `name` on a local team.
func _row(team: int, name: String) -> Control:
	for c in m._local_lists[team].get_children():
		if c.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == name):
			return c
	return null


## Every enabled, focusable control on the page can be reached from the
## focused one by moving up, down, left and right.
func _reachable(page: String, what := "") -> void:
	var start: Control = m.get_viewport().gui_get_focus_owner()
	var want := _usable_in(m._pages[page])
	var seen := _walk(start)
	var missing := PackedStringArray()
	for c in want:
		if not seen.has(c):
			missing.append(_name(c))
	_check(start != null and missing.is_empty(), "all %d controls reachable %s%s" % [
			want.size(), what, (": missing " + ", ".join(missing)) if not missing.is_empty() else ""])


func _reachable_keyboard() -> void:
	var want := _usable_in(m._keyboard)
	var seen := _walk(m.get_viewport().gui_get_focus_owner())
	var outside := 0
	for c: Control in seen:
		if not m._keyboard.is_ancestor_of(c):
			outside += 1
	_check(seen.size() == want.size() and outside == 0, "every key reachable, and nothing behind it (%d of %d, %d outside)" % [
			seen.size(), want.size(), outside])


func _walk(start: Control) -> Dictionary:
	var seen := {}
	if start == null:
		return seen
	var todo: Array[Control] = [start]
	seen[start] = true
	while not todo.is_empty():
		var c: Control = todo.pop_back()
		for side in SIDES:
			var n := c.find_valid_focus_neighbor(side)
			if n != null and not seen.has(n):
				seen[n] = true
				todo.append(n)
	return seen


func _usable_in(n: Node) -> Array[Control]:
	var out: Array[Control] = []
	for child in n.get_children(true):
		if child is Control and m._usable(child):
			out.append(child)
		out.append_array(_usable_in(child))
	return out


func _name(c: Control) -> String:
	if c is Button:
		return "%s \"%s\"" % [c.get_class(), c.text]
	return c.get_class()


func _focus_text() -> String:
	var f := m.get_viewport().gui_get_focus_owner()
	return f.text if f is Button else (_name(f) if f != null else "")


func _pad(b: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	await _frames(2)


## A UDP port nothing is using, so two runs at once don't collide.
static func _free_port() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for attempt in 50:
		var port := rng.randi_range(20000, 40000)
		var u := PacketPeerUDP.new()
		var ok := u.bind(port) == OK
		u.close()
		if ok:
			return port
	return 24711


## Rebinding from each pad whose buttons trade places: the button pressed is the
## one the cell names, and the one that then works, even if another kind of pad or
## the mouse was used last. The menus rename a press before the settings page
## sees it, so the page mustn't do it again.
func _rebind_by_label() -> void:
	print("rebinding goes by the label on the button pressed")
	var Pads = Settings.Pads
	g.close_local()
	var cell_btn: Button = m._settings._key_btns["pad.beam"]
	var tabs: TabContainer = m._settings._tabs
	var tab := 0
	for i in tabs.get_tab_count():
		if tabs.get_tab_control(i).is_ancestor_of(cell_btn):
			tab = i
	# Each row: the pad, then Godot's button for the one pressed and its label.
	for row: Array in [
		["Nintendo Switch Joy-Con (R)", "8199", JOY_BUTTON_B, "X"],
		["Nintendo Switch Joy-Con (R)", "8199", JOY_BUTTON_X, "B"],
		["Nintendo Switch Joy-Con (R)", "8199", JOY_BUTTON_A, "A"],
		["Nintendo Switch Joy-Con (L)", "8198", JOY_BUTTON_B, "Right"],
		["Nintendo Switch Pro Controller", "8201", JOY_BUTTON_B, "A"],
		["Nintendo Switch Pro Controller", "8201", JOY_BUTTON_A, "B"],
		["Nintendo Switch Pro Controller", "8201", JOY_BUTTON_X, "Y"],
	]:
		Pads.fake[0] = [row[0], {"vendor_id": "1406", "product_id": row[1]}]
		m.show_page("settings") # the check below presses B, which leaves it
		tabs.current_tab = tab
		await _frames(2)
		Pads.last_kind = Pads.Kind.XBOX
		m._settings._start_rebind("pad.beam")
		await _press_on(0, row[2])
		var cell: String = cell_btn.text
		_check(m._settings._rebinding == "" and cell == row[3], "%s: pressing %s shows %s" % [row[0], row[3], cell])
		var e := InputEventJoypadButton.new()
		e.button_index = row[2]
		e.pressed = true
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		_check(g.get("_input")._held(0, "beam"), "and it then beams")
		await _frames(1)
		e = InputEventJoypadButton.new()
		e.button_index = row[2]
		Input.parse_input_event(e)
		await _frames(2)
	Settings.reset_keys()
	m._settings._refresh_keys()
	Pads.fake.clear()
	Pads.last_kind = Pads.Kind.XBOX
	m.show_page("home")
	await _frames(2)


## Whether a row of the Play local lobby has a label reading `text`.
func _row_says(text: String) -> bool:
	return m._local_lists.any(func(list: Node) -> bool: return list.find_children("*", "Label", true, false).any(
			func(l: Label) -> bool: return l.text == text))


## Eight gamepads fill a 4v4, whether a gamepad or the mouse starts it.
func _eight_players() -> void:
	print("eight gamepads in one match")
	var Pads = Settings.Pads
	for i in 8:
		Pads.fake[i] = [["Xbox 360 Controller", "PS3 Controller", "PS4 Controller", "Nintendo Switch Pro Controller"][i % 4], {}]
	Settings.set_value("role", g.OVERLORD)
	Settings.set_value("team_size", 1)
	g.close_local()
	m.show_page("home")
	await _frames(2)
	m.get_viewport().gui_get_focus_owner().find_next_valid_focus().grab_focus()
	await _press_on(3, JOY_BUTTON_B) # Godot's B is the right button: A on a Switch pad
	_check(m.page() == "local" and g.get("_input").lead == "pad3", "a Switch pad's A opens the lobby, and it leads")
	_check(m._local_note.text.contains("Press A / Cross"), "the page says how to join (%s)" % m._local_note.text)
	g.pick_seat(0, g.OVERLORD)
	await _press_on(5, JOY_BUTTON_A)
	_check(not g.in_match and g.lobby.size() == 2 and g.lobby[1]["name"] == "Player 2" and g.lobby[1]["team"] == -1,
			"another pad's A joins on neutral ground, and doesn't press Start match (%s)" % [g.lobby])
	var id: int = g.lobby[1]["id"]
	_check(g.device_label(id) == "PS3" and g.device_label(g.LOCAL) == "Switch Pro", "their rows say what they play with (%s, %s)" % [g.device_label(id), g.device_label(g.LOCAL)])
	var stands := func(text: String) -> bool: return m._local_neutral.find_children("*", "Label", true, false).any(
			func(l: Label) -> bool: return l.text == text)
	_check(stands.call("Player 2") and stands.call("PS3"), "on neutral ground on the page")
	_reachable("local", "with a gamepad in")
	_check(g.start_local_match().begins_with("Player 2 hasn't"), "the match waits for it (%s)" % g.start_local_match())
	m._local_start.grab_focus()
	var was := m.get_viewport().gui_get_focus_owner()
	await _press_on(5, JOY_BUTTON_A)
	_check(not g._entry(id)["ready"], "its A can't say ready without a side")
	await _flick(5, JOY_AXIS_LEFT_X, 1.0)
	_check(g.point_of(id) == [1, g.GREY, 0, 0] and g._entry(id)["team"] == -1, "its stick right points at Kepler's nearest Grey, and moves nobody")
	await _flick(5, JOY_AXIS_LEFT_X, -1.0)
	_check(g.point_of(id) == [], "left again is home")
	await _flick(5, JOY_AXIS_LEFT_X, 1.0)
	await _flick(5, JOY_AXIS_LEFT_Y, -1.0)
	_check(g.point_of(id) == [1, g.OVERLORD, 0, 0], "up from the Grey is Kepler's saucer (%s)" % [g.point_of(id)])
	await _press_on(5, JOY_BUTTON_B)
	_check(g.point_of(id) == [] and g.lobby.size() == 2, "B brings the marker home, and doesn't leave")
	await _flick(5, JOY_AXIS_LEFT_X, 1.0)
	await _press_on(5, JOY_BUTTON_A)
	_check(g._entry(id)["role"] == g.GREY and g._entry(id)["team"] == 1 and not g._entry(id)["ready"], "A takes the seat")
	await _flick(5, JOY_AXIS_LEFT_X, -1.0)
	await _press_on(5, JOY_BUTTON_A)
	_check(g._entry(id)["team"] == 0, "left and A changes side")
	await _flick(5, JOY_AXIS_LEFT_Y, -1.0)
	_check(g.point_of(id) == [], "the marker won't go on Player 1's saucer, which is taken")
	_check(m.get_viewport().gui_get_focus_owner() == was, "and none of it moves Player 1's focus")
	await _press_on(5, JOY_BUTTON_A)
	_check(g._entry(id)["ready"] and not g.in_match and m._local_ready.text == "1 / 1 ready", "A again says it's ready (%s)" % m._local_ready.text)
	_check(_row_says("READY") and _row_says("PS3"), "which shows, with what it plays with")
	_reachable("local", "with a gamepad ready")
	await _press_on(5, JOY_BUTTON_A)
	await _flick(5, JOY_AXIS_LEFT_X, 1.0)
	_check(g._entry(id)["ready"] and g._entry(id)["team"] == 0 and g.point_of(id) == [], "it stays ready, and its stick doesn't move it")
	await _press_on(5, JOY_BUTTON_B)
	_check(g.lobby.size() == 2 and not g._entry(id)["ready"] and g._entry(id)["team"] == 0, "B takes ready back")
	_open_seats(1)[0].grab_focus()
	await _flick(5, JOY_AXIS_LEFT_X, 1.0)
	await _press_on(5, JOY_BUTTON_A)
	var now := m.get_viewport().gui_get_focus_owner()
	_check(now != null and now != m._local_start and m._local_lists.has(now.get_parent()), "with Player 1 on a seat as it moves, focus stays among the seats")
	await _press_on(5, JOY_BUTTON_B)
	_check(g.lobby.size() == 2 and g._entry(id)["team"] == -1, "B again steps back")
	await _press_on(5, JOY_BUTTON_B)
	_check(g.lobby.size() == 1 and m.page() == "local", "and once more leaves, but not the page")
	var ps3: Array = Pads.fake[5]
	Pads.fake[5] = ["Nintendo Switch Joy-Con (R)", {"vendor_id": "1406", "product_id": "8199"}]
	await _press_on(5, JOY_BUTTON_A)
	await _press_on(5, JOY_BUTTON_B) # Godot's B is on the right: marked X on a sideways right Joy-Con
	_check(g.lobby.size() == 2, "a Joy-Con's X doesn't leave")
	await _press_on(5, JOY_BUTTON_X) # and its X on the left, marked B
	_check(g.lobby.size() == 1, "its B does")
	Pads.fake[5] = ["Extraordinarily Long Brand Gamepad 9000", {}]
	await _press_on(5, JOY_BUTTON_A)
	var long: String = g.device_label(g.lobby[1]["id"])
	_check(long.length() <= g.DEVICE_LABEL_MAX and long.ends_with("…") and stands.call(long), "a long name is cut short (%s)" % long)
	await _press_on(5, JOY_BUTTON_B)
	Pads.fake[5] = ps3
	await _key_press(KEY_PERIOD)
	_check(g.lobby.size() == 2 and g.device_name(g.lobby[1]["id"]) == "keyboard", "half the keyboard joins with its fire key")
	var before: Dictionary = g.lobby[1].duplicate()
	await _key_press(KEY_PERIOD)
	_check(g.lobby[1]["team"] != before["team"] or g.lobby[1]["role"] != before["role"], "which then tries the next seat")
	await _key_press(KEY_SLASH)
	_check(g.lobby.size() == 2 and g.lobby[1]["team"] == -1, "its beam key steps back")
	await _key_press(KEY_SLASH)
	_check(g.lobby.size() == 1, "and then leaves")

	# Alone, everything here is Player 1's.
	m._first["local"].grab_focus()
	await _press_on(3, JOY_BUTTON_B)
	_check(g.in_match and g.humans.size() == 1, "Player 1 can start alone")
	await _press_on(5, JOY_BUTTON_A)
	_check(g.humans.size() == 1, "a stray press on another pad adds nobody")
	await _stick(5, JOY_AXIS_LEFT_X, 1.0)
	_check(g._unit_of("1:kb1").in_move.x > 0.9, "it plays as Player 1")
	await _stick(5, JOY_AXIS_LEFT_X, 0.0)
	g.end_match()
	await _frames(3)
	_check(m.page() == "local" and g.lobby.is_empty(), "the match ends back in the lobby, with no side picked")
	g.pick_seat(0, g.OVERLORD)

	for i in 8:
		if i != 3:
			await _press_on(i, JOY_BUTTON_B if i % 4 == 3 else JOY_BUTTON_A)
	_check(g.lobby.size() == 8 and g.greys_per_team == 3, "eight pads make it a 4v4 (%d)" % g.lobby.size())
	await _key_press(KEY_PERIOD)
	_check(g.lobby.size() == 8 and g.notice == "Every seat is taken.", "with no room for a ninth player")
	await _sides()
	m._first["local"].grab_focus()
	await _press_on(3, JOY_BUTTON_B)
	_check(g.humans.size() == 8 and g._view.labels.size() == 8, "all eight are in the match (%s)" % [g.humans])
	var names: Array = g._view.labels.values()
	names.sort()
	_check(names == ["P1", "P2", "P3", "P4", "P5", "P6", "P7", "P8"], "as P1 to P8 (%s)" % [names])
	await _drives_own_unit()
	g.end_match()
	await _frames(3)
	_check(g.lobby.size() == 7 and g.my_entry().is_empty() and g.lobby.all(func(e: Dictionary) -> bool: return e["team"] == -1),
			"and all back on neutral ground after (%s)" % [g.lobby])
	Pads.fake.erase(5)
	await _frames(3)
	_check(g.lobby.size() == 6, "an unplugged pad loses its place")
	Pads.fake[5] = ["PS3 Controller", {}]
	g.close_local()

	# Opened with the mouse: the keyboard is Player 1, though nobody may play it.
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	g.menu_used(click)
	g.open_local()
	m.show_page("local")
	await _frames(3)
	_check(g.get("_input").lead == "kb1", "after a click the keyboard leads")
	for i in 7:
		await _press_on(i, JOY_BUTTON_B if i % 4 == 3 else JOY_BUTTON_A)
	g.pick_seat(0, g.OVERLORD)
	for e: Dictionary in g.lobby.slice(1) + [g.lobby[0]]:
		if e["team"] < 0:
			g._place(e)
	g.start_local_match()
	await _frames(3)
	await _press_on(7, JOY_BUTTON_B)
	_check(g.humans.size() == 8 and g.get("_input").lead == "pad7", "an eighth gamepad takes the untouched keyboard's seat (%s)" % g.get("_input").lead)
	await _drives_own_unit()
	g.notice = ""
	await _key_press(KEY_SPACE)
	_check(g.notice.begins_with("Every seat is taken"), "after that the keyboard is told it's full (%s)" % g.notice)
	g.close_local()
	await _frames(3)
	Pads.fake.clear()
	g.get("_input").lead = "kb1"
	m.show_page("home")
	await _frames(2)


## Everyone picks a side with their own stick and A. The last to look finds the
## seats taken until someone steps back.
func _sides() -> void:
	var a := func(i: int) -> JoyButton: return JOY_BUTTON_B if i % 4 == 3 else JOY_BUTTON_A # (Switch pads' are swapped)
	var b := func(i: int) -> JoyButton: return JOY_BUTTON_A if i % 4 == 3 else JOY_BUTTON_B
	var pads := range(8).filter(func(i: int) -> bool: return i != 3)
	for n in 6:
		await _flick(pads[n], JOY_AXIS_LEFT_X, 1.0 if n % 2 else -1.0)
		await _press_on(pads[n], a.call(pads[n]))
	var greys := func(team: int) -> Array: return g.seats_of(team).slice(1).map(func(o: Array) -> int: return o[2])
	_check(not 0 in greys.call(0) and not 0 in greys.call(1), "six pads take the six Greys, nearest first (%s %s)" % [greys.call(0), greys.call(1)])
	_reachable("local", "with every Grey taken")
	var last: int = pads[6]
	await _flick(last, JOY_AXIS_LEFT_X, 1.0)
	_check(g.point_of(_pad_id(last))[1] == g.OVERLORD, "the seventh can only point at a saucer")
	await _press_on(last, a.call(last))
	var first: int = pads[0]
	var was: Dictionary = g._entry(_pad_id(first)).duplicate()
	await _press_on(first, b.call(first))
	_check(g._entry(_pad_id(first))["team"] == -1, "one steps back")
	await _press_on(last, b.call(last))
	await _flick(last, JOY_AXIS_LEFT_X, -1.0)
	await _press_on(last, a.call(last))
	var now: Dictionary = g._entry(_pad_id(last))
	_check([now["team"], now["role"], now["slot"]] == [was["team"], was["role"], was["slot"]], "and the seventh takes its place")
	await _flick(first, JOY_AXIS_LEFT_X, 1.0)
	await _press_on(first, a.call(first))
	_check(g._entry(_pad_id(first))["team"] == 1 and g._entry(_pad_id(first))["role"] == g.OVERLORD, "then the first has the seventh's")



func _pad_id(i: int) -> int:
	var place: int = g.get("_input").place(g.pad_device(i))
	return g.LOCAL if place == 0 else g.DEVICE_ID + place


## Each gamepad's stick should move one unit, a different one each.
func _drives_own_unit() -> void:
	var moved := {}
	for i in 8:
		var e := InputEventJoypadMotion.new()
		e.device = i
		e.axis = JOY_AXIS_LEFT_X
		e.axis_value = 1.0
		Input.parse_input_event(e)
		await _frames(3)
		var mine := []
		for u in g.sim.units:
			if u.in_move.x > 0.9:
				mine.append(u.id)
		if mine.size() == 1:
			moved[mine[0]] = true
		e = e.duplicate()
		e.axis_value = 0.0
		Input.parse_input_event(e)
		await _frames(3)
	_check(moved.size() == 8, "each gamepad drives a unit of its own (%d)" % moved.size())


func _stick(id: int, axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = id
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	await _frames(3)


func _flick(id: int, axis: JoyAxis, value: float) -> void:
	await _stick(id, axis, value)
	await _stick(id, axis, 0.0)


func _press_on(id: int, b: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = id
		e.button_index = b
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(3)


func _key_press(k: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(3)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(cond: bool, what: String) -> void:
	_last = what
	print("  %s  %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_failed += 1
