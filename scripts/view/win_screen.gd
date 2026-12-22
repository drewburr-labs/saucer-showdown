extends RefCounted
## The win screen, drawn by the HUD once a map's win is confirmed. It comes in
## two parts: first a pop-up naming how the map was won and nothing else, then
## (once the pop-up slides away) the match board: a slot per map the match can
## run to, each won map showing how it was won in the winner's colours, plus
## the score and what to press next.

const Cfg = preload("res://scripts/sim/config.gd")
const Sim = preload("res://scripts/sim/sim.gd")
const Art = preload("res://scripts/view/art.gd")

const INK := Color("140f26")
const SKIN := Color("aab5c6")
const GOLD := Color("ffd84a")
const SLIDE := 0.45 # seconds the pop-up takes to slide off and the board to slide on
const GREY_SCALE := 1.12 # as the arena draws them

## What each kind of win is called on the pop-up, by Sim.Win.
const POP_NAMES := ["", "MILITARY VICTORY", "ECONOMIC VICTORY", "TRACTOR VICTORY", "BULL VICTORY"]


## Draw the whole screen on `hud`, `t` seconds after the win was confirmed.
## `hold` is how long the pop-up stays before the board takes over.
static func draw(hud, game, sim: Sim, t: float, hold: float) -> void:
	var slide := _ease(clampf((t - hold) / SLIDE, 0.0, 1.0))
	hud.draw_rect(Rect2(0, 0, Cfg.W, Cfg.H), Color(0.0, 0.0, 0.05, lerpf(0.3, 0.5, slide)))
	if slide < 1.0:
		_draw_popup(hud, sim, t, -slide * Cfg.W)
	if slide > 0.0:
		_draw_board(hud, game, sim, t - hold - SLIDE, (1.0 - slide) * Cfg.W)


static func _ease(k: float) -> float:
	return 1.0 - pow(1.0 - k, 3.0)


## Overshoots a little then settles: for things popping in.
static func _pop(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	var c := 2.2
	return 1.0 + (c + 1.0) * pow(k - 1.0, 3.0) + c * pow(k - 1.0, 2.0)


# --- Part one: the pop-up ------------------------------------------------

static func _draw_popup(hud, sim: Sim, t: float, ox: float) -> void:
	var c: Color = Cfg.TEAM_COLORS[sim.winner]
	var grow := _pop(t / 0.35)
	var h := 150.0 * clampf(t / 0.2, 0.0, 1.0)
	var mid := 340.0
	var top := mid - h * 0.5
	hud.draw_rect(Rect2(ox, top, Cfg.W, h), Color(0.03, 0.02, 0.1, 0.94))
	for i in 3:
		var a := 0.9 - i * 0.3
		hud.draw_line(Vector2(ox, top - i * 3), Vector2(ox + Cfg.W, top - i * 3), Color(c, a), 2.0)
		hud.draw_line(Vector2(ox, top + h + i * 3), Vector2(ox + Cfg.W, top + h + i * 3), Color(c, a), 2.0)
	if t < 0.05:
		return
	var size := int(maxf(8.0, 76.0 * grow))
	var shine := c.lightened(0.25 + 0.1 * sin(t * 6.0))
	hud._text(hud._title, Vector2(ox, mid + size * 0.36), POP_NAMES[sim.win_reason], size, shine,
			HORIZONTAL_ALIGNMENT_CENTER, Cfg.W, true, 12)


# --- Part two: the match board -------------------------------------------

static func _draw_board(hud, game, sim: Sim, t: float, ox: float) -> void:
	var c: Color = Cfg.TEAM_COLORS[sim.winner]
	var need: int = game.maps_to_win
	var slots := 2 * need - 1
	var results: Array = game.map_results
	var match_over: bool = game.match_winner >= 0
	var card := 150.0 if slots <= 3 else 128.0
	var panel := Rect2(ox + 150.0, 130.0, Cfg.W - 300.0, card + 290.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.02, 0.1, 0.95)
	sb.border_color = Color(c, 0.9)
	sb.set_border_width_all(3)
	sb.border_width_top = 6
	sb.set_corner_radius_all(18)
	hud.draw_style_box(sb, panel)
	var x0 := panel.position.x
	var w := panel.size.x
	var y := panel.position.y

	hud._text(hud._font, Vector2(x0, y + 40), game.match_name(need).to_upper(), 17, GOLD, HORIZONTAL_ALIGNMENT_CENTER, w)
	var title: String = "%s wins the %s" % [Cfg.TEAM_NAMES[sim.winner], "match!" if match_over else "round"]
	hud._text(hud._title, Vector2(x0, y + 90), title.to_upper(), 44, c.lightened(0.2), HORIZONTAL_ALIGNMENT_CENTER, w, true, 8)

	# A card per map the match can run to.
	var gap := 26.0 if slots <= 3 else 18.0
	var row_w := slots * card + (slots - 1) * gap
	var cy := y + 132.0
	for i in slots:
		var r := Rect2(x0 + (w - row_w) * 0.5 + i * (card + gap), cy, card, card)
		var latest := i == results.size() - 1
		var k := _pop((t - 0.1) / 0.4) if latest else 1.0
		if latest and t < 0.1:
			k = 0.0
		_draw_slot(hud, r, i, results[i] if i < results.size() else [], k, match_over, t)

	# The score, in each team's colour.
	var sy := cy + card + 62.0
	var left: String = Cfg.TEAM_NAMES[0].to_upper()
	var right: String = Cfg.TEAM_NAMES[1].to_upper()
	var mid := "%d  –  %d" % [game.map_wins[0], game.map_wins[1]]
	var fs := 30
	var mw: float = hud._title.get_string_size(mid, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var cx := x0 + w * 0.5
	var pad := 22.0
	hud._text(hud._title, Vector2(cx - mw * 0.5, sy), mid, fs, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, -1, true)
	var lx := cx - mw * 0.5 - pad - 400.0
	hud._text(hud._title, Vector2(lx, sy), left, fs, Cfg.TEAM_COLORS[0].lightened(0.15), HORIZONTAL_ALIGNMENT_RIGHT, 400.0, true)
	hud._text(hud._title, Vector2(cx + mw * 0.5 + pad, sy), right, fs, Cfg.TEAM_COLORS[1].lightened(0.15), HORIZONTAL_ALIGNMENT_LEFT, -1, true)

	var blink := 0.55 + 0.35 * sin(t * 3.0)
	var secs := maxi(1, ceili((game.NEXT_ROUND - game._win_ticks) / 60.0))
	var next := "Round %d starts in %d   ·   Enter to start now" % [results.size() + 1, secs]
	if match_over:
		next = hud._vote_line()
	hud._text(hud._font, Vector2(x0, sy + 64), next, 18, Color(1, 1, 1, blink), HORIZONTAL_ALIGNMENT_CENTER, w)


## One map's card: how it was won (`result` is [team, Sim.Win]), or a blank
## for a map still to play, or one the match was decided without. `k` scales
## the icon as it pops in.
static func _draw_slot(hud, r: Rect2, i: int, result: Array, k: float, match_over: bool, t: float) -> void:
	hud._text(hud._font, Vector2(r.position.x, r.position.y - 8), "ROUND %d" % (i + 1), 13, Color(1, 1, 1, 0.5),
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(14)
	sb.set_border_width_all(2)
	if result.is_empty():
		sb.bg_color = Color(1, 1, 1, 0.03)
		sb.border_color = Color(1, 1, 1, 0.12 if match_over else 0.25)
		hud.draw_style_box(sb, r)
		var mark := "–" if match_over else "?"
		hud._text(hud._title, Vector2(r.position.x, r.get_center().y + 18), mark, 48, Color(1, 1, 1, 0.12 if match_over else 0.3),
				HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		return
	var team: int = result[0]
	var how: int = result[1]
	var c: Color = Cfg.TEAM_COLORS[team]
	sb.bg_color = Color(c, 0.16)
	sb.border_color = c
	sb.set_border_width_all(3)
	hud.draw_style_box(sb, r)
	if k <= 0.0:
		return
	var sc := (1.25 if r.size.x >= 150.0 else 1.1) * k
	var p := r.get_center() + Vector2(0, -12)
	var at: float = hud._t + i * 0.37 # each card's animation a little out of step with the others
	match how:
		Sim.Win.TRACTOR:
			_tractor_icon(hud, p, sc, team, at)
		Sim.Win.BULL:
			_bull_icon(hud, p, sc, team, at)
		Sim.Win.MILITARY:
			_warrior_icon(hud, p, sc * 1.15, team, at)
		Sim.Win.ECONOMIC:
			_cow_icon(hud, p, sc * 1.2, team, at)
	hud._text(hud._title, Vector2(r.position.x, r.end.y - 12), Sim.WIN_NAMES[how].to_upper(), 17, c.lightened(0.3),
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, true, 5)


# --- Icons -----------------------------------------------------------------
# Each runs on `t`, a clock in seconds, and stays inside its card.

## Draws sprite `name` with its SVG-space `pivot` at `pos`, `scale` times its size.
static func _tex(hud, name: String, team: int, pos: Vector2, pivot: Vector2, scale: float, rot := 0.0,
		mod := Color.WHITE) -> void:
	hud.draw_set_transform(pos, rot, Vector2(scale / Art.RS, scale / Art.RS))
	hud.draw_texture(Art.tex(name, team), -pivot * Art.RS, mod)
	hud.draw_set_transform(Vector2.ZERO)


## A grey of `team` driving the tractor on the spot: the engine shakes it, the
## wheels turn, exhaust puffs off the back and the rider bounces along.
static func _tractor_icon(hud, p: Vector2, sc: float, team: int, t: float) -> void:
	var c: Color = Cfg.TEAM_COLORS[team]
	var shake := sin(t * 40.0) * 0.6 + sin(t * 9.0) * 0.5 # engine rumble plus a bumpy field
	var o := p + Vector2(0, 17.0 + shake) * sc # the tractor's own centre
	# Exhaust: puffs rise and grow from the stack at the back, fading as they go.
	for k in 3:
		var ph := fmod(t * 1.6 + k / 3.0, 1.0)
		var pp := o + Vector2(-26.0 - 14.0 * ph, -40.0 - 20.0 * ph) * sc
		hud.draw_circle(pp, (2.5 + 5.0 * ph) * sc, Color(0.75, 0.75, 0.82, 0.55 * (1.0 - ph)), true, -1.0, true)
	# The rider sits where the sim puts one (its centre 29 px over the tractor's) and
	# bounces a beat behind the tractor.
	var bounce := maxf(0.0, sin(t * 9.0 - 0.6)) * 1.6
	var feet := o + Vector2(0, -14.0 - bounce) * sc
	for side in [-1.0, 1.0]:
		var hip := feet + Vector2(side * 3.5, -7.0) * sc * GREY_SCALE
		var foot := o + Vector2(side * 3.5 + 5.0, -16.0) * sc
		hud.draw_line(hip, foot, INK, 6.0 * sc, true)
		hud.draw_line(hip, foot, c.darkened(0.45), 3.2 * sc, true)
	_tex(hud, "grey", team, o + Vector2(0, -29.0 - bounce) * sc, Vector2(18, 24), sc * GREY_SCALE, sin(t * 4.5) * 0.05)
	_tex(hud, "tractor", -1, o, Vector2(44, 38), sc)
	var spin := t * 7.0
	_tex(hud, "wheel", -1, o + Vector2(-17, 5) * sc, Vector2(16, 16), sc * 30.0 / 32.0, spin)
	_tex(hud, "wheel", -1, o + Vector2(19, 10) * sc, Vector2(16, 16), sc * 20.0 / 32.0, spin * 1.5)
	# Dust kicked up behind the back wheel.
	for k in 2:
		var ph := fmod(t * 2.4 + k * 0.5, 1.0)
		var dp := o + Vector2(-34.0 - 12.0 * ph, 18.0 - 6.0 * ph) * sc
		hud.draw_circle(dp, (1.5 + 3.0 * ph) * sc, Color(0.62, 0.52, 0.42, 0.5 * (1.0 - ph)), true, -1.0, true)


## A grey of `team` shooing the bull along: the bull trots on the spot, snorting,
## with the grey waving its arms behind it.
static func _bull_icon(hud, p: Vector2, sc: float, team: int, t: float) -> void:
	var c: Color = Cfg.TEAM_COLORS[team]
	var g := sc * GREY_SCALE
	var o := p + Vector2(12.0, 20.0 + absf(sin(t * 7.0)) * -1.5) * sc # the bull's centre
	var ground := p.y + 37.0 * sc
	# The grey, hopping behind it.
	var hop := absf(sin(t * 6.0)) * 4.0
	var gp := p + Vector2(-30.0, 22.0 - hop) * sc
	for side in [-1.0, 1.0]:
		var hip := gp + Vector2(side * 3.5, 9.0) * g
		var foot := Vector2(gp.x + side * 4.0 * g, ground - hop * sc)
		hud.draw_line(hip, foot, INK, 6.0 * sc, true)
		hud.draw_line(hip, foot, c.darkened(0.45), 3.2 * sc, true)
		var hand := gp + Vector2(side * 13.0, -14.0 + sin(t * 12.0 + side) * 5.0) * g
		hud.draw_line(gp + Vector2(side * 7.0, 0.0) * g, hand, INK, 5.0 * sc, true)
		hud.draw_line(gp + Vector2(side * 7.0, 0.0) * g, hand, c, 2.6 * sc, true)
	_tex(hud, "grey", team, gp, Vector2(18, 24), g, sin(t * 6.0) * 0.06)
	# The bull's legs, then its body.
	for k in 4:
		var lx: float = [-17.0, -10.0, 9.0, 16.0][k]
		var swing := sin(t * 7.0 + (PI if k % 2 == 0 else 0.0)) * 3.0
		var hip := o + Vector2(lx, 6.0) * sc
		var hoof := Vector2(o.x + (lx + swing) * sc, ground)
		hud.draw_line(hip, hoof, INK, 8.0 * sc, true)
		hud.draw_line(hip, hoof, Color("3f241c"), 4.6 * sc, true)
	_tex(hud, "bull", -1, o, Vector2(34, 30), sc)
	# Snorts from its nose.
	for k in 2:
		var ph := fmod(t * 1.8 + k * 0.5, 1.0)
		hud.draw_circle(o + Vector2(38.0 + 12.0 * ph, 2.0 - 5.0 * ph) * sc, (1.5 + 3.0 * ph) * sc,
				Color(0.9, 0.9, 0.95, 0.5 * (1.0 - ph)), true, -1.0, true)


## A grey of `team` armed as a warrior, firing its ray gun every so often: a
## muzzle flash, a kick back, and a bolt flying off to the card's edge.
static func _warrior_icon(hud, p: Vector2, sc: float, team: int, t: float) -> void:
	var c: Color = Cfg.TEAM_COLORS[team]
	var g := sc * GREY_SCALE
	var every := 0.9
	var since := fmod(t, every) # seconds since the last shot
	var kick := maxf(0.0, 1.0 - since / 0.12) * 2.0
	var breathe := sin(t * 3.0) * 0.6
	var feet := p + Vector2(-9, 22) * sc # off centre, so grey and gun together are
	var at := func(v: Vector2) -> Vector2: return feet + v * g
	var up := Vector2(-kick, breathe) # the upper body: kicks back on a shot, breathes between
	for side in [-1.0, 1.0]:
		var hip: Vector2 = at.call(Vector2(side * 3.5, -7.0) + up * 0.5)
		var foot: Vector2 = at.call(Vector2(side * 5.0, 0.0))
		hud.draw_line(hip, foot, INK, 6.0 * sc, true)
		hud.draw_line(hip, foot, c.darkened(0.45), 3.2 * sc, true)
		hud.draw_circle(foot + Vector2(1.0, -0.5) * sc, 2.8 * sc, INK, true, -1.0, true)
	var shoulder := Vector2(0, -16.0) + up
	var hand: Vector2 = at.call(Vector2(11.0, -15.0) + up)
	_arm(hud, at.call(shoulder + Vector2(1.0, 0)), at.call(Vector2(8.0, -13.0) + up), c.darkened(0.35), sc)
	var body: Vector2 = at.call(Vector2(0, -15.0) + up)
	var tilt := -kick * 0.03
	_tex(hud, "grey", team, body, Vector2(18, 24), g, tilt)
	_tex(hud, "warrior", team, body, Vector2(18, 24), g, tilt)
	_arm(hud, at.call(shoulder + Vector2(-3.0, 0)), hand, c.darkened(0.15), sc)
	_tex(hud, "raygun", team, hand, Vector2(5, 7), sc * 0.9, -kick * 0.08)
	var muzzle := hand + Vector2(22, -3) * sc
	if since < 0.08:
		hud.draw_circle(muzzle, (6.0 - since * 40.0) * sc, Color(c.lightened(0.6), 0.85), true, -1.0, true)
		hud.draw_circle(muzzle, 3.0 * sc, Color.WHITE, true, -1.0, true)
	# The bolt, flying out until it leaves the card.
	var fly := since / 0.3
	if fly < 1.0:
		var bx := muzzle + Vector2(4.0 + 30.0 * fly, 0) * sc
		var a := 1.0 - fly * fly
		hud.draw_line(bx - Vector2(12, 0) * sc, bx, Color(c.lightened(0.5), 0.9 * a), 4.0 * sc, true)
		hud.draw_circle(bx, 2.6 * sc, Color(1, 1, 1, a), true, -1.0, true)


static func _arm(hud, a: Vector2, b: Vector2, col: Color, sc: float) -> void:
	hud.draw_line(a, b, INK, 5.5 * sc, true)
	hud.draw_line(a, b, col, 2.8 * sc, true)
	hud.draw_circle(b, 2.6 * sc, INK, true, -1.0, true)
	hud.draw_circle(b, 1.7 * sc, SKIN, true, -1.0, true)


## A cow glowing in `team`'s colour, like a probed one, walking on the spot:
## legs stepping, body bobbing and tail-end swaying, the antenna light pulsing.
static func _cow_icon(hud, p: Vector2, sc: float, team: int, t: float) -> void:
	p += Vector2(0, 5) * sc # the cow reaches 22 px above its pivot but only 12 below (to its hooves)
	var c: Color = Cfg.TEAM_COLORS[team]
	var pulse := 0.8 + 0.2 * sin(t * 5.0)
	for i in 6:
		var rr := (40.0 - i * 5.0) * sc
		hud.draw_circle(p, rr, Color(c.lightened(0.3), 0.06 * pulse), true, -1.0, true)
	var walk := t * 7.0
	var bob := -absf(sin(walk)) * 1.5
	var rot := sin(walk * 0.5) * 0.04
	var body := p + Vector2(0, bob) * sc
	var xf := Transform2D(rot, body)
	for kk in 4:
		var lx: float = [-10.0, -5.0, 6.0, 11.0][kk]
		var swing := sin(walk + (PI if kk % 2 == 0 else 0.0)) * 2.5
		var hip := xf * (Vector2(lx, 2.0) * sc)
		var hoof := p + Vector2(lx + swing, 10.0 - maxf(0.0, -sin(walk + (PI if kk % 2 == 0 else 0.0))) * 1.5) * sc
		hud.draw_line(hip, hoof, INK, 6.0 * sc, true)
		hud.draw_line(hip, hoof, Color("e6e8f0"), 3.4 * sc, true)
		hud.draw_circle(hoof, 2.6 * sc, Color("3a2f40"), true, -1.0, true)
	_tex(hud, "cow", -1, body, Vector2(22, 22), sc, rot, Color.WHITE.lerp(c.lightened(0.4), 0.35))
	var ant := xf * (Vector2(16.0, -16.0 + sin(t * 6.0) * 1.0) * sc)
	hud.draw_line(xf * (Vector2(14.0, -9.0) * sc), ant, INK, 2.0 * sc, true)
	hud.draw_circle(ant, (3.4 + pulse) * sc, Color(c.lightened(0.5), 0.5 * pulse), true, -1.0, true)
	hud.draw_circle(ant, 2.6 * sc, c.lightened(0.35), true, -1.0, true)
