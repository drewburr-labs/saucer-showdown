extends VBoxContainer
## How to play: the goal, the two units, the farm's gadgets and the controls,
## in tabs, each point with a small animated picture drawn from the game's own
## sprites. Opened from the home screen and the in-game menu.

signal closed

const Cfg = preload("res://scripts/sim/config.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")
const Hud = preload("res://scripts/view/hud.gd")
const Pic = preload("res://scripts/ui/how_to_pic.gd")

var _tabs: TabContainer
var _keys: GridContainer


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	add_child(UI.title("HOW TO PLAY"))
	_tabs = TabContainer.new()
	_tabs.custom_minimum_size = Vector2(0, 500)
	add_child(_tabs)
	_tabs.add_child(_goal_tab())
	_tabs.add_child(_units_tab())
	_tabs.add_child(_farm_tab())
	_tabs.add_child(_controls_tab())
	var back := UI.button("Back", func() -> void: closed.emit())
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(back)


## Called each time the page opens: start on the first tab, with today's keys.
func open() -> void:
	_tabs.current_tab = 0
	_fill_keys()


## Show the next (1) or previous (-1) tab, and focus its tab bar.
func cycle_tab(dir: int) -> void:
	_tabs.current_tab = posmod(_tabs.current_tab + dir, _tabs.get_tab_count())
	_tabs.get_tab_bar().grab_focus()


func first_focus() -> Control:
	return _tabs.get_tab_bar()


# --- Tabs ----------------------------------------------------------------------

func _goal_tab() -> Control:
	var box := UI.column(16)
	box.name = "Goal"
	box.add_child(_centred("Two alien fleets fight over one farm. Win a round any one of three ways:", 18, Color.WHITE))
	var row := UI.row(16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var c: Color = Cfg.TEAM_COLORS[0]
	row.add_child(_card("military", "Military",
			"Shoot down the rival Overlord %d times. A saucer takes %d hits to bring down." % [Cfg.OVERLORD_LIVES, Cfg.OV_HP], c))
	row.add_child(_card("economic", "Economic",
			"Bank %d cows in your silo. A probed cow counts for %d." % [Cfg.SILO_GOAL, Cfg.PROBED_VALUE], c))
	row.add_child(_card("tractor", "Tractor",
			"Ride the farmer's tractor all the way into your crop circle.", c))
	box.add_child(_centred("A match is a single round, best of 3 or best of 5. The top bar shows the round, "
			+ "each team's round wins, both Overlords' lives, the silo counts and where the tractor is.", 16, UI.DIM))
	return box


func _units_tab() -> Control:
	var box := UI.column(18)
	box.name = "Your unit"
	box.add_child(_centred("Each team has one Overlord and some Greys. You keep your unit for the whole match.", 18, Color.WHITE))
	box.add_child(_unit_row("overlord", "Overlord", "the saucer, one per team",
			"Flies anywhere. Fire shoots the way you're moving. Hold the tractor beam over a cow or a teammate "
			+ "to lift it and fly it wherever you like (you're slower while beaming). Touch a Probe Station to claim it for your team."))
	box.add_child(_unit_row("grey", "Grey", "everyone else",
			"Runs and jumps; down + jump drops through a platform. Touch a cow to pick it up, then carry it to "
			+ "your silo's ledge to bank it. Press use next to the tractor to ride it, and use or jump to hop off."))
	return box


func _farm_tab() -> Control:
	var box := UI.column(14)
	box.name = "The farm"
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	box.add_child(grid)
	var items := [
		["station", "Probe Station", "Upper decks. Stand in one holding a cow to become a warrior: a ray gun and a short hover. Enemy stations are locked."],
		["wormhole", "Wormhole", "Lower decks. Stand in one holding a cow for a speed boost that lasts all round."],
		["probed", "Probed cow", "Beam a cow through a Probe Station and it glows: slower to carry, but banks for %d." % Cfg.PROBED_VALUE],
		["heist", "Cow heist", "An enemy Grey that touches a cow in your beam steals it. Keep your cargo high."],
		["damage", "Saucer damage", "A saucer smokes after one hit and sparks after two. The third brings it down."],
		["wreck", "Wrecks", "A downed saucer stays where it fell, as a platform, until its Overlord flies again."],
	]
	for it: Array in items:
		grid.add_child(_small_card(it[0], it[1], it[2]))
	return box


func _controls_tab() -> Control:
	var box := UI.column(14)
	box.name = "Controls"
	_keys = GridContainer.new()
	_keys.columns = 6
	_keys.add_theme_constant_override("h_separation", 26)
	_keys.add_theme_constant_override("v_separation", 10)
	box.add_child(_keys)
	box.add_child(UI.spacer(4))
	for line: String in [
		"Esc or Start opens the menu. F1 shows the controls during a match, and F3 hands your seat to a bot so you can watch (local games).",
		"A warrior can't carry cows or ride the tractor, and only the Overlord can beam.",
		"In the menus: the d-pad or stick moves, A presses, B goes back, and LB / RB switch tabs.",
		"Every key and button can be changed in Settings, under Controls.",
	]:
		box.add_child(UI.label(line, 16, UI.DIM, true))
	return box


func _fill_keys() -> void:
	for c in _keys.get_children():
		c.free()
	var rows := [
		["", "Move", "Jump", "Fire / use", "Tractor beam", "Join"],
		["Player 1", Hud._moves("kb1"), Hud._bound("kb1", "jump"), Hud._bound("kb1", "action"), Hud._bound("kb1", "beam"), "always in"],
		["Player 2", Hud._moves("kb2"), Hud._bound("kb2", "jump"), Hud._bound("kb2", "action"), Hud._bound("kb2", "beam"), Hud._bound("kb2", "join")],
		["Gamepad", "Stick / D-pad", Hud._bound("pad", "jump"), Hud._bound("pad", "action"), Hud._bound("pad", "beam"), Hud._bound("pad", "jump")],
	]
	for r in rows.size():
		for i in rows[r].size():
			var head: bool = r == 0 or i == 0
			var l := UI.label(rows[r][i], 18, UI.GOLD if head else Color.WHITE)
			if head:
				l.add_theme_font_override("font", UI.Art.title_font())
			_keys.add_child(l)


# --- Builders --------------------------------------------------------------------

func _centred(text: String, size: int, color: Color) -> Label:
	var l := UI.label(text, size, color, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _panel(bg: Color, border: Color, width := 2) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", sb)
	return p


## A win condition: its picture, its name and how to get it.
func _card(kind: String, title: String, text: String, c: Color) -> Control:
	var p := _panel(Color(c, 0.16), c, 3)
	p.custom_minimum_size = Vector2(270, 0)
	var v := UI.column(6)
	p.add_child(v)
	v.add_child(Pic.make(kind, Vector2(240, 140)))
	v.add_child(UI.title(title.to_upper(), 24, c.lightened(0.3)))
	v.add_child(_centred(text, 16, Color.WHITE))
	return p


func _unit_row(kind: String, title: String, who: String, text: String) -> Control:
	var p := _panel(Color(1, 1, 1, 0.04), Color(1, 1, 1, 0.12))
	var h := UI.row(18)
	p.add_child(h)
	h.add_child(Pic.make(kind, Vector2(230, 150)))
	var v := UI.column(4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var name_row := UI.row(10)
	var t := UI.title(title.to_upper(), 26)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_row.add_child(t)
	var w := UI.label("· " + who, 16, UI.DIM)
	w.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_row.add_child(w)
	v.add_child(name_row)
	v.add_child(UI.label(text, 16, Color.WHITE, true))
	return p


func _small_card(kind: String, title: String, text: String) -> Control:
	var p := _panel(Color(1, 1, 1, 0.04), Color(1, 1, 1, 0.12))
	p.custom_minimum_size = Vector2(278, 0)
	var v := UI.column(4)
	p.add_child(v)
	v.add_child(Pic.make(kind, Vector2(254, 80)))
	v.add_child(UI.title(title.to_upper(), 19))
	v.add_child(_centred(text, 14, UI.DIM))
	return p
