extends Control
## One looping picture on the How to play page: a few seconds of the game acted
## out with its own sprites, drawn the way the arena draws them. Nothing here
## touches a running sim; each scene runs on its own clock inside its rectangle.
## The "map" picture draws the farm itself from MapData, with labels.
##
## Scenes play out left to right, so "your" team is Kepler (green), whose silo,
## crop circle and tractor run are on the right; Zeta (purple) is the enemy.

const Cfg = preload("res://scripts/sim/config.gd")
const Art = preload("res://scripts/view/art.gd")
const WinScreen = preload("res://scripts/view/win_screen.gd")
const MapData = preload("res://scripts/sim/map_data.gd")
const ArenaView = preload("res://scripts/view/arena_view.gd")
## Where a damaged saucer shows its hits: the arena's own spots.
const SCORCHES := ArenaView.SCORCHES

const INK := Color("140f26")
const GOLD := Color("ffd84a")
const CYAN := Color("59d7ff")
const NEUTRAL := Color("c9d6ff") # an unclaimed station's ring
const PROBE_GREEN := Color("b8ff4a") # a probed cow's antenna, as the arena draws it
const GREY_SCALE := WinScreen.GREY_SCALE
const US := 1
const THEM := 0

var kind := ""
var _t := 0.0
static var _farm: MapData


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
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("0b0a22")
	sb.set_corner_radius_all(10)
	draw_style_box(sb, Rect2(Vector2.ZERO, size))
	if kind != "map" and kind not in ["military", "economic", "damage"]:
		_ground(w, h)
	if has_method("_" + kind):
		call("_" + kind, w, h)


# --- The goal -----------------------------------------------------------------------

func _military(w: float, h: float) -> void:
	WinScreen._warrior_icon(self, Vector2(w * 0.5 - 10.0, h * 0.5 - 4.0), 1.3, US, _t)


func _economic(w: float, h: float) -> void:
	# A plain cow: any cow banks. (The probed kind gets its own picture under Cows.)
	_cow_walking(Vector2(w * 0.5, h * 0.5 - 4.0), 1.4, _t * 5.0)
	_word(Vector2(w - 62.0, 32.0), "×12", 24, GOLD)


func _tractor(w: float, h: float) -> void:
	var gy := h - 14.0
	_crop_flag(Vector2(w - 44.0, gy), US, 0.75)
	WinScreen._tractor_icon(self, Vector2(w * 0.38, gy - 46.0), 1.15, US, _t)


# --- Overlord ----------------------------------------------------------------------

## The saucer sweeps back and forth, shooting the way it's going.
func _ov_fly(w: float, h: float) -> void:
	var s := sin(_t * 0.9)
	var sp := Vector2(w * 0.5 + s * w * 0.3, 34.0 + sin(_t * 2.3) * 4.0)
	var dir := signf(cos(_t * 0.9))
	_saucer(sp, 0.8, US)
	var since := fmod(_t, 0.7)
	var fly := since / 0.4
	if fly < 1.0:
		_bolt(sp + Vector2(dir * (36.0 + 110.0 * fly), 6.0), dir, US, 1.0 - fly * fly)
	# An enemy Grey on the ground, ducking the fire.
	_grey(Vector2(w * 0.5 + sin(_t * 0.6 + 2.0) * w * 0.35, h - 14.0), 0.9, THEM, _t * 10.0)


## An enemy saucer shoots; ours raises its shield just in time, and the shot
## stops at it.
func _ov_shield(w: float, h: float) -> void:
	var k := fmod(_t, 2.0)
	var sp := Vector2(w * 0.72, h * 0.42 + sin(_t * 2.0) * 2.0)
	var foe := Vector2(w * 0.18, sp.y)
	var r := Cfg.GUARD_RADIUS * 0.8
	_saucer(foe, 0.7, THEM)
	_saucer(sp, 0.7, US)
	var c: Color = Cfg.TEAM_COLORS[US].lightened(0.45)
	var fly := (k - 0.3) / 0.6
	if fly >= 0.0 and fly < 1.0:
		_bolt(Vector2(lerpf(foe.x + 32.0, sp.x - r, fly), sp.y), 1.0, THEM, 1.0)
	var up := (k - 0.7) / Cfg.GUARD_TIME
	if up >= 0.0 and up < 1.0:
		draw_circle(sp, r, Color(c, 0.22), true, -1.0, true)
		draw_arc(sp, r, 0.0, TAU, 40, c, 1.5 + 3.0 * (1.0 - up), true)
	var hit := (k - 0.9) / 0.3
	if hit >= 0.0 and hit < 1.0:
		draw_circle(sp - Vector2(r, 0), 12.0 * (1.0 - hit), Color(1, 1, 1, 0.8 * (1.0 - hit)), true, -1.0, true)


## The saucer lifts a teammate off the ground and drops it on a high plank.
func _ov_carry(w: float, h: float) -> void:
	var cycle := 4.2
	var k := fmod(_t, cycle)
	var cow := int(floorf(_t / cycle)) % 2 == 1 # every other loop it carries a cow instead
	var gy := h - 14.0
	var deck_y := gy - 14.0
	_plank(w * 0.62, w * 0.97, deck_y)
	var x0 := w * 0.24
	var x1 := w * 0.8
	var release := 2.7
	var sx := lerpf(x0, x1, _smooth((k - 1.4) / 1.2))
	var sy := 21.0 + sin(_t * 2.2) * 2.0
	if k > release: # let go, and fly off up and away
		var off := (k - release)
		sx = x1 + off * off * 120.0
		sy -= off * 18.0
	var sp := Vector2(sx, sy)
	var beaming := k < release
	# Where its cargo hangs under the beam, and where it lands: a Grey by its
	# feet, a cow by its middle.
	var hang := sp.y + (52.0 if not cow else 40.0)
	var ground := gy if not cow else gy - 10.0
	var land := deck_y if not cow else deck_y - 10.0
	var at: Vector2
	if k < 0.4:
		at = Vector2(x0, ground)
	elif k < 1.4:
		at = Vector2(x0, lerpf(ground, hang, _smooth((k - 0.4) / 1.0)))
	elif beaming:
		at = Vector2(sx, hang)
	else:
		var f := clampf((k - release) / 0.25, 0.0, 1.0)
		at = Vector2(x1, lerpf(hang, land, f * f))
	if beaming:
		_beam(sp, gy, US)
	var a := 1.0 - clampf((k - 3.9) / 0.3, 0.0, 1.0)
	if cow:
		_cow(at, 0.75, sin(_t * 3.0) * 0.08 if beaming and k > 0.4 else 0.0, a)
	else:
		_grey(at, 0.85, US, 0.0, false, a)
	_saucer(sp, 0.6, US)


## The saucer flies through a neutral station, which turns its colour.
func _ov_claim(w: float, h: float) -> void:
	var cycle := 3.4
	var k := fmod(_t, cycle)
	var st := Vector2(w * 0.55, h * 0.52)
	_plank(st.x - 48.0, st.x + 48.0, st.y + 24.0)
	var touch := 1.3
	_station_at(st, US if k >= touch else -1, 0.9)
	var sp := Vector2(lerpf(-30.0, w + 40.0, k / 2.6), st.y - 12.0 + sin(_t * 3.0) * 2.0)
	if k < 2.8:
		_saucer(sp, 0.55, US)
	var burst := (k - touch) / 0.5
	if burst > 0.0 and burst < 1.0:
		draw_arc(st, 20.0 + 26.0 * burst, 0.0, TAU, 32, Color(Cfg.TEAM_COLORS[US].lightened(0.3), 1.0 - burst), 4.0, true)


# --- Grey --------------------------------------------------------------------------

## A Grey runs, jumps up onto a plank, then drops back down through it.
func _grey_jump(w: float, h: float) -> void:
	var cycle := 3.6
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var py := gy - 40.0
	_plank(w * 0.42, w * 0.86, py)
	var feet: Vector2
	var walk := 0.0
	if k < 0.8:
		feet = Vector2(lerpf(16.0, w * 0.34, k / 0.8), gy)
		walk = _t * 11.0
	elif k < 1.3:
		var j := (k - 0.8) / 0.5
		feet = Vector2(lerpf(w * 0.34, w * 0.54, j), lerpf(gy, py, j) - sin(j * PI) * 10.0)
	elif k < 2.4:
		feet = Vector2(lerpf(w * 0.54, w * 0.68, clampf((k - 1.3) / 0.5, 0.0, 1.0)), py)
		walk = _t * 11.0 if k < 1.8 else 0.0
	elif k < 2.8:
		var d := (k - 2.4) / 0.4
		feet = Vector2(w * 0.68, lerpf(py, gy, d * d))
	else:
		feet = Vector2(w * 0.68, gy)
	if k > 1.9 and k < 2.9:
		# Beside the Grey, not over it, so it stays inside the picture.
		var label := "down + jump"
		var tw := Art.title_font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		_word(Vector2(w * 0.68 - 22.0 - tw, py - 14.0), label, 16, Color(GOLD, 1.0 - clampf((k - 2.6) / 0.3, 0.0, 1.0)))
	_grey(feet, 0.95, US, walk)


## Banking, both ways in turn: a Grey carries a cow onto the silo ledge,
## then the saucer beams one in.
func _grey_bank(w: float, h: float) -> void:
	var k := fmod(_t, 6.4)
	if k < 3.0:
		_bank_by_grey(w, h, k)
	else:
		_bank_by_beam(w, h, k - 3.0)


func _bank_by_grey(w: float, h: float, k: float) -> void:
	var gy := h - 14.0
	var silo_x := w - 34.0
	var ledge := gy - 24.0
	_silo(Vector2(silo_x, gy), US)
	var run := clampf(k / 1.8, 0.0, 1.0)
	var x := lerpf(22.0, silo_x - 20.0, run)
	var hop := sin(clampf((run - 0.6) / 0.4, 0.0, 1.0) * PI * 0.5) * 24.0
	var feet := Vector2(x, gy - hop if run < 1.0 else ledge)
	var a := 1.0 - clampf((k - 2.7) / 0.3, 0.0, 1.0)
	_grey(feet, 0.95, US, _t * 11.0 if run < 1.0 else 0.0, false, a)
	if k < 2.0:
		_carried(feet, 0.95)
	else:
		var up := clampf((k - 2.0) / 0.8, 0.0, 1.0)
		# Beside the Grey on the ledge, rising a little, so it stays inside the picture.
		_word(Vector2(silo_x - 70.0, ledge - 6.0 - 22.0 * up), "+1", 24, Color(GOLD, 1.0 - up * up))


## A warrior jumps, hovers on its jets while jump is held (only then does
## "hold jump" show) and its fuel bar runs down, lets go and drops, and the bar
## refills as it lands. It fires all the while.
func _warrior(w: float, h: float) -> void:
	var cycle := 2.8
	var k := fmod(_t, cycle)
	var top := 32.0
	var lift := 0.0
	var hovering := false
	var holding := k < 1.5 # jump is held from take-off until it lets go
	if k < 0.4: # the jump
		lift = top * sin(k / 0.4 * PI * 0.5)
	elif k < 1.5: # still holding: the jets keep it up
		lift = top + sin((k - 0.4) * 6.0) * 1.5
		hovering = true
	elif k < 1.85: # let go: it falls
		var f := (k - 1.5) / 0.35
		lift = top * (1.0 - f * f)
	var p := Vector2(w * 0.34, h - 14.0 - 21.0 - lift)
	if hovering:
		for i in 3:
			var ph := fmod(_t * 4.0 + i / 3.0, 1.0)
			var jet := p + Vector2(-9.0, 26.0) + Vector2(0, 14.0 * ph)
			draw_circle(jet, 4.0 * (1.0 - ph) + 1.0, Color(CYAN, 0.7 * (1.0 - ph)), true, -1.0, true)
	WinScreen._warrior_icon(self, p, 0.95, US, _t)
	var bar := p + Vector2(-8.5, -28.0) # over its helmet, as in the arena
	var fuel := clampf(1.0 - (k - 0.4) / 1.15, 0.05, 1.0)
	if k < 1.85:
		ArenaView.fuel_bar(self, bar, fuel, _t)
	elif k - 1.85 < ArenaView.REFILL_SHOW:
		ArenaView.refill_bar(self, bar, fuel, k - 1.85)
	if holding:
		var a := minf(1.0, minf(k / 0.08, (1.5 - k) / 0.12))
		_word(Vector2(w * 0.6, 30.0), "hold jump", 16, Color(GOLD, 0.9 * a))


# --- Cows --------------------------------------------------------------------------

## A Grey walks up to a grazing cow and lifts it overhead.
func _cow_pick(w: float, h: float) -> void:
	var cycle := 3.2
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var cow_x := w * 0.62
	var reach := 0.9 * (Cfg.GREY_HALF.x + Cfg.COW_HALF.x)
	var feet: Vector2
	if k < 1.2:
		feet = Vector2(lerpf(14.0, cow_x - reach, k / 1.2), gy)
	else:
		feet = Vector2(lerpf(cow_x - reach, 14.0, clampf((k - 1.5) / 1.5, 0.0, 1.0)), gy)
	var moving := k < 1.2 or k > 1.5
	var a := 1.0 - clampf((k - 2.9) / 0.3, 0.0, 1.0)
	_grey(feet, 1.0, US, _t * 10.0 if moving else 0.0, k > 1.5, a)
	if k < 1.2:
		_cow_walking(Vector2(cow_x + sin(_t * 0.7) * 6.0, gy - 12.0), 0.95, _t * 2.0)
	else:
		var up := clampf((k - 1.2) / 0.25, 0.0, 1.0)
		var held := feet + Vector2(0, -44.0)
		var from := Vector2(cow_x, gy - 12.0)
		if up < 1.0:
			_cow(from.lerp(held, up), 0.95 * lerpf(1.0, 0.65, up))
		else:
			_carried(feet, 1.0, a)
	if k > 0.9 and k < 1.7:
		_word(Vector2(cow_x - 58.0, gy - 66.0), "use", 18, GOLD)


## The saucer drags a cow through a station, and the cow comes out glowing.
func _cow_probe(w: float, h: float) -> void:
	var cycle := 3.6
	var k := fmod(_t, cycle)
	var st := Vector2(w * 0.5, h * 0.62)
	_station_at(st, US, 0.9)
	var sx := lerpf(-10.0, w + 30.0, k / 3.2)
	var sp := Vector2(sx, 14.0)
	_beam(sp, h - 14.0, US)
	var cow := Vector2(sx, st.y)
	var probed := sx >= st.x
	if probed:
		var pulse := 0.8 + 0.2 * sin(_t * 5.0)
		for i in 4:
			draw_circle(cow, (30.0 - i * 6.0), Color(Cfg.TEAM_COLORS[US].lightened(0.3), 0.08 * pulse), true, -1.0, true)
	_cow(cow, 0.75, sin(_t * 3.0) * 0.08, 1.0, probed)
	_saucer(sp, 0.55, US)
	var since := (sx - st.x) / 60.0
	if since > 0.0 and since < 1.0:
		draw_circle(st, 30.0 * (1.0 - since), Color(1, 1, 1, 0.6 * (1.0 - since)), true, -1.0, true)
	if probed:
		_word(Vector2(minf(cow.x + 22.0, w - 40.0), cow.y - 18.0), "×2", 20, GOLD)


# --- Tractor -----------------------------------------------------------------------

## A Grey walks up to the parked tractor and climbs on.
func _tr_board(w: float, h: float) -> void:
	var cycle := 3.4
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var o := Vector2(w * 0.62, gy - Cfg.TRACTOR_HALF.y * 0.95)
	var sc := 0.95
	if k < 1.4:
		_tractor_parked(o, sc)
		var x := lerpf(10.0, o.x - 46.0, minf(k / 1.1, 1.0))
		var feet := Vector2(x, gy)
		var j := (k - 1.1) / 0.3
		if j > 0.0:
			feet = Vector2(lerpf(o.x - 46.0, o.x, j), lerpf(gy, o.y - 14.0 * sc, j) - sin(j * PI) * 20.0)
		_grey(feet, sc, US, _t * 11.0 if k < 1.1 else 0.0)
		if k > 0.9:
			_word(Vector2(o.x - 70.0, o.y - 50.0), "use", 18, GOLD)
	else:
		WinScreen._tractor_icon(self, o - Vector2(0, 17.0) * sc, sc, US, _t)


## The tractor rolls along and flattens an enemy Grey in front of it.
func _tr_squash(w: float, h: float) -> void:
	var cycle := 3.0
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var sc := 0.85
	var foe := w * 0.72
	var hit_x := foe - (Cfg.TRACTOR_HALF.x + 4.0) * sc
	var impact := 0.9 # seconds into the loop: soon, so there's little waiting for it
	var speed := w * 0.1
	var x := hit_x + (k - impact) * speed
	var o := Vector2(x, gy - Cfg.TRACTOR_HALF.y * sc)
	if k < impact:
		_grey(Vector2(foe, gy), 0.85, THEM, 0.0, true)
	else:
		_poof(Vector2(foe, gy - 16.0), (k - impact) / 0.6)
	WinScreen._tractor_icon(self, o - Vector2(0, 17.0) * sc, sc, US, _t)


## The tractor rolls into the crop circle by your flag.
func _tr_flag(w: float, h: float) -> void:
	var cycle := 3.8
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var circle := Vector2(w * 0.74, gy)
	_crop_flag(circle, US, 0.8, true, false)
	var sc := 0.8
	var x := lerpf(w * 0.1, circle.x, _smooth(k / 2.2))
	WinScreen._tractor_icon(self, Vector2(x, gy - Cfg.TRACTOR_HALF.y * sc - 17.0 * sc), sc, US, _t if k < 2.2 else 0.0)
	_crop_flag(circle, US, 0.8, false, true) # the flag in front, so the tractor never hides it
	if k > 2.2:
		var p := clampf((k - 2.2) / 0.3, 0.0, 1.0)
		_word(Vector2(w * 0.5 - 30.0, 34.0), "WIN!", int(14 + 14 * p), GOLD)
		for i in 6:
			var ang := TAU * i / 6.0 + k
			var d := 20.0 + 30.0 * fmod(k - 2.2, 0.8) / 0.8
			draw_circle(circle + Vector2(0, -30) + Vector2.from_angle(ang) * d, 2.5, Color(GOLD, 0.8), true, -1.0, true)


# --- Stations and wormholes --------------------------------------------------------

## A Grey carries a cow into a station and comes out a warrior.
func _station(w: float, h: float) -> void:
	var cycle := 4.0
	var k := fmod(_t, cycle)
	var st := Vector2(w * 0.36, h * 0.48)
	_plank(st.x - 60.0, st.x + 60.0, st.y + 24.0)
	_station_at(st, US, 0.9)
	var gy := st.y + 24.0
	if k < 1.7:
		var x := lerpf(-10.0, st.x, clampf(k / 1.2, 0.0, 1.0))
		_grey(Vector2(x, gy), 0.9, US, _t * 11.0 if k < 1.2 else 0.0)
		_carried(Vector2(x, gy), 0.9)
	else:
		WinScreen._warrior_icon(self, Vector2(st.x + 9.0, gy - 21.0 * 0.85), 0.85, US, k - 1.7)
	var flash := 1.0 - absf(k - 1.7) / 0.2
	if flash > 0.0:
		draw_circle(st, 40.0 * flash, Color(1, 1, 1, 0.7 * flash), true, -1.0, true)


## A Grey stands in a wormhole, the cow it carries spirals in, and it zips away.
func _wh_enter(w: float, h: float) -> void:
	var cycle := 3.4
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var wp := Vector2(w * 0.34, gy - 24.0)
	_wormhole(wp)
	var x: float
	if k < 1.0:
		x = lerpf(-10.0, wp.x, k)
	elif k < 1.6:
		x = wp.x
	else:
		x = wp.x + (k - 1.6) * 230.0
	var fast := k >= 1.6
	if fast:
		for i in 3:
			var ly := gy - 10.0 - i * 9.0
			draw_line(Vector2(x - 50.0, ly), Vector2(x - 16.0 - 6.0 * i, ly), Color(CYAN, 0.6), 3.0, true)
	_grey(Vector2(x, gy), 0.9, US, _t * (18.0 if fast else 11.0) if k < 1.0 or fast else 0.0)
	if k < 1.0:
		_carried(Vector2(x, gy), 0.9)
	elif k < 1.6:
		var s := (k - 1.0) / 0.6
		var held := Vector2(x, gy) + Vector2(0, -44.0 * 0.9)
		var spot := held.lerp(wp, s)
		WinScreen._tex(self, "cow", -1, spot, Vector2(22, 22), 0.55 * (1.0 - s), s * 9.0)


## Two Greys race: the boosted one pulls ahead.
func _wh_fast(w: float, h: float) -> void:
	var speed0 := 140.0
	var finish := w - 100.0 # the labels sit past the finish
	var cycle := (finish - 16.0) / (speed0 * 1.35) + 0.5
	var k := fmod(_t, cycle)
	var lanes := [h - 14.0, h - 62.0]
	_plank(0.0, w, lanes[1])
	for i in 2:
		var speed := 1.35 if i == 1 else 1.0
		var x := minf(16.0 + k * speed0 * speed, finish)
		var gy: float = lanes[i]
		if i == 1:
			for s in 3:
				var ly := gy - 10.0 - s * 9.0
				draw_line(Vector2(x - 46.0, ly), Vector2(x - 16.0 - 6.0 * s, ly), Color(CYAN, 0.6), 3.0, true)
		_grey(Vector2(x, gy), 0.85, US, _t * (14.0 if i == 1 else 10.0))
		_word(Vector2(w - 84.0, gy - 12.0), "boosted" if i == 1 else "normal", 15, Color(CYAN if i == 1 else Color.WHITE, 0.8))


# --- Combat ------------------------------------------------------------------------

## A warrior shoots an enemy Grey carrying a cow, which drops to the ground.
func _grey_shot(w: float, h: float) -> void:
	var cycle := 3.2
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var sc := 0.85
	var wp := Vector2(w * 0.2, gy - 22.0 * sc)
	WinScreen._warrior_icon(self, wp, sc, US, 0.5) # held still: this scene times its own shot
	var g := sc * GREY_SCALE
	var muzzle := wp + Vector2(-9, 22) * sc + Vector2(11.0, -15.0) * g + Vector2(22, -3) * sc
	var foe_x := lerpf(w * 0.95, w * 0.66, clampf(k / 1.2, 0.0, 1.0))
	var shot := 0.9
	var reach := 0.35
	var fly := (k - shot) / reach
	if fly > -0.1 and fly < 0.0:
		draw_circle(muzzle, 5.0, Color(Cfg.TEAM_COLORS[US].lightened(0.6), 0.85), true, -1.0, true)
	if fly >= 0.0 and fly < 1.0:
		_bolt(muzzle.lerp(Vector2(foe_x, muzzle.y), fly), 1.0, US, 1.0)
	if fly < 1.0:
		_grey(Vector2(foe_x, gy), 0.9, THEM, _t * 10.0 if k < 1.2 else 0.0, true)
		_carried(Vector2(foe_x, gy), 0.9)
	else:
		var since := (k - shot - reach)
		_poof(Vector2(foe_x, gy - 16.0), since / 0.5)
		var fall := clampf(since / 0.4, 0.0, 1.0)
		var top := gy - 44.0 * 0.9
		_cow(Vector2(foe_x + 12.0 * fall, lerpf(top, gy - 10.0, fall * fall)), lerpf(0.56, 0.75, fall), fall * 0.2)


## Three saucers: whole, then holed once and smoking, then holed twice,
## sparking and wobbling, as the arena draws a damaged one.
func _damage(w: float, h: float) -> void:
	for i in 3:
		var p := Vector2(w * (0.18 + 0.32 * i), h * 0.44 + sin(_t * 2.0 + i) * 2.0)
		_saucer_damaged(p, 0.62, US, i, i * 1.3)
		for pip in Cfg.OV_HP:
			var on := pip < Cfg.OV_HP - i
			draw_rect(Rect2(p.x - 18.0 + pip * 13.0, h - 26.0, 10.0, 8.0), Cfg.TEAM_COLORS[US] if on else Color(1, 1, 1, 0.15))
		_word(Vector2(p.x - 26.0, h - 6.0), ["3 left", "2 left", "1 left"][i], 13, Color(1, 1, 1, 0.6))


## A wreck on the ground, and a Grey bouncing on it.
func _wreck(w: float, h: float) -> void:
	var gy := h - 14.0
	var wp := Vector2(w * 0.5, gy - 12.0)
	WinScreen._tex(self, "wreck", THEM, wp, Vector2(40, 24), 0.95, 0.1)
	var top := wp.y - 8.0 * 0.95 - 2.0
	var ph := fmod(_t, 1.1) / 1.1
	_grey(Vector2(wp.x - 4.0, top - sin(ph * PI) * 18.0), 0.95, US, 0.0)
	for i in 3:
		var s := fmod(_t * 0.6 + i / 3.0, 1.0)
		draw_circle(wp + Vector2(18.0 + 6.0 * s, -8.0 - 34.0 * s), 3.0 + 5.0 * s,
				Color(0.5, 0.5, 0.55, 0.45 * (1.0 - s)), true, -1.0, true)


## The saucer banks a cow by beaming it into the silo.
func _ov_bank(w: float, h: float) -> void:
	_bank_by_beam(w, h, fmod(_t, 3.4))


## A warrior walks over a cow and up to the tractor: it can't pick up the one
## or climb onto the other.
func _warrior_limits(w: float, h: float) -> void:
	var cycle := 4.0
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var cow_x := w * 0.36
	var tr := Vector2(w * 0.8, gy - Cfg.TRACTOR_HALF.y * 0.8)
	_tractor_parked(tr, 0.8)
	_cow_walking(Vector2(cow_x + sin(_t * 0.7) * 4.0, gy - 12.0), 0.85, _t * 2.0)
	var stop := tr.x - 44.0
	var x := minf(lerpf(-12.0, stop, k / 2.6), stop)
	var feet := Vector2(x, gy)
	_warrior_walking(feet, 0.9, US, _t * 11.0 if x < stop else 0.0)
	# A cross over each as the warrior gets to it.
	var at_cow := clampf(1.0 - absf(x - cow_x) / 30.0, 0.0, 1.0)
	if at_cow > 0.0:
		_no(Vector2(cow_x, gy - 42.0), at_cow)
	if x >= stop - 1.0 and k < cycle - 0.2:
		_no(tr + Vector2(0, -46.0), clampf((k - 2.6) / 0.2, 0.0, 1.0))


## A Grey in warrior armour with its ray gun, walking (`walk` is its stride).
func _warrior_walking(feet: Vector2, sc: float, team: int, walk: float, face_left := false) -> void:
	_grey(feet, sc, team, walk, face_left)
	var g := sc * GREY_SCALE
	var bob := -absf(sin(walk)) * 1.5 if walk != 0.0 else 0.0
	var body := feet + Vector2(0, -15.0 + bob) * g
	_texf("warrior", team, body, Vector2(18, 24), g, face_left)
	_texf("raygun", team, body + Vector2(-9.0 if face_left else 9.0, 2.0) * g, Vector2(5, 7), sc * 0.9, face_left)


## A red cross: "can't".
func _no(p: Vector2, a: float) -> void:
	var red := Color(1.0, 0.35, 0.35, a)
	for d: Vector2 in [Vector2(8, 8), Vector2(8, -8)]:
		draw_line(p - d, p + d, Color(INK, a), 7.0, true)
		draw_line(p - d, p + d, red, 4.0, true)


# --- More cows ---------------------------------------------------------------------

## The saucer beams a cow over to the silo and drops it in (`k` runs 0 to 3.4).
func _bank_by_beam(w: float, h: float, k: float) -> void:
	var gy := h - 14.0
	var silo_x := w - 34.0
	_silo(Vector2(silo_x, gy), US)
	var over := silo_x + 17.0
	var sx := lerpf(w * 0.2, over, _smooth(k / 1.8))
	var sp := Vector2(sx, 18.0 + sin(_t * 2.2) * 2.0)
	var release := 1.9
	if k < release:
		_beam(sp, gy, US)
		_cow(Vector2(sx, sp.y + 38.0), 0.7, sin(_t * 3.0) * 0.08)
	else:
		var f := clampf((k - release) / 0.3, 0.0, 1.0)
		_cow(Vector2(over, sp.y + 38.0 + 30.0 * f * f), 0.7, 0.0, 1.0 - f)
		var up := clampf((k - release) / 0.9, 0.0, 1.0)
		_word(Vector2(silo_x - 44.0, 58.0 - 16.0 * up), "+1", 24, Color(GOLD, 1.0 - up * up))
	_saucer(sp, 0.55, US)


## A Grey drops a cow by the enemy's silo; it lobs in and scores for them.
func _cow_wrong_silo(w: float, h: float) -> void:
	var cycle := 3.2
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var silo_x := w - 34.0
	_silo(Vector2(silo_x, gy), THEM)
	var drop := 1.1
	var x := lerpf(20.0, silo_x - 70.0, minf(k / drop, 1.0))
	var feet := Vector2(x, gy)
	_grey(feet, 0.95, US, _t * 11.0 if k < drop else 0.0)
	var held := feet + Vector2(0, -44.0 * 0.95)
	if k < drop:
		_carried(feet, 0.95)
	else:
		var f := clampf((k - drop) / 0.6, 0.0, 1.0)
		var target := Vector2(silo_x + 17.0, 40.0)
		var pos := held.lerp(target, f) - Vector2(0, sin(f * PI) * 34.0)
		if f < 1.0:
			_cow(pos, 0.6, f * 4.0)
		var up := clampf((k - drop - 0.6) / 0.9, 0.0, 1.0)
		if k > drop + 0.6:
			_word(Vector2(silo_x - 44.0, 58.0 - 16.0 * up), "+1", 24, Color(Cfg.TEAM_COLORS[THEM].lightened(0.3), 1.0 - up * up))


## An enemy Grey runs under your beam and snatches the cow out of it.
func _heist(w: float, h: float) -> void:
	var cycle := 3.2
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var sp := Vector2(w * 0.3, 20.0 + sin(_t * 2.2) * 2.0)
	_beam(sp, gy, US)
	var hang := Vector2(sp.x, gy - 24.0 + sin(_t * 4.0) * 2.0)
	var grab := 0.9
	var x: float
	if k < grab:
		x = lerpf(w * 0.75, sp.x + 6.0, k / grab)
	else:
		x = sp.x + 6.0 + (k - grab) * 90.0
	var jump := sin(clampf((k - (grab - 0.3)) / 0.5, 0.0, 1.0) * PI) * 12.0
	var feet := Vector2(x, gy - jump)
	_grey(feet, 0.9, THEM, _t * 11.0, k < grab)
	if k < grab:
		_cow(hang, 0.72, sin(_t * 3.0) * 0.08)
	else:
		_carried(feet, 0.9)
		var a := 1.0 - clampf((k - grab) / 0.8, 0.0, 1.0)
		_word(Vector2(sp.x + 30.0, hang.y - 14.0), "!", 30, Color(GOLD, a))
	if k > grab - 0.3 and k < grab + 0.5:
		_word(Vector2(sp.x - 62.0, hang.y - 4.0), "use", 18, GOLD)
	_saucer(sp, 0.55, US)


# --- More tractor -------------------------------------------------------------------

## Which way it goes: toward Zeta's circle on the left, Kepler's on the right.
func _tr_sides(w: float, h: float) -> void:
	var gy := h - 14.0
	_crop_flag(Vector2(30.0, gy), THEM, 0.5)
	_crop_flag(Vector2(w - 30.0, gy), US, 0.5)
	_tractor_parked(Vector2(w * 0.5, gy - Cfg.TRACTOR_HALF.y * 0.7), 0.7)
	for side: float in [-1.0, 1.0]:
		var team := THEM if side < 0.0 else US
		var c: Color = Cfg.TEAM_COLORS[team].lightened(0.2)
		var pulse := fmod(_t * 1.2 + (0.5 if side > 0.0 else 0.0), 1.0)
		for n in 3:
			var x := w * 0.5 + side * (38.0 + n * 12.0 + pulse * 10.0)
			var a := (1.0 - pulse) * (1.0 - n * 0.25)
			draw_polyline(PackedVector2Array([Vector2(x - side * 5.0, 26.0), Vector2(x, 33.0), Vector2(x - side * 5.0, 40.0)]),
					Color(c, a), 3.0, true)
		var label := "Zeta" if side < 0.0 else "Kepler"
		var tw := Art.title_font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		_word(Vector2(30.0 - tw * 0.5 if side < 0.0 else w - 30.0 - tw * 0.5, 22.0), label, 15, c)


## The driver hops off; an enemy Grey climbs on and drives it back.
func _tr_steal(w: float, h: float) -> void:
	var cycle := 4.2
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var sc := 0.8
	var y := gy - Cfg.TRACTOR_HALF.y * sc
	var stop := w * 0.5
	var x := stop
	var hop := 0.8
	var board := 2.0
	if k < hop:
		x = stop - (hop - k) * 30.0
	elif k > board:
		x = stop - (k - board) * 30.0
	var o := Vector2(x, y)
	var a := 1.0 - clampf((k - 3.9) / 0.3, 0.0, 1.0)
	if k < hop:
		_tractor_driven(o, sc, US, 1.0)
	elif k < board:
		_tractor_parked(o, sc)
	else:
		_tractor_driven(o, sc, THEM, -1.0)
	# Our Grey hops off backwards and wanders off.
	if k >= hop:
		var f := clampf((k - hop) / 0.4, 0.0, 1.0)
		var seat := o + Vector2(0, -14.0 * sc)
		var off := Vector2(seat.x - 40.0 * f - (k - hop - 0.4) * 70.0 * float(k > hop + 0.4), lerpf(seat.y, gy, f) - sin(f * PI) * 16.0)
		_grey(off, sc, US, _t * 11.0 if k > hop + 0.4 else 0.0, true, a)
	# The enemy walks in from the right and climbs on.
	if k > 1.0 and k < board:
		var g := clampf((k - 1.0) / 0.7, 0.0, 1.0)
		var feet := Vector2(lerpf(w + 12.0, stop + 34.0, g), gy)
		if k > 1.7:
			var j := (k - 1.7) / 0.3
			feet = Vector2(lerpf(stop + 34.0, stop, j), lerpf(gy, y - 14.0 * sc, j) - sin(j * PI) * 14.0)
		_grey(feet, sc, THEM, _t * 11.0 if k < 1.7 else 0.0, true)


## A shot from an enemy saucer knocks the driver off; the tractor stops.
func _tr_shot(w: float, h: float) -> void:
	var cycle := 3.4
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var sc := 0.8
	var y := gy - Cfg.TRACTOR_HALF.y * sc
	var hit := 1.0
	var x := w * 0.32 + minf(k, hit) * 26.0
	var o := Vector2(x, y)
	var seat := o + Vector2(0, -14.0 * sc)
	var foe := Vector2(w * 0.82, 22.0 + sin(_t * 2.0) * 2.0)
	var shot := 0.6
	var fly := (k - shot) / (hit - shot)
	if k < hit:
		_tractor_driven(o, sc, US, 1.0)
	else:
		_tractor_parked(o, sc)
		_poof(seat + Vector2(0, -16.0), (k - hit) / 0.5)
	if fly >= 0.0 and fly < 1.0:
		var from := foe + Vector2(-20.0, 10.0)
		var to := seat + Vector2(0, -18.0)
		var b := from.lerp(to, fly)
		var dir := (to - from).normalized()
		draw_line(b - dir * 14.0, b, Color(Cfg.TEAM_COLORS[THEM].lightened(0.5), 0.9), 4.0, true)
		draw_circle(b, 3.0, Color.WHITE, true, -1.0, true)
	_saucer(foe, 0.55, THEM)


# --- Bull ---------------------------------------------------------------------------

## A Grey walks up behind the bull, and it ambles off toward the Grey's crop circle.
func _bull_shoo(w: float, h: float) -> void:
	var cycle := 3.8
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var sc := 0.8
	_crop_flag(Vector2(w - 26.0, gy), US, 0.5)
	var arrive := 0.7
	var go := maxf(0.0, k - arrive - 0.2)
	var bx := w * 0.42 + go * 20.0
	var gx := lerpf(-12.0, w * 0.42 - 50.0, minf(k / arrive, 1.0)) + go * 20.0
	_bull(Vector2(bx, gy - Cfg.BULL_HALF.y * sc), sc, 1.0, go * 9.0)
	_grey(Vector2(gx, gy), sc, US, _t * 11.0 if k < arrive else go * 5.0)
	if go > 0.0:
		_chevrons(Vector2(bx + 44.0, gy - 52.0), 1.0, 2, Cfg.TEAM_COLORS[US].lightened(0.2))


## One Grey a side holds the bull still, warrior or no warrior; a second Grey on
## one side gets it moving.
func _bull_more(w: float, h: float) -> void:
	var cycle := 4.2
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var sc := 0.75
	var join := 1.0
	var go := maxf(0.0, k - join - 0.3)
	var bx := w * 0.4 + go * 14.0
	_bull(Vector2(bx, gy - Cfg.BULL_HALF.y * sc), sc, 1.0, go * 9.0)
	_grey(Vector2(bx - 46.0, gy), sc, US, go * 5.0)
	var second := lerpf(-12.0, w * 0.4 - 66.0, clampf((k - join + 0.5) / 0.8, 0.0, 1.0)) + go * 14.0
	_grey(Vector2(second, gy), sc, US, _t * 11.0 if k < join + 0.3 else go * 5.0)
	_grey(Vector2(bx + 56.0, gy), sc, THEM, -go * 5.0, true)
	# An enemy warrior stands by too, and counts for nothing.
	_warrior_walking(Vector2(bx + 80.0, gy), sc, THEM, -go * 5.0, true)
	if go > 0.0:
		_chevrons(Vector2(bx, gy - 56.0), 1.0, 2, Cfg.TEAM_COLORS[US].lightened(0.2))
	else:
		_word(Vector2(bx - 6.0, gy - 46.0), "=", 20, Color(1, 1, 1, 0.8))


## Play one scene, then another: each runs from its own start for its `len_`.
func _in_turn(first: Callable, first_len: float, second: Callable, second_len: float, w: float, h: float) -> void:
	var now := _t
	_t = fmod(now, first_len + second_len)
	if _t < first_len:
		first.call(w, h)
	else:
		_t -= first_len
		second.call(w, h)
	_t = now


## An enemy Grey is herding the bull its way until your saucer's beam stops it.
func _bull_beam(w: float, h: float) -> void:
	var k := fmod(_t, 4.4)
	var gy := h - 14.0
	var sc := 0.75
	var caught := 1.3
	var go := minf(k, caught)
	var bx := w * 0.56 - go * 20.0
	var held := k >= caught
	var sp := Vector2(lerpf(w + 40.0, bx, _smooth(k / caught)), 20.0 + sin(_t * 2.2) * 2.0)
	if held:
		_beam(sp, gy, US)
	_bull(Vector2(bx, gy - Cfg.BULL_HALF.y * sc), sc, -1.0, go * 9.0)
	_grey(Vector2(bx + 50.0, gy), sc, THEM, -go * 5.0, true)
	if held:
		for n in 2:
			var ph := fmod(_t * 1.1 + n / 2.0, 1.0)
			draw_set_transform(Vector2(bx, gy - 1.0), 0.0, Vector2(1.0, 0.25))
			draw_arc(Vector2.ZERO, lerpf(42.0, 22.0, ph), 0.0, TAU, 32, Color(Cfg.TEAM_COLORS[US].lightened(0.5), 0.9 * sin(ph * PI)), 3.0, true)
			draw_set_transform(Vector2.ZERO)
	else:
		_chevrons(Vector2(bx - 34.0, gy - 52.0), -1.0, 2, Cfg.TEAM_COLORS[THEM].lightened(0.2))
	_saucer(sp, 0.6, US)


## A crowd fills the bull's temper ring; then so do shots.
func _bull_temper(w: float, h: float) -> void:
	_in_turn(_temper_crowd, 4.6, _temper_shot, 3.6, w, h)


## It charges the bigger crowd; then a Grey jumps clear of one.
func _bull_charge(w: float, h: float) -> void:
	_in_turn(_charge_run, 3.4, _charge_jump, 2.8, w, h)


## A warrior's shots fill the ring a chunk at a time, until the bull turns on them.
func _temper_shot(w: float, h: float) -> void:
	var gy := h - 14.0
	var sc := 0.8
	var o := Vector2(w * 0.68, gy - Cfg.BULL_HALF.y * sc)
	var gun := Vector2(w * 0.2 + 22.0, o.y)
	var edge := o.x - 26.0 * sc
	var fly := 0.25
	var heat := 0.0
	for n in 4:
		var since := _t - 0.4 - n * 0.6 # after this shot left the gun
		if since >= fly:
			heat = minf(1.0, heat + Cfg.BULL_TEMPER_SHOT)
	var mad := heat >= 1.0
	if mad:
		o.x += sin(_t * 60.0) * 1.2
	_bull(o, sc, -1.0 if mad else 1.0, 0.0, heat, 1 if mad else 0)
	_temper_ring(o + Vector2(0, -40.0 * sc), heat, mad)
	_warrior_walking(Vector2(w * 0.2, gy), sc, US, 0.0)
	for n in 4:
		var since := _t - 0.4 - n * 0.6
		if since >= 0.0 and since < fly:
			_bolt(Vector2(lerpf(gun.x, edge, since / fly), gun.y), 1.0, US, 1.0)
		elif since >= fly and since < fly + 0.25:
			var f := (since - fly) / 0.25
			for i in 6:
				var d := Vector2.from_angle(TAU * i / 6.0) * (4.0 + 12.0 * f)
				draw_circle(Vector2(edge, gun.y) + d, 2.2 * (1.0 - f) + 0.6, Color("ff5a4a", 1.0 - f), true, -1.0, true)


## Two Greys by the bull fill its temper ring; one leaves, and it cools.
func _temper_crowd(w: float, h: float) -> void:
	var cycle := 4.6
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var sc := 0.8
	var leave := 2.2
	var heat := clampf(k / leave, 0.0, 1.0) * 0.9
	var away := 0.0
	if k > leave:
		away = minf((k - leave) / 0.6, 1.0)
		heat = maxf(0.0, 0.9 - (k - leave - 0.3) / 1.6 * 0.9) if k > leave + 0.3 else 0.9
	var o := Vector2(w * 0.5, gy - Cfg.BULL_HALF.y * sc)
	_bull(o, sc, 1.0, 0.0, heat)
	_temper_ring(o + Vector2(0, -40.0 * sc), heat, false)
	_grey(Vector2(o.x - 50.0, gy), sc, US, 0.0)
	_grey(Vector2(o.x + 52.0 + away * 70.0, gy), sc, THEM, _t * 11.0 if away > 0.0 and away < 1.0 else 0.0, away == 0.0)


## The ring is full: the bull paws the ground, then runs down the bigger crowd.
func _charge_run(w: float, h: float) -> void:
	var cycle := 3.4
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var sc := 0.75
	var windup := 0.8
	var run := 0.35
	var from := w * 0.34
	var to := w * 0.72
	var f := clampf((k - windup) / run, 0.0, 1.0)
	var bx := lerpf(from, to, f)
	var o := Vector2(bx, gy - Cfg.BULL_HALF.y * sc)
	var foes := [w * 0.6, w * 0.74]
	for fx: float in foes:
		var hit: float = windup + run * clampf((fx - 26.0 * sc - from) / (to - from), 0.0, 1.0)
		if k < hit:
			_grey(Vector2(fx, gy), sc, THEM, 0.0, true)
		else:
			_poof(Vector2(fx, gy - 16.0), (k - hit) / 0.6)
	_grey(Vector2(from - 48.0, gy), sc, US, 0.0)
	var mode := 0
	if k < windup:
		mode = 1
		o.x += sin(_t * 60.0) * 1.2
	elif f < 1.0:
		mode = 2
	_bull(o, sc, 1.0, f * 30.0, 1.0 if k < windup + run + 0.3 else 0.0, mode)
	if k < windup:
		_temper_ring(o + Vector2(0, -40.0 * sc), 1.0, true)
		_word(Vector2(o.x + 24.0, o.y - 30.0), "!", 26, Color("ff5a4a"))


## A Grey jumps a charging bull and lands behind it.
func _charge_jump(w: float, h: float) -> void:
	var cycle := 2.8
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var sc := 0.75
	var start := 0.5
	var run := 0.5
	var f := clampf((k - start) / run, 0.0, 1.0)
	var bx := lerpf(w * 0.22, w * 0.78, f)
	var gx := w * 0.52
	var j := clampf((k - start - 0.05) / 0.6, 0.0, 1.0)
	var o := Vector2(bx, gy - Cfg.BULL_HALF.y * sc)
	_bull(o, sc, 1.0, f * 30.0, 1.0 if k < start + run + 0.3 else 0.0, 2 if f > 0.0 and f < 1.0 else (1 if k < start else 0))
	_grey(Vector2(gx, gy - sin(j * PI) * 54.0), sc, US, 0.0, true)
	if j > 0.0 and j < 1.0:
		_word(Vector2(gx + 14.0, 26.0), "jump", 18, GOLD)


## A Grey shoos the bull into the crop circle by its flag.
func _bull_flag(w: float, h: float) -> void:
	var cycle := 3.8
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var circle := Vector2(w * 0.74, gy)
	_crop_flag(circle, US, 0.8, true, false)
	var sc := 0.75
	var f := _smooth(k / 2.2)
	var x := lerpf(w * 0.24, circle.x, f)
	var moving := k < 2.2
	_bull(Vector2(x, gy - Cfg.BULL_HALF.y * sc), sc, 1.0, k * 9.0 if moving else 0.0)
	_grey(Vector2(x - 48.0, gy), sc, US, _t * 6.0 if moving else 0.0)
	_crop_flag(circle, US, 0.8, false, true) # the flag in front, so the bull never hides it
	if k > 2.2:
		var p := clampf((k - 2.2) / 0.3, 0.0, 1.0)
		_word(Vector2(w * 0.5 - 30.0, 34.0), "WIN!", int(14 + 14 * p), GOLD)
		for i in 6:
			var ang := TAU * i / 6.0 + k
			var d := 20.0 + 30.0 * fmod(k - 2.2, 0.8) / 0.8
			draw_circle(circle + Vector2(0, -30) + Vector2.from_angle(ang) * d, 2.5, Color(GOLD, 0.8), true, -1.0, true)


## The bull as the arena draws it, centred on `o` and facing `face`: `walk` is its
## stride, `heat` how red its temper has it (0 to 1), and `mode` 0 calm, 1 pawing
## the ground or 2 charging.
func _bull(o: Vector2, sc: float, face: float, walk: float, heat := 0.0, mode := 0) -> void:
	var lean := 0.0
	if mode == 1:
		lean = 0.1 * face
	elif mode == 2:
		lean = 0.16 * face
	var xf := Transform2D(lean, o)
	var hide := Color("553024").lerp(Color("a8362c"), heat * 0.7)
	var ground := o.y + (Cfg.BULL_HALF.y - 2.0) * sc
	for i in 4:
		var lx: float = [-17.0, -10.0, 9.0, 16.0][i] * face * sc
		var swing := sin(walk + (PI if i % 2 == 0 else 0.0)) * (5.0 if mode == 2 else 3.0) * sc
		if mode == 1 and i == 3:
			swing = -absf(sin(_t * 14.0)) * 7.0 * face * sc
		var hip := xf * Vector2(lx, 6.0 * sc)
		var hoof := Vector2((xf * Vector2(lx + swing, 0.0)).x, ground)
		draw_line(hip, hoof, INK, 8.0 * sc, true)
		draw_line(hip, hoof, hide.darkened(0.25), 4.6 * sc, true)
		draw_circle(hoof, 3.2 * sc, Color("20141a"), true, -1.0, true)
	draw_set_transform(o, lean, Vector2(face * sc / Art.RS, sc / Art.RS))
	draw_texture(Art.tex("bull"), -Vector2(34, 30) * Art.RS, Color.WHITE.lerp(Color(1.0, 0.55, 0.5), heat * 0.8))
	draw_set_transform(Vector2.ZERO)


## The bull's temper ring, `heat` full (0 to 1); it flashes when about to go.
func _temper_ring(p: Vector2, heat: float, flash: bool) -> void:
	if heat <= 0.02:
		return
	var c := Color("ffcc33").lerp(Color("ff4433"), heat)
	if flash and fmod(_t, 0.16) < 0.08:
		c = Color.WHITE
	draw_arc(p, 9.0, 0.0, TAU, 28, Color(INK, 0.8), 6.0, true)
	draw_arc(p, 9.0, -PI / 2.0, -PI / 2.0 + TAU * heat, 28, c, 3.4, true)


## `n` chevrons pointing `side` (1 right, -1 left), pulsing along.
func _chevrons(p: Vector2, side: float, n: int, c: Color) -> void:
	var pulse := fmod(_t * 1.2, 1.0)
	for i in n:
		var x := p.x + side * (i * 12.0 + pulse * 10.0)
		var a := (1.0 - pulse) * (1.0 - i * 0.25)
		draw_polyline(PackedVector2Array([Vector2(x - side * 5.0, p.y - 7.0), Vector2(x, p.y), Vector2(x - side * 5.0, p.y + 7.0)]),
				Color(c, a), 3.0, true)


# --- More stations and wormholes ----------------------------------------------------

## A Grey brings a cow to an enemy station, and nothing happens.
func _st_locked(w: float, h: float) -> void:
	var cycle := 3.0
	var k := fmod(_t, cycle)
	var st := Vector2(w * 0.5, h * 0.48)
	_plank(st.x - 60.0, st.x + 60.0, st.y + 24.0)
	_station_at(st, THEM, 0.9)
	var gy := st.y + 24.0
	var x := lerpf(-10.0, st.x, clampf(k / 1.1, 0.0, 1.0))
	_grey(Vector2(x, gy), 0.9, US, _t * 11.0 if k < 1.1 else 0.0)
	_carried(Vector2(x, gy), 0.9)
	if k > 1.3:
		var a := clampf((k - 1.3) / 0.2, 0.0, 1.0) * (0.75 + 0.25 * sin(_t * 10.0))
		var cx := st + Vector2(42.0, -26.0)
		var red := Color(1.0, 0.35, 0.35, a)
		draw_line(cx + Vector2(-8, -8), cx + Vector2(8, 8), Color(INK, a), 7.0, true)
		draw_line(cx + Vector2(8, -8), cx + Vector2(-8, 8), Color(INK, a), 7.0, true)
		draw_line(cx + Vector2(-8, -8), cx + Vector2(8, 8), red, 4.0, true)
		draw_line(cx + Vector2(8, -8), cx + Vector2(-8, 8), red, 4.0, true)


## A boosted Grey goes down and comes back at normal speed.
func _wh_lose(w: float, h: float) -> void:
	var cycle := 3.6
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var hit := 0.8
	var back := 1.5
	if k < hit:
		var x := 20.0 + k * 150.0
		_speed_lines(Vector2(x, gy))
		_grey(Vector2(x, gy), 0.9, US, _t * 16.0)
	elif k < back:
		_poof(Vector2(20.0 + hit * 150.0, gy - 16.0), (k - hit) / 0.5)
	else:
		var x := 20.0 + (k - back) * 150.0 / Cfg.SPEED_BOOST
		var a := clampf((k - back) / 0.25, 0.0, 1.0)
		_grey(Vector2(x, gy), 0.9, US, _t * 16.0 / Cfg.SPEED_BOOST, false, a)
		if k - back < 1.0:
			_bubble(Vector2(x, gy - 16.0), 20.0)
		_word(Vector2(w - 86.0, 30.0), "boost gone", 15, Color(1, 1, 1, 0.8 * a))


# --- More combat --------------------------------------------------------------------

## A warrior's shot fades out before it reaches a far-off enemy.
func _shot_range(w: float, h: float) -> void:
	var gy := h - 14.0
	var sc := 0.85
	var wp := Vector2(w * 0.14, gy - 22.0 * sc)
	WinScreen._warrior_icon(self, wp, sc, US, 0.5)
	var g := sc * GREY_SCALE
	var muzzle := wp + Vector2(-9, 22) * sc + Vector2(11.0, -15.0) * g + Vector2(22, -3) * sc
	var reach := w * 0.52
	var since := fmod(_t, 1.2)
	var fly := since / 0.7
	if since < 0.06:
		draw_circle(muzzle, 5.0, Color(Cfg.TEAM_COLORS[US].lightened(0.6), 0.85), true, -1.0, true)
	if fly < 1.0:
		var b := muzzle + Vector2(reach * fly, 0)
		var fade := 1.0 - pow(fly, 3.0)
		_bolt(b, 1.0, US, fade)
	# Where shots give out.
	var end := muzzle.x + reach
	for i in 4:
		draw_line(Vector2(end, muzzle.y - 12.0 + i * 7.0), Vector2(end, muzzle.y - 8.0 + i * 7.0), Color(1, 1, 1, 0.3), 2.0)
	_grey(Vector2(w * 0.88, gy), 0.85, THEM, 0.0, true)


## A warrior hits the enemy saucer three times and it crashes to a wreck;
## the enemy's lives, top left, lose one.
func _ov_down(w: float, h: float) -> void:
	var cycle := 3.5
	var k := fmod(_t, cycle)
	var gy := h - 14.0
	var sc := 0.8
	var wp := Vector2(w * 0.14, gy - 22.0 * sc)
	WinScreen._warrior_icon(self, wp, sc, US, 0.5)
	var g := sc * GREY_SCALE
	var muzzle := wp + Vector2(-9, 22) * sc + Vector2(11.0, -15.0) * g + Vector2(22, -3) * sc
	var sp := Vector2(w * 0.66, 34.0 + sin(_t * 2.0) * 2.0)
	var hits := [0.5, 1.1, 1.7]
	var fall := 1.9
	var dmg := 0
	for t0: float in hits:
		if k >= t0 + 0.25:
			dmg += 1
		var fly := (k - t0) / 0.25
		if fly >= 0.0 and fly < 1.0:
			var b := muzzle.lerp(sp, fly)
			var dir := (sp - muzzle).normalized()
			draw_line(b - dir * 14.0, b, Color(Cfg.TEAM_COLORS[US].lightened(0.5), 0.9), 4.0, true)
			draw_circle(b, 3.0, Color.WHITE, true, -1.0, true)
		if fly >= 1.0 and fly < 1.6:
			draw_circle(sp, 16.0 * (1.6 - fly), Color(1.0, 0.85, 0.5, 0.7 * (1.6 - fly)), true, -1.0, true)
	if k < fall:
		_saucer_damaged(sp, 0.6, THEM, mini(dmg, 2))
	else:
		var f := clampf((k - fall) / 0.4, 0.0, 1.0)
		var wy := lerpf(sp.y, gy - 10.0, f * f)
		if f < 1.0:
			_saucer_damaged(Vector2(sp.x, wy), 0.6, THEM, 2)
		else:
			WinScreen._tex(self, "wreck", THEM, Vector2(sp.x, gy - 10.0), Vector2(40, 24), 0.75, 0.1)
			_poof(Vector2(sp.x, gy - 18.0), (k - fall - 0.4) / 0.6)
	# The enemy's saucers left: one goes dark as it crashes.
	var lost := 1 if k >= fall + 0.4 else 0
	for i in Cfg.OVERLORD_LIVES:
		var on := i < Cfg.OVERLORD_LIVES - lost
		var lp := Vector2(16.0 + i * 24.0, 14.0)
		WinScreen._tex(self, "saucer", THEM, lp, Vector2(44, 30), 0.26, 0.0, Color(1, 1, 1, 1.0 if on else 0.2))


## The shield bubble round anyone just back, as the arena draws it.
func _bubble(p: Vector2, r := 22.0) -> void:
	var sa := 0.35 + 0.25 * sin(_t * 20.0)
	draw_circle(p, r, Color(0.7, 0.9, 1.0, sa * 0.3), true, -1.0, true)
	draw_arc(p, r, 0.0, TAU, 32, Color(1, 1, 1, sa + 0.2), 2.0, true)


## An enemy Grey just back, in its shield: a warrior's shots pass through it.
func _shield(w: float, h: float) -> void:
	var gy := h - 14.0
	var sc := 0.85
	var wp := Vector2(w * 0.14, gy - 22.0 * sc)
	WinScreen._warrior_icon(self, wp, sc, US, 0.5)
	var g := sc * GREY_SCALE
	var muzzle := wp + Vector2(-9, 22) * sc + Vector2(11.0, -15.0) * g + Vector2(22, -3) * sc
	var foe := Vector2(w * 0.66, gy)
	_grey(foe, 0.9, THEM, 0.0, true)
	_bubble(foe + Vector2(0, -16.0), 22.0)
	for n in 2:
		var since := fmod(_t + n * 0.6, 1.2)
		var fly := since / 0.8
		if since < 0.06:
			draw_circle(muzzle, 5.0, Color(Cfg.TEAM_COLORS[US].lightened(0.6), 0.85), true, -1.0, true)
		if fly < 1.0:
			_bolt(muzzle + Vector2((w - muzzle.x + 10.0) * fly, 0), 1.0, US, 1.0 - fly * fly * fly)


func _speed_lines(feet: Vector2) -> void:
	for i in 3:
		var ly := feet.y - 10.0 - i * 9.0
		draw_line(Vector2(feet.x - 46.0, ly), Vector2(feet.x - 16.0 - 6.0 * i, ly), Color(CYAN, 0.6), 3.0, true)


# --- The farm map --------------------------------------------------------------------

## The whole farm drawn small from MapData, with each thing labelled.
func _map(w: float, h: float) -> void:
	if _farm == null:
		_farm = MapData.new()
	var m := _farm
	var s := minf(w / Cfg.W, h / (Cfg.H - 40.0))
	var off := Vector2((w - Cfg.W * s) * 0.5, -40.0 * s)
	var at := func(p: Vector2) -> Vector2: return off + p * s
	draw_rect(Rect2(at.call(Vector2(0, Cfg.GROUND_Y)), Vector2(Cfg.W, Cfg.H - Cfg.GROUND_Y) * s), Color("2a2140"))
	draw_line(at.call(Vector2(0, Cfg.GROUND_Y)), at.call(Vector2(Cfg.W, Cfg.GROUND_Y)), Color("4f7a3a"), 3.0)
	WinScreen._tex(self, "barn", -1, at.call(m.barn.position - Vector2(20, 0)), Vector2.ZERO, s)
	for i in range(1, m.platforms.size()):
		var p = m.platforms[i]
		var a: Vector2 = at.call(Vector2(p.x0, p.y))
		draw_rect(Rect2(a, Vector2((p.x1 - p.x0) * s, 5.0)), Color("8a6440"))
		draw_rect(Rect2(a + Vector2(0, 5.0), Vector2((p.x1 - p.x0) * s, 2.0)), Color("4a3424"))
	for team in 2:
		var c: Color = Cfg.TEAM_COLORS[team]
		var z: Rect2 = m.silo_zone[team]
		var top: Vector2 = at.call(Vector2(z.position.x, 260.0))
		var bottom: Vector2 = at.call(Vector2(z.end.x, Cfg.GROUND_Y))
		var r := Rect2(top, bottom - top)
		draw_rect(r, c.darkened(0.5))
		draw_rect(Rect2(r.position.x + (r.size.x - 6.0 if team == 0 else 0.0), r.position.y, 6.0, r.size.y), c.darkened(0.2))
		draw_arc(Vector2(r.get_center().x, r.position.y), r.size.x * 0.5, PI, TAU, 16, c, 3.0, true)
		_crop_flag(at.call(Vector2(m.crop_x[team], Cfg.GROUND_Y)), team, s * 1.3)
	for i in m.stations.size():
		_station_at(at.call(m.stations[i]), -1, s * 1.1)
	for p: Vector2 in m.wormholes:
		_wormhole(at.call(p), s * 1.2)
	_tractor_parked(at.call(m.tractor_start), s * 1.1)
	# Cows amble back and forth in the pasture, either side of the tractor.
	var homes := [m.pasture.x + 30.0, m.pasture.x + 70.0, m.pasture.y - 45.0]
	for i in homes.size():
		var x: float = homes[i] + sin(_t * 0.5 + i * 2.1) * 16.0
		_cow_walking(at.call(Vector2(x, Cfg.GROUND_Y - 12.0)), s * 1.1, _t * 4.0 + i)
	# The Overlords hover by their spawns, bobbing and swaying, tilting into the sway.
	for team in 2:
		var ph := _t * 0.7 + team * 1.7
		var hover := Vector2(sin(ph) * 22.0, sin(_t * 2.2 + team) * 4.0)
		_saucer(at.call(m.overlord_spawn[team] + hover), s * 1.1, team, cos(ph) * 0.08)
	# Labels, each by what it names.
	var lbl := func(p: Vector2, text: String, centre := true) -> void:
		var q: Vector2 = at.call(p)
		var tw := Art.title_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		_word(q - Vector2(tw * 0.5 if centre else 0.0, 0.0), text, 15, GOLD)
	lbl.call(Vector2(640, m.stations[1].y - 46.0), "Probe Stations")
	lbl.call(Vector2(m.wormholes[0].x, m.wormholes[0].y - 34.0), "Wormhole")
	lbl.call(Vector2(m.wormholes[1].x, m.wormholes[1].y - 34.0), "Wormhole")
	lbl.call(Vector2(640, Cfg.GROUND_Y + 34.0), "Tractor · pasture with cows")
	lbl.call(Vector2(m.crop_x[0], Cfg.GROUND_Y + 34.0), "Zeta crop circle")
	lbl.call(Vector2(m.crop_x[1], Cfg.GROUND_Y + 34.0), "Kepler crop circle")
	lbl.call(Vector2(14, 246), "Zeta silo", false)
	var kw := Art.title_font().get_string_size("Kepler silo", HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	lbl.call(Vector2(Cfg.W - 14 - kw / s, 246), "Kepler silo", false)
	lbl.call(Vector2(m.silo_point[0].x + 30.0, m.silo_point[0].y - 26.0), "ledge", false)
	lbl.call(Vector2(m.silo_point[1].x - 30.0 - 44.0 / s, m.silo_point[1].y - 26.0), "ledge", false)
	lbl.call(Vector2(m.overlord_spawn[0].x, m.overlord_spawn[0].y - 30.0), "Zeta Overlord")
	lbl.call(Vector2(m.overlord_spawn[1].x, m.overlord_spawn[1].y - 30.0), "Kepler Overlord")


# --- Pieces ----------------------------------------------------------------------

static func _smooth(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)


func _ground(w: float, h: float) -> void:
	draw_rect(Rect2(0, h - 14.0, w, 14.0), Color("2a2140"))
	draw_line(Vector2(0, h - 14.0), Vector2(w, h - 14.0), Color("4f7a3a"), 3.0)


func _plank(x0: float, x1: float, y: float) -> void:
	draw_rect(Rect2(x0, y, x1 - x0, 6.0), Color("8a6440"))
	draw_rect(Rect2(x0, y + 6.0, x1 - x0, 3.0), Color("4a3424"))


func _word(pos: Vector2, s: String, sz: int, c: Color) -> void:
	var f := Art.title_font()
	draw_string_outline(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 6, Color(INK, c.a))
	draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, c)


func _saucer(p: Vector2, sc: float, team: int, rot := 0.0) -> void:
	WinScreen._tex(self, "saucer", team, p, Vector2(44, 30), sc, rot)


## A saucer that has taken `dmg` hits: a scorched hole and crack for each (at
## the arena's spots), smoke from each hole, and at two hits sparks, flickering
## lights and a nervous wobble. `seed` keeps saucers side by side out of step.
func _saucer_damaged(p: Vector2, sc: float, team: int, dmg: int, seed := 0.0) -> void:
	var t := _t + seed
	var rot := sin(t * 9.0) * 0.06 if dmg >= 2 else 0.0
	if dmg >= 2:
		p.y += sin(t * 23.0) * 1.2 * sc
	var xf := Transform2D(rot, Vector2(sc, sc), 0.0, p)
	# Smoke rises from each hole, darker and thicker once it's badly hurt.
	for k in mini(dmg, SCORCHES.size()):
		var q: Vector2 = xf * (SCORCHES[k][0] as Vector2)
		for n in 3:
			var ph := fmod(t * 0.9 + n / 3.0 + k * 0.5, 1.0)
			var shade := 0.25 if dmg >= 2 else 0.5
			draw_circle(q + Vector2((4.0 - 8.0 * ph) * sc, -30.0 * ph * sc), (3.0 + 5.0 * ph) * sc + 1.0,
					Color(shade, shade * 0.95, shade * 1.15, 0.6 * (1.0 - ph)), true, -1.0, true)
	_saucer(p, sc, team, rot)
	# Its lights, with the ones by each hole shorting out.
	var c: Color = Cfg.TEAM_COLORS[team]
	var sockets := [Vector2(-28, 5.5), Vector2(-14, 8), Vector2(0, 8.8), Vector2(14, 8), Vector2(28, 5.5)]
	for k in sockets.size():
		var on := int(t * 8.0) % sockets.size() == k
		var la := 0.95 if on else 0.6
		if (dmg >= 1 and k == 1) or (dmg >= 2 and k == 3):
			la *= 0.15 if fmod(t * 13.0 + k * 1.7, 3.0) > 0.4 else 1.0
		draw_circle(xf * (sockets[k] as Vector2), 2.4 * sc + 0.6, Color(GOLD if on else c.lightened(0.6), la), true, -1.0, true)
	# The holes themselves: soot, a crack and a glowing ember.
	var soot := Color(0.08, 0.06, 0.12)
	for k in mini(dmg, SCORCHES.size()):
		var sc_k: Array = SCORCHES[k]
		var hc: Vector2 = sc_k[0]
		draw_set_transform_matrix(xf)
		draw_circle(hc, 8.0, Color(soot, 0.4), true, -1.0, true)
		draw_circle(hc + Vector2(-3.0, 1.0), 4.5, Color(soot, 0.75), true, -1.0, true)
		draw_circle(hc + Vector2(2.5, 0.0), 5.0, Color(soot, 0.85), true, -1.0, true)
		draw_polyline(PackedVector2Array(sc_k[1]), INK, 2.0, true)
		var fl := 0.55 + 0.45 * sin(t * 19.0 + k * 3.0) * sin(t * 7.0 + k)
		draw_circle(hc + Vector2(1.0, 0.0), 1.6 + fl, Color(1.0, 0.55, 0.2, 0.9), true, -1.0, true)
		draw_set_transform(Vector2.ZERO)
	# Badly hurt, the holes spit sparks.
	if dmg >= 2:
		for k in SCORCHES.size():
			var q: Vector2 = xf * (SCORCHES[k][0] as Vector2)
			for n in 3:
				var ph := fmod(t * 2.6 + n * 0.33 + k * 0.5, 1.0)
				var ang := -PI * (0.15 + 0.7 * fmod(n * 0.37 + floorf(t * 2.6 + n * 0.33 + k * 0.5) * 0.61, 1.0))
				var v := Vector2.from_angle(ang) * 26.0 * ph + Vector2(0, 30.0 * ph * ph)
				draw_line(q + v, q + v * 1.25, Color(1.0, 0.85, 0.4, 1.0 - ph), 1.6, true)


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


func _bolt(p: Vector2, dir: float, team: int, a: float) -> void:
	var c: Color = Cfg.TEAM_COLORS[team]
	draw_line(p - Vector2(14.0 * dir, 0), p, Color(c.lightened(0.5), 0.9 * a), 4.0, true)
	draw_circle(p, 3.0, Color(1, 1, 1, a), true, -1.0, true)


## A puff where a Grey went down, `k` from 0 to 1 as it clears.
func _poof(p: Vector2, k: float) -> void:
	if k < 0.0 or k > 1.0:
		return
	for i in 7:
		var d := Vector2.from_angle(TAU * i / 7.0) * (6.0 + 22.0 * k)
		draw_circle(p + d, 6.0 * (1.0 - k) + 1.0, Color(0.85, 0.85, 0.95, 0.8 * (1.0 - k)), true, -1.0, true)


## A cow sprite; a `probed` one is tinted and wears the probe antenna, as the
## arena draws it.
func _cow(p: Vector2, sc: float, rot := 0.0, a := 1.0, probed := false) -> void:
	var mod := Color(0.85, 1.0, 0.7) if probed else Color.WHITE
	mod.a = a
	WinScreen._tex(self, "cow", -1, p, Vector2(22, 22), sc, rot, mod)
	if probed:
		var xf := Transform2D(rot, Vector2(sc, sc), 0.0, p)
		var ant := xf * Vector2(16.0, -16.0)
		draw_line(xf * Vector2(14.0, -9.0), ant, Color(INK, a), 2.0 * sc, true)
		draw_circle(ant, 2.6 * sc, Color(PROBE_GREEN, a), true, -1.0, true)


## A cow on its legs, walking in place (`walk` is its stride's phase).
func _cow_walking(p: Vector2, sc: float, walk: float) -> void:
	var bob := -absf(sin(walk)) * 1.2
	for kk in 4:
		var lx: float = [-10.0, -5.0, 6.0, 11.0][kk]
		var ph := walk + (PI if kk % 2 == 0 else 0.0)
		var hip := p + Vector2(lx, 2.0 + bob) * sc
		var hoof := p + Vector2(lx + sin(ph) * 2.0, 10.0) * sc
		draw_line(hip, hoof, INK, 6.0 * sc, true)
		draw_line(hip, hoof, Color("e6e8f0"), 3.4 * sc, true)
		draw_circle(hoof, 2.6 * sc, Color("3a2f40"), true, -1.0, true)
	_cow(p + Vector2(0, bob) * sc, sc)


## A cow held over a Grey's head, as it carries one.
func _carried(feet: Vector2, sc: float, a := 1.0) -> void:
	_cow(feet + Vector2(0, -44.0) * sc, 0.62 * sc, sin(_t * 8.0) * 0.06, a)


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


## Sprite `name` with its `pivot` at `pos`, mirrored when `flip`.
func _texf(name: String, team: int, pos: Vector2, pivot: Vector2, sc: float, flip: bool, rot := 0.0) -> void:
	draw_set_transform(pos, rot, Vector2((-1.0 if flip else 1.0) * sc / Art.RS, sc / Art.RS))
	draw_texture(Art.tex(name, team), -pivot * Art.RS)
	draw_set_transform(Vector2.ZERO)


## The tractor being driven `face` (1 right, -1 left) by a Grey of `team`:
## the engine shakes it, the wheels turn and exhaust puffs off the back.
func _tractor_driven(o: Vector2, sc: float, team: int, face: float) -> void:
	var flip := face < 0.0
	var shake := sin(_t * 40.0) * 0.6 * sc
	var p := o + Vector2(0, shake)
	for k in 3:
		var ph := fmod(_t * 1.6 + k / 3.0, 1.0)
		var pp := p + Vector2(face * (-26.0 - 14.0 * ph), -40.0 - 20.0 * ph) * sc
		draw_circle(pp, (2.5 + 5.0 * ph) * sc, Color(0.75, 0.75, 0.82, 0.55 * (1.0 - ph)), true, -1.0, true)
	var bounce := maxf(0.0, sin(_t * 9.0 - 0.6)) * 1.6 * sc
	_grey(p + Vector2(0, -14.0 * sc - bounce), sc, team, 0.0, flip)
	_texf("tractor", -1, p, Vector2(44, 38), sc, flip)
	var spin := _t * 7.0 * face
	_texf("wheel", -1, p + Vector2(-17.0 * face, 5.0) * sc, Vector2(16, 16), sc * 30.0 / 32.0, false, spin)
	_texf("wheel", -1, p + Vector2(19.0 * face, 10.0) * sc, Vector2(16, 16), sc * 20.0 / 32.0, false, spin * 1.5)


func _tractor_parked(o: Vector2, sc: float) -> void:
	WinScreen._tex(self, "tractor", -1, o, Vector2(44, 38), sc)
	WinScreen._tex(self, "wheel", -1, o + Vector2(-17, 5) * sc, Vector2(16, 16), sc * 30.0 / 32.0)
	WinScreen._tex(self, "wheel", -1, o + Vector2(19, 10) * sc, Vector2(16, 16), sc * 20.0 / 32.0)


## A team's silo wall with its ledge, on the ground at `base`.
func _silo(base: Vector2, team: int) -> void:
	var c: Color = Cfg.TEAM_COLORS[team]
	var r := Rect2(base.x - 6.0, 12.0, 46.0, base.y - 12.0)
	draw_rect(r, c.darkened(0.45))
	draw_rect(Rect2(r.position.x, r.position.y, 8.0, r.size.y), c.darkened(0.2))
	draw_rect(Rect2(base.x - 26.0, base.y - 24.0, 26.0, 6.0), Color("8a6440"))
	draw_arc(Vector2(base.x + 17.0, 12.0), 23.0, PI, TAU, 20, c, 4.0, true)


## A Probe Station as the arena draws one; `team` -1 is unclaimed.
func _station_at(p: Vector2, team: int, sc: float) -> void:
	var rim: Color = NEUTRAL if team < 0 else Cfg.TEAM_COLORS[team]
	WinScreen._tex(self, "station", -1, p, Vector2(40, 36), sc)
	var r := Cfg.GATE_RADIUS * sc
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	draw_circle(p, r - 3.0 * sc, Color(rim, 0.12 + 0.06 * pulse), true, -1.0, true)
	draw_arc(p, r, 0.0, TAU, 40, INK, 6.0 * sc, true)
	draw_arc(p, r, 0.0, TAU, 40, rim, 3.5 * sc, true)
	draw_arc(p, r - 5.0 * sc, _t * 1.5, _t * 1.5 + PI * 1.3, 24, Color(rim, 0.6), 2.0 * sc, true)
	var hy := sin(_t * 3.0) * 2.0 * sc
	draw_polyline(PackedVector2Array([p + Vector2(-8, 6) * sc + Vector2(0, hy), p + Vector2(0, -5) * sc + Vector2(0, hy),
			p + Vector2(8, 6) * sc + Vector2(0, hy)]), rim.lightened(0.3), 3.0 * sc, true)
	var top := p + Vector2(0, -r - 14.0 * sc)
	draw_line(p + Vector2(0, -r - 2.0 * sc), top, INK, 4.0 * sc, true)
	draw_line(p + Vector2(0, -r - 2.0 * sc), top, Color("b7bfd8"), 2.0 * sc, true)
	draw_circle(top, 3.5 * sc, rim, true, -1.0, true)


func _wormhole(p: Vector2, sc := 1.0) -> void:
	var r := Cfg.GATE_RADIUS * sc
	draw_circle(p, r + 3.0 * sc, INK, true, -1.0, true)
	draw_circle(p, r, Color("061224"), true, -1.0, true)
	WinScreen._tex(self, "swirl", -1, p, Vector2(32, 32), 0.78 * sc, _t * 2.4, Color(CYAN, 0.9))
	WinScreen._tex(self, "swirl", -1, p, Vector2(32, 32), 0.5 * sc, -_t * 1.5 + 1.0, Color(Color("b48cff"), 0.8))
	draw_circle(p, 4.0 * sc, Color.WHITE, true, -1.0, true)
	draw_arc(p, r + 1.0 * sc, 0.0, TAU, 40, Color(CYAN, 0.8), 2.5 * sc, true)


## A team's crop circle with its beacon pole and pennant, as the arena draws
## them, centred on `base` on the ground.
func _crop_flag(base: Vector2, team: int, sc: float, circle := true, flag := true) -> void:
	var c: Color = Cfg.TEAM_COLORS[team]
	if circle:
		_crop_circle(base + Vector2(0, 4.0 * sc), c, sc)
	if not flag:
		return
	var wave := sin(_t * 4.0 + team) * 3.0 * sc
	var fd := (1.0 if team == 0 else -1.0) * sc
	draw_line(base, base + Vector2(0, -44) * sc, Color("8b93b3"), 3.0 * sc, true)
	draw_colored_polygon(PackedVector2Array([
		base + Vector2(0, -44) * sc, base + Vector2(fd * 22, -38 * sc + wave), base + Vector2(0, -31) * sc]), c)
	draw_circle(base + Vector2(0, -46) * sc, 3.0 * sc, Color.WHITE, true, -1.0, true)


func _crop_circle(p: Vector2, c: Color, sc: float) -> void:
	draw_set_transform(p, 0.0, Vector2(sc, 0.32 * sc))
	draw_circle(Vector2.ZERO, 58.0, Color(0.05, 0.1, 0.06, 0.6), true, -1.0, true)
	draw_arc(Vector2.ZERO, 54.0, 0.0, TAU, 48, c, 4.0, true)
	draw_arc(Vector2.ZERO, 36.0, 0.0, TAU, 40, Color(c, 0.7), 3.0, true)
	draw_circle(Vector2.ZERO, 12.0, Color(c, 0.85), true, -1.0, true)
	for k in 6:
		var a := TAU * k / 6.0 + _t * 0.3
		draw_circle(Vector2.from_angle(a) * 45.0, 5.0, Color(c, 0.85), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
