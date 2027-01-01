extends CanvasLayer
## Every screen outside the arena: home, the local lobby, play online, the
## online lobby, the in-game menu, settings and how to play. Main decides what the game is
## doing and this follows along: during a match the menus stay hidden until
## Esc or Start, while in a room they show the lobby, and otherwise the home screen.
## Bots play a match behind them.
##
## Everything works from a gamepad too: the d-pad or stick moves between
## controls, A presses, B goes back, LB / RB switch tabs, and A on a
## text field opens an on-screen keyboard.

const Cfg = preload("res://scripts/sim/config.gd")
const Settings = preload("res://scripts/settings.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")
const SettingsPage = preload("res://scripts/ui/settings_page.gd")
const HowToPlay = preload("res://scripts/ui/how_to_play.gd")
const Bot = preload("res://scripts/sim/bot.gd")
const Lineup = preload("res://scripts/ui/lineup.gd")
const PadKeyboard = preload("res://scripts/ui/pad_keyboard.gd")
const Qr = preload("res://scripts/phone/qr.gd")

## Actions that move or use focus; if focus has gone missing, the first of
## these puts it back on the page instead.
const NAV_ACTIONS := ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept", "ui_focus_next", "ui_focus_prev"]

## What each bot difficulty means, by Bot.Skill.
## Each match length's name and what it means, by maps to win (Main.MATCH_LENGTHS).
const LENGTH_NAMES := {1: "Single round", 2: "Best of 3", 3: "Best of 5"}
const LENGTH_BLURBS := {
	1: "One round decides the match.",
	2: "Best of 3: first to win 2 rounds takes the match.",
	3: "Best of 5: first to win 3 rounds takes the match.",
}
const SKILL_BLURBS := [
	"Easy bots aim wide, shoot less often and fly slower saucers.",
	"Normal bots play the game as it was balanced.",
	"Hard bots aim true, open fire from further off and rethink their plans sooner.",
]

var game # Main

var _root: Control
var _pages := {} # name -> Control
var _first := {} # name -> the Control to focus when it opens
var _page := "none"
var _settings_from := "home" # the page settings goes back to
var _howto_from := "home" # the page how to play goes back to
var _after_room := "home" # where to land once a match or room is over
var _toast: PanelContainer
var _toast_text: Label
var _fps: Label

var _version: Label
var _update_btn: Button
var _skill_btns: Array[Button] = [] # bot difficulty, on the match settings page
var _length_btns: Array[Button] = [] # match length, there too
var _qr: TextureRect
var _qr_for := "" # the address _qr shows
var _phone_url: Label
var _phone_net_btn: Button # shows another of this machine's addresses
var _phones_off: Control # beside the local seats: the button that lets phones join
var _phones_on: Control # or the code to scan
var _phones_btn: Button
var _phones_stop: Button
var _local_heads: Array[Label] = []
var _local_lists: Array[Container] = []
var _local_summary: Label
var _local_note: Label
var _local_ready: Label
var _local_start: Button
var _local_match_btn: Button
var _local_back: Button
var _local_sig := ""
var _online_name: LineEdit
var _code: LineEdit
var _host_btn: Button
var _join_btn: Button
var _online_status: Label

var _room_code: Label
var _invite_btn: Button # Steam builds only
var _room_hint: Label
var _copied_t := 0.0 # how long the hint under the room code still says it was copied
var _size_btns: Array[Button] = [] # team size, on the match settings page
var _match_summary: Label # the lobby's one line on the match: size, bots, length
var _match_btn: Button # the host's way into match settings
var _match_skill_blurb: Label
var _match_length_blurb: Label
var _team_heads: Array[Label] = []
var _team_lists: Array[Container] = []
var _lobby_name: LineEdit
var _count: Label
var _room_note: Label
var _ready_btn: Button # everyone's: the match starts when all are ready
var _lobby_p2: Button
var _waiting: Label
var _lobby_sig := ""
var _lobby_seat := [] # the seat we had when the online lobby was last drawn: [team, role, slot]
var _lobby_neutral: VBoxContainer # who hasn't picked a side, online and in a local game
var _local_neutral: VBoxContainer

const READY_GREEN := Color("7dff9a")

var _pause_note: Label
var _pause_btns := {} # name -> Button
var _settings: SettingsPage
var _howto: HowToPlay
var _keyboard: PadKeyboard


func _ready() -> void:
	_map_pad_buttons()
	layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = UI.make_theme()
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.05, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	_build_home()
	_build_local()
	_build_online()
	_build_lobby()
	_build_match()
	_build_pause()
	var box := _add_page("settings", 760)
	_settings = SettingsPage.new()
	_settings.closed.connect(_close_settings)
	_settings.songs_changed.connect(func() -> void: game.songs_changed())
	_settings.listen.connect(func(song: String) -> void: game.listen(song))
	_settings.listening = func() -> String: return game.listening()
	box.add_child(_settings)
	_first["settings"] = _settings.first_focus()
	box = _add_page("howto", 960)
	_howto = HowToPlay.new()
	_howto.closed.connect(_close_howto)
	box.add_child(_howto)
	_first["howto"] = _howto.first_focus()

	_toast = PanelContainer.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.position.y = 18
	var ts := StyleBoxFlat.new()
	ts.bg_color = UI.PANEL_BG
	ts.border_color = UI.GOLD
	ts.set_border_width_all(2)
	ts.set_corner_radius_all(16)
	ts.content_margin_left = 20
	ts.content_margin_right = 20
	ts.content_margin_top = 6
	ts.content_margin_bottom = 6
	_toast.add_theme_stylebox_override("panel", ts)
	_toast_text = UI.label("", 16, UI.GOLD)
	_toast.add_child(_toast_text)
	_toast.visible = false
	_root.add_child(_toast)

	# Not under _root, so focus can't wander between it and the page behind.
	get_window().window_input.connect(_name_button)
	_keyboard = PadKeyboard.new()
	_keyboard.theme = _root.theme
	add_child(_keyboard)

	_fps = UI.label("", 14, Color(1, 1, 1, 0.75))
	_fps.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_fps.position = Vector2(get_viewport().get_visible_rect().size.x - 90, 4)
	_fps.size = Vector2(84, 20)
	_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps.add_theme_constant_override("outline_size", 4)
	_fps.add_theme_color_override("font_outline_color", UI.INK)
	add_child(_fps)
	show_page("home")


## Godot's ui_accept and ui_cancel only have keys (its d-pad and stick moves
## do have the gamepad), so a pad could move between buttons but not press
## them. Give every gamepad's A and B to them.
static func _map_pad_buttons() -> void:
	for pair: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var e := InputEventJoypadButton.new()
		e.device = -1 # all devices
		e.button_index = pair[1]
		if not InputMap.action_has_event(pair[0], e):
			InputMap.action_add_event(pair[0], e)


## True while a menu covers the game (and takes the keyboard).
func is_open() -> bool:
	return _root != null and _root.visible


func page() -> String:
	return _page


func show_page(name: String) -> void:
	if name == _page:
		return
	for k: String in _pages:
		_pages[k].visible = k == name
	_page = name
	_root.visible = name != ""
	if _keyboard.is_open():
		_keyboard.cancel()
	match name:
		"online":
			_online_name.text = Settings.value("name")
			_online_status.text = ""
		"lobby":
			_lobby_name.text = game.player_name
			_lobby_sig = ""
		"local":
			_local_sig = ""
		"settings":
			_settings.open()
		"howto":
			_howto.open()
	_refresh()
	if is_inside_tree():
		_focus_page.call_deferred()


## Focus the page's first control, or the first usable one when that's hidden
## or disabled (a client's lobby has no Start button).
func _focus_page() -> void:
	var c := _focus_target()
	if c != null:
		c.grab_focus()


func _focus_target() -> Control:
	if _keyboard.is_open():
		return _keyboard.first_focus()
	if not _pages.has(_page):
		return null
	# Without a side, the first thing to do in a lobby is pick one.
	if _page == "local" and game.my_entry().is_empty() or _page == "lobby" and game.my_entry().get("team", 0) < 0:
		var seat := _first_usable((_local_lists if _page == "local" else _team_lists)[0])
		if seat != null:
			return seat
	var f: Control = _first.get(_page)
	if f != null and _usable(f):
		return f
	return _first_usable(_pages[_page])


static func _usable(c: Control) -> bool:
	return c.is_visible_in_tree() and c.focus_mode == Control.FOCUS_ALL \
			and not (c is BaseButton and c.disabled)


static func _first_usable(n: Node) -> Control:
	for child in n.get_children():
		if child is Control and _usable(child):
			return child
		var deeper := _first_usable(child)
		if deeper != null:
			return deeper
	return null


# --- Following the game --------------------------------------------------

func _process(delta: float) -> void:
	_copied_t = maxf(_copied_t - delta, 0.0)
	_fps.visible = Settings.value("show_fps")
	if _fps.visible:
		_fps.text = "%d fps" % Engine.get_frames_per_second()
	if game == null:
		return
	_follow()
	if is_open():
		_refresh()


## Pick the page that fits what the game is doing now.
func _follow() -> void:
	# Settings and how to play go back where they came from, so they count as that page.
	var from_settings := _settings_from if _page == "settings" else (_howto_from if _page == "howto" else "")
	if game.in_match:
		if _page not in ["", "pause"] and from_settings != "pause":
			show_page("")
		_after_room = "local" if game.role == game.Role.OFFLINE else "online"
	elif game.local_lobby:
		if _page not in ["local", "match"]:
			show_page("local")
	elif game.in_lobby:
		if _page not in ["lobby", "match"] and from_settings != "lobby" \
				or _page == "match" and game.role != game.Role.HOST:
			show_page("lobby")
		_after_room = "online"
	elif _page in ["", "pause", "lobby", "match", "local"] or from_settings in ["pause", "lobby"]:
		show_page("online" if game.role != game.Role.OFFLINE else _after_room)


## Before anything sees a gamepad press: a Switch pad's A and B by their
## labels, as in the match.
func _name_button(event: InputEvent) -> void:
	var pad := event as InputEventJoypadButton
	if pad != null:
		pad.button_index = Settings.Pads.button_at(pad.device, pad.button_index) as JoyButton


## In the local lobby only Player 1 works the menus. Any other gamepad gets
## itself a seat instead: true if this came from one.
func _guest_pad(event: InputEvent) -> bool:
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return false
	var device: String = game.pad_device(event.device)
	if not game.is_guest(device):
		return false
	if _page == "local" and (_pad_pressed(event, JOY_BUTTON_A) or _pad_pressed(event, JOY_BUTTON_B)):
		game.pad_in_lobby(device, _pad_pressed(event, JOY_BUTTON_A))
	return true


## Gamepad extras that must come before the controls see the event.
func _input(event: InputEvent) -> void:
	if not is_open() and not _keyboard.is_open():
		return
	if _guest_pad(event):
		get_viewport().set_input_as_handled()
		return
	game.menu_used(event)
	if _keyboard.is_open():
		if _keyboard.handle(event):
			get_viewport().set_input_as_handled()
			return
	elif _pad_pressed(event, JOY_BUTTON_A):
		var field := get_viewport().gui_get_focus_owner() as LineEdit
		if field != null and field.editable:
			_keyboard.open(field, "ROOM CODE" if field == _code else "YOUR NAME")
			get_viewport().set_input_as_handled()
			return
	elif _page in ["settings", "howto"] and (_pad_pressed(event, JOY_BUTTON_LEFT_SHOULDER) or _pad_pressed(event, JOY_BUTTON_RIGHT_SHOULDER)):
		var dir := 1 if _pad_pressed(event, JOY_BUTTON_RIGHT_SHOULDER) else -1
		if _page == "settings":
			_settings.cycle_tab(dir)
		else:
			_howto.cycle_tab(dir)
		get_viewport().set_input_as_handled()
		return
	# Focus went missing (the focused button was hidden, or a click on empty
	# space): the first press puts it back rather than doing nothing.
	var owner := get_viewport().gui_get_focus_owner()
	if owner != null and owner.is_visible_in_tree():
		return
	for a: String in NAV_ACTIONS:
		if event.is_action_pressed(a):
			_focus_page()
			get_viewport().set_input_as_handled()
			return


static func _pad_pressed(event: InputEvent, button: JoyButton) -> bool:
	var pad := event as InputEventJoypadButton
	return pad != null and pad.pressed and pad.button_index == button


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		_escape() # (the on-screen keyboard took Esc already, in _input)
		get_viewport().set_input_as_handled()
	elif _is_start(event) and _page in ["", "pause"]:
		# Gamepad Start opens and closes the in-game menu, like Esc.
		_escape()
		get_viewport().set_input_as_handled()
	elif is_open() and event.is_action_pressed("ui_cancel"):
		# Gamepad B; Esc is handled above.
		if not _undo_seat():
			_escape()
		get_viewport().set_input_as_handled()


## B in a lobby undoes what we've picked, one thing at a time, as it does for
## the other gamepads in a local game: ready, then our seat. Returns whether
## there was anything to undo.
func _undo_seat() -> bool:
	var me: Dictionary = game.my_entry()
	if not _page in ["local", "lobby"] or me.get("team", -1) < 0:
		return false
	if me["ready"]:
		game.set_ready(false)
		return true
	# From our own seat, so that focus stays there once it's open. (Online, that
	# may take the host a moment.)
	var lists := _local_lists if _page == "local" else _team_lists
	lists[me["team"]].get_child(0 if me["role"] == game.OVERLORD else 1 + me["slot"]).grab_focus()
	game.step_back()
	return true


static func _is_start(event: InputEvent) -> bool:
	return _pad_pressed(event, JOY_BUTTON_START)


func _escape() -> void:
	match _page:
		"":
			if game.in_match:
				_open_pause()
		"pause":
			_resume()
		"settings":
			_close_settings()
		"howto":
			_close_howto()
		"local":
			_back_home()
		"online":
			_back_home()
		"match":
			show_page(_match_from())


## The page match settings belong to: the online lobby, or the local one.
func _match_from() -> String:
	return "local" if game.local_lobby else "lobby"


func _back_home() -> void:
	game.close_local()
	if game.role != game.Role.OFFLINE:
		game.leave()
	_after_room = "home"
	show_page("home")


func _refresh() -> void:
	match _page:
		"home":
			var up = game.updater
			var status: String = up.status_text() if up != null else ""
			_version.text = (up.version if up != null else "") + ("   ·   " + status if status != "" else "")
			_refresh_update(up)
		"local":
			_refresh_local()
		"online":
			_refresh_online()
		"lobby":
			_refresh_lobby()
		"match":
			_refresh_match()
		"pause":
			_refresh_pause()
	var host: bool = game.role != game.Role.CLIENT
	for b in _skill_btns:
		var k: int = b.get_meta("skill")
		b.set_pressed_no_signal(k == game.bot_skill)
		b.disabled = not host
		b.tooltip_text = SKILL_BLURBS[k] if host else "The host picks how well the bots play."
	for b in _length_btns:
		var n: int = b.get_meta("maps")
		b.set_pressed_no_signal(n == game.maps_to_win)
		b.disabled = not host
		b.tooltip_text = LENGTH_BLURBS[n] if host else "The host picks the match length."
	var on: bool = Settings.value("extra_players")
	_lobby_p2.set_pressed_no_signal(on)
	_lobby_p2.text = "More players: On" if on else "More players: Off"
	_lobby_p2.tooltip_text = ("Gamepads join with %s, a second keyboard with %s. Click to turn off." % [_pad_join(), _p2_key()]) if on \
			else "Only you play at this machine; every keyboard and gamepad controls you. Click to let friends here join, up to 8 players in a 4v4."
	var show_toast: bool = game.notice_t > 0.0 and game.notice != ""
	_toast.visible = show_toast
	if show_toast:
		_toast_text.text = game.notice
		_toast.modulate.a = minf(1.0, game.notice_t)
		_toast.reset_size()
		_toast.position.x = (get_viewport().get_visible_rect().size.x - _toast.size.x) * 0.5


# --- Pages ---------------------------------------------------------------

func _add_page(name: String, width: float, framed := true) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.visible = false
	_root.add_child(center)
	var box := UI.column(14)
	if framed:
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(width, 0)
		center.add_child(panel)
		panel.add_child(box)
	else:
		box.custom_minimum_size = Vector2(width, 0)
		center.add_child(box)
	_pages[name] = center
	return box


func _build_home() -> void:
	var box := _add_page("home", 560, false)
	box.add_child(UI.title("SAUCER SHOWDOWN", 76))
	var sub := UI.label("Two alien fleets. One farm. Three ways to win.", 20, UI.DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	box.add_child(UI.spacer(18))
	var buttons := UI.column(12)
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(buttons)
	var online := UI.big_button("Play online", func() -> void: show_page("online"))
	buttons.add_child(online)
	buttons.add_child(UI.big_button("Play local", func() -> void:
		var err: String = game.open_local()
		if err != "":
			game._say(err)
		show_page("local")))
	buttons.add_child(UI.big_button("How to play", func() -> void: _open_howto("home")))
	buttons.add_child(UI.big_button("Settings", func() -> void: _open_settings("home")))
	buttons.add_child(UI.big_button("Quit", func() -> void: get_tree().quit()))
	# Checks for, installs, or retries a failed update: press it again to go on.
	_update_btn = UI.button("", func() -> void:
		if game.updater != null:
			game.updater.install())
	_update_btn.custom_minimum_size = Vector2(320, 40)
	_update_btn.visible = false
	buttons.add_child(_update_btn)
	# No panel behind these, so give them a solid fill over the busy arena.
	for b: Button in buttons.get_children():
		for state in ["normal", "hover", "disabled"]:
			var sb: StyleBoxFlat = _root.theme.get_stylebox(state, "Button").duplicate()
			sb.bg_color = UI.PANEL_BG.lerp(Color.WHITE, 0.12 if state == "hover" else 0.04)
			sb.border_color = Color(1, 1, 1, 0.2)
			sb.set_border_width_all(2)
			b.add_theme_stylebox_override(state, sb)
	_first["home"] = online
	box.add_child(UI.spacer(18))
	_version = UI.label("", 14, Color(1, 1, 1, 0.5))
	_version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_version)


func _refresh_update(up) -> void:
	var on: bool = up != null and up.enabled()
	_update_btn.visible = on
	if not on:
		return
	var S = up.State
	match up.state:
		S.CHECKING:
			_update_btn.text = "Checking for updates…"
		S.AVAILABLE:
			_update_btn.text = "Install update %s" % up.latest
		S.DOWNLOADING:
			_update_btn.text = "Downloading… %d%%" % roundi(up.progress() * 100.0)
		S.INSTALLING:
			_update_btn.text = "Installing…"
		S.FAILED:
			_update_btn.text = "Retry the update"
		_:
			_update_btn.text = "Check for updates"
	_update_btn.disabled = up.state in [S.CHECKING, S.DOWNLOADING, S.INSTALLING]


## Easy / Normal / Hard toggles for how well the bots play.
func _skill_row() -> HBoxContainer:
	var r := UI.row(8)
	for k in Bot.SKILL_NAMES.size():
		var b := UI.button(Bot.SKILL_NAMES[k])
		b.toggle_mode = true
		b.set_meta("skill", k)
		b.pressed.connect(func() -> void:
			var err: String = game.set_bot_skill(k)
			if err != "":
				game._say(err))
		r.add_child(b)
		_skill_btns.append(b)
	return r


func _length_row() -> HBoxContainer:
	var r := UI.row(8)
	for n: int in LENGTH_BLURBS:
		var b := UI.button(LENGTH_NAMES[n])
		b.toggle_mode = true
		b.set_meta("maps", n)
		b.pressed.connect(func() -> void:
			var err: String = game.set_maps_to_win(n)
			if err != "":
				game._say(err))
		r.add_child(b)
		_length_btns.append(b)
	return r


## The local lobby: everyone's seats, with the code phones join by beside them.
## Player 1 works this page; the rest pick seats on their own devices.
func _build_local() -> void:
	var box := _add_page("local", 1180)
	var top := UI.row(24)
	box.add_child(top)
	var title := UI.title("PLAY LOCAL")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top.add_child(title)
	_local_summary = UI.title("", 22, Color.WHITE)
	_local_summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(_local_summary)
	_local_match_btn = UI.button("Match settings", func() -> void: show_page("match"))
	top.add_child(_local_match_btn)

	var middle := UI.row(20)
	box.add_child(middle)
	var side := UI.column(0)
	side.custom_minimum_size = Vector2(212, 330)
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	middle.add_child(side)
	var off := UI.column(10)
	_phones_off = off
	side.add_child(off)
	_phones_btn = UI.button("Let phones join", _let_phones.bind(true))
	_phones_btn.custom_minimum_size.y = 54
	off.add_child(_phones_btn)
	var why := UI.label("Friends scan a code and play with their phone as the controller.", 15, UI.DIM, true)
	why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	off.add_child(why)
	var on := UI.column(5)
	_phones_on = on
	side.add_child(on)
	_qr = TextureRect.new()
	_qr.custom_minimum_size = Vector2(212, 212)
	_qr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_qr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_qr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	on.add_child(_qr)
	for l: Array in [["Scan to join, or open", 14, UI.DIM], ["", 19, UI.GOLD]]:
		var label := UI.label(l[0], l[1], l[2])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		on.add_child(label)
		_phone_url = label
	_phone_net_btn = UI.button("", func() -> void: game.phones.next_address())
	_phones_stop = UI.button("Stop phones joining", _let_phones.bind(false))
	for b: Button in [_phone_net_btn, _phones_stop]:
		b.add_theme_font_size_override("font_size", 14)
		on.add_child(b)
	var teams := UI.row(12)
	teams.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(teams)
	_add_team(teams, 0, _local_heads, _local_lists)
	_local_neutral = _add_neutral(teams, 172)
	_add_team(teams, 1, _local_heads, _local_lists)

	_local_note = UI.label("", 15, UI.GOLD, true)
	_local_note.custom_minimum_size.y = 42 # two lines, so the page doesn't jump
	box.add_child(_local_note)

	var bottom := UI.row()
	box.add_child(bottom)
	_local_back = UI.button("Back", _back_home)
	bottom.add_child(_local_back)
	_local_ready = UI.label("", 16, UI.DIM)
	_local_ready.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_local_ready.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_local_ready.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(_local_ready)
	_local_start = UI.big_button("Start match", func() -> void:
		var err: String = game.start_local_match()
		if err != "":
			game._say(err))
	_local_start.custom_minimum_size = Vector2(240, 54)
	bottom.add_child(_local_start)
	_first["local"] = _local_start


## Let phones into local games or stop them, now and next time.
func _let_phones(on: bool) -> void:
	var err := ""
	if on:
		err = game.open_phones()
	else:
		game.close_phones()
	if err != "":
		game._say(err)
		return
	Settings.set_value("phones", on)
	_refresh_local()
	(_phones_stop if on else _phones_btn).grab_focus()


func _refresh_local() -> void:
	if not game.local_lobby:
		return
	var p = game.phones
	_phones_off.visible = p == null
	_phones_on.visible = p != null
	if p != null:
		if _qr_for != p.url():
			_qr_for = p.url()
			_qr.texture = Qr.texture(_qr_for)
			_phone_url.text = p.host()
		_phone_net_btn.visible = p.address_count() > 1
		_phone_net_btn.text = "Won't load? Try address %d of %d" % [(p.address + 1) % p.address_count() + 1, p.address_count()]
	_local_summary.text = "%s  ·  %s bots  ·  %s" % [game.size_name(game.greys_per_team),
			Bot.SKILL_NAMES[game.bot_skill], LENGTH_NAMES[game.maps_to_win]]
	_local_note.text = _join_note()

	var others := 0
	var ready := 0
	var here := []
	for e: Dictionary in game.lobby:
		here.append([game.here(e["id"]), game.device_label(e["id"])])
		if e["id"] != game.LOCAL and game.device_name(e["id"]) != "keyboard": # (which has no key to say so)
			others += 1
			ready += int(e["ready"])
	var undecided: PackedStringArray = game.undecided()
	if game.lobby.is_empty():
		_local_ready.text = "Pick a side first"
	elif not undecided.is_empty():
		_local_ready.text = "%s still to pick a side" % _names(undecided)
	else:
		_local_ready.text = "" if others == 0 else "%d / %d ready" % [ready, others]

	var points := {}
	for e: Dictionary in game.lobby:
		points[e["id"]] = [game.point_of(e["id"]), game.answer_keys(e["id"])]
	var sig := "%s|%s|%d|%s" % [str(game.lobby), str(here), game.greys_per_team, points]
	if sig == _local_sig:
		return
	_local_sig = sig
	# Players come and go while Player 1 is on a seat button, and rebuilding
	# frees it: put focus back on the same row, or failing that, nearby.
	var at := Vector2i(-1, -1)
	var owner := get_viewport().gui_get_focus_owner()
	for team in 2:
		for row in _local_lists[team].get_children():
			if owner != null and (owner == row or row.is_ancestor_of(owner)):
				at = Vector2i(team, row.get_index())
	for team in 2:
		var per_team: int = 1 + game.greys_per_team
		_local_heads[team].text = "%d / %d" % [game.team_count(team), per_team]
		var list := _local_lists[team]
		for child in list.get_children():
			list.remove_child(child)
			child.queue_free()
		for at_seat: Array in game.seats_of(team):
			var by := _pointers(at_seat)
			list.add_child(_open_seat(at_seat, by) if at_seat[2] == 0 else _local_seat(at_seat))
	var neutral := []
	if game.my_entry().is_empty(): # (Player 1 is only in the lobby with a side)
		neutral.append([game.LOCAL, "Player 1", "you", true])
	for e: Dictionary in game.lobby:
		if e["team"] < 0:
			neutral.append([e["id"], e["name"], game.device_label(e["id"]) if game.here(e["id"]) else "reconnecting…", false])
	_fill_neutral(_local_neutral, neutral)
	_link_local()
	if at.x >= 0:
		_nearest_seat(_local_lists, at, _local_match_btn).grab_focus()


## The button closest to row `at.y` of team `at.x`, else one of the other
## team's, else `other`. Never Start match: a press meant for a seat mustn't
## start it.
static func _nearest_seat(lists: Array[Container], at: Vector2i, other: Control) -> Control:
	for team: int in [at.x, 1 - at.x]:
		var seats := lists[team].get_children().filter(func(seat: Control) -> bool: return seat is Button)
		if not seats.is_empty():
			seats.sort_custom(func(a: Node, b: Node) -> bool: return absi(a.get_index() - at.y) < absi(b.get_index() - at.y))
			return seats[0]
	return other


## How the others join and, once some have, how they pick seats.
func _join_note() -> String:
	var halves := PackedStringArray()
	for d: String in ["kb1", "kb2"]:
		if game.is_guest(d):
			halves.append(d)
	var pads := false
	var keys := false
	for e: Dictionary in game.lobby:
		if e["id"] >= game.DEVICE_ID:
			var kb: bool = e["id"] - game.DEVICE_ID == 1 or halves.size() == 2 and e["id"] - game.DEVICE_ID == game.guest_place("kb1")
			keys = keys or kb
			pads = pads or not kb
	var pad: String = Settings.Pads.all_names(JOY_BUTTON_A)
	var key := func(d: String, action: String) -> String: return Settings.key_names(d, [Settings.keys(d, action)[0]])
	var parts := PackedStringArray()
	parts.append("Gamepads: move the stick to an open spot. %s joins it, and then says you're ready. %s steps back, and then leaves." % [pad, Settings.Pads.all_names(JOY_BUTTON_B)] if pads \
			else "Press %s on another gamepad to join." % pad)
	for d in halves:
		var which := "Second keyboard player" if halves.size() == 1 else ("Keyboard, left side" if d == "kb1" else "Right side")
		parts.append(("%s: %s tries the next spot, %s steps back." if keys else "%s: %s to join, %s to leave.") % [
				which, key.call(d, "action"), key.call(d, "beam")])
	if game.my_entry().is_empty():
		parts.insert(0, "Pick an open spot to join that side.")
	return "  ".join(parts)


## The players whose markers are on seat `at` (see main.gd's seats_of()).
func _pointers(at: Array) -> Array:
	return game.lobby.filter(func(e: Dictionary) -> bool: return game.point_of(e["id"]) == at)


## The markers on an open seat, and how the first of them takes it.
func _add_pointers(lines: Array, by: Array) -> void:
	for e: Dictionary in by:
		var l := UI.label("P%d" % e["num"], 13, UI.INK)
		var sb := StyleBoxFlat.new()
		sb.bg_color = UI.GOLD
		sb.set_corner_radius_all(5)
		sb.content_margin_left = 5
		sb.content_margin_right = 5
		l.add_theme_stylebox_override("normal", sb)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lines[0].add_child(l)
	_add_key(lines[1], game.answer_keys(by[0]["id"])[0], "join")


## A button's name in a chip, and what it does.
func _add_key(h: HBoxContainer, key: String, does: String) -> void:
	var l := UI.label(key, 13, UI.INK)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.WHITE
	sb.set_corner_radius_all(9)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	l.add_theme_stylebox_override("normal", sb)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	h.add_child(UI.label(does, 14))


## A seat in the lineup: whoever's in it standing over their name and two lines
## of small print, `lines`, which the caller fills in. It's a button if there's
## something to press, else a panel. `at` is as in main.gd's seats_of().
func _seat(at: Array, e: Dictionary, is_button: bool, gold: bool, mine := false) -> Control:
	var team: int = at[0]
	var c: Color = Cfg.TEAM_COLORS[team]
	var r: Control = Button.new() if is_button else PanelContainer.new()
	r.set_meta("seat", at)
	for state: String in (["normal", "hover", "pressed"] if is_button else ["panel"]):
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(c, (0.22 if mine else 0.0) + (0.14 if state in ["hover", "pressed"] else 0.0))
		sb.set_corner_radius_all(10)
		if mine or gold:
			sb.border_color = UI.GOLD if mine else Color(UI.GOLD, 0.6)
			sb.set_border_width_all(2)
		r.add_theme_stylebox_override(state, sb)
	var col := UI.column(0)
	r.add_child(col)
	if is_button:
		col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_child(Lineup.Figure.new(team, -1 if at[1] == game.OVERLORD else at[3], e.get("ready", false), e.is_empty()))
	var words := UI.column(0)
	words.custom_minimum_size.y = Lineup.TEXT_H
	col.add_child(words)
	var n := UI.label(e.get("name", "Open"), 18, UI.GOLD if mine else (Color(1, 1, 1, 0.55) if e.is_empty() else Color.WHITE))
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(n)
	for i in 2:
		var line := UI.row(6)
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		words.add_child(line)
	r.set_meta("lines", [words.get_child(1), words.get_child(2)])
	return r


## A word on one of a seat's lines, cut short if there isn't room.
func _say_on(line: HBoxContainer, text: String, color: Color, size := 14) -> void:
	var l := UI.label(text, size, color)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(l)


## A player's seat in a local game. Player 1's steps them back.
func _local_seat(at: Array) -> Control:
	var e: Dictionary = game._entry(at[2])
	var mine: bool = at[2] == game.LOCAL
	var r := _seat(at, e, mine, false, mine)
	var lines: Array = r.get_meta("lines")
	_say_on(lines[0], _short(game.device_label(at[2]), 15) if game.here(at[2]) else "reconnecting…", UI.DIM)
	if mine:
		_add_step_back(r, lines[1])
	elif e["ready"]:
		_say_on(lines[1], "READY", READY_GREEN)
	_ignore_mouse(r.get_child(0))
	return r


## Make our own seat `r` the way back to neutral ground.
func _add_step_back(r: Button, line: HBoxContainer) -> void:
	_say_on(line, "Step back ›", Color(Cfg.TEAM_COLORS[r.get_meta("seat")[0]]).lightened(0.45))
	r.tooltip_text = "Back to neutral ground. Your spot is then open to anyone."
	r.pressed.connect(func() -> void: game.step_back())


## Let clicks through to the seat's button.
static func _ignore_mouse(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in c.get_children():
		_ignore_mouse(child)


## A name cut to leave room beside it.
static func _short(name: String, most := 10) -> String:
	return name if name.length() <= most else name.left(most - 1).strip_edges() + "…"


func _link_local() -> void:
	var first := _link_seats(_local_lists, _local_match_btn, [_local_back, _local_start])
	if first != null:
		for b: Button in [_phones_btn, _phone_net_btn, _phones_stop]:
			b.focus_neighbor_right = b.get_path_to(first)


func _build_online() -> void:
	var box := _add_page("online", 560)
	box.add_child(UI.title("PLAY ONLINE"))
	var name_row := UI.row()
	box.add_child(name_row)
	name_row.add_child(UI.label("Your name", 17, UI.DIM))
	_online_name = UI.name_field()
	_online_name.text_changed.connect(func(t: String) -> void: game.set_player_name(t))
	name_row.add_child(_online_name)
	box.add_child(UI.spacer(2))
	_host_btn = UI.big_button("Host a game", _on_host)
	_host_btn.size_flags_horizontal = Control.SIZE_FILL
	box.add_child(_host_btn)
	box.add_child(UI.label("…or join a friend's game with their room code", 15, UI.DIM))
	var join_row := UI.row()
	box.add_child(join_row)
	_code = LineEdit.new()
	_code.placeholder_text = "Room code, e.g. KX4PZ"
	_code.max_length = 64
	_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code.text_submitted.connect(func(_t: String) -> void: _on_join())
	join_row.add_child(_code)
	_join_btn = UI.button("Join", _on_join)
	join_row.add_child(_join_btn)
	_online_status = UI.label("", 15, UI.GOLD, true)
	box.add_child(_online_status)
	var back := UI.button("Back", _back_home)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(back)
	_first["online"] = _host_btn


func _refresh_online() -> void:
	var busy: bool = game.role != game.Role.OFFLINE
	_host_btn.disabled = busy
	_join_btn.disabled = busy
	_code.editable = not busy
	if busy:
		_online_status.text = game.net_status
	elif game.notice_t > 0.0:
		_online_status.text = game.notice


func _on_host() -> void:
	game.set_player_name(_online_name.text)
	var err: String = game.host()
	_online_status.text = err if err != "" else game.net_status


func _on_join() -> void:
	game.set_player_name(_online_name.text)
	var err: String = game.join(_code.text)
	_online_status.text = err if err != "" else game.net_status


func _build_lobby() -> void:
	var box := _add_page("lobby", 1180)
	var top := UI.row(24)
	box.add_child(top)
	var code_box := UI.column(0)
	code_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(code_box)
	code_box.add_child(UI.label("ROOM CODE", 14, UI.DIM))
	_room_code = UI.title("", 52, Color.WHITE)
	_room_code.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_room_code.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN # only the code itself is clickable
	# Clicking the code copies it.
	_room_code.mouse_filter = Control.MOUSE_FILTER_STOP
	_room_code.gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			_copy_room_code())
	var code_row := UI.row(24)
	code_box.add_child(code_row)
	code_row.add_child(_room_code)
	_invite_btn = UI.button("Invite friends", func() -> void: game.steam.invite())
	_invite_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_invite_btn.visible = false
	code_row.add_child(_invite_btn)
	_room_hint = UI.label("", 15, UI.DIM)
	code_box.add_child(_room_hint)
	var match_box := UI.column(6)
	match_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(match_box)
	var match_head := UI.label("MATCH", 14, UI.DIM)
	match_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	match_box.add_child(match_head)
	_match_summary = UI.title("", 30, Color.WHITE)
	_match_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	match_box.add_child(_match_summary)
	_match_btn = UI.button("Match settings", func() -> void: show_page("match"))
	_match_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	match_box.add_child(_match_btn)

	var teams := UI.row(12)
	box.add_child(teams)
	_add_team(teams, 0, _team_heads, _team_lists)
	_lobby_neutral = _add_neutral(teams, 204)
	_add_team(teams, 1, _team_heads, _team_lists)

	var name_row := UI.row()
	box.add_child(name_row)
	name_row.add_child(UI.label("Your name", 17, UI.DIM))
	_lobby_name = UI.name_field()
	_lobby_name.size_flags_horizontal = Control.SIZE_FILL
	_lobby_name.text_submitted.connect(func(t: String) -> void:
		game.set_player_name(t)
		_lobby_name.release_focus())
	_lobby_name.focus_exited.connect(func() -> void: game.set_player_name(_lobby_name.text))
	name_row.add_child(_lobby_name)
	_room_note = UI.label("", 15, UI.GOLD, true)
	_room_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_room_note.custom_minimum_size.y = 42 # two lines, so the page doesn't jump
	name_row.add_child(_room_note)
	_count = UI.label("", 17, Color.WHITE)
	name_row.add_child(_count)

	var bottom := UI.row()
	box.add_child(bottom)
	var leave := UI.button("Leave room", func() -> void:
		_after_room = "online"
		game.leave())
	bottom.add_child(leave)
	bottom.add_child(UI.button("Settings", func() -> void: _open_settings("lobby")))
	_lobby_p2 = _p2_toggle()
	bottom.add_child(_lobby_p2)
	var gap2 := Control.new()
	gap2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(gap2)
	_waiting = UI.label("", 16, UI.DIM)
	_waiting.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(_waiting)
	_ready_btn = UI.big_button("Ready", func() -> void:
		game.set_ready(not game.my_entry().get("ready", false)))
	_ready_btn.custom_minimum_size = Vector2(240, 54)
	bottom.add_child(_ready_btn)
	_first["lobby"] = _ready_btn


## A team's panel for a lobby: its name, how many are on it, and a list of
## seats. The count's label and the list go on the end of `heads` and `lists`.
func _add_team(teams: HBoxContainer, team: int, heads: Array[Label], lists: Array[Container]) -> void:
	var c: Color = Cfg.TEAM_COLORS[team]
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(c, 0.08)
	sb.border_color = Color(c, 0.8)
	sb.set_border_width_all(2)
	sb.border_width_top = 5
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(16)
	sb.content_margin_top = 10
	panel.add_theme_stylebox_override("panel", sb)
	teams.add_child(panel)
	var col := UI.column(0)
	panel.add_child(col)
	var head := UI.row()
	col.add_child(head)
	var tname := UI.title(Cfg.TEAM_NAMES[team], 26, c.lightened(0.2))
	tname.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tname)
	var count := UI.label("", 16, UI.DIM)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(count)
	heads.append(count)
	var list := Lineup.new()
	list.team = team
	col.add_child(list)
	lists.append(list)


## The ground between the teams, where players stand until they pick a side.
## Returns the list for _fill_neutral().
func _add_neutral(teams: HBoxContainer, width: float) -> VBoxContainer:
	var c: Color = UI.Art.NEUTRAL
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(c, 0.05)
	sb.border_color = Color(c, 0.45)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	teams.add_child(panel)
	var col := UI.column(0)
	panel.add_child(col)
	col.add_child(UI.title("Neutral ground", 19, c))
	var hint := UI.label("‹ pick a side ›", 14, UI.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint)
	col.add_child(UI.spacer(8))
	var list := UI.column(4)
	col.add_child(list)
	return list


## List `who` on neutral ground: [player id, name, small print, whether it's us].
func _fill_neutral(list: VBoxContainer, who: Array) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var tex: Texture2D = UI.Art.sheet("neutral")
	for p: Array in who:
		var row := PanelContainer.new()
		row.custom_minimum_size.y = 36
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(UI.Art.NEUTRAL, 0.16 if p[3] else 0.07)
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		if p[3]:
			sb.border_color = UI.GOLD
			sb.set_border_width_all(2)
		row.add_theme_stylebox_override("panel", sb)
		var h := UI.row(6)
		row.add_child(h)
		# The head of one of the three Greys, in nobody's colours.
		var look := absi(p[0]) % 3
		var head := AtlasTexture.new()
		head.atlas = tex
		var cell: Rect2 = UI.Art.cell(tex, "neutral", look)
		head.region = Rect2(cell.position + cell.size * Vector2(0.16, [0.12, 0.17, 0.02][look]), cell.size * Vector2(0.68, 0.56))
		var pic := TextureRect.new()
		pic.texture = head
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(30, 30)
		h.add_child(pic)
		var words := UI.column(-4)
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(words)
		for l: Array in [[p[1], 16, UI.GOLD if p[3] else Color.WHITE], [p[2], 12, UI.DIM]]:
			if l[0] != "":
				var label := UI.label(l[0], l[1], l[2])
				label.clip_text = true
				label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				words.add_child(label)
		list.add_child(row)


func _copy_room_code() -> void:
	if game.room_code == "":
		return
	DisplayServer.clipboard_set(game.room_code)
	_copied_t = 1.5


## "Ann", "Ann and Bo", "Ann, Bo and 2 more".
static func _names(list: PackedStringArray) -> String:
	if list.size() == 1:
		return list[0]
	if list.size() == 2:
		return "%s and %s" % [list[0], list[1]]
	return "%s, %s and %d more" % [list[0], list[1], list.size() - 2]


## The host's match settings, off the lobby: team size, bots and match length.
func _build_match() -> void:
	var box := _add_page("match", 600)
	box.add_child(UI.title("MATCH SETTINGS"))
	box.add_child(UI.label("Team size", 15, UI.DIM))
	var sizes := UI.row()
	box.add_child(sizes)
	for greys: int in [1, 2, 3]:
		var b := UI.button("%dv%d" % [greys + 1, greys + 1])
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			var err: String = game.set_team_size(greys)
			if err != "":
				game._say(err))
		sizes.add_child(b)
		_size_btns.append(b)
	box.add_child(UI.label("Bot difficulty", 15, UI.DIM))
	var skills := _skill_row()
	for b in skills.get_children():
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(skills)
	_match_skill_blurb = UI.label("", 15, UI.DIM, true)
	box.add_child(_match_skill_blurb)
	box.add_child(UI.label("Match length", 15, UI.DIM))
	var lengths := _length_row()
	for b in lengths.get_children():
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(lengths)
	_match_length_blurb = UI.label("", 15, UI.DIM, true)
	box.add_child(_match_length_blurb)
	box.add_child(UI.label("A change asks everyone to ready up again.", 15, UI.GOLD, true))
	var done := UI.big_button("Done", func() -> void: show_page(_match_from()))
	done.size_flags_horizontal = Control.SIZE_FILL
	box.add_child(done)
	_first["match"] = done


func _refresh_match() -> void:
	for i in _size_btns.size():
		var greys: int = game.TEAM_SIZES[i]
		_size_btns[i].set_pressed_no_signal(greys == game.greys_per_team)
		var fits: bool = greys == game.greys_per_team or game.lobby.size() <= 2 * (1 + greys)
		_size_btns[i].disabled = not fits
		_size_btns[i].tooltip_text = "" if fits else "%d players won't fit in a %s." % [game.lobby.size(), game.size_name(greys)]
	_match_skill_blurb.text = SKILL_BLURBS[game.bot_skill]
	_match_length_blurb.text = LENGTH_BLURBS[game.maps_to_win]


func _refresh_lobby() -> void:
	var host: bool = game.role == game.Role.HOST
	var me: int = game.my_id()
	var per_team: int = 1 + game.greys_per_team
	var full: bool = game.lobby.size() >= game.room_size()

	var has_code: bool = game.room_code != ""
	_room_code.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if has_code else Control.CURSOR_ARROW
	_room_code.tooltip_text = "Click to copy" if has_code else ""
	_invite_btn.visible = game.steam.can_invite()
	_invite_btn.disabled = full
	if has_code:
		_room_code.text = "  ".join(game.room_code.split(""))
		_room_hint.text = "Copied! Send it to your friends." if _copied_t > 0.0 \
			else ("Invite Steam friends, or send anyone the code. Click it to copy." if _invite_btn.visible \
			else "Friends pick Play online and type this code in. Click it to copy.")
	elif game.via_relay():
		_room_code.text = "· · · · ·"
		_room_hint.text = "Opening a room on the relay server…"
	else:
		_room_code.text = "DIRECT"
		_room_hint.text = game.net_status

	_match_summary.text = "%s  ·  %s bots  ·  %s" % [game.size_name(game.greys_per_team),
			Bot.SKILL_NAMES[game.bot_skill], LENGTH_NAMES[game.maps_to_win]]
	_match_btn.visible = host

	for team in 2:
		_team_heads[team].text = "%d / %d" % [game.team_count(team), per_team]

	_count.text = "%d / %d players" % [game.lobby.size(), game.room_size()]
	_count.add_theme_color_override("font_color", UI.GOLD if full else Color.WHITE)
	var seated: bool = game.my_entry().get("team", -1) >= 0
	if full:
		_room_note.text = "The room is full.%s" % (" A bigger team size makes more room." if host and game.greys_per_team < 3 else "")
	elif seated:
		_room_note.text = "Want someone's spot? They step back to neutral ground, and it's open to anyone."
	else:
		_room_note.text = "Pick any open spot to join that side. %s bots play whatever is left." % Bot.SKILL_NAMES[game.bot_skill]
	var ready: bool = game.my_entry().get("ready", false)
	_ready_btn.text = "Cancel ready" if ready else "Ready"
	_ready_btn.disabled = not seated
	_ready_btn.tooltip_text = "Take it back: the match waits for you" if ready \
			else "The match starts when everyone is ready"
	var waiting_for := PackedStringArray()
	for e: Dictionary in game.lobby:
		if not e.get("ready", false) and e["id"] != me:
			waiting_for.append(e["name"])
	if ready:
		_waiting.text = "Waiting for %s…" % _names(waiting_for) if not waiting_for.is_empty() else "Starting…"
	elif not seated:
		_waiting.text = "Pick a side first"
	elif game.lobby.size() == 1:
		_waiting.text = "Ready starts the match"
	elif waiting_for.is_empty():
		_waiting.text = "Everyone else is ready"
	else:
		_waiting.text = "%d / %d ready" % [game.lobby.size() - waiting_for.size() - 1, game.lobby.size()]
	if not host:
		var ping: int = game.ping_ms
		if ping >= 0:
			_waiting.text += "   ·   ping %d ms" % ping

	var sig := "%s|%d|%d" % [str(game.lobby), game.greys_per_team, me]
	if sig == _lobby_sig:
		return
	_lobby_sig = sig
	# Rebuilding frees the seat button that had focus, so put focus back on it,
	# or the nearest one that's open. Only our own pick moves it on to Ready:
	# what anyone else does mustn't.
	var mine: Dictionary = game.my_entry()
	var my_seat := [mine["team"], mine["role"], mine["slot"]] if seated else []
	var picked := seated and my_seat != _lobby_seat
	_lobby_seat = my_seat
	var had := Vector2i(-1, -1)
	var owner := get_viewport().gui_get_focus_owner()
	for team in 2:
		for row in _team_lists[team].get_children():
			if owner != null and (owner == row or row.is_ancestor_of(owner)):
				had = Vector2i(team, row.get_index())
	# Each team's seats: its Overlord, then its Greys.
	for team in 2:
		var list := _team_lists[team]
		for child in list.get_children():
			list.remove_child(child)
			child.queue_free()
		for at: Array in game.seats_of(team):
			list.add_child(_open_seat(at) if at[2] == 0 else _online_seat(at))
	_fill_neutral(_lobby_neutral, game.lobby.filter(func(e: Dictionary) -> bool: return e["team"] < 0).map(func(e: Dictionary) -> Array:
		var tags := PackedStringArray(["you"] if e["id"] == me else [])
		if e["id"] == game.LOCAL:
			tags.append("host")
		return [e["id"], e["name"], " · ".join(tags), e["id"] == me]))
	_link_seats(_team_lists, _match_btn if host else null, [_lobby_name, _ready_btn if seated else _lobby_p2])
	_lobby_p2.focus_neighbor_right = _lobby_p2.get_path_to(_ready_btn) if seated else NodePath()
	if had.x >= 0 and picked and not ready:
		_ready_btn.grab_focus.call_deferred() # just picked a side
	elif had.x >= 0:
		_nearest_seat(_team_lists, had, _lobby_name).grab_focus.call_deferred()


## Seats nobody can press take no focus, and then Godot's guess at what's next to
## what goes astray. So link them up as they stand: the saucers side by side,
## with each team's Greys below and all the Greys in a row. `over` is what's
## above them and `under` what's below each team. Returns the first seat.
func _link_seats(lists: Array[Container], over: Control, under: Array) -> Button:
	var rows := [[], []] # saucers and Greys, left to right
	for team in 2:
		var seats := lists[team].get_children()
		for i in seats.size():
			var row: Array = rows[0 if i == 0 else 1]
			if seats[i] is Button:
				row.insert(row.size() if team == 0 or i < 2 else row.size() - _count_team(row, 1), [seats[i], team])
	for r in 2:
		for i in rows[r].size():
			var b: Button = rows[r][i][0]
			var team: int = rows[r][i][1]
			var up: Control = over if r == 0 else _beside(rows[0], team, over)
			if up != null:
				b.focus_neighbor_top = b.get_path_to(up)
			b.focus_neighbor_bottom = b.get_path_to(under[team] if r == 1 else _beside(rows[1], team, under[team]))
			if i > 0:
				b.focus_neighbor_left = b.get_path_to(rows[r][i - 1][0])
			if i + 1 < rows[r].size():
				b.focus_neighbor_right = b.get_path_to(rows[r][i + 1][0])
	var all: Array = rows[0] + rows[1]
	if over != null:
		over.focus_neighbor_bottom = NodePath() if all.is_empty() else over.get_path_to(_beside(rows[0], 1, _beside(rows[1], 1, all[0][0])))
	for team in 2:
		under[team].focus_neighbor_top = NodePath() if all.is_empty() \
				else under[team].get_path_to(_beside(rows[1], team, _beside(rows[0], team, all.back()[0])))
	return null if all.is_empty() else all[0][0]


static func _count_team(row: Array, team: int) -> int:
	return row.filter(func(o: Array) -> bool: return o[1] == team).size()


## The middle one of `team`'s buttons in a row for _link_seats(), or `other`.
static func _beside(row: Array, team: int, other: Control) -> Control:
	var own := row.filter(func(o: Array) -> bool: return o[1] == team)
	return other if own.is_empty() else own[own.size() / 2][0]


## A button that lets (or stops) more players at this machine joining.
## Off, every keyboard and gamepad here drives the one player.
func _p2_toggle() -> Button:
	var b := UI.button("")
	b.toggle_mode = true
	b.custom_minimum_size.x = 190
	b.toggled.connect(func(on: bool) -> void: Settings.set_value("extra_players", on))
	return b


func _p2_key() -> String:
	return OS.get_keycode_string(Settings.keys("kb2", "join")[0])


## A gamepad joins with its jump button.
func _pad_join() -> String:
	return Settings.Pads.all_names(Settings.keys("pad", "jump")[0])


## A player's seat online. Our own steps us back.
func _online_seat(at: Array) -> Control:
	var e: Dictionary = game.lobby.filter(func(o: Dictionary) -> bool: return o["id"] == at[2])[0]
	var mine: bool = at[2] == game.my_id()
	var r := _seat(at, e, mine, false, mine)
	var lines: Array = r.get_meta("lines")
	if at[2] == game.LOCAL:
		_say_on(lines[0], "HOST", UI.GOLD)
	if e["ready"]:
		_say_on(lines[0], "READY", READY_GREEN)
	elif at[2] != game.LOCAL:
		_say_on(lines[0], "not ready", UI.DIM)
	if mine:
		_add_step_back(r, lines[1])
	_ignore_mouse(r.get_child(0))
	return r


## An open seat: a bot plays it unless someone takes it with this button.
## In a local game, `by` are the players whose markers are on it.
func _open_seat(at: Array, by := []) -> Button:
	var b: Button = _seat(at, {}, true, not by.is_empty())
	b.tooltip_text = "Play %s for %s. A bot does otherwise." % ["the Overlord" if at[1] == game.OVERLORD else "this Grey", Cfg.TEAM_NAMES[at[0]]]
	var lines: Array = b.get_meta("lines")
	if by.is_empty():
		_say_on(lines[0], "a bot plays", UI.DIM)
		_say_on(lines[1], "Join ›", Color(Cfg.TEAM_COLORS[at[0]]).lightened(0.45))
	else:
		_add_pointers(lines, by)
	_ignore_mouse(b.get_child(0))
	b.pressed.connect(func() -> void:
		var err: String = game.pick_seat(at[0], at[1], at[3])
		if err != "":
			game._say(err)
		elif game.local_lobby:
			_local_start.grab_focus())
	return b


func _build_pause() -> void:
	var box := _add_page("pause", 420)
	box.add_child(UI.title("MENU"))
	_pause_note = UI.label("", 15, UI.DIM, true)
	_pause_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_pause_note)
	var add := func(key: String, text: String, f: Callable) -> void:
		var b := UI.big_button(text, f)
		b.size_flags_horizontal = Control.SIZE_FILL
		box.add_child(b)
		_pause_btns[key] = b
	add.call("resume", "Resume", _resume)
	add.call("restart", "Restart match", func() -> void:
		var err: String = game.start_local_match()
		if err != "":
			game._say(err)
		else:
			show_page(""))
	add.call("help", "", func() -> void:
		game.show_help = not game.show_help
		_resume())
	add.call("howto", "How to play", func() -> void: _open_howto("pause"))
	add.call("settings", "Settings", func() -> void: _open_settings("pause"))
	add.call("lobby", "End match · back to lobby", func() -> void: game.end_match())
	add.call("setup", "End match · back to lobby", func() -> void: game.end_match())
	add.call("leave", "Leave room", func() -> void:
		_after_room = "online"
		game.leave())
	add.call("home", "Quit to home screen", func() -> void:
		game.close_local()
		_after_room = "home"
		if game.role == game.Role.OFFLINE:
			game.end_match()
		else:
			game.leave())
	_first["pause"] = _pause_btns["resume"]


func _refresh_pause() -> void:
	_pause_btns["help"].text = "Hide controls" if game.show_help else "Show controls"
	var offline: bool = game.role == game.Role.OFFLINE
	var host: bool = game.role == game.Role.HOST
	_pause_btns["restart"].visible = offline
	_pause_btns["setup"].visible = offline
	_pause_btns["lobby"].visible = host
	_pause_btns["leave"].visible = not offline
	if game.phones != null:
		_pause_note.text = "Paused%s. Any phone can resume." % (" by %s" % game.phones.paused_by if game.phones.paused_by != "" else "")
	elif offline:
		_pause_note.text = "Paused."
	elif host:
		_pause_note.text = "The game is paused for everyone while this is open."
	else:
		_pause_note.text = "The game carries on while this is open; only the host can pause."
	_pause_btns["home"].text = "Quit to home screen" if offline else ("Close room · home screen" if host else "Leave · home screen")
	_pause_btns["leave"].visible = false if host else not offline


func _open_pause() -> void:
	game.set_paused(true)
	show_page("pause")


## Main opens and closes the in-game menu for a phone.
func pause() -> void:
	_open_pause()


func unpause() -> void:
	_resume()


func _resume() -> void:
	game.set_paused(false)
	if game.phones != null:
		game.phones.paused_by = ""
	show_page("")


func _open_settings(from: String) -> void:
	_settings_from = from
	show_page("settings")


func _close_settings() -> void:
	if _settings_from == "pause" and not game.in_match:
		_follow()
		return
	show_page(_settings_from)


func _open_howto(from: String) -> void:
	_howto_from = from
	show_page("howto")


func _close_howto() -> void:
	if _howto_from == "pause" and not game.in_match:
		_follow()
		return
	show_page(_howto_from)
