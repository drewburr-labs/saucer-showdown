extends Control
## One looping picture on the How to play page: a few seconds of the game acted
## out with its own sprites. Nothing here touches the sim; each scene runs on
## its own clock and stays inside its rectangle.

const Cfg = preload("res://scripts/sim/config.gd")
const Art = preload("res://scripts/view/art.gd")
const WinScreen = preload("res://scripts/view/win_screen.gd")

const INK := Color("140f26")
const GOLD := Color("ffd84a")
const CYAN := Color("59d7ff")
const SKIN := Color("aab5c6")
const GREY_SCALE := WinScreen.GREY_SCALE
const US := 0 # the team the pictures show as yours
const THEM := 1

var kind := ""
var _t := 0.0


static func make(what: String, size: Vector2) -> Control:
	var p = load("res://scripts/ui/how_to_pic.gd").new()
	p.kind = what
	p.custom_minimum_size = size
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.clip_contents = true
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_t += delta
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_style_box(_backing(), Rect2(Vector2.ZERO, size))
	var mid := size * 0.5
	match kind:
		"military":
			WinScreen._warrior_icon(self, mid + Vector2(-10, -4), 1.35, US, _t)
		"economic":
			WinScreen._cow_icon(self, mid + Vector2(0, -6), 1.45, US, _t)
			_word(Vector2(w - 70, 34), "×12", 26, GOLD)
		"tractor":
			_crop_circle(Vector2(w - 34, h - 16), US)
			WinScreen._tractor_icon(self, mid + Vector2(-24, -10), 1.3, US, _t)
		"overlord":
			_overlord(w, h)
		"grey":
			_grey_scene(w, h)
		"station":
			_station_scene(w, h)
		"wormhole":
			_wormhole_scene(w, h)
		"probed":
			_ground(w, h)
			WinScreen._cow_icon(self, Vector2(w * 0.42, h * 0.52), 1.05, US, _t)
			_word(Vector2(w * 0.66, h * 0.5), "= 2 cows", 20, GOLD)
		"heist":
			_heist_scene(w, h)
		"damage":
			_damage_scene(w, h)
		"wreck":
			_wreck_scene(w, h)


func _backing() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("0b0a22")
	sb.set_corner_radius_all(10)
	return sb


# --- Scenes ----------------------------------------------------------------------

## The saucer bobs, beams a cow up off the ground, and fires now and then.
func _overlord(w: float, h: float) -> void:
	_ground(w, h)
	var cycle := 3.6
	var k := fmod(_t, cycle)
	var sp := Vector2(w * 0.42 + sin(_t * 0.9) * 10.0, 34.0 + sin(_t * 2.2) * 3.0)
	var floor_y := h - 14.0
	_beam(sp, floor_y, US)
	# The cow rises up the beam, rides under the saucer, then drops and starts over.
	var lift := clampf(k / 1.6, 0.0, 1.0)
	lift = 1.0 - pow(1.0 - lift, 2.0)
	var cy := lerpf(floor_y - 10.0, sp.y + 36.0, lift)
	var fade := 1.0 - clampf((k - 3.2) / 0.4, 0.0, 1.0)
	_cow(Vector2(sp.x, cy + (sin(_t * 5.0) * 1.5 if lift >= 1.0 else 0.0)), 0.8, sin(_t * 3.0) * 0.08, fade)
	_saucer(sp, 0.95, US)
	# A shot every 1.2 s, the way it's moving.
	var since := fmod(_t, 1.2)
	var fly := since / 0.35
	if fly < 1.0:
		var bx := sp + Vector2(40.0 + 120.0 * fly, 4.0)
		_bolt(bx, US, 1.0 - fly * fly)


## A Grey runs a cow across to the silo's ledge and banks it.
func _grey_scene(w: float, h: float) -> void:
	_ground(w, h)
	var cycle := 3.0
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var silo_x := w - 34.0
	_silo(Vector2(silo_x, gy), h, US)
	var run := clampf(k / 1.8, 0.0, 1.0)
	var x := lerpf(22.0, silo_x - 26.0, run)
	var hop := 0.0
	if run > 0.55 and run < 1.0:
		hop = sin((run - 0.55) / 0.45 * PI) * 30.0 # up onto the ledge
	var ledge := gy - 34.0 if run >= 1.0 else gy
	var feet := Vector2(x, minf(gy - hop, gy) if run < 1.0 else ledge)
	var a := 1.0 - clampf((k - 2.7) / 0.3, 0.0, 1.0)
	var carrying := k < 2.0
	_grey(feet, 1.25, US, _t * 11.0 if run < 1.0 else 0.0, false, a)
	if carrying:
		_carried(feet, 1.25)
	else:
		var up := clampf((k - 2.0) / 0.8, 0.0, 1.0)
		_word(Vector2(silo_x - 16.0, gy - 60.0 - 24.0 * up), "+1", 24, Color(GOLD, 1.0 - up * up))


## A Grey carries a cow into a Probe Station and comes out a warrior.
func _station_scene(w: float, h: float) -> void:
	_ground(w, h)
	var cycle := 4.0
	var k := fmod(_t, cycle)
	var sp := Vector2(w * 0.36, h * 0.5 - 2.0)
	_station(sp, US, 0.85)
	var gy := sp.y + 15.0
	if k < 1.7:
		var x := lerpf(-10.0, sp.x, clampf(k / 1.2, 0.0, 1.0))
		_grey(Vector2(x, gy), 0.95, US, _t * 11.0 if k < 1.2 else 0.0)
		_carried(Vector2(x, gy), 0.95)
	else:
		WinScreen._warrior_icon(self, sp + Vector2(10, -6), 0.85, US, k - 1.7)
	var flash := 1.0 - absf(k - 1.7) / 0.2
	if flash > 0.0:
		draw_circle(sp, 40.0 * flash, Color(1, 1, 1, 0.7 * flash), true, -1.0, true)


## A Grey carries a cow into a wormhole and zips off faster.
func _wormhole_scene(w: float, h: float) -> void:
	_ground(w, h)
	var cycle := 3.2
	var k := fmod(_t, cycle)
	var wp := Vector2(w * 0.32, h * 0.5)
	_wormhole(wp)
	var gy := wp.y + 14.0
	var x: float
	var fast := k > 1.5
	if k < 1.0:
		x = lerpf(-10.0, wp.x, k)
	elif k < 1.5:
		x = wp.x
	else:
		x = wp.x + (k - 1.5) * 220.0
	if fast:
		for i in 3:
			var ly := gy - 10.0 - i * 9.0
			draw_line(Vector2(x - 18.0 - 30.0, ly), Vector2(x - 18.0 - 8.0 * i, ly), Color(CYAN, 0.6), 3.0, true)
	_grey(Vector2(x, gy), 0.95, US, _t * (18.0 if fast else 11.0) if k < 1.0 or fast else 0.0)
	if k < 1.5:
		_carried(Vector2(x, gy), 0.95)


## An enemy Grey runs under your beam and snatches the cow out of it.
func _heist_scene(w: float, h: float) -> void:
	_ground(w, h)
	var cycle := 3.6
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var sp := Vector2(w * 0.3, 22.0 + sin(_t * 2.2) * 2.0)
	_beam(sp, gy, US)
	var hang := Vector2(sp.x, gy - 22.0 + sin(_t * 4.0) * 2.0)
	var grab := 1.4
	var x: float
	if k < grab:
		x = lerpf(w + 16.0, sp.x + 6.0, k / grab)
	else:
		x = sp.x + 6.0 + (k - grab) * 110.0
	var jump := sin(clampf((k - (grab - 0.3)) / 0.5, 0.0, 1.0) * PI) * 14.0
	var feet := Vector2(x, gy - jump)
	_grey(feet, 0.95, THEM, _t * 11.0, true)
	if k < grab:
		_cow(hang, 0.75, sin(_t * 3.0) * 0.08)
	else:
		_carried(feet, 0.95)
		var a := 1.0 - clampf((k - grab) / 0.8, 0.0, 1.0)
		_word(Vector2(sp.x + 26.0, hang.y - 14.0), "!", 30, Color(GOLD, a))
	_saucer(sp, 0.6, US)


## Three saucers: whole, smoking after one hit, sparking after two.
func _damage_scene(w: float, h: float) -> void:
	for i in 3:
		var p := Vector2(w * (0.18 + 0.32 * i), h * 0.44 + sin(_t * 2.0 + i) * 2.0)
		_saucer(p, 0.62, US)
		if i >= 1:
			for s in 3:
				var ph := fmod(_t * 0.9 + s / 3.0, 1.0)
				draw_circle(p + Vector2(8.0 - 8.0 * ph, -10.0 - 24.0 * ph), 3.0 + 5.0 * ph,
						Color(0.55, 0.55, 0.6, 0.6 * (1.0 - ph)), true, -1.0, true)
		if i >= 2:
			for s in 4:
				var ph := fmod(_t * 3.1 + s * 0.27, 1.0)
				var ang := s * 1.7 + floorf(_t * 3.1 + s * 0.27) * 2.3
				var dir := Vector2(cos(ang), sin(ang) * 0.6 - 0.4)
				var a := p + Vector2(-6, 2) + dir * 16.0 * ph
				draw_line(a, a + dir * 5.0, Color(1.0, 0.85, 0.3, 1.0 - ph), 2.0, true)
		# What's left of its hull.
		for pip in Cfg.OV_HP:
			var on := pip < Cfg.OV_HP - i
			var r := Rect2(p.x - 18.0 + pip * 13.0, h - 22.0, 10.0, 8.0)
			draw_rect(r, Cfg.TEAM_COLORS[US] if on else Color(1, 1, 1, 0.15))


## A wreck on the ground, and a Grey bouncing on it.
func _wreck_scene(w: float, h: float) -> void:
	_ground(w, h)
	var gy := h - 14.0
	var wp := Vector2(w * 0.5, gy - 12.0)
	WinScreen._tex(self, "wreck", THEM, wp, Vector2(40, 24), 0.95, 0.1)
	var top := wp.y - 8.0 * 0.95 - 2.0
	var ph := fmod(_t, 1.1) / 1.1
	var jump := sin(ph * PI) * 16.0
	_grey(Vector2(wp.x - 4.0, top - jump), 0.95, US, 0.0)
	for i in 3: # smoke still rising from it
		var s := fmod(_t * 0.6 + i / 3.0, 1.0)
		draw_circle(wp + Vector2(18.0 + 6.0 * s, -8.0 - 34.0 * s), 3.0 + 5.0 * s,
				Color(0.5, 0.5, 0.55, 0.45 * (1.0 - s)), true, -1.0, true)


# --- Pieces ----------------------------------------------------------------------

func _ground(w: float, h: float) -> void:
	draw_rect(Rect2(0, h - 14.0, w, 14.0), Color("2a2140"))
	draw_line(Vector2(0, h - 14.0), Vector2(w, h - 14.0), Color("4f7a3a"), 3.0)


func _word(pos: Vector2, s: String, sz: int, c: Color) -> void:
	var f := Art.title_font()
	draw_string_outline(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 6, Color(INK, c.a))
	draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, c)


func _saucer(p: Vector2, sc: float, team: int) -> void:
	WinScreen._tex(self, "saucer", team, p, Vector2(44, 30), sc)


func _beam(p: Vector2, bottom: float, team: int) -> void:
	var c: Color = Cfg.TEAM_COLORS[team].lightened(0.5)
	p += Vector2(0, 8)
	var hw := 30.0
	draw_polygon(PackedVector2Array([p + Vector2(-8, 0), p + Vector2(8, 0), Vector2(p.x + hw, bottom), Vector2(p.x - hw, bottom)]),
			PackedColorArray([Color(c, 0.45), Color(c, 0.45), Color(c, 0.06), Color(c, 0.06)]))
	for k in 3:
		var ph := fmod(_t * 0.9 + k / 3.0, 1.0)
		var y := lerpf(bottom, p.y + 6.0, ph)
		draw_set_transform(Vector2(p.x, y), 0.0, Vector2(1.0, 0.22))
		draw_arc(Vector2.ZERO, lerpf(hw, 8.0, ph), 0.0, TAU, 24, Color(c, 0.5 * sin(ph * PI)), 3.0, true)
		draw_set_transform(Vector2.ZERO)


func _bolt(p: Vector2, team: int, a: float) -> void:
	var c: Color = Cfg.TEAM_COLORS[team]
	draw_line(p - Vector2(14, 0), p, Color(c.lightened(0.5), 0.9 * a), 4.0, true)
	draw_circle(p, 3.0, Color(1, 1, 1, a), true, -1.0, true)


func _cow(p: Vector2, sc: float, rot := 0.0, a := 1.0) -> void:
	WinScreen._tex(self, "cow", -1, p, Vector2(22, 22), sc, rot, Color(1, 1, 1, a))


## A cow held over a Grey's head, as it carries one.
func _carried(feet: Vector2, sc: float) -> void:
	_cow(feet + Vector2(0, -44.0) * sc, 0.62 * sc, sin(_t * 8.0) * 0.06)


## A Grey standing at `feet`; `walk` is its stride's phase (0 for standing).
func _grey(feet: Vector2, sc: float, team: int, walk: float, face_left := false, a := 1.0) -> void:
	var c: Color = Cfg.TEAM_COLORS[team]
	var g := sc * GREY_SCALE
	var moving := walk != 0.0
	var bob := -absf(sin(walk)) * 1.5 if moving else 0.0
	for side in [-1.0, 1.0]:
		var swing: float = sin(walk + (PI if side > 0.0 else 0.0)) * 4.0 if moving else 0.0
		var hip := feet + Vector2(side * 3.5, -7.0 + bob) * g
		var foot := feet + Vector2(side * 3.5 + swing, 0.0) * g
		draw_line(hip, foot, Color(INK, a), 6.0 * sc, true)
		draw_line(hip, foot, Color(c.darkened(0.45), a), 3.2 * sc, true)
	var body := feet + Vector2(0, -15.0 + bob) * g
	if face_left:
		draw_set_transform(body, 0.0, Vector2(-g / Art.RS, g / Art.RS))
		draw_texture(Art.tex("grey", team), -Vector2(18, 24) * Art.RS, Color(1, 1, 1, a))
		draw_set_transform(Vector2.ZERO)
	else:
		WinScreen._tex(self, "grey", team, body, Vector2(18, 24), g, 0.0, Color(1, 1, 1, a))


## Your team's silo wall with its ledge, standing on the ground at `base`.
func _silo(base: Vector2, h: float, team: int) -> void:
	var c: Color = Cfg.TEAM_COLORS[team]
	var r := Rect2(base.x - 6.0, 10.0, 46.0, base.y - 10.0)
	draw_rect(r, c.darkened(0.45))
	draw_rect(Rect2(r.position.x, r.position.y, 8.0, r.size.y), c.darkened(0.2))
	draw_rect(Rect2(base.x - 22.0, base.y - 38.0, 22.0, 6.0), c.lightened(0.2))
	draw_arc(Vector2(base.x + 17.0, 10.0), 23.0, PI, TAU, 20, c, 4.0, true)


## A Probe Station claimed by `team`, as the arena draws one.
func _station(p: Vector2, team: int, sc: float) -> void:
	var rim: Color = Cfg.TEAM_COLORS[team]
	WinScreen._tex(self, "station", -1, p, Vector2(40, 36), sc)
	var r := Cfg.GATE_RADIUS * sc
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	draw_circle(p, r - 3.0, Color(rim, 0.12 + 0.06 * pulse), true, -1.0, true)
	draw_arc(p, r, 0.0, TAU, 40, INK, 6.0, true)
	draw_arc(p, r, 0.0, TAU, 40, rim, 3.5, true)
	draw_arc(p, r - 5.0, _t * 1.5, _t * 1.5 + PI * 1.3, 24, Color(rim, 0.6), 2.0, true)


func _wormhole(p: Vector2) -> void:
	var r := Cfg.GATE_RADIUS
	draw_circle(p, r + 3.0, INK, true, -1.0, true)
	draw_circle(p, r, Color("061224"), true, -1.0, true)
	_spin("swirl", p, _t * 2.4, 0.78, Color(CYAN, 0.9))
	_spin("swirl", p, -_t * 1.5 + 1.0, 0.5, Color(Color("b48cff"), 0.8))
	draw_circle(p, 4.0, Color.WHITE, true, -1.0, true)
	draw_arc(p, r + 1.0, 0.0, TAU, 40, Color(CYAN, 0.8), 2.5, true)


func _spin(name: String, p: Vector2, rot: float, sc: float, mod: Color) -> void:
	WinScreen._tex(self, name, -1, p, Vector2(32, 32), sc, rot, mod)


## The crop circle the tractor is heading for.
func _crop_circle(p: Vector2, team: int) -> void:
	var c: Color = Cfg.TEAM_COLORS[team]
	var pulse := 0.6 + 0.4 * sin(_t * 3.0)
	draw_set_transform(p, 0.0, Vector2(1.0, 0.3))
	draw_circle(Vector2.ZERO, 30.0, Color(c, 0.25 * pulse), true, -1.0, true)
	draw_arc(Vector2.ZERO, 30.0, 0.0, TAU, 32, c, 3.0, true)
	draw_arc(Vector2.ZERO, 18.0, 0.0, TAU, 24, Color(c, 0.7), 2.0, true)
	draw_set_transform(Vector2.ZERO)
