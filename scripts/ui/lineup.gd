extends Container
## A team in a lobby: its Overlord's seat in the air and its Greys' in a row on
## the ground. Its children are the seats, the Overlord's first. The teams face
## each other, so Kepler's Greys stand in the opposite order to Zeta's.

const Cfg = preload("res://scripts/sim/config.gd")
const Art = preload("res://scripts/view/art.gd")

const GAP := 6.0
const TEXT_H := 62.0 # a seat's name and the two lines under it
const SAUCER := 1.55 # how big things are drawn, against the arena
const GREY := 2.2
const TOP_H := 84.0 + TEXT_H
const GROUND_H := 114.0 + TEXT_H
const SAUCER_W := 220.0

var team := 0


func _get_minimum_size() -> Vector2:
	return Vector2(0, TOP_H + GAP + GROUND_H)


func _notification(what: int) -> void:
	if what != NOTIFICATION_SORT_CHILDREN:
		return
	var seats := get_children()
	if seats.is_empty():
		return
	var low := size.y - GROUND_H
	fit_child_in_rect(seats[0], Rect2((size.x - SAUCER_W) * 0.5, 0, SAUCER_W, TOP_H))
	var greys := seats.size() - 1
	var w := minf(170.0, (size.x + GAP) / maxi(3, greys) - GAP)
	var left := (size.x - greys * w - (greys - 1) * GAP) * 0.5
	for i in greys:
		var at := i if team == 0 else greys - 1 - i
		fit_child_in_rect(seats[1 + i], Rect2(left + at * (w + GAP), low, w, GROUND_H))
	queue_redraw()


func _draw() -> void:
	# The ground they stand on, out to the panel's edges.
	var c: Color = Cfg.TEAM_COLORS[team]
	var y := size.y - TEXT_H
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(c.darkened(0.78), 0.95)
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	draw_style_box(sb, Rect2(-14, y, size.x + 28, TEXT_H + 14))
	draw_rect(Rect2(-14, y - 1.5, size.x + 28, 3), Color(c, 0.7))


## Who's in a seat: the saucer, hovering, or one of the Greys. Ready, a saucer's
## lights go green and a Grey waves; an open seat is only a dark shape.
class Figure extends Control:
	const LAMPS := preload("res://scripts/view/arena_view.gd").LAMPS
	const GREEN := Color("7dff9a")
	const SHADE := Color(0.13, 0.11, 0.26)

	var team := 0
	var slot := -1 # which Grey, or -1 for the Overlord
	var ready_now := false
	var open := false
	var _t := 0.0

	func _init(p_team: int, p_slot: int, p_ready := false, p_open := false) -> void:
		team = p_team
		slot = p_slot
		ready_now = p_ready
		open = p_open
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		size_flags_vertical = Control.SIZE_EXPAND_FILL

	func _process(_delta: float) -> void:
		if is_visible_in_tree():
			_t = Time.get_ticks_msec() / 1000.0 # (seats are rebuilt often; a clock of their own would jump)
			queue_redraw()

	func _draw() -> void:
		var side := 1.0 if team == 0 else -1.0
		var mod := SHADE if open else Color.WHITE
		if slot < 0:
			var p := Vector2(size.x * 0.5, size.y * 0.5 + 5.0 + (0.0 if open else sin(_t * 2.0 + team * 1.7) * 3.0))
			Art.draw(self, "saucer", team, 0, p, Vector2(side, 1.0) * SAUCER, 0.0, mod)
			if ready_now:
				for l: Vector2 in LAMPS:
					draw_circle(p + l * SAUCER, 2.6 * SAUCER, Color(GREEN, 0.35), true, -1.0, true)
					draw_circle(p + l * SAUCER, 1.6 * SAUCER, GREEN, true, -1.0, true)
			return
		var feet := Vector2(size.x * 0.5, size.y)
		draw_set_transform(feet, 0.0, Vector2(1.0, 0.2))
		draw_circle(Vector2.ZERO, 13.0 * GREY, Color(0, 0, 0, 0.35), true, -1.0, true)
		draw_set_transform(Vector2.ZERO)
		var anim: Array = Art.GREY_BIG["wave" if ready_now else "idle"]
		var breath := 0.0 if open else 0.006 * sin(_t * 2.6 + slot * 1.9 + team)
		Art.draw(self, "grey%d_big" % slot, team, Art.frame(anim, _t * 1.1 + slot * 0.3), feet,
				Vector2(side * (1.0 - breath), 1.0 + breath) * GREY, 0.0, mod)
