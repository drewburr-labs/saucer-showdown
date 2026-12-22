extends VBoxContainer
## How to play: a list of sections down the left (the goal, a map of the farm,
## each unit and each thing on the farm, combat and the controls) and the
## picked one on the right. Each element's section says where it is, acts out
## what you do with it in pictures (see how_to_pic.gd), then lists its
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

## Every element's section: its name in the list and where it is on the farm,
## then either a row of captioned pictures ("steps", [picture, caption]) over a few
## plain rules, for the units, or a card per rule ("cards", [picture, rule]),
## for everything on the farm. In the text, {move}, {jump}, {fire}, {use},
## {beam} and {down} are the controls, named in gold.
const ELEMENTS := [
	{
		"name": "Overlord",
		"where": "The saucer. Each team has one, and it starts high on its own side.",
		"steps": [["ov_fly", "Fly and shoot"], ["ov_carry", "Carry teammates and cows"], ["ov_bank", "Bank a cow"], ["ov_claim", "Claim a station"]],
		"rules": [
			"Fly anywhere, and press {fire} to shoot the way you're moving.",
			"Hold {beam} to lift a cow or one of your Greys and carry it anywhere. You're slower while beaming, and can't shoot.",
			"Beam a cow into your silo to bank it.",
			"Touch a Probe Station to claim it for your team.",
			"Your saucer takes 3 hits. Lose 3 saucers and you lose the round.",
		],
	},
	{
		"name": "Grey",
		"where": "Everyone on the team who isn't the Overlord. Greys start on the ground by their silo.",
		"steps": [["grey_jump", "Run, jump, drop"], ["grey_bank", "Bank a cow"], ["warrior", "Fight as a warrior"],
				["warrior_limits", "Warriors can't carry cows or drive"]],
		"rules": [
			"Run and jump. Hold {down} and press {jump} to drop through a plank.",
			"Greys do the farm work: carry cows to your silo, drive the tractor, and use Probe Stations and wormholes.",
			"Greys have no gun until they become warriors. One shot takes a Grey down, and it respawns after a short wait.",
			"Warriors can't pick up cows or drive the tractor.",
		],
	},
	{
		"name": "Cows",
		"where": "Cows graze in the pasture under the barn, and more keep wandering in.",
		"cards": [
			["cow_pick", "Touch a cow to pick it up, one at a time. Press {use} to put it down. Carrying one slows you."],
			["grey_bank", "Carry a cow onto your silo's ledge to bank it, or have your Overlord beam it in. Bank 12 to win the round."],
			["cow_wrong_silo", "A cow that lands in a silo counts for that silo's team, even the enemy's."],
			["cow_probe", "Your Overlord can beam a cow through a neutral or friendly Probe Station to double its value. Probed cows glow and are slower to carry."],
			["heist", "An enemy Grey who touches a cow in your Overlord's beam steals it."],
		],
	},
	{
		"name": "Tractor",
		"where": "Parked in the middle of the ground at the start of every round.",
		"cards": [
			["tr_board", "Press {use} next to the tractor to drive it. Warriors can't, and climbing on drops your cow."],
			["tr_sides", "The tractor drives slowly toward the driver's crop circle: left for Zeta, right for Kepler."],
			["tr_squash", "The tractor runs over enemy Greys in its way."],
			["tr_steal", "Press {jump} or {use} to hop off the tractor. It stops, and an enemy can drive it back."],
			["tr_shot", "The tractor's driver is exposed: one shot knocks them off."],
			["tr_flag", "Drive the tractor into your crop circle, the one with your flag, to win the round."],
		],
	},
	{
		"name": "Probe Stations",
		"where": "Three Probe Stations sit on the highest planks. Each starts neutral, with a white ring.",
		"cards": [
			["ov_claim", "An Overlord claims a station by touching it, and its ring turns their colour. Enemy stations can be taken the same way."],
			["station", "Bring a cow to a neutral or friendly station to become a warrior. The cow is used up."],
			["warrior", "Warriors use {fire} to shoot and hold {jump} in the air to hover, but can't carry cows or drive. Go down and the armour is gone."],
			["cow_probe", "Your Overlord can beam a cow through a station to double its value."],
			["st_locked", "Enemy stations don't work for you until your Overlord takes them back."],
			["ov_carry", "Climb the planks to reach the stations, or get beamed up by your Overlord."],
		],
	},
	{
		"name": "Wormholes",
		"where": "Two wormholes sit on low planks either side of the barn. Either team can use them.",
		"cards": [
			["wh_enter", "Bring a cow to a wormhole to run faster for the rest of the round. The cow is used up."],
			["wh_keep", "The boost stays even if you go down, but you only get it once."],
			["wh_fast", "Boosted Greys outrun everyone, though carrying a cow still slows them down."],
		],
	},
	{
		"name": "Combat",
		"where": "Overlords can always shoot. Greys can once they're warriors.",
		"cards": [
			["shot_range", "Shots fly straight, and only so far."],
			["grey_shot", "Greys go down in one hit, and drop what they carry."],
			["damage", "Saucers take 3 hits: they smoke after one and spark after two."],
			["wreck", "A downed saucer leaves a wreck you can stand on until its Overlord respawns."],
			["shield", "Anyone who respawns is shielded for a moment: shots pass through them and the tractor can't run them over."],
			["ov_down", "Down the enemy Overlord 3 times to win the round."],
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
	_add(list, content, "Controls", _controls())
	_add(list, content, "Farm map", _map())
	for e: Dictionary in ELEMENTS:
		_add(list, content, e["name"], _element(e))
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
	]:
		box.add_child(UI.label(line, 16, UI.DIM, true))
	return box


func _map() -> Control:
	var box := _section("Farm map", "Zeta Fleet (purple) holds the left side and Kepler Collective (green) the right. Each team's silo and crop circle are on its own side.")
	box.add_child(Pic.make("map", Vector2(CONTENT_W, CONTENT_W * Cfg.H / Cfg.W * 0.92)))
	return box


func _element(e: Dictionary) -> Control:
	var box := _section(e["name"], e["where"])
	if e.has("cards"):
		_rule_cards(box, e["cards"])
		return box
	var steps: Array = e["steps"]
	# Three to a row; four go two by two, so none get cramped.
	var row := GridContainer.new()
	row.columns = 2 if steps.size() == 4 else steps.size()
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 12)
	box.add_child(row)
	var w := (CONTENT_W - 12.0 * (row.columns - 1)) / row.columns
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
		cap.text = "[center]%s[/center]" % steps[i][1]
		v.add_child(cap)
		row.add_child(card)
	box.add_child(UI.spacer(2))
	for rule: String in e["rules"]:
		box.add_child(_rule_text(rule, 15))
	return box


## A card for each rule, three to a row: its picture over its words.
func _rule_cards(box: VBoxContainer, cards: Array) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	box.add_child(grid)
	var w := (CONTENT_W - 24.0) / 3.0
	for c: Array in cards:
		var card := _panel(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.1), 8)
		card.custom_minimum_size = Vector2(w, 0)
		var v := UI.column(6)
		card.add_child(v)
		v.add_child(Pic.make(c[0], Vector2(w - 16.0, 104)))
		v.add_child(_rule_text(c[1], 14))
		grid.add_child(card)


## A rule's words, with its controls named in gold (refilled on open()).
func _rule_text(rule: String, size: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.focus_mode = Control.FOCUS_NONE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_override("normal_font", UI.Art.body_font())
	r.add_theme_color_override("default_color", Color(1, 1, 1, 0.9))
	r.add_theme_constant_override("line_separation", 1)
	r.text = _fill(rule)
	_rules.append([r, rule])
	return r


func _controls() -> Control:
	var box := _section("Controls", "What each player presses. Change any of it in Settings, under Controls.")
	_keys = GridContainer.new()
	_keys.columns = 6
	_keys.add_theme_constant_override("h_separation", 26)
	_keys.add_theme_constant_override("v_separation", 10)
	box.add_child(_keys)
	box.add_child(UI.spacer(4))
	for line: String in [
		"Fire and use are the same button. Overlords and warriors shoot with it, and Greys use it to put down a cow or climb onto the tractor.",
		"Esc or Start opens the menu. F1 shows the controls during a match, and F3 hands your seat to a bot so you can watch (local games).",
		"To play with friends at the same machine, turn on 2nd player on the setup screen or in the lobby. Player 2 and extra gamepads can then join at any time.",
		"In the menus: the d-pad or stick moves, A presses, B goes back, and LB / RB switch tabs and sections.",
	]:
		box.add_child(UI.label(line, 16, UI.DIM, true))
	return box


func _fill_keys() -> void:
	for c in _keys.get_children():
		c.free()
	var rows := [
		["", "Move", "Jump", "Fire / use", "Beam", "Join"],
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


## A rule with each {control} named in gold: just its word, as the Controls
## section's table heads it (the keys themselves are there).
static func _fill(rule: String) -> String:
	var words := {}
	for k: String in ["move", "jump", "fire", "use", "beam", "down"]:
		words[k] = "[color=#%s]%s[/color]" % [KEY, k]
	return rule.format(words)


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
