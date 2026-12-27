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
## What each choice of tractor and bull means, by Main.Objectives.
const OBJECTIVES_BLURBS := [
	"Rounds take turns between the tractor and the bull. Which comes first is random.",
	"Every round has the tractor.",
	"Every round has the bull.",
]
const SKILL_BLURBS := [
	"Easy bots aim wide, shoot less often and fly slower saucers.",
	"Normal bots play the game as it was balanced.",
	"Hard bots aim true, open fire from further off and rethink their plans sooner.",
]
## Each role's sprite, for the role buttons and the lobby's seats.
const ROLE_SPRITES := ["saucer", "grey"]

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
var _objectives_btns: Array[Button] = [] # tractor, bull or both, there too
var _qr: TextureRect
var _qr_for := "" # the address _qr shows
var _phone_url: Label
var _phone_net_btn: Button # shows another of this machine's addresses
var _phones_off: Control # beside the local seats: the button that lets phones join
var _phones_on: Control # or the code to scan
var _phones_btn: Button
var _phones_stop: Button
var _local_heads: Array[Label] = []
var _local_lists: Array[VBoxContainer] = []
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
var _room_hint: Label
var _copied_t := 0.0 # how long the hint under the room code still says it was copied
var _size_btns: Array[Button] = [] # team size, on the match settings page
var _match_summary: Label # the lobby's one line on the match: size, bots, length
var _match_btn: Button # the host's way into match settings
var _match_skill_blurb: Label
var _match_length_blurb: Label
var _match_objectives_blurb: Label
var _team_heads: Array[Label] = []
var _team_lists: Array[VBoxContainer] = []
var _lobby_name: LineEdit
var _count: Label
var _room_note: Label
var _ready_btn: Button # everyone's: the match starts when all are ready
var _lobby_p2: Button
var _waiting: Label
var _lobby_sig := ""

const SEAT_H := 38 # a lobby seat row's height
const ASKED_H := 64 # and with someone asking for the seat, in a local game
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
	_fps.position = Vector2(Cfg.W - 90, 4)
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
		_escape()
		get_viewport().set_input_as_handled()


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
			# Asked for their seat, Player 1's B says no, like everyone's.
			if game.asker(game.LOCAL) != 0:
				game.answer_swap(game.LOCAL, game.asker(game.LOCAL), false)
			elif not game.just_asked(game.LOCAL):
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
	for b in _objectives_btns:
		var n: int = b.get_meta("objectives")
		b.set_pressed_no_signal(n == game.objectives)
		b.disabled = not host
		b.tooltip_text = OBJECTIVES_BLURBS[n] if host else "The host picks between the tractor and the bull."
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
		_toast.position.x = (Cfg.W - _toast.size.x) * 0.5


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


## Take turns / Tractor / Bull toggles for what the rounds are fought over.
func _objectives_row() -> HBoxContainer:
	var r := UI.row(8)
	for n in game.OBJECTIVES_NAMES.size():
		var b := UI.button(game.OBJECTIVES_NAMES[n])
		b.toggle_mode = true
		b.set_meta("objectives", n)
		b.pressed.connect(func() -> void:
			var err: String = game.set_objectives(n)
			if err != "":
				game._say(err))
		r.add_child(b)
		_objectives_btns.append(b)
	return r


## The local lobby: everyone's seats, with the code phones join by beside them.
## Player 1 works this page; the rest pick seats on their own devices.
func _build_local() -> void:
	var box := _add_page("local", 1080)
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
	side.custom_minimum_size = Vector2(230, 330)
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
	var teams := UI.row(16)
	teams.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(teams)
	for team in 2:
		_add_team(teams, team, _local_heads, _local_lists)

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
	_local_ready.text = "" if others == 0 else "%d / %d ready" % [ready, others]

	var points := {}
	var asks := {}
	for e: Dictionary in game.lobby:
		points[e["id"]] = [game.point_of(e["id"]), game.answer_keys(e["id"])]
		asks[e["id"]] = game.asker(e["id"])
	var sig := "%s|%s|%d|%s|%s" % [str(game.lobby), str(here), game.greys_per_team, points, asks]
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
		var pointed := [] # open seats of a kind are all one to a marker: only the first shows it
		for at_seat: Array in game.seats_of(team):
			var by := [] if at_seat in pointed else _pointers(at_seat)
			pointed.append(at_seat)
			list.add_child(_open_seat(team, at_seat[1], by) if at_seat[2] == 0 else _local_row(game._entry(at_seat[2]), by))
	_link_local()
	if at.x >= 0:
		_nearest_seat(at).grab_focus()


## The button closest to row `at.y` of team `at.x`, else one of the other
## team's. Never Start match: a press meant for a seat mustn't start it.
func _nearest_seat(at: Vector2i) -> Control:
	for team: int in [at.x, 1 - at.x]:
		var seats := _local_lists[team].get_children().filter(func(row: Control) -> bool: return _row_button(row) != null)
		if not seats.is_empty():
			seats.sort_custom(func(a: Node, b: Node) -> bool: return absi(a.get_index() - at.y) < absi(b.get_index() - at.y))
			return _row_button(seats[0])
	return _local_match_btn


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
	parts.append("Gamepads: point at a seat with the stick. %s picks it, or says you're ready. %s goes back, or leaves." % [pad, Settings.Pads.all_names(JOY_BUTTON_B)] if pads \
			else "Press %s on another gamepad to join." % pad)
	for d in halves:
		var which := "Second keyboard player" if halves.size() == 1 else ("Keyboard, left side" if d == "kb1" else "Right side")
		parts.append(("%s: %s tries the next seat, %s leaves." if keys else "%s: %s to join, %s to leave.") % [
				which, key.call(d, "action"), key.call(d, "beam")])
	if game.my_entry().is_empty():
		parts.insert(0, "You're not playing: take a seat to join in.")
	return "  ".join(parts)


## The players whose markers are on seat `at` (see main.gd's seats_of()).
func _pointers(at: Array) -> Array:
	return game.lobby.filter(func(e: Dictionary) -> bool: return game.point_of(e["id"]) == at)


## The markers on a seat, and what the first of them can do there.
func _add_pointers(h: HBoxContainer, at: Array, by: Array) -> void:
	for e: Dictionary in by:
		var l := UI.label("P%d" % e["num"], 13, UI.INK)
		var sb := StyleBoxFlat.new()
		sb.bg_color = UI.GOLD
		sb.set_corner_radius_all(5)
		sb.content_margin_left = 5
		sb.content_margin_right = 5
		l.add_theme_stylebox_override("normal", sb)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(l)
	var first: Dictionary = by[0]
	if first["wants"] != 0:
		return # their own row says what they're waiting for
	if at[2] != 0 and game.settled(at[2]):
		return # READY says why not
	if not game.can_pick(first, at):
		h.add_child(UI.label("reconnecting…" if at[2] != 0 and not game.here(at[2]) else "already a Grey", 14, UI.DIM))
	else:
		_add_key(h, game.answer_keys(first["id"])[0], "take seat" if at[2] == 0 else "ask to swap")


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


## A player's seat, with the markers of those in `by` on it. Player 1's gives it
## up, and anyone else's asks them to swap with Player 1. Someone who's asked
## for their seat gets a second line with the question and how to answer, and
## whoever asked sees who they're waiting for.
func _local_row(e: Dictionary, by: Array) -> Control:
	var team: int = e["team"]
	var id: int = e["id"]
	var me: Dictionary = game.my_entry()
	var mine: bool = id == game.LOCAL
	var asked: bool = me.get("wants", 0) == id
	var asker: Dictionary = game._entry(game.asker(id))
	var at := [team, e["role"], id]
	var can_swap: bool = not mine and not me.is_empty() and game.can_pick(me, at)
	var is_button: bool = can_swap or mine and asker.is_empty()
	var r: Control = Button.new() if is_button else PanelContainer.new()
	for state: String in (["normal", "hover", "pressed"] if is_button else ["panel"]):
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(Cfg.TEAM_COLORS[team], 0.28 if mine or state == "hover" else 0.18)
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		if not asker.is_empty() or not by.is_empty():
			sb.border_color = UI.GOLD
			sb.set_border_width_all(2)
		r.add_theme_stylebox_override(state, sb)
	r.custom_minimum_size = Vector2(0, SEAT_H if asker.is_empty() else ASKED_H)
	var lines := UI.column(0)
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_child(lines)
	var h := UI.row(8)
	lines.add_child(h)
	var hint := ""
	if is_button:
		lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lines.offset_left = 12
		lines.offset_right = -12
		if mine and e["wants"] != 0:
			hint = "Cancel ›"
			r.pressed.connect(func() -> void: game.ask_swap(0))
		elif mine:
			hint = "Leave ›"
			r.tooltip_text = "Give up your seat; a bot plays it unless someone takes it"
			r.pressed.connect(func() -> void: game.leave_seat())
		else:
			hint = "Cancel ›" if asked else "Swap ›"
			r.tooltip_text = "Take back your ask to swap with %s" % e["name"] if asked else "Ask %s to swap seats with you" % e["name"]
			r.pressed.connect(func() -> void:
				var err: String = game.ask_swap(0 if asked else id)
				if err != "":
					game._say(err))
	h.add_child(_role_icon(e["role"], team))
	var n := UI.label(e["name"], 18, UI.GOLD if mine else Color.WHITE)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	h.add_child(n)
	var keys: Array = game.answer_keys(id)
	if not by.is_empty():
		_add_pointers(h, at, by)
		hint = ""
	elif e["wants"] != 0:
		h.add_child(UI.label("asked %s" % _short(game._entry(e["wants"]).get("name", "")), 14, UI.GOLD))
		if not keys.is_empty() and asker.is_empty():
			_add_key(h, keys[1], "cancel")
		if not mine:
			hint = ""
	else:
		h.add_child(UI.label(game.device_label(id) if game.here(id) else "reconnecting…", 14, UI.DIM))
	if e["ready"]:
		h.add_child(UI.label("READY", 14, READY_GREEN))
	elif hint != "":
		h.add_child(UI.label(hint, 14, Color(Cfg.TEAM_COLORS[team]).lightened(0.45)))
	if not asker.is_empty():
		var q := UI.row(8)
		lines.add_child(q)
		var what := UI.label("%s wants this seat" % _short(asker["name"]), 14, UI.GOLD)
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		q.add_child(what)
		if mine:
			for yes: bool in [true, false]:
				q.add_child(_answer_button(asker["id"], yes))
		elif keys.is_empty():
			q.add_child(UI.label("answer on the phone", 14, UI.DIM))
		else:
			_add_key(q, keys[0], "swap")
			_add_key(q, keys[1], "no")
	_ignore_mouse(lines)
	return r


## Player 1's answer to `who`, who asked for their seat.
func _answer_button(who: int, yes: bool) -> Button:
	var b := UI.button("Swap" if yes else "No", func() -> void: game.answer_swap(game.LOCAL, who, yes))
	b.add_theme_font_size_override("font_size", 14)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var sb := b.get_theme_stylebox(state).duplicate() as StyleBox
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		b.add_theme_stylebox_override(state, sb)
	b.custom_minimum_size = Vector2(62, 26)
	return b


## A lobby row's button: the row itself, or the first one in it, or null.
static func _row_button(row: Control) -> Button:
	if row is Button:
		return row
	var inside := row.find_children("*", "Button", true, false)
	return inside[0] if not inside.is_empty() else null


## Let clicks through to the row's button, but not those on buttons inside it.
static func _ignore_mouse(c: Control) -> void:
	if c is Button:
		return
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in c.get_children():
		_ignore_mouse(child)


## A name cut to leave room for the row's own.
static func _short(name: String) -> String:
	return name if name.length() <= 10 else name.left(9).strip_edges() + "…"


## As _link_seats() does for the online lobby: rows that aren't buttons would
## throw off Godot's guess at what's next to what.
func _link_local() -> void:
	for team in 2:
		# (Player 1's row, when someone asks for their seat, has two buttons in it.)
		var seats := []
		for row in _local_lists[team].get_children():
			var first := _row_button(row)
			if first != null:
				seats.append(first)
		for i in seats.size():
			var b: Button = seats[i]
			var up: Control = seats[i - 1] if i > 0 else _local_match_btn
			var down: Control = seats[i + 1] if i + 1 < seats.size() else ([_local_back, _local_start][team] as Control)
			b.focus_neighbor_top = b.get_path_to(up)
			b.focus_neighbor_bottom = b.get_path_to(down)
			if not b.get_parent() == _local_lists[team]:
				var no: Button = b.get_parent().get_child(b.get_index() + 1)
				no.focus_neighbor_top = no.get_path_to(up)
				no.focus_neighbor_bottom = no.get_path_to(down)
		if not seats.is_empty():
			if team == 1:
				_local_start.focus_neighbor_top = _local_start.get_path_to(seats.back())
				_local_match_btn.focus_neighbor_bottom = _local_match_btn.get_path_to(seats.front())
			else:
				for b: Button in [_phones_btn, _phone_net_btn, _phones_stop]:
					b.focus_neighbor_right = b.get_path_to(seats.front())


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
	var box := _add_page("lobby", 960)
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
	code_box.add_child(_room_code)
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

	var teams := UI.row(18)
	box.add_child(teams)
	for team in 2:
		_add_team(teams, team, _team_heads, _team_lists)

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
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(gap)
	_count = UI.label("", 17, Color.WHITE)
	name_row.add_child(_count)

	_room_note = UI.label("", 15, UI.GOLD, true)
	box.add_child(_room_note)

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
func _add_team(teams: HBoxContainer, team: int, heads: Array[Label], lists: Array[VBoxContainer]) -> void:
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
	panel.add_theme_stylebox_override("panel", sb)
	teams.add_child(panel)
	var col := UI.column(8)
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
	var list := UI.column(6)
	list.custom_minimum_size = Vector2(0, 4 * SEAT_H + 3 * 6)
	col.add_child(list)
	lists.append(list)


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
	box.add_child(UI.label("Tractor or bull", 15, UI.DIM))
	var objectives := _objectives_row()
	for b in objectives.get_children():
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(objectives)
	_match_objectives_blurb = UI.label("", 15, UI.DIM, true)
	box.add_child(_match_objectives_blurb)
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
	_match_objectives_blurb.text = OBJECTIVES_BLURBS[game.objectives]


func _refresh_lobby() -> void:
	var host: bool = game.role == game.Role.HOST
	var me: int = game.my_id()
	var per_team: int = 1 + game.greys_per_team
	var full: bool = game.lobby.size() >= game.room_size()

	var has_code: bool = game.room_code != ""
	_room_code.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if has_code else Control.CURSOR_ARROW
	_room_code.tooltip_text = "Click to copy" if has_code else ""
	if has_code:
		_room_code.text = "  ".join(game.room_code.split(""))
		_room_hint.text = "Copied! Send it to your friends." if _copied_t > 0.0 \
			else "Friends pick Play online and type this code in. Click it to copy."
	elif game.via_relay():
		_room_code.text = "· · · · ·"
		_room_hint.text = "Opening a room on the relay server…"
	else:
		_room_code.text = "DIRECT"
		_room_hint.text = game.net_status

	_match_summary.text = "%s  ·  %s bots  ·  %s  ·  %s" % [game.size_name(game.greys_per_team),
			Bot.SKILL_NAMES[game.bot_skill], LENGTH_NAMES[game.maps_to_win],
			["Tractor and bull", "Tractor only", "Bull only"][game.objectives]]
	_match_btn.visible = host

	for team in 2:
		_team_heads[team].text = "%d / %d" % [game.team_count(team), per_team]

	_count.text = "%d / %d players" % [game.lobby.size(), game.room_size()]
	_count.add_theme_color_override("font_color", UI.GOLD if full else Color.WHITE)
	if full:
		_room_note.text = "The room is full: to move, pick a player and ask to swap seats. Anyone else who tries to join will be told so%s." % (
				", unless you pick a bigger team size" if host and game.greys_per_team < 3 else "")
	else:
		_room_note.text = "Pick an open seat to play it, or a player to ask to swap: the Overlord flies the saucer, Greys run the ground. %s bots fill every open seat, and the match starts when everyone is ready." % \
				Bot.SKILL_NAMES[game.bot_skill]
	var ready: bool = game.my_entry().get("ready", false)
	_ready_btn.text = "Cancel ready" if ready else "Ready"
	_ready_btn.tooltip_text = "Take it back: the match waits for you" if ready \
			else "The match starts when everyone is ready"
	var waiting_for := PackedStringArray()
	for e: Dictionary in game.lobby:
		if not e.get("ready", false) and e["id"] != me:
			waiting_for.append(e["name"])
	if ready:
		_waiting.text = "Waiting for %s…" % _names(waiting_for) if not waiting_for.is_empty() else "Starting…"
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
	# Rebuilding frees the seat button that had focus (say, the one just
	# pressed), so put focus back on an open seat on the same team.
	var had := -1
	var owner := get_viewport().gui_get_focus_owner()
	for team in 2:
		if owner != null and _team_lists[team].is_ancestor_of(owner):
			had = team
	# Each team's seats: its Overlord, then its Greys.
	for team in 2:
		var list := _team_lists[team]
		for child in list.get_children():
			list.remove_child(child)
			child.queue_free()
		list.custom_minimum_size.y = per_team * SEAT_H + (per_team - 1) * 6
		for r: int in [game.OVERLORD, game.GREY]:
			var shown := 0
			for e: Dictionary in game.lobby:
				if e["team"] == team and e["role"] == r:
					list.add_child(_player_row(e, e["id"] == me, e["id"] == game.LOCAL, team))
					shown += 1
			for k in range(shown, game.seats_for(r)):
				list.add_child(_open_seat(team, r))
	_link_seats(host)
	if had >= 0:
		for team: int in [had, 1 - had]:
			var c := _first_usable(_team_lists[team])
			if c != null:
				c.grab_focus.call_deferred()
				return
		_focus_page.call_deferred()


## Open seats can sit above a player's row, which takes no focus, and then
## Godot's guess at what's below them skips the Start button. Chain each
## team's seat buttons, and from the last go down to what's under its panel.
func _link_seats(host: bool) -> void:
	var under: Array[Control] = [_lobby_name, _ready_btn]
	for team in 2:
		var seats: Array[Button] = []
		for c in _team_lists[team].get_children():
			if c is Button:
				seats.append(c)
		for i in seats.size():
			var b := seats[i]
			b.focus_neighbor_bottom = b.get_path_to(seats[i + 1] if i + 1 < seats.size() else under[team])
			if i > 0:
				b.focus_neighbor_top = b.get_path_to(seats[i - 1])
	_lobby_p2.focus_neighbor_right = _lobby_p2.get_path_to(_ready_btn)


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


## A player's seat. Someone else's is a button: press it to ask them to swap
## seats, which is how anyone moves once every seat is taken.
func _player_row(e: Dictionary, mine: bool, is_host: bool, team: int) -> Control:
	var r: Control
	var wants_mine: bool = e.get("wants", 0) == game.my_id()
	var asked: bool = not mine and game.my_entry().get("wants", 0) == e["id"]
	if mine:
		r = PanelContainer.new()
	else:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_ALL
		b.tooltip_text = "Take back your ask to swap with %s" % e["name"] if asked \
				else "Ask %s to swap seats with you" % e["name"]
		var id: int = e["id"]
		b.pressed.connect(func() -> void:
			var err: String = game.ask_swap(0 if asked else id)
			if err != "":
				game._say(err))
		r = b
	for state: String in (["panel"] if mine else ["normal", "hover", "pressed"]):
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(Cfg.TEAM_COLORS[team], 0.28 if mine else (0.24 if state != "normal" else 0.16))
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 3
		sb.content_margin_bottom = 3
		if mine or wants_mine or asked:
			sb.border_color = UI.GOLD if mine else Color(UI.GOLD, 0.6)
			sb.set_border_width_all(2)
		r.add_theme_stylebox_override(state, sb)
	r.custom_minimum_size = Vector2(0, SEAT_H)
	var h := UI.row(8)
	if mine:
		r.add_child(h)
	else:
		h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 12
		h.offset_right = -12
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(h)
	h.add_child(_role_icon(e["role"], team))
	var tag := UI.label(game.ROLE_NAMES[e["role"]].to_upper(), 13, Color(Cfg.TEAM_COLORS[team]).lightened(0.45))
	tag.custom_minimum_size.x = 74
	h.add_child(tag)
	var n := UI.label(e["name"], 18, UI.GOLD if mine else Color.WHITE)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	h.add_child(n)
	if mine:
		h.add_child(UI.label("you", 14, UI.DIM))
	if is_host:
		h.add_child(UI.label("HOST", 14, UI.GOLD))
	if e.get("ready", false):
		h.add_child(UI.label("READY", 14, READY_GREEN))
	if not mine:
		var hint := "asked · Cancel ›" if asked else ("wants your seat · Swap ›" if wants_mine else "Swap ›")
		h.add_child(UI.label(hint, 14, UI.GOLD if wants_mine or asked else Color(Cfg.TEAM_COLORS[team]).lightened(0.45)))
	for c in h.get_children():
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## An open seat: a bot plays it unless someone takes it with this button.
## In a local game, `by` are the players whose markers are on it.
func _open_seat(team: int, r: int, by := []) -> Button:
	var b := _role_button(r, team)
	b.text = "%s · open, a bot plays" % game.ROLE_NAMES[r]
	b.tooltip_text = "Play %s for %s" % ["the Overlord" if r == game.OVERLORD else "a Grey", Cfg.TEAM_NAMES[team]]
	b.custom_minimum_size = Vector2(0, SEAT_H)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	for state in ["normal", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.03)
		sb.border_color = Color(1, 1, 1, 0.1)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		b.add_theme_stylebox_override(state, sb)
	if not by.is_empty():
		b.text = "%s · open" % game.ROLE_NAMES[r]
		var sb: StyleBoxFlat = b.get_theme_stylebox("normal").duplicate()
		sb.border_color = UI.GOLD
		sb.set_border_width_all(2)
		b.add_theme_stylebox_override("normal", sb)
		var h := UI.row(8)
		h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		h.offset_right = -12
		h.alignment = BoxContainer.ALIGNMENT_END
		b.add_child(h)
		_add_pointers(h, [team, r, 0], by)
		_ignore_mouse(h)
	var take := UI.label("" if not by.is_empty() else "Take seat ›", 14, Color(Cfg.TEAM_COLORS[team]).lightened(0.45))
	take.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	take.offset_left = -110
	take.offset_right = -12
	take.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	take.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	take.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(take)
	b.pressed.connect(func() -> void:
		var err: String = game.pick_seat(team, r)
		if err != "":
			game._say(err))
	return b


## A button showing a role's sprite and name.
func _role_button(r: int, team: int) -> Button:
	var b := UI.button(game.ROLE_NAMES[r])
	b.icon = UI.Art.tex(ROLE_SPRITES[r], team)
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 40 if r == 0 else 22)
	return b


func _role_icon(r: int, team: int) -> TextureRect:
	var t := TextureRect.new()
	t.texture = UI.Art.tex(ROLE_SPRITES[r], team)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(40, 28)
	return t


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
