extends VBoxContainer
## How to play: a list of sections down the left (the goal, a map of the farm,
## each unit and each thing on the farm, combat and the controls) and the
## picked one on the right. Each element's section says where it is, acts out
## what you do with it in numbered pictures (see how_to_pic.gd), then lists its
## rules. Opened from the home screen and the in-game menu.
##
## Moving focus through the list picks a section, so a gamepad's d-pad reads it
## top to bottom; LB / RB step through it too.

signal closed

const Cfg = preload("res://scripts/sim/config.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")
const Hud = preload("res://scripts/view/hud.gd")
const Pic = preload("res://scripts/ui/how_to_pic.gd")

const CONTENT_W := 760.0
const CONTENT_H := 548.0
const KEY := "ffd84a" # gold, for the controls named in the rules

## Every element's section: its name in the list, where it is on the farm,
## its numbered pictures ([picture, caption]) and its rules. In the rules,
## {move}, {jump}, {fire}, {use}, {beam} and {down} become the bound controls.
const ELEMENTS := [
	{
		"name": "Overlord",
		"where": "The saucer. Each team has one, and it starts high on its own side.",
		"steps": [["ov_fly", "Fly and shoot"], ["ov_carry", "Carry a teammate"], ["ov_claim", "Claim a station"]],
		"rules": [
			"Fly anywhere with {move}. Press {fire} to shoot the way you're moving, once every 0.7 s.",
			"Hold {beam} over a loose cow, or one of your own Greys, below you to lift it, then fly it wherever you like. Let go to drop it: it keeps some of your speed, so you can throw it.",
			"While beaming you fly at under half speed and can't shoot.",
			"Beam a cow into your silo to bank it, or through a neutral or friendly Probe Station to probe it (worth 2).",
			"Touch a Probe Station to claim it for your team, even one the enemy holds.",
			"Your saucer takes 3 hits. Lose 3 saucers and the enemy wins the round. Each comes back 5 s later, shielded for 2.5 s.",
		],
	},
	{
		"name": "Grey",
		"where": "Everyone on the team who isn't the Overlord. Greys start on the ground by their silo.",
		"steps": [["grey_jump", "Run, jump, drop"], ["grey_bank", "Bank a cow"], ["warrior", "Fight as a warrior"]],
		"rules": [
			"Run with {move} and jump with {jump}. Hold {down} and press {jump} to drop through the plank you're standing on.",
			"Touch a cow to pick it up, then carry it onto your silo's ledge to bank it. Press {use} to put it down.",
			"Stand by the tractor and press {use} to drive it.",
			"Stand in a Probe Station holding a cow to become a warrior, or in a wormhole for a speed boost.",
			"A Grey has no gun: one shot and you're down, dropping whatever you carry. You're back 3 s later, shielded for 1.5 s.",
			"A warrior shoots a ray gun with {fire} and hovers for a moment by holding {jump} in the air, but can't carry cows or drive the tractor. Go down and the armour is gone.",
		],
	},
	{
		"name": "Cows",
		"where": "They graze in the pasture under the barn. Three to start, then a new one every 8 s while fewer than 5 are grazing.",
		"steps": [["cow_pick", "Pick one up"], ["grey_bank", "Bank it"], ["cow_probe", "Probe it for ×2"]],
		"rules": [
			"A Grey picks a cow up by touching it, one at a time. Press {use} to put it down. Carrying a cow slows you.",
			"Bank it by carrying it onto your silo's ledge, or by beaming it into your silo. 12 banked wins the round.",
			"A cow dropped or thrown into a silo counts for that silo's team, even if it's the enemy's.",
			"Beam a cow through a neutral or friendly Probe Station and it's probed: it glows, is slower to carry, and banks for 2.",
			"Or spend one: at a Probe Station to become a warrior, at a wormhole to get faster. The cow is used up.",
			"Watch out: a Grey who's shot drops their cow, and an enemy Grey who touches a cow in your beam steals it.",
		],
	},
	{
		"name": "Tractor",
		"where": "Parked in the middle of the ground at the start of every round.",
		"steps": [["tr_board", "Climb aboard"], ["tr_squash", "Drive it home"], ["tr_flag", "Reach your flag"]],
		"rules": [
			"Any Grey can drive it: press {use} next to it. A warrior can't, and climbing on drops any cow you're holding.",
			"It drives itself toward the driver's crop circle: left for Zeta, right for Kepler. It's slow, about 40 seconds from the middle.",
			"It runs over enemy Greys standing on the ground in front of it.",
			"Press {jump} or {use} to hop off. It stops where it is, and an enemy can climb on and drive it back the other way.",
			"The driver is out in the open: one shot knocks them off, and their Overlord can't beam them away.",
			"Drive it into your crop circle (the one with your flag) for a Tractor win.",
		],
	},
	{
		"name": "Probe Stations",
		"where": "Three, on the top decks: left, middle and right. Each starts neutral, with a white ring.",
		"steps": [["ov_claim", "An Overlord claims it"], ["station", "Spend a cow: warrior"], ["cow_probe", "Beam a cow through: probed"]],
		"rules": [
			"An Overlord claims a station by touching it, and its ring turns that team's colour. Touching an enemy station takes it over.",
			"A Grey holding a cow who stands in a neutral or friendly station for half a second spends the cow and becomes a warrior.",
			"An Overlord who beams a cow through a neutral or friendly station probes it: it glows, banks for 2, and is slower to carry.",
			"An enemy station does nothing for you until your Overlord takes it back.",
			"Greys reach the top decks by climbing the planks, or faster in their Overlord's beam.",
		],
	},
	{
		"name": "Wormholes",
		"where": "Two, on the low decks either side of the barn. Either team can use either one.",
		"steps": [["wh_enter", "Bring a cow"], ["wh_fast", "Run 35% faster"]],
		"rules": [
			"A Grey holding a cow who stands in a wormhole for half a second spends the cow and runs 35% faster.",
			"The boost lasts for the rest of the round, even after you go down.",
			"It only works once: a boosted Grey can't stack another.",
			"Carrying a cow still slows you down, boost or not.",
		],
	},
	{
		"name": "Combat",
		"where": "Overlords can always shoot. Greys can only once they've become warriors.",
		"steps": [["grey_shot", "Greys go down in one"], ["damage", "Saucers take 3 hits"], ["wreck", "Wrecks are platforms"]],
		"rules": [
			"Shots fly in a straight line for a short way, about a fifth of the farm's width.",
			"A Grey goes down in one hit. A saucer takes 3: it smokes after one and sparks after two, and the bar by its lives in the top bar shows what's left.",
			"A downed saucer leaves a wreck where it falls. Anyone can stand on it until its Overlord comes back, 5 s later.",
			"Anyone coming back is shielded for a moment (1.5 s for a Grey, 2.5 s for a saucer): shots pass through them and the tractor can't run them over.",
			"The tractor takes out enemy Greys standing on the ground in front of it.",
			"Bring down the enemy Overlord 3 times for a Military win.",
		],
	},
]

var current := -1
var _buttons: Array[Button] = []
var _sections: Array[Control] = []
var _rules: Array = [] # [RichTextLabel, template] pairs, filled in with the bindings on open()
var _keys: GridContainer


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	add_child(UI.title("HOW TO PLAY"))
	var body := UI.row(18)
	add_child(body)
	var list := UI.column(5)
	list.custom_minimum_size = Vector2(170, 0)
	body.add_child(list)
	var content := Control.new()
	content.custom_minimum_size = Vector2(CONTENT_W, CONTENT_H)
	body.add_child(content)

	_add(list, content, "Goal", _goal())
	_add(list, content, "Farm map", _map())
	for e: Dictionary in ELEMENTS:
		_add(list, content, e["name"], _element(e))
	_add(list, content, "Controls", _controls())
	list.add_child(UI.spacer(10))
	var back := UI.button("Back", func() -> void: closed.emit())
	list.add_child(back)
	select(0)


## Called each time the page opens: start at the top, with today's bindings.
func open() -> void:
	select(0)
	for pair: Array in _rules:
		pair[0].text = _fill(pair[1])
	_fill_keys()


func section_count() -> int:
	return _sections.size()


func section_name(i: int) -> String:
	return _buttons[i].text


func select(i: int) -> void:
	current = i
	for k in _sections.size():
		_sections[k].visible = k == i
		_buttons[k].set_pressed_no_signal(k == i)


## Show the next (1) or previous (-1) section, and focus it in the list.
func cycle_tab(dir: int) -> void:
	select(posmod(current + dir, _sections.size()))
	_buttons[current].grab_focus()


func first_focus() -> Control:
	return _buttons[0]


func _add(list: VBoxContainer, content: Control, title: String, section: Control) -> void:
	var i := _buttons.size()
	var b := UI.button(title, func() -> void: select(i))
	b.toggle_mode = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_entered.connect(func() -> void: select(i))
	list.add_child(b)
	_buttons.append(b)
	section.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.add_child(section)
	_sections.append(section)


# --- Sections --------------------------------------------------------------------

func _goal() -> Control:
	var box := _section("Goal", "Two alien fleets fight over one farm. Win a round any one of three ways:")
	var row := UI.row(12)
	box.add_child(row)
	var c: Color = Cfg.TEAM_COLORS[Pic.US]
	row.add_child(_card("military", "Military", "Shoot down the rival Overlord 3 times. A saucer takes 3 hits to bring down.", c))
	row.add_child(_card("economic", "Economic", "Bank 12 cows in your silo. A probed cow counts for 2.", c))
	row.add_child(_card("tractor", "Tractor", "Drive the farmer's tractor all the way into your crop circle.", c))
	box.add_child(UI.spacer(2))
	for line: String in [
		"A match is a single round, best of 3 or best of 5, picked before it starts. Every round is on the same farm and starts afresh: cows, stations, the tractor and speed boosts all reset.",
		"The top bar shows the round, each team's round wins, both Overlords' lives and hull, the silo counts and where the tractor is.",
		"The sections on the left go through everything on the farm, one at a time.",
	]:
		box.add_child(UI.label(line, 16, UI.DIM, true))
	return box


func _map() -> Control:
	var box := _section("Farm map", "Zeta Fleet (purple) holds the left side and Kepler Collective (green) the right. Each team's silo and crop circle are on its own side.")
	box.add_child(Pic.make("map", Vector2(CONTENT_W, CONTENT_W * Cfg.H / Cfg.W * 0.92)))
	return box


func _element(e: Dictionary) -> Control:
	var box := _section(e["name"], e["where"])
	var steps: Array = e["steps"]
	var row := UI.row(12)
	box.add_child(row)
	var w := (CONTENT_W - 12.0 * (steps.size() - 1)) / steps.size()
	for i in steps.size():
		var card := _panel(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.1), 8)
		card.custom_minimum_size = Vector2(w, 0)
		var v := UI.column(4)
		card.add_child(v)
		v.add_child(Pic.make(steps[i][0], Vector2(w - 16.0, 112)))
		var cap := RichTextLabel.new()
		cap.bbcode_enabled = true
		cap.fit_content = true
		cap.scroll_active = false
		cap.focus_mode = Control.FOCUS_NONE
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cap.add_theme_font_size_override("normal_font_size", 16)
		cap.add_theme_font_override("normal_font", UI.Art.body_font())
		cap.text = "[center][color=#%s]%d[/color]  %s[/center]" % [KEY, i + 1, steps[i][1]]
		v.add_child(cap)
		row.add_child(card)
	box.add_child(UI.spacer(2))
	for rule: String in e["rules"]:
		var r := RichTextLabel.new()
		r.bbcode_enabled = true
		r.fit_content = true
		r.scroll_active = false
		r.focus_mode = Control.FOCUS_NONE
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_theme_font_size_override("normal_font_size", 15)
		r.add_theme_font_override("normal_font", UI.Art.body_font())
		r.add_theme_color_override("default_color", Color(1, 1, 1, 0.9))
		r.add_theme_constant_override("line_separation", 1)
		r.text = _fill(rule)
		box.add_child(r)
		_rules.append([r, rule])
	return box


func _controls() -> Control:
	var box := _section("Controls", "What each player presses. Change any of it in Settings, under Controls.")
	_keys = GridContainer.new()
	_keys.columns = 6
	_keys.add_theme_constant_override("h_separation", 26)
	_keys.add_theme_constant_override("v_separation", 10)
	box.add_child(_keys)
	box.add_child(UI.spacer(4))
	for line: String in [
		"Fire and use are one button: a Grey uses it to drop a cow or board the tractor, a warrior and an Overlord to shoot.",
		"Esc or Start opens the menu. F1 shows the controls during a match, and F3 hands your seat to a bot so you can watch (local games).",
		"Player 2 and extra gamepads can join a local match once 2nd player is on, on the setup screen or in the lobby.",
		"In the menus: the d-pad or stick moves, A presses, B goes back, and LB / RB switch tabs and sections.",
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


## A rule with its {action}s turned into Player 1's key and the gamepad's button.
static func _fill(rule: String) -> String:
	var both := func(name: String, action: String) -> String:
		return "[color=#%s]%s (%s / %s)[/color]" % [KEY, name, Hud._bound("kb1", action), Hud._bound("pad", action)]
	return rule.format({
		"move": "[color=#%s]%s or the stick[/color]" % [KEY, Hud._moves("kb1")],
		"jump": both.call("jump", "jump"),
		"fire": both.call("fire", "action"),
		"use": both.call("use", "action"),
		"beam": both.call("beam", "beam"),
		"down": "[color=#%s]down[/color]" % KEY,
	})


# --- Builders --------------------------------------------------------------------

## A section's column: its title and the line under it.
func _section(title: String, where: String) -> VBoxContainer:
	var box := UI.column(8)
	box.visible = false
	var t := UI.title(title.to_upper(), 30)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(t)
	box.add_child(UI.label(where, 16, UI.DIM, true))
	return box


func _panel(bg: Color, border: Color, pad := 12, width := 2) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(pad)
	p.add_theme_stylebox_override("panel", sb)
	return p


## A win condition: its picture, its name and how to get it.
func _card(kind: String, title: String, text: String, c: Color) -> Control:
	var p := _panel(Color(c, 0.16), c, 10, 3)
	p.custom_minimum_size = Vector2((CONTENT_W - 24.0) / 3.0, 0)
	var v := UI.column(6)
	p.add_child(v)
	v.add_child(Pic.make(kind, Vector2((CONTENT_W - 24.0) / 3.0 - 20.0, 130)))
	v.add_child(UI.title(title.to_upper(), 24, c.lightened(0.3)))
	var l := UI.label(text, 16, Color.WHITE, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	return p
