extends Node2D
## Draws the arena from the sim's state each frame: the SVG sprites in
## assets/sprites, animated here, plus particles and an additive glow pass.
## Nothing in this file feeds back into the simulation.

const Cfg = preload("res://scripts/sim/config.gd")
const E = preload("res://scripts/sim/entities.gd")
const Art = preload("res://scripts/view/art.gd")

const RS := Art.RS
const GOLD := Color("ffd84a")
const CYAN := Color("59d7ff")
const INK := Color("140f26")
const FX_LIFE := 1.1
const PEN_MID := -18.0 # the middle of a pen's sprites, from where the bull wins toward the middle of the map
const GATE_MID := 69.0 # and of its gate's
const GATE_POST := Vector2(66.0, 34.0) # the post the gate shuts against, from there too
const GATE_FRAMES := 16
const GATE_TIME := 0.45 # seconds it takes to swing shut
const GATE_BOUNCE := 0.16
const FUEL_RED := Color("ff4433")
const FUEL_GREEN := Color("5dff6e")
const FUEL_SIZE := Vector2(32.0, 5.0)
const FUEL_LOW := 0.3 # below this the hover's bar flashes and its jets sputter
const REFILL_SHOW := 0.55 # how long the green bar shows after a landing
const PAD := 0.74 # how big the cow over a Probe Station is, to its sprite
const PAD_COW := Vector2(44, 78) # its hooves on that sprite, which stand here:
const PAD_TOP := Vector2(0, 16.5) # from the station's centre
const COW_SPAN := Vector2(46, 79) # its top and bottom on that sprite
const PRIZE_GUN := Vector2(-13, -17) # what a station hands out, over the cow
const PRIZE_X2 := Vector2(13, -17)
const GUN_READY := Vector2(0, -44) # and where the gun waits, over a Grey being upgraded
const PROBE_TIME := 0.7 # the rings that paint a cow
const CHEVRONS := Vector2(0, -19) # a Boost Pad's, over its cow
const CHEVRONS_UP := Vector2(0, -95) # and while a Grey stands there, over its cow and name
const BOOST_DIVE := 0.28 # the cow dropping into the pad as the Grey takes off
const BOOST_BURST := 0.45 # and the streaks it leaves
const GHOSTS := [0.12, 0.08, 0.04] # how long ago each afterimage of a boosted Grey was
const GHOST := Color(0.6, 0.9, 1.0)
const WISP_LIFE := 0.32
const WISP_RATE := 22.0 # a second, off each boosted Grey
const PRIZE_RANGE := 190.0 # how near a cow is when its prize lights alone
# When, from 0 to 1, each part of turning a Grey into a warrior is done: the cow
# is in the slot, its light has reached the gun, and the gun and armour are on.
const UP_COW := 0.32
const UP_GUN := 0.52
const UP_ARMED := 0.82
const BOARD := 30.0 # a platform board's length
const LAMPS := [Vector2(-32.8, 5.4), Vector2(-18.2, 6.8), Vector2(0, 7.3), Vector2(18.2, 6.8), Vector2(32.8, 5.4)] # on a saucer's rim, from its pivot
const SIDE := (Art.WIDEST - Cfg.W) * 0.5 # the scenery past each end of the arena, at its widest
const GREY_SCALE := 1.12 # drawn a touch larger than the hitbox so they read at a glance
# Where a damaged saucer shows its hits: [scorch centre, crack] in pixels from its pivot.
const SCORCHES := [
	[Vector2(-17, -3), [Vector2(-22, -6), Vector2(-17, -3), Vector2(-19, 1), Vector2(-14, 3)]],
	[Vector2(18, 1), [Vector2(12, -4), Vector2(17, 0), Vector2(23, -2), Vector2(21, 4)]],
]

var sim # Sim
var labels: Dictionary = {} # unit id -> "P1"

var _t := 0.0
var _fx: Array = [] # text pop-ups
var _parts: Array = [] # particles
var _stars: Array = []
var _clouds: Array = []
var _anim: Dictionary = {} # instance id -> per-thing animation state
var _sheets: Array[Texture2D] = [] # held so they stay loaded
var _seen_bolts: Dictionary = {}
var _charging: Array[float] = [] # each station's recharge time left, last frame
var _probing: Dictionary = {} # cow id -> seconds since it was probed
var _pulled: Dictionary = {} # and how far the pad then pulled it, which the view eases
var _boosts: Array = [] # Greys that just took off from a Boost Pad
var _wisps: Array = [] # wind left behind by boosted Greys
var _shake := 0.0
var _gate_t := [0.0, 0.0] # seconds since each pen's gate began to shut, or 0 while it's open
var _shoot_t := 4.0
var _shooting: Dictionary = {}
var _font: Font
var _title: Font
var _dot: Texture2D # soft round light, for glows
var _disc_tex: Texture2D # hard-edged white circle, for _disc()
var _glow: Node2D # additive layer, drawn over the world
var _vignette: Node2D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_font = Art.body_font()
	_title = Art.title_font()
	_rng.seed = 51

	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.45))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 128
	_dot = gt
	_disc_tex = Art.disc()

	_glow = Node2D.new()
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = mat
	_glow.draw.connect(_draw_glow)
	add_child(_glow)

	_vignette = Node2D.new()
	_vignette.draw.connect(_draw_vignette)
	add_child(_vignette)

	for i in 140:
		_stars.append({
			"p": Vector2(_rng.randf_range(0.0, Cfg.W), _rng.randf_range(0.0, 470.0)),
			"s": _rng.randf_range(0.6, 2.0) if i % 7 != 0 else 2.6,
			"ph": _rng.randf_range(0.0, TAU),
			"sp": _rng.randf_range(1.0, 3.5),
		})
	for i in 140: # and more past the ends
		var sx := _rng.randf_range(0.0, SIDE)
		_stars.append({
			"p": Vector2(sx - SIDE if i % 2 == 0 else Cfg.W + sx, _rng.randf_range(0.0, 470.0)),
			"s": _rng.randf_range(0.6, 2.0) if i % 9 != 0 else 2.6,
			"ph": _rng.randf_range(0.0, TAU),
			"sp": _rng.randf_range(1.0, 3.5),
		})
	for i in 9:
		_clouds.append({
			"x": _rng.randf_range(-SIDE, Cfg.W + SIDE),
			"y": _rng.randf_range(90.0, 330.0),
			"w": _rng.randf_range(120.0, 220.0),
			"v": _rng.randf_range(4.0, 10.0),
		})
	# Rasterise everything up front so the first frames don't hitch.
	for n in ["backdrop", "station_cow", "station_slot"]:
		Art.tex(n)
	for team in 2:
		for n: String in Art.SHEETS:
			_sheets.append(Art.sheet(n, team))
			_sheets.append(Art.sheet(n, team, true))
	_sheets.append(Art.sheet("raygun", Art.NO_TEAM))
	for size: Vector2 in [Vector2(9, 6), Vector2(22, 2), Vector2(36, 2)]:
		Art.ring(size.x, size.y)


func _process(delta: float) -> void:
	_t += delta
	for f in _fx:
		f["t"] += delta
	_fx = _fx.filter(func(f: Dictionary) -> bool: return f["t"] < FX_LIFE)
	for b: Dictionary in _boosts:
		b["t"] += delta
	_boosts = _boosts.filter(func(b: Dictionary) -> bool: return b["t"] < BOOST_BURST)
	for w: Dictionary in _wisps:
		w["t"] += delta
	_wisps = _wisps.filter(func(w: Dictionary) -> bool: return w["t"] < WISP_LIFE)
	_step_particles(delta)
	_step_gates(delta)
	if sim != null:
		_spawn_ambient(delta)
		_track_bolts()
		_track_stations()
	for id: int in _probing.keys():
		_probing[id] += delta
		if _probing[id] >= PROBE_TIME:
			_probing.erase(id)
			_pulled.erase(id)
	for c in _clouds:
		c["x"] += c["v"] * delta
		if c["x"] - c["w"] > Cfg.W + SIDE:
			c["x"] = -SIDE - c["w"]
	_shoot_t -= delta
	if _shoot_t <= 0.0:
		_shoot_t = _rng.randf_range(6.0, 14.0)
		_shooting = {"p": Vector2(_rng.randf_range(200.0, 1100.0), _rng.randf_range(80.0, 220.0)), "t": 0.0}
	if not _shooting.is_empty():
		_shooting["t"] += delta
		if _shooting["t"] > 0.8:
			_shooting = {}
	if Engine.get_process_frames() % 600 == 0:
		_prune_anim()
	_shake = maxf(0.0, _shake - delta * 18.0)
	position = Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * _shake
	queue_redraw()
	_glow.queue_redraw()


func add_events(events: Array) -> void:
	for ev: Dictionary in events:
		var team: int = ev.get("team", 0)
		var c: Color = Cfg.TEAM_COLORS[team]
		var p: Vector2 = ev["pos"]
		var text := ""
		match ev["type"]:
			"deposit":
				text = "+%d" % ev["value"]
				_burst(p, 22, GOLD, 60.0, 260.0, 0.9, true)
				_burst(p, 10, c.lightened(0.4), 30.0, 160.0, 0.7, true)
			"heist":
				text = "HEIST!"
				_burst(p, 18, Color("ff5a7a"), 80.0, 240.0, 0.6, true)
			"warrior":
				text = "WARRIOR"
				_burst(p, 30, GOLD, 80.0, 300.0, 0.8, true)
				_flash(p, 90.0, GOLD)
			"speed":
				text = "SPEED"
				_burst(p, 24, CYAN, 80.0, 300.0, 0.7, true)
				_flash(p, 80.0, CYAN)
				_boosts.append({"pos": p, "face": _booster_facing(p, team), "by": ev["by"], "t": 0.0})
			"probed":
				text = "PROBED ×2"
				_burst(p, 20, c.lightened(0.4), 40.0, 200.0, 0.8, true)
				_probing[ev["id"]] = 0.0
				_pulled[ev["id"]] = ev["from"] - p
			"claim":
				text = "CLAIMED"
				_flash(p, 110.0, c)
				_burst(p, 26, c.lightened(0.3), 60.0, 220.0, 0.8, true)
			"hit":
				_saucer_hit(sim.units[ev["id"]], p)
			"block":
				text = "BLOCKED"
				_burst(p, 16, c.lightened(0.6), 80.0, 280.0, 0.4, true)
				_flash(p, 60.0, c.lightened(0.5))
			"bull_shot":
				_burst(p, 10, Color("ff5a4a"), 40.0, 180.0, 0.4, true)
			"bull_snort":
				text = "!"
				c = Color("ff5a4a")
				_dust(p + Vector2(0, Cfg.BULL_HALF.y), 6)
			"bull_charge":
				_dust(p + Vector2(0, Cfg.BULL_HALF.y), 14)
			"kill":
				if ev["kind"] == E.Kind.OVERLORD:
					_explode(p, c, true)
				else:
					_explode(p, c, false)
			"win":
				for k in 6:
					var q := Vector2(_rng.randf_range(160.0, Cfg.W - 160.0), _rng.randf_range(120.0, 360.0))
					_burst(q, 40, c.lightened(_rng.randf_range(0.0, 0.6)), 80.0, 340.0, 1.6, true)
		if text != "":
			_fx.append({"pos": p, "t": 0.0, "text": text, "color": c})


## A station that has just finished recharging lights up with a pop.
func _track_stations() -> void:
	for i in sim.station_cd.size():
		var left: float = sim.station_cd[i]
		if i < _charging.size() and left <= 0.0 and _charging[i] > 0.0 and _charging[i] < 0.5:
			var c := station_color(sim.station_owner[i])
			_flash(sim.map.stations[i], 80.0, c)
			_burst(sim.map.stations[i], 12, c.lightened(0.4), 40.0, 150.0, 0.6, true)
	_charging.assign(sim.station_cd)


# --- Frame -----------------------------------------------------------------

func _draw() -> void:
	if sim == null:
		return
	_draw_backdrop()
	_draw_silos()
	Art.draw(self, "barn", -1, 0, sim.map.barn.position - Vector2(20, 0))
	_draw_ground()
	_draw_platforms()
	_draw_gates()
	for w: E.Wreck in sim.wrecks:
		_draw_wreck(w)
	_draw_bull()
	for u: E.Unit in sim.units:
		if u.alive and u.kind == E.Kind.OVERLORD and u.in_beam:
			_draw_beam(u)
	for c: E.Cow in sim.cows:
		if c.state != E.CowState.CARRIED:
			_draw_cow(c)
	for u: E.Unit in sim.units:
		if not u.alive:
			continue
		if u.kind == E.Kind.OVERLORD:
			_draw_overlord(u)
		else:
			_draw_grey(u)
			if u.carrying != null:
				_draw_cow(u.carrying)
	for team in 2: # its top rail is level with the ground, so it never hides anyone
		draw_pen(self, Vector2(sim.map.pen_x[team], Cfg.GROUND_Y), team, true, gate_shut(_gate_t[team]))
	_draw_particles(false)
	for b: E.Bolt in sim.bolts:
		var dir := b.vel.normalized()
		draw_line(b.pos - dir * 16.0, b.pos, Color(1, 1, 1, 0.95), 3.0, true)
	for u: E.Unit in sim.units:
		if u.alive and labels.has(u.id):
			_draw_label(u)
	for f in _fx:
		var k: float = f["t"] / FX_LIFE
		var col: Color = f["color"]
		var rise := 34.0 * (1.0 - pow(1.0 - k, 3.0))
		var a := 1.0 if k < 0.6 else 1.0 - (k - 0.6) / 0.4
		var size := int(22 + 8 * maxf(0.0, 1.0 - k * 5.0))
		var pos: Vector2 = f["pos"] + Vector2(-80.0, -26.0 - rise)
		draw_string_outline(_title, pos, f["text"], HORIZONTAL_ALIGNMENT_CENTER, 160.0, size, 6, Color(INK, a))
		draw_string(_title, pos, f["text"], HORIZONTAL_ALIGNMENT_CENTER, 160.0, size, Color(col.lightened(0.55), a))


## Everything that should light up, drawn additively over the world.
func _draw_glow() -> void:
	if sim == null:
		return
	var g := _glow
	var m = sim.map
	# Barn windows and lantern
	var b: Rect2 = m.barn
	var flick := 0.85 + 0.15 * sin(_t * 7.0) * sin(_t * 3.1)
	_light(g, b.position + Vector2(120, 81), 70.0, Color(1.0, 0.7, 0.3, 0.35 * flick))
	_light(g, b.position + Vector2(33, 95), 40.0, Color(1.0, 0.7, 0.3, 0.3 * flick))
	_light(g, b.position + Vector2(207, 95), 40.0, Color(1.0, 0.7, 0.3, 0.3 * flick))
	_light(g, b.position + Vector2(120, 104), 26.0, Color(1.0, 0.8, 0.4, 0.45 * flick))
	# Silo hatches and gauges
	for team in 2:
		var c: Color = Cfg.TEAM_COLORS[team]
		var hx := 58.0 if team == 0 else Cfg.W - 58.0
		_light(g, Vector2(hx, 420), 60.0, Color(c, 0.22 + 0.1 * sin(_t * 3.0)))
		var fill := clampf(float(sim.silo[team]) / Cfg.SILO_GOAL, 0.0, 1.0)
		if fill > 0.0:
			var gx := 32.0 if team == 0 else Cfg.W - 32.0
			var top := 630.0 - 296.0 * fill
			_light_rect(g, Rect2(gx - 26, top, 52, 630 - top), Color(c, 0.18))
	# Bull pens
	for team in 2:
		var c: Color = Cfg.TEAM_COLORS[team]
		var p := Vector2(m.pen_x[team], Cfg.GROUND_Y + 20.0)
		_light(g, p, 80.0, Color(c, 0.13 + 0.04 * sin(_t * 2.5 + team)), Vector2(1.6, 0.5))
	# Stations: lit while ready, dark while they recharge
	for i in m.stations.size():
		var p: Vector2 = m.stations[i]
		var c := station_color(sim.station_owner[i])
		if _charge(i) >= 1.0:
			_light(g, p + Vector2(0, 6), 46.0, Color(c, 0.34 + 0.12 * sin(_t * 4.0 + i)))
		else:
			_light(g, p + Vector2(0, 6), 36.0, Color(c, 0.08))
	for u: E.Unit in sim.units:
		if u.alive and u.upgrade_t > 0.0:
			var k := _upgrade_k(u)
			var c: Color = Cfg.TEAM_COLORS[u.team]
			var p: Vector2 = m.stations[u.upgrade_at]
			_light(g, p, 70.0 + 30.0 * k, Color(c.lightened(0.3), 0.75 * _bump(k, UP_COW, UP_ARMED)))
			_light(g, p, 85.0, Color(GOLD, 0.8 * _bump(k, UP_ARMED - 0.08, 1.0)))
	# Boost Pads
	for p: Vector2 in m.boost_pads:
		_light(g, p + Vector2(0, 6), 46.0, Color(CYAN, 0.34 + 0.12 * sin(_t * 4.0)))
	# Wrecks
	for w: E.Wreck in sim.wrecks:
		var fl := 0.6 + 0.4 * sin(_t * 17.0 + w.pos.x) * sin(_t * 7.0)
		_light(g, w.pos + Vector2(6, -8), 30.0, Color(1.0, 0.45, 0.15, 0.35 * fl))
	# The bull glows hotter as its temper rises.
	var bl: E.Bull = sim.bull
	if bl.temper > 0.0 or bl.mode != E.Bull.CALM:
		var heat := 1.0 if bl.mode in [E.Bull.WINDUP, E.Bull.CHARGE] else bl.temper
		_light(g, bl.pos, 60.0, Color(1.0, 0.25, 0.15, 0.3 * heat * (0.8 + 0.2 * sin(_t * 14.0))), Vector2(1.3, 0.9))
	# Units
	for u: E.Unit in sim.units:
		if not u.alive:
			continue
		var c: Color = Cfg.TEAM_COLORS[u.team]
		if u.kind == E.Kind.OVERLORD:
			var a: Dictionary = _anim.get(u.get_instance_id(), {})
			var rot: float = a.get("rot", 0.0)
			var bob: float = a.get("bob", 0.0)
			var p := u.pos + Vector2(0, bob)
			_light(g, p + Vector2(0, 14), 46.0, Color(c, 0.35), Vector2(1.3, 0.55))
			var dmg := Cfg.OV_HP - u.hp
			for k in LAMPS.size():
				var on := int(_t * 8.0) % LAMPS.size() == k
				var q: Vector2 = p + (LAMPS[k] as Vector2).rotated(rot)
				var lc := GOLD if on else c.lightened(0.6)
				var la := 0.95 if on else 0.6
				# Hits short out the lights nearest each scorch.
				if (dmg >= 1 and k == 1) or (dmg >= 2 and k == 3):
					la *= 0.15 if fmod(_t * 13.0 + k * 1.7, 3.0) > 0.4 else 1.0
				_light(g, q, 9.0 if on else 6.0, Color(lc, la))
			for k in mini(dmg, SCORCHES.size()):
				var fl := 0.55 + 0.45 * sin(_t * 19.0 + k * 3.0) * sin(_t * 7.0 + k)
				var q: Vector2 = p + (SCORCHES[k][0] as Vector2).rotated(rot)
				_light(g, q, 14.0 if dmg >= 2 else 9.0, Color(1.0, 0.5, 0.15, (0.55 if dmg >= 2 else 0.3) * fl))
			if u.guard_t > 0.0:
				_light(g, p, Cfg.GUARD_RADIUS * 1.7, Color(c.lightened(0.3), 0.5))
			if u.in_beam:
				_light(g, p + Vector2(0, 10), 30.0, Color(c.lightened(0.5), 0.6))
		else:
			if u.hovering():
				_light(g, u.pos + Vector2(0, 20), 26.0, Color(1.0, 0.6, 0.2, 0.7))
			if u.speedy:
				_light(g, u.pos + Vector2(0, 12), 26.0, Color(CYAN, 0.5))
	for cow: E.Cow in sim.cows:
		if cow.probed_by >= 0:
			_light(g, cow.pos, 36.0, Color(Cfg.TEAM_COLORS[cow.probed_by], 0.5 + 0.12 * sin(_t * 5.0)))
	# Bolts
	for bolt: E.Bolt in sim.bolts:
		var c: Color = Cfg.TEAM_COLORS[bolt.team].lightened(0.3)
		var dir := bolt.vel.normalized()
		_light(g, bolt.pos, 16.0, Color(c, 0.9))
		_light(g, bolt.pos - dir * 10.0, 13.0, Color(c, 0.5))
		_light(g, bolt.pos - dir * 22.0, 9.0, Color(c, 0.25))
	_draw_particles(true)
	# Pop-up rings
	for f in _fx:
		var k: float = f["t"] / FX_LIFE
		var col: Color = f["color"]
		col.a = (1.0 - k) * 0.8
		g.draw_arc(f["pos"], 10.0 + 46.0 * k, 0.0, TAU, 32, col, 3.0 * (1.0 - k) + 0.5, true)


## The window changed shape: the vignette is only drawn when asked.
func refit() -> void:
	_vignette.queue_redraw()


func _draw_vignette() -> void:
	var v := _vignette
	var steps := 10
	for i in steps:
		var k := float(i) / steps
		var a := 0.05 * (1.0 - k)
		var inset := 60.0 * k
		v.draw_rect(Rect2(-Art.side - 10, -10, Cfg.W + 2.0 * Art.side + 20, inset + 10), Color(0, 0, 0.05, a))
		v.draw_rect(Rect2(-Art.side - 10, Cfg.H - inset, Cfg.W + 2.0 * Art.side + 20, inset + 10), Color(0, 0, 0.05, a))
		v.draw_rect(Rect2(-Art.side - 10, -10, inset + 10, Cfg.H + 20), Color(0, 0, 0.05, a))
		v.draw_rect(Rect2(Cfg.W + Art.side - inset, -10, inset + 10, Cfg.H + 20), Color(0, 0, 0.05, a))


# --- Scenery ---------------------------------------------------------------

func _draw_backdrop() -> void:
	var bd := Art.tex("backdrop")
	draw_set_transform(Vector2(-SIDE - 16.0, -8), 0.0, Vector2(Art.WIDEST + 32.0, 736.0) / (bd.get_size()))
	draw_texture(bd, Vector2.ZERO)
	draw_set_transform(Vector2.ZERO)
	for s in _stars:
		var tw: float = 0.55 + 0.45 * sin(_t * s["sp"] + s["ph"])
		var sz: float = s["s"]
		var c := Color(1.0, 0.97, 0.9, 0.35 + 0.6 * tw)
		if sz > 2.4:
			draw_line(s["p"] - Vector2(4.0 * tw, 0), s["p"] + Vector2(4.0 * tw, 0), c, 1.0, true)
			draw_line(s["p"] - Vector2(0, 4.0 * tw), s["p"] + Vector2(0, 4.0 * tw), c, 1.0, true)
		_disc(s["p"], sz * 0.5 + 0.3 * tw, c)
	if not _shooting.is_empty():
		var k: float = _shooting["t"] / 0.8
		var head: Vector2 = _shooting["p"] + Vector2(260, 90) * k
		var tail: Vector2 = head - Vector2(70, 24) * minf(1.0, k * 3.0)
		draw_line(tail, head, Color(1, 1, 1, 0.8 * (1.0 - k)), 2.0, true)
	for c in _clouds:
		var x: float = c["x"]
		var y: float = c["y"]
		var w: float = c["w"]
		for k in 5:
			var cx := x + (k - 2) * w * 0.2
			var r := w * (0.18 + 0.06 * float(2 - absi(k - 2)))
			draw_set_transform(Vector2(cx, y - r * 0.2), 0.0, Vector2(1.0, 0.45))
			_disc(Vector2.ZERO, r, Color(0.32, 0.27, 0.55, 0.18))
			draw_set_transform(Vector2.ZERO)


func _draw_silos() -> void:
	for team in 2:
		var c: Color = Cfg.TEAM_COLORS[team]
		var right := team == 1
		Art.draw(self, "silo", team, 0, Vector2(Cfg.W - 72.0 if right else -8.0, 260.0))
		# Gauge: one segment per cow banked
		var gx := 20.0 if not right else Cfg.W - 44.0
		var top := 334.0
		var h := 296.0
		var seg := h / Cfg.SILO_GOAL
		var banked: int = sim.silo[team]
		for i in mini(banked, Cfg.SILO_GOAL):
			var y := top + h - seg * (i + 1)
			var col := c.lightened(0.15 * float(i % 2))
			draw_rect(Rect2(gx + 2, y + 1.5, 20, seg - 3), col)
			draw_rect(Rect2(gx + 3, y + 2, 5, seg - 4), Color(1, 1, 1, 0.25))
		for i in range(1, Cfg.SILO_GOAL):
			var y := top + h - seg * i
			draw_line(Vector2(gx + 2, y), Vector2(gx + 7, y), Color(1, 1, 1, 0.25), 1.0)
		if banked > 0 and banked < Cfg.SILO_GOAL:
			var y := top + h - seg * banked
			for k in 3:
				var by := y + fmod(_t * 22.0 + k * 9.0, seg * banked)
				draw_circle(Vector2(gx + 8 + k * 5, by), 1.4, Color(1, 1, 1, 0.5))
		# Deposit chevrons pointing into the hatch
		var zone: Rect2 = sim.map.silo_zone[team]
		var dir := -1.0 if not right else 1.0
		var hx := 82.0 if not right else Cfg.W - 82.0
		for k in 3:
			var ph := fmod(_t * 1.6 + k / 3.0, 1.0)
			var x := hx + dir * 22.0 * ph
			var a := sin(ph * PI) * 0.8
			var y := zone.get_center().y + 4.0
			draw_polyline(PackedVector2Array([Vector2(x - dir * 6, y - 9), Vector2(x, y), Vector2(x - dir * 6, y + 9)]), Color(c.lightened(0.4), a), 3.0, true)


## Past the arena's ends, which only a screen wider than 16:9 shows: dimmed,
## behind a glowing field in each team's colour, since saucers and shots stop there.
func _draw_sides() -> void:
	if Art.side <= 0.0:
		return
	var s := Art.side + 20.0
	for team in 2:
		var x := 0.0 if team == 0 else Cfg.W
		var d := -1.0 if team == 0 else 1.0
		draw_rect(Rect2(minf(x, x + d * s), -20, s, Cfg.H + 40), Color(0.01, 0.01, 0.06, 0.42))
		var c: Color = Color(Cfg.TEAM_COLORS[team]).lightened(0.2)
		for k in 14: # a soft glow, fading outward
			draw_rect(Rect2(x + d * k * 3.0 - (3.0 if d < 0.0 else 0.0), -20, 3.0, Cfg.GROUND_Y + 20), Color(c, 0.16 * pow(1.0 - k / 14.0, 2.0)))
		draw_rect(Rect2(x - 1.0, -20, 2, Cfg.GROUND_Y + 20), Color(c, 0.45))
		for k in 5: # light drifting up it
			var y := Cfg.GROUND_Y - fmod(_t * 40.0 + k * 140.0, 700.0)
			for j in 8:
				draw_rect(Rect2(x - 1.0, y - j * 6.0, 2, 6), Color(1, 1, 1, 0.5 * sin(PI * (j + 0.5) / 8.0)))


func _draw_ground() -> void:
	if Art.side > 0.0:
		for o: float in [-Cfg.W, Cfg.W]:
			Art.draw(self, "ground", -1, 0, Vector2(o, Cfg.GROUND_Y))
	Art.draw(self, "ground", -1, 0, Vector2(0, Cfg.GROUND_Y))
	_draw_sides()
	for team in 2:
		draw_pen(self, Vector2(sim.map.pen_x[team], Cfg.GROUND_Y), team, false, gate_shut(_gate_t[team]))


## Half of `team`'s bull pen: the ground and back fence, which go behind the bull, or
## the `front` fence. `at` is where the bull wins, and `shut` how far the gate has
## swung: open, it's part of the back, and it comes to the front as it shuts. The
## far end never has a fence, since the pen is no wall: Greys run through it.
## How to Play draws it too.
static func draw_pen(ci: CanvasItem, at: Vector2, team: int, front: bool, shut := 0.0, sc := 1.0) -> void:
	var dir := 1.0 if team == 0 else -1.0
	var size := Vector2(sc, sc)
	if not front:
		Art.draw(ci, "pen_back", team, 0, at + Vector2(PEN_MID * dir * sc, 0), size)
	if front == (shut > 0.0):
		Art.draw(ci, "pen_gate", team, roundi(shut * (GATE_FRAMES - 1)), at + Vector2(GATE_MID * dir * sc, 0), size)
	if front:
		Art.draw(ci, "pen_front", team, 0, at + Vector2(PEN_MID * dir * sc, 0), size)


## How far shut a gate is `t` seconds after it starts to swing (0 if it hasn't):
## faster and faster until it hits the post, then a small bounce.
static func gate_shut(t: float) -> float:
	if t < GATE_TIME:
		return pow(maxf(t, 0.0) / GATE_TIME, 2.0)
	return 1.0 - 0.14 * sin(PI * minf((t - GATE_TIME) / GATE_BOUNCE, 1.0))


## `team` has won with the bull: its pen's gate swings shut. It opens again with
## the next round.
func shut_gate(team: int) -> void:
	_gate_t[team] = maxf(_gate_t[team], 0.001)


func _step_gates(dt: float) -> void:
	for team in 2:
		if sim == null or sim.winner < 0:
			_gate_t[team] = 0.0
		elif _gate_t[team] > 0.0:
			var was: float = _gate_t[team]
			_gate_t[team] += dt
			if was < GATE_TIME and _gate_t[team] >= GATE_TIME:
				_dust(Vector2(sim.map.pen_x[team] + GATE_POST.x * (1.0 if team == 0 else -1.0), Cfg.GROUND_Y + GATE_POST.y), 10)
				_shake = maxf(_shake, 3.0)


## What a deck is made of: steel for the silo ledges and under the Probe
## Stations, the barn's own roof, and wooden boards for the rest.
func _deck_sprite(p) -> String:
	var m = sim.map
	if p.y == m.barn.position.y and p.x0 <= m.barn.position.x and p.x1 >= m.barn.end.x:
		return "ridge"
	if p.x0 <= 0.0 or p.x1 >= Cfg.W:
		return "steel"
	for s: Vector2 in m.stations:
		if s.x > p.x0 and s.x < p.x1 and p.y > s.y and p.y - s.y < 60.0:
			return "steel"
	return "board"


func _draw_platforms() -> void:
	var m = sim.map
	for i in range(1, m.platforms.size()):
		var p = m.platforms[i]
		var w: float = p.x1 - p.x0
		var deck := _deck_sprite(p)
		var kinds := 8 if deck == "board" else 4
		if deck != "ridge":
			var metal := 2 if deck == "steel" else 0
			Art.draw(self, "brace", -1, metal, Vector2(p.x0 + 13.0, p.y))
			Art.draw(self, "brace", -1, metal + 1, Vector2(p.x1 - 35.0, p.y))
		if w >= 180.0 and i % 3 == 0: # little lanterns on the long decks
			Art.draw(self, "lantern", -1, 0, Vector2(p.x0 + w * 0.5, p.y))
		# Boards about 30 px long, stretched a touch to fit.
		var n := maxi(1, roundi(w / BOARD))
		for k in n:
			Art.draw(self, deck, -1, (i * 3 + k * 5) % kinds, Vector2(p.x0 + w * (k + 0.5) / n, p.y), Vector2(w / n / BOARD, 1.0))


func _draw_gates() -> void:
	var m = sim.map
	for i in m.stations.size():
		var up: E.Unit = null
		for u: E.Unit in sim.units:
			if u.alive and u.upgrade_t > 0.0 and u.upgrade_at == i:
				up = u
		draw_station(self, m.stations[i], sim.station_owner[i], _charge(i), _t + i * 0.7,
				_upgrade_k(up) if up != null else -1.0, up.facing if up != null else 1.0, 1.0, _prize(i))
	for p: Vector2 in m.boost_pads:
		var use := -1.0
		for u: E.Unit in sim.units:
			if u.alive and u.gate_t > 0.0 and u.pos.distance_to(p) < 60.0:
				use = maxf(use, clampf(u.gate_t / Cfg.GATE_DWELL, 0.0, 1.0))
		draw_boost_pad(self, p, _t, 1.0 if p.x < Cfg.W * 0.5 else -1.0, 1.0, use)
	for b: Dictionary in _boosts:
		draw_take_off(self, b["pos"], b["face"], b["t"], 1.0, b["by"])
	for w: Dictionary in _wisps:
		draw_wisp(self, w["pos"], w["dir"], w["t"] / WISP_LIFE)


static func station_color(team: int) -> Color:
	return Art.NEUTRAL if team < 0 else Cfg.TEAM_COLORS[team]


## Which prize station `i` is about to give: "gun" while a Grey it works for is
## bringing it a cow, "x2" while an Overlord is, or "" for either.
func _prize(i: int) -> String:
	var gun := false
	var x2 := false
	for u: E.Unit in sim.units:
		if not u.alive or sim.station_owner[i] not in [-1, u.team] or u.pos.distance_to(sim.map.stations[i]) > PRIZE_RANGE:
			continue
		if u.carrying != null and u.carrying.probed_by < 0:
			gun = true
		elif u.beam_target is E.Cow:
			x2 = true
	return "" if gun == x2 else ("gun" if gun else "x2")


## How far station `i` has recharged, 0 to 1.
func _charge(i: int) -> float:
	return 1.0 - clampf(sim.station_cd[i] / Cfg.STATION_RECHARGE, 0.0, 1.0)


func _upgrade_k(u: E.Unit) -> float:
	return 1.0 - clampf(u.upgrade_t / Cfg.UPGRADE_TIME, 0.0, 1.0)


## Up from 0 at `from` to 1 halfway, and back to 0 at `to`.
static func _bump(k: float, from: float, to: float) -> float:
	return sin(clampf((k - from) / (to - from), 0.0, 1.0) * PI)


## A Probe Station centred on `p`: a floor pad with a cow over it, which fills
## from the hooves up as it recharges, and the two things it can do with a cow:
## arm a Grey, or make the cow worth double. `prize` lights just one of them.
## `up` is how far through turning a Grey into a warrior it is, or -1. How to
## Play draws it too.
static func draw_station(ci: CanvasItem, p: Vector2, team: int, charge: float, t: float,
		up := -1.0, face := 1.0, sc := 1.0, prize := "") -> void:
	var c := station_color(team)
	var ready := charge >= 1.0 or (up >= 0.0 and up < UP_GUN)
	Art.draw(ci, "station", -1, 0, p, Vector2(sc, sc), 0.0, Color.WHITE if ready else Color(0.72, 0.72, 0.8))
	ci.draw_line(p + Vector2(-16, 21.8) * sc, p + Vector2(16, 21.8) * sc, c if ready else Color(c, 0.35), 2.2 * sc, true)
	if up < 0.0:
		if ready: # light shining up off the pad
			var low := PAD_TOP * sc
			ci.draw_polygon(PackedVector2Array([p + low + Vector2(-17, 0) * sc, p + low + Vector2(17, 0) * sc,
					p + Vector2(23, -11) * sc, p + Vector2(-23, -11) * sc]),
					PackedColorArray([Color(c, 0.3), Color(c, 0.3), Color(c, 0.0), Color(c, 0.0)]))
			_pad_cow(ci, "station_cow", p, sc, c.lightened(0.12 + 0.12 * sin(t * 4.0)))
		else:
			_pad_cow(ci, "station_slot", p, sc, Color(c, 0.6))
			_pad_cow(ci, "station_cow", p, sc, Color(c, 0.6), charge)
		var bob := Vector2(0, sin(t * 2.5) * 1.2) if ready else Vector2.ZERO
		_prize_gun(ci, p + (PRIZE_GUN + bob) * sc, team, sc, 0.2 if not ready else (0.3 if prize == "x2" else 1.0))
		_gold(ci, p + (PRIZE_X2 + bob) * sc, "×2", 15, sc, 0.2 if not ready else (0.3 if prize == "gun" else 1.0))
		return

	# The cow hops off the Grey's head onto the pad, which soaks it up...
	if up < UP_COW:
		var k := up / UP_COW
		_pad_cow(ci, "station_cow", p, sc, c.lightened(0.3 * k))
		_prize_gun(ci, p + PRIZE_GUN * sc, team, sc, 1.0)
		_gold(ci, p + PRIZE_X2 * sc, "×2", 15, sc, 1.0 - k)
		var at := Vector2(0, lerpf(-34.0, 6.0, k * k) - 26.0 * sin(k * PI))
		var size := lerpf(1.0, PAD, k)
		Art.draw(ci, "cow", -1, Art.COW["held"][0], p + at * sc, Vector2(face * size, size) * sc, face * TAU * k)
		return
	# ...then its light runs up either side to the gun, as it rises overhead.
	var drain := clampf((up - UP_COW) / (UP_GUN - UP_COW), 0.0, 1.0)
	_pad_cow(ci, "station_slot", p, sc, Color(c, 0.6))
	if drain < 1.0:
		_pad_cow(ci, "station_cow", p, sc, Color.WHITE.lerp(c.lightened(0.4), drain), 1.0 - drain)
		var gun := PRIZE_GUN.lerp(GUN_READY, smoothstep(0.0, 0.8, drain))
		for side: float in [-1.0, 1.0]:
			for i in 4:
				var k := drain * 1.3 - i * 0.1
				if k > 0.0 and k < 1.0:
					var spot := Vector2(side * 20.0, 19.0).lerp(gun, k) + Vector2(side * 16.0 * sin(k * PI), 0)
					ci.draw_circle(p + spot * sc, (4.5 - i * 0.7) * sc, Color(c.lightened(0.6), 0.95 - i * 0.18), true, -1.0, true)
		_prize_gun(ci, p + gun * sc, team, sc * lerpf(1.0, 1.25, drain), 1.0)


## The cow over a station's pad. `fill` under 1 shows only the bottom of it.
static func _pad_cow(ci: CanvasItem, name: String, p: Vector2, sc: float, mod: Color, fill := 1.0) -> void:
	var tex := Art.tex(name)
	var size := tex.get_size() / Art.RS
	var top := lerpf(COW_SPAN.y, COW_SPAN.x, fill) if fill < 1.0 else 0.0
	var part := Rect2(0.0, top, size.x, size.y - top)
	ci.draw_texture_rect_region(tex, Rect2(p + (PAD_TOP + (part.position - PAD_COW) * PAD) * sc, part.size * PAD * sc),
			Rect2(part.position * Art.RS, part.size * Art.RS), mod)


static func _prize_gun(ci: CanvasItem, at: Vector2, team: int, sc: float, a: float) -> void:
	# (`at` is the middle of the gun, not its grip.)
	Art.draw(ci, "raygun", Art.NO_TEAM if team < 0 else team, 0, at + Vector2(-8, 1) * 0.9 * sc, Vector2(sc, sc) * 0.9, 0.0, Color(1, 1, 1, a))


## What a cow is worth, in gold, centred on `at`.
static func _gold(ci: CanvasItem, at: Vector2, text: String, size: int, sc: float, a: float) -> void:
	ci.draw_set_transform(at, 0.0, Vector2(sc, sc))
	var pos := Vector2(-30.0, size * 0.36)
	ci.draw_string_outline(Art.title_font(), pos, text, HORIZONTAL_ALIGNMENT_CENTER, 60.0, size, 5, Color(INK, a))
	ci.draw_string(Art.title_font(), pos, text, HORIZONTAL_ALIGNMENT_CENTER, 60.0, size, Color(GOLD, a))
	ci.draw_set_transform(Vector2.ZERO)


## A cow, in the colour of `team` if that team probed it (-1 for a plain one).
## `k` under 1 is partway through being probed: rings rise over it, painting it
## from the hooves up. How to Play draws it too.
static func draw_cow(ci: CanvasItem, team: int, at_frame: int, p: Vector2, scale: Vector2, rot := 0.0,
		a := 1.0, k := 1.0) -> void:
	if team < 0 or k < 1.0:
		Art.draw(ci, "cow", -1, at_frame, p, scale, rot, Color(1, 1, 1, a))
	if team < 0:
		return
	if k >= 1.0:
		Art.draw(ci, "cow_probed", team, at_frame, p, scale, rot, Color(1, 1, 1, a))
		return
	var tex := Art.sheet("cow_probed", team, scale.x < 0.0)
	var size: Vector2 = Art.SHEETS["cow_probed"][0]
	var pivot: Vector2 = Art.SHEETS["cow_probed"][1]
	var cell := Art.cell(tex, "cow_probed", at_frame)
	var res := cell.size.x / size.x
	var line := lerpf(size.y, 0.0, smoothstep(0.05, 0.8, k)) # how far down the paint has got to
	ci.draw_set_transform(p, rot, scale)
	ci.draw_texture_rect_region(tex, Rect2(Vector2(0, line) - pivot, Vector2(size.x, size.y - line)),
			Rect2(cell.position + Vector2(0, line) * res, Vector2(size.x, size.y - line) * res), Color(1, 1, 1, a))
	var c: Color = Cfg.TEAM_COLORS[team].lightened(0.45)
	for i in 3:
		var y := minf(line + i * 9.0, size.y - 3.0) - pivot.y
		ci.draw_set_transform_matrix(Transform2D(rot, scale, 0.0, p) * Transform2D(0.0, Vector2(1.0, 0.28), 0.0, Vector2(2, y)))
		ci.draw_arc(Vector2.ZERO, 29.0, 0.0, TAU, 32, Color(c, a * (1.0 - i * 0.3) * (1.0 - smoothstep(0.8, 1.0, k))), 4.0, true)
	ci.draw_set_transform(Vector2.ZERO)


## How far off the floor a Grey floats partway through its upgrade.
static func upgrade_lift(k: float) -> float:
	return 7.0 * smoothstep(UP_COW, UP_GUN, k) * (1.0 - smoothstep(UP_ARMED - 0.08, UP_ARMED, k))


## In front of a Grey being upgraded: the gun drops from over the station
## at `st` into its hands, and its armour (it's Grey `slot`) comes down over it, stood
## at `feet`, and clamps on.
static func draw_upgrade_gear(ci: CanvasItem, st: Vector2, team: int, slot: int, feet: Vector2,
		k: float, face: float, scale: Vector2, sc := 1.0) -> void:
	if k < UP_GUN:
		return
	var fall := clampf((k - UP_GUN) / (UP_ARMED - UP_GUN), 0.0, 1.0)
	var hit := fall * fall
	Art.draw(ci, "armour%d" % slot, team, 0, feet + Vector2(0, lerpf(-34.0, 0.0, hit) * sc), Vector2(face, 1.0) * scale, 0.0,
			Color(1, 1, 1, minf(1.0, fall * 4.0)))
	var from := st + GUN_READY * sc
	var hands := feet + Vector2(face * 4.0, -16.0) * scale
	var at := from.lerp(hands, fall) + Vector2(face * 20.0 * sin(fall * PI), 0) * sc
	Art.draw(ci, "raygun", team, 0, at, Vector2(face, 1.0) * lerpf(1.25, 0.9, fall) * sc, face * TAU * (fall - 1.0))
	# A ring snaps out as it all locks into place.
	var snap := (k - UP_ARMED) / (1.0 - UP_ARMED)
	if snap > 0.0 and snap < 1.0:
		ci.draw_arc(feet + Vector2(0, -15.0) * scale, lerpf(12.0, 34.0, snap) * sc, 0.0, TAU, 32, Color(GOLD.lightened(0.5), 1.0 - snap), 4.0 * sc, true)


# --- Boost Pads --------------------------------------------------------------

## A Boost Pad centred on `p`: the same floor pad as a Probe Station, with a cow
## running `dir` over it and chevrons for the speed it gives. `use` is how far
## through taking a Grey's cow it is, which lights the chevrons one by one, or
## -1; they move `up` out of the Grey's way. How to Play draws it too.
static func draw_boost_pad(ci: CanvasItem, p: Vector2, t: float, dir := 1.0, sc := 1.0, use := -1.0,
		up := CHEVRONS_UP) -> void:
	var busy := use >= 0.0
	Art.draw(ci, "station", -1, 0, p, Vector2(sc, sc))
	ci.draw_line(p + Vector2(-16, 21.8) * sc, p + Vector2(16, 21.8) * sc, CYAN, 2.2 * sc, true)
	var low := PAD_TOP * sc
	ci.draw_polygon(PackedVector2Array([p + low + Vector2(-17, 0) * sc, p + low + Vector2(17, 0) * sc,
			p + Vector2(23, -11) * sc, p + Vector2(-23, -11) * sc]),
			PackedColorArray([Color(CYAN, 0.3), Color(CYAN, 0.3), Color(CYAN, 0.0), Color(CYAN, 0.0)]))
	# The station's cow, leaning into a run.
	var tex := Art.tex("station_cow")
	ci.draw_set_transform_matrix(Transform2D(Vector2(dir, 0) * sc, Vector2(-dir * 0.32, 1.0) * sc, p + (PAD_TOP + Vector2(2.0 * dir, 0)) * sc))
	ci.draw_texture_rect(tex, Rect2(-PAD_COW * PAD, tex.get_size() / Art.RS * PAD), false, CYAN.lightened(0.15 + 0.12 * sin(t * 4.0)))
	ci.draw_set_transform(Vector2.ZERO)
	for i in 3: # wind streaming off its back
		var k := fposmod(t * (4.4 if busy else 2.2) + i * 0.37, 1.0)
		var tail := Vector2(-dir * (15.0 + 9.0 * k), -5.0 + 7.0 * i)
		ci.draw_line(p + tail * sc, p + (tail - Vector2(dir * 9.0, 0)) * sc, Color(CYAN.lightened(0.3), 0.9 * sin(k * PI)), 2.0 * sc, true)
	var mid := CHEVRONS.lerp(up, smoothstep(0.0, 0.25, use)) + Vector2(0, sin(t * 2.5) * 1.2)
	for i in 3:
		var at := p + (mid + Vector2(dir * (i - 1) * 9.0, 0)) * sc
		if not busy: # a ripple runs forward along them
			_chevron(ci, at, dir, sc, Color(CYAN.lightened(0.2), 0.35 + 0.65 * maxf(0.0, sin(t * 5.0 - i * 0.9))))
		elif use * 3.0 > i:
			_chevron(ci, at, dir, sc * 1.15, CYAN.lightened(0.6))
		else:
			_chevron(ci, at, dir, sc, Color(CYAN.lightened(0.2), 0.25))


static func _chevron(ci: CanvasItem, at: Vector2, dir: float, sc: float, c: Color) -> void:
	var pts := PackedVector2Array([at + Vector2(-dir * 3.0, -5) * sc, at + Vector2(dir * 2.5, 0) * sc, at + Vector2(-dir * 3.0, 5) * sc])
	ci.draw_polyline(pts, Color(INK, c.a), 5.8 * sc, true)
	ci.draw_polyline(pts, c, 3.2 * sc, true)


## `t` seconds after a Grey centred on `p` got its boost: the cow it carried
## (`by` is the team that probed it, if any) dives into the pad, and streaks fly
## off the way the Grey faces.
static func draw_take_off(ci: CanvasItem, p: Vector2, face: float, t: float, sc := 1.0, by := -1) -> void:
	if t < BOOST_DIVE:
		var q := t / BOOST_DIVE
		var size := lerpf(1.0, 0.25, q) * sc
		draw_cow(ci, by, Art.COW["held"][0], p + Vector2(0, lerpf(-37.0, 6.0, q * q)) * sc,
				Vector2(face * size, size), face * q * 3.0, 1.0 - q * 0.5)
	var k := t / BOOST_BURST
	if k < 1.0:
		for i in 4:
			var y := -14.0 + i * 9.0
			ci.draw_line(p + Vector2(face * 50.0 * k, y) * sc, p + Vector2(face * lerpf(22.0, 84.0, k), y) * sc,
					Color(CYAN.lightened(0.4), 1.0 - k), 3.0 * sc, true)


## A wisp of wind off a boosted Grey running `dir`, whose front end is at `at`.
## It stays where the Grey left it, and thins away as `k` goes from 0 to 1.
static func draw_wisp(ci: CanvasItem, at: Vector2, dir: float, k: float, sc := 1.0) -> void:
	var length := 34.0 * smoothstep(0.0, 0.3, k) * (1.0 - 0.5 * k)
	if length < 1.0:
		return
	var back := Vector2(-dir * length, 0) * sc
	var c := CYAN.lightened(0.45)
	ci.draw_polyline_colors(PackedVector2Array([at, at + back * 0.3, at + back]),
			PackedColorArray([Color(c, 0.0), Color(c, 0.85 * (1.0 - k)), Color(c, 0.0)]), 2.6 * sc, true)


## Which way the Grey that just got its boost at `p` faces.
func _booster_facing(p: Vector2, team: int) -> float:
	for u: E.Unit in sim.units:
		if u.alive and u.speedy and u.team == team and u.pos.distance_to(p) < 40.0:
			return u.facing
	return 1.0


# --- Things ----------------------------------------------------------------

func _draw_wreck(w: E.Wreck) -> void:
	var team: int = w.owner.team if w.owner != null else 0
	var tilt := 0.12 if int(w.pos.x) % 2 == 0 else -0.12
	Art.draw(self, "wreck", team, 0, w.pos, Vector2(signf(tilt), 1.0), tilt * 0.4)


## The bull: it reddens and shakes as its
## temper rises, and a ring over its back that fills until it charges.
func _draw_bull() -> void:
	var b: E.Bull = sim.bull
	var a: Dictionary = _anim.get_or_add(b.get_instance_id(), {"walk": 0.0})
	var face := b.facing
	var angry := b.mode in [E.Bull.WINDUP, E.Bull.CHARGE]
	var heat := 1.0 if angry else b.temper
	var speed := Cfg.BULL_CHARGE_SPEED if b.mode == E.Bull.CHARGE else absf(b.vel)
	a["walk"] += speed * get_process_delta_time() * 0.3
	var walk: float = a["walk"]
	var p := b.pos
	if b.mode == E.Bull.WINDUP:
		p.x += sin(_t * 60.0) * 1.5
	elif heat > 0.6:
		p.x += sin(_t * 45.0) * (heat - 0.6) * 2.0
	var anim: Array = Art.BULL["stand"]
	if b.mode == E.Bull.CHARGE:
		anim = Art.BULL["charge"]
	elif b.mode == E.Bull.WINDUP: # head down, pawing the ground
		anim = Art.BULL["windup"] if fmod(_t, 0.44) < 0.22 else Art.BULL["charge"]
	elif speed > 1.0:
		anim = Art.BULL["walk"]
	Art.draw(self, "bull", -1, Art.frame(anim, walk / TAU), p, Vector2(face, 1.0), 0.0,
			Color.WHITE.lerp(Color(1.0, 0.55, 0.5), heat * 0.8))
	# Temper ring: fills as it gets angrier, and flashes when it's about to go.
	if heat > 0.02:
		var c := Color("ffcc33").lerp(Color("ff4433"), heat)
		if angry and fmod(_t, 0.16) < 0.08:
			c = Color.WHITE
		var o := b.pos + Vector2(0, -42.0)
		_stamp(Art.ring(9.0, 6.0), o, Color(INK, 0.8))
		draw_arc(o, 9.0, -PI / 2.0, -PI / 2.0 + TAU * heat, 28, c, 3.4, true)


func _draw_beam(u: E.Unit) -> void:
	var c := Cfg.TEAM_COLORS[u.team].lightened(0.5) as Color
	var a: Dictionary = _anim.get(u.get_instance_id(), {})
	var p := u.pos + Vector2(0, a.get("bob", 0.0) + 8.0)
	var bottom := minf(p.y + Cfg.BEAM_RANGE, Cfg.GROUND_Y)
	var hw := Cfg.BEAM_HALF_W
	draw_polygon(PackedVector2Array([
		p + Vector2(-9, 0), p + Vector2(9, 0),
		Vector2(p.x + hw, bottom), Vector2(p.x - hw, bottom)]),
		PackedColorArray([Color(c, 0.45), Color(c, 0.45), Color(c, 0.06), Color(c, 0.06)]))
	for k in 4:
		var ph := fmod(_t * 0.9 + k / 4.0, 1.0)
		var y := lerpf(bottom, p.y + 6.0, ph)
		var half := lerpf(hw, 9.0, ph)
		draw_set_transform(Vector2(p.x, y), 0.0, Vector2(1.0, 0.22))
		draw_arc(Vector2.ZERO, half, 0.0, TAU, 28, Color(c, 0.5 * sin(ph * PI)), 3.0, true)
		draw_set_transform(Vector2.ZERO)
	draw_set_transform(Vector2(p.x, bottom), 0.0, Vector2(1.0, 0.25))
	_disc(Vector2.ZERO, hw, Color(c, 0.2))
	draw_set_transform(Vector2.ZERO)
	# Rings close in around the bull's feet while the beam holds it.
	if sim.pins_bull(u) and sim.bull.mode == E.Bull.CALM:
		var at := Vector2(sim.bull.pos.x, Cfg.GROUND_Y - 2.0)
		for k in 2:
			var ph := fmod(_t * 1.1 + k / 2.0, 1.0)
			draw_set_transform(at, 0.0, Vector2(1.0, 0.25))
			draw_arc(Vector2.ZERO, lerpf(52.0, 28.0, ph), 0.0, TAU, 32, Color(c, 0.9 * sin(ph * PI)), 3.0, true)
		draw_set_transform(Vector2.ZERO)


func _draw_cow(c: E.Cow) -> void:
	var id := c.get_instance_id()
	var a: Dictionary = _anim.get_or_add(id, {"face": 1.0 if id % 2 == 0 else -1.0, "walk": 0.0})
	if absf(c.vel.x) > 2.0:
		a["face"] = signf(c.vel.x)
	var face: float = a["face"]
	var p := c.pos
	var rot := 0.0
	var anim: Array = Art.COW["stand"]
	var phase := 0.0
	match c.state:
		E.CowState.CARRIED:
			# Sat on top of the grey's head, however tall it is.
			anim = Art.COW["held"]
			rot = sin(_t * 6.0 + id) * 0.08
			if c.holder != null:
				face = c.holder.facing
				p.y = c.holder.pos.y + c.holder.half.y - Art.GREY_TOP[c.holder.slot] * GREY_SCALE - 7.0
		E.CowState.BEAMED:
			rot = sin(_t * 2.6 + id) * 0.35
			anim = Art.COW["walk"]
			phase = _t * 1.4
		_:
			if not c.grounded: # legs going in mid-air
				anim = Art.COW["walk"]
				phase = _t * 1.4
			elif absf(c.vel.x) > 2.0:
				a["walk"] += absf(c.vel.x) * get_process_delta_time() * 0.35
				anim = Art.COW["walk"]
				phase = a["walk"] / TAU
	if _probing.has(c.id) and c.state == E.CowState.LOOSE:
		p += _pulled[c.id] * (1.0 - smoothstep(0.0, 0.2, _probing[c.id]))
	draw_cow(self, c.probed_by, Art.frame(anim, phase), p, Vector2(face, 1.0), rot, 1.0,
			_probing.get(c.id, PROBE_TIME) / PROBE_TIME)
	if _stolen(c):
		_gold(self, p + Vector2(0, -36.0 + sin(_t * 5.0) * 1.5), "×%d" % Cfg.STOLEN_VALUE, 18, 1.0, 1.0)


## Whether a Grey from the other team has a cow that one team probed.
func _stolen(c: E.Cow) -> bool:
	return c.probed_by >= 0 and c.state == E.CowState.CARRIED and c.holder.team != c.probed_by


func _draw_grey(u: E.Unit) -> void:
	var id := u.get_instance_id()
	var a: Dictionary = _anim.get_or_add(id, {"walk": 0.0, "squash": 0.0, "was_grounded": true, "fuel": 1.0, "refill_t": 0.0, "air_t": 0.0, "hold_t": 0.0, "trail": []})
	var dt := get_process_delta_time()
	var on_ground := u.grounded
	if on_ground and not a["was_grounded"]:
		a["squash"] = 1.0
		_dust(u.pos + Vector2(0, u.half.y), 5)
	a["was_grounded"] = on_ground
	a["squash"] = maxf(0.0, a["squash"] - dt * 6.0)
	a["air_t"] = 0.0 if on_ground else a["air_t"] + dt
	a["hold_t"] = 0.0 if u.carrying == null else a["hold_t"] + dt
	var running := u.grounded and absf(u.vel.x) > 20.0
	if running:
		a["walk"] += absf(u.vel.x) * dt * 0.075
	var walk: float = a["walk"]
	var c: Color = Cfg.TEAM_COLORS[u.team]
	var face := u.facing
	var p := u.pos
	var sq: float = a["squash"]
	var scale := Vector2(1.0 + 0.2 * sq, 1.0 - 0.2 * sq)
	if not on_ground and u.held_by == null:
		var st := clampf(absf(u.vel.y) / 1400.0, 0.0, 0.12)
		scale = Vector2(1.0 - st * 0.6, 1.0 + st)
	scale *= GREY_SCALE
	var rot := 0.0
	if u.held_by != null:
		rot = sin(_t * 3.0 + id) * 0.3
	# Pivot at the feet so squash keeps them planted
	var feet := p + Vector2(0, u.half.y)
	var up := _upgrade_k(u) if u.upgrade_t > 0.0 else -1.0
	if up >= 0.0:
		feet.y -= upgrade_lift(up)
		var clamp_on := _bump(up, UP_ARMED - 0.04, 1.0) # it buckles as the armour lands
		scale *= Vector2(1.0 + 0.18 * clamp_on, 1.0 - 0.18 * clamp_on)
	if u.shield_t > 0.0:
		var sa := 0.35 + 0.25 * sin(_t * 20.0)
		_disc(p, 22.0, Color(0.7, 0.9, 1.0, sa * 0.3))
		_stamp(Art.ring(22.0, 2.0), p, Color(1, 1, 1, sa + 0.2))

	if u.hovering():
		_draw_jets(u, feet)
	var sprite := ("warrior%d" if u.warrior else "grey%d") % u.slot
	var at_frame := _grey_frame(u, a, running, up >= 0.0)
	_draw_boost_trail(u, a, feet, sprite, at_frame, Vector2(scale.x * face, scale.y))
	Art.draw(self, sprite, u.team, at_frame, feet, Vector2(scale.x * face, scale.y), rot)
	if up >= 0.0:
		draw_upgrade_gear(self, sim.map.stations[u.upgrade_at], u.team, u.slot, feet, up, face, scale)
	_draw_fuel(u, a, dt)


## Flames from a warrior's jetpack, which shrink as the fuel goes and sputter at
## the end.
func _draw_jets(u: E.Unit, feet: Vector2) -> void:
	var left := u.hover_fuel / Cfg.HOVER_TIME
	if left <= FUEL_LOW and fmod(_t, 0.1) <= 0.045:
		return
	var size := lerpf(0.5, 1.0, minf(1.0, left / 0.6))
	for k in 2:
		var at := feet + Vector2(-u.facing * (4.5 + 4.0 * k), -13.0)
		var tip := at + Vector2(-u.facing * 2.0, (13.0 + 4.0 * sin(_t * 40.0 + k * 2.0)) * size)
		var side := Vector2(3.2 * size, 0)
		draw_colored_polygon(PackedVector2Array([at - side, at + side, tip]), Color("ffb347"))
		draw_colored_polygon(PackedVector2Array([at - side * 0.5, at + side * 0.5, at.lerp(tip, 0.6)]), Color("fff3b0"))


## Which of its frames (Art.GREY, or Art.WARRIOR for a warrior) a Grey is on.
func _grey_frame(u: E.Unit, a: Dictionary, running: bool, upgrading: bool) -> int:
	var stride: float = a["walk"] / TAU
	if u.warrior:
		if u.grounded:
			return Art.frame(Art.WARRIOR["run"], stride) if running else Art.frame(Art.WARRIOR["idle"], _t * 0.45 + u.id * 0.37)
		return Art.frame(Art.WARRIOR["hover"] if u.hovering() or u.vel.y < 0.0 else Art.WARRIOR["fall"])
	if u.held_by != null or upgrading:
		return Art.frame(Art.GREY["wide"])
	if u.carrying != null:
		if a["hold_t"] < 0.1: # up goes the cow
			return Art.frame(Art.GREY["raise"], a["hold_t"] / 0.1)
		return Art.frame(Art.GREY["lift_run"], stride) if running else Art.frame(Art.GREY["lift"])
	if not u.grounded:
		if a["air_t"] < 0.05:
			return Art.frame(Art.GREY["launch"])
		return Art.frame(Art.GREY["rise"] if u.vel.y < 0.0 else Art.GREY["fall"])
	if running:
		return Art.frame(Art.GREY["run"], stride)
	return Art.frame(Art.GREY["idle"], _t * 0.45 + u.id * 0.37)


## Behind a Grey with a speed boost: afterimages while it runs.
func _draw_boost_trail(u: E.Unit, a: Dictionary, feet: Vector2, sprite: String, at_frame: int, scale: Vector2) -> void:
	var trail: Array = a["trail"]
	if not u.speedy or u.held_by != null or absf(u.vel.x) < 60.0:
		trail.clear()
		return
	for age: float in GHOSTS:
		for i in range(trail.size() - 1, -1, -1): # the newest that's old enough
			var g: Dictionary = trail[i]
			if _t - g["t"] >= age:
				Art.draw(self, g["sprite"], u.team, g["frame"], g["feet"], g["scale"], 0.0, Color(GHOST, 0.4 - age * 2.4))
				break
	trail.append({"t": _t, "feet": feet, "sprite": sprite, "frame": at_frame, "scale": scale})
	while _t - trail[0]["t"] > 0.2:
		trail.pop_front()


## A warrior's hover fuel, over its head while the tank isn't full. The sim
## refills it the moment the warrior lands, and the bar shoots up in green.
func _draw_fuel(u: E.Unit, a: Dictionary, dt: float) -> void:
	var at := u.pos + Vector2(0, u.half.y - Art.WARRIOR_TOP[u.slot] * GREY_SCALE - 5.0)
	a["refill_t"] = maxf(0.0, a["refill_t"] - dt)
	if not u.warrior:
		a["fuel"] = 1.0
		a["refill_t"] = 0.0
	elif not u.grounded:
		a["fuel"] = clampf(u.hover_fuel / Cfg.HOVER_TIME, 0.0, 1.0)
		a["refill_t"] = 0.0
		fuel_bar(self, at, a["fuel"], _t)
	else:
		if a["fuel"] < 1.0:
			a["refill_t"] = REFILL_SHOW
			a["refill_from"] = a["fuel"]
			a["fuel"] = 1.0
		if a["refill_t"] > 0.0:
			refill_bar(self, at, a["refill_from"], REFILL_SHOW - a["refill_t"])


## The fuel bar, centred on `at`: yellow, then red and flashing when it's low.
## Nothing at all when full. How to Play draws it too.
static func fuel_bar(ci: CanvasItem, at: Vector2, k: float, t: float) -> void:
	if k >= 1.0:
		return
	var c := FUEL_RED.lerp(GOLD, clampf((k - 0.15) / 0.35, 0.0, 1.0))
	if k < FUEL_LOW and fmod(t, 0.16) < 0.08:
		c = Color.WHITE
	_bar(ci, at, k, c, FUEL_RED if k < FUEL_LOW else INK, 1.0)


## The bar `t` seconds after a landing: up from `from` to full in green, with a
## white flash as it gets there, then gone.
static func refill_bar(ci: CanvasItem, at: Vector2, from: float, t: float) -> void:
	var up := clampf(t / 0.12, 0.0, 1.0)
	var flash := clampf(1.0 - absf(t - 0.14) / 0.08, 0.0, 1.0)
	var fade := clampf((REFILL_SHOW - t) / 0.2, 0.0, 1.0)
	_bar(ci, at, lerpf(from, 1.0, up), FUEL_GREEN.lerp(Color.WHITE, flash * 0.8), FUEL_GREEN.darkened(0.35), fade)


static func _bar(ci: CanvasItem, at: Vector2, k: float, fill: Color, rim: Color, alpha: float) -> void:
	var r := Rect2(at - FUEL_SIZE / 2.0, FUEL_SIZE)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(INK, 0.9 * alpha)
	back.border_color = Color(rim, alpha)
	back.set_border_width_all(1)
	back.set_corner_radius_all(4)
	back.set_expand_margin_all(2.5)
	ci.draw_style_box(back, r)
	if k > 0.0:
		var front := StyleBoxFlat.new()
		front.bg_color = Color(fill, alpha)
		front.set_corner_radius_all(2)
		ci.draw_style_box(front, Rect2(r.position, Vector2(r.size.x * k, r.size.y)))


func _draw_overlord(u: E.Unit) -> void:
	var id := u.get_instance_id()
	var a: Dictionary = _anim.get_or_add(id, {"rot": 0.0, "bob": 0.0})
	var dt := get_process_delta_time()
	var target := clampf(u.vel.x / Cfg.OV_SPEED, -1.0, 1.0) * 0.2
	a["rot"] = lerpf(a["rot"], target, minf(1.0, dt * 8.0))
	a["bob"] = sin(_t * 2.4 + u.id) * 2.5
	var dmg := Cfg.OV_HP - u.hp
	if dmg >= 2: # limping: a nervous wobble on top of the bob
		a["bob"] += sin(_t * 23.0 + u.id) * 1.2
	a["hurt"] = maxf(0.0, a.get("hurt", 0.0) - dt)
	var p := u.pos + Vector2(0, a["bob"])
	var rot: float = a["rot"] + (sin(_t * 9.0 + u.id * 2.0) * 0.06 if dmg >= 2 else 0.0)
	if u.shield_t > 0.0:
		var sa := 0.35 + 0.25 * sin(_t * 20.0)
		_disc(p, 36.0, Color(0.7, 0.9, 1.0, sa * 0.25))
		_stamp(Art.ring(36.0, 2.0), p, Color(1, 1, 1, sa + 0.2))
	Art.draw(self, "saucer", u.team, 0, p, Vector2.ONE, rot)
	_draw_damage(p, rot, dmg)
	if a["hurt"] > 0.0: # white flash on a fresh hit
		Art.draw(self, "saucer", u.team, 0, p, Vector2.ONE, rot, Color(3.0, 3.0, 3.0, a["hurt"] / 0.18))
	if u.guard_t > 0.0:
		_draw_guard(p, u)
	elif u.guard_cd > 0.0:
		_draw_recharge(p + Vector2(0.0, 24.0), u)
	# Blaster pod on the facing side, or the side being aimed at
	var side := signf(u.in_aim.x) if absf(u.in_aim.x) > 0.2 else u.facing
	var pod := p + Vector2(side * 30.0, 6.0).rotated(rot)
	Art.draw(self, "pod", -1, 0, pod, Vector2(side, 1.0), rot)


## The shield an Overlord raised: a solid ring in its team's colour, so it
## doesn't read as the pale flicker of a respawn. It pops open, and fades as
## its time runs out.
func _draw_guard(p: Vector2, u: E.Unit) -> void:
	var c: Color = Cfg.TEAM_COLORS[u.team].lightened(0.45)
	var left := u.guard_t / Cfg.GUARD_TIME
	var grow := minf(1.0, 0.7 + (1.0 - left) * 3.0)
	var r := Cfg.GUARD_RADIUS * grow
	_disc(p, r, Color(c, 0.22))
	var ring := Art.ring(Cfg.GUARD_RADIUS, 4.0) # one cached size, stretched
	var size := ring.get_size() / RS * grow
	draw_texture_rect(ring, Rect2(p - size * 0.5, size), false, Color(c, 0.45 + 0.55 * left))
	for k in 3:
		var from := _t * 5.0 + TAU * k / 3.0
		draw_arc(p, r - 6.0, from, from + 0.9, 12, Color(1, 1, 1, 0.7), 2.0, true)


## Under the saucer while its shield recharges: a bar that fills up.
func _draw_recharge(p: Vector2, u: E.Unit) -> void:
	var k := 1.0 - clampf(u.guard_cd / Cfg.GUARD_RECHARGE, 0.0, 1.0)
	var r := Rect2(p.x - 17.0, p.y, 34.0, 4.0)
	draw_rect(r.grow(1.5), Color(INK, 0.8))
	draw_rect(Rect2(r.position, Vector2(r.size.x * k, r.size.y)), Cfg.TEAM_COLORS[u.team].lightened(0.45))


## Scorch marks and cracks on the hull, one set per hit taken.
func _draw_damage(p: Vector2, rot: float, dmg: int) -> void:
	if dmg <= 0:
		return
	var xf := Transform2D(rot, p)
	var soot := Color(0.08, 0.06, 0.12)
	for k in mini(dmg, SCORCHES.size()):
		var sc: Array = SCORCHES[k]
		var c: Vector2 = sc[0]
		draw_set_transform_matrix(xf)
		_disc(c, 8.0, Color(soot, 0.4))
		_disc(c + Vector2(-3.0, 1.0), 4.5, Color(soot, 0.75))
		_disc(c + Vector2(2.5, 0.0), 5.0, Color(soot, 0.85))
		draw_polyline(PackedVector2Array(sc[1]), INK, 2.0, true)
		_disc(c + Vector2(1.0, 0.0), 1.6, Color(1.0, 0.55, 0.2, 0.9))
		draw_set_transform(Vector2.ZERO)


func _saucer_hit(u: E.Unit, p: Vector2) -> void:
	var a: Dictionary = _anim.get_or_add(u.get_instance_id(), {"rot": 0.0, "bob": 0.0})
	a["hurt"] = 0.18
	_flash(p, 80.0, Color(1.0, 0.85, 0.5))
	for i in 22:
		var v := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(120.0, 340.0)
		_part(p, v, _rng.randf_range(0.25, 0.6), _rng.randf_range(1.2, 2.4), Color(1.0, _rng.randf_range(0.65, 0.95), 0.35), true, 600.0, 0.0, 2.5)
	for i in 6:
		var v := Vector2(_rng.randf_range(-40.0, 40.0), _rng.randf_range(-60.0, -15.0))
		_part(p, v, _rng.randf_range(0.7, 1.1), _rng.randf_range(4.0, 7.0), Color(0.35, 0.33, 0.45, 0.6), false, -20.0, 1.5, 1.0)
	_shake = maxf(_shake, 3.5)


func _draw_label(u: E.Unit) -> void:
	var c: Color = Cfg.TEAM_COLORS[u.team].lightened(0.45)
	var top := u.pos.y - u.half.y - 18.0
	if u.kind == E.Kind.GREY:
		top = u.pos.y + u.half.y - (Art.WARRIOR_TOP if u.warrior else Art.GREY_TOP)[u.slot] * GREY_SCALE - 5.0
	if u.kind == E.Kind.GREY and u.carrying != null:
		top -= 40.0 if _stolen(u.carrying) else (30.0 if u.carrying.probed_by >= 0 else 22.0)
	if u.warrior:
		top -= 9.0 # room for the fuel bar
	var s: String = labels[u.id]
	var pos := Vector2(u.pos.x - 30.0, top - 6.0)
	draw_string_outline(_title, pos, s, HORIZONTAL_ALIGNMENT_CENTER, 60.0, 16, 5, INK)
	draw_string(_title, pos, s, HORIZONTAL_ALIGNMENT_CENTER, 60.0, 16, c)
	var tip := Vector2(u.pos.x, top + 5.0)
	draw_colored_polygon(PackedVector2Array([tip + Vector2(-5, -5), tip + Vector2(5, -5), tip]), c)


# --- Particles -------------------------------------------------------------
# Each particle: p, v, life, max, size, color, add (glow layer), grav, grow

func _step_particles(dt: float) -> void:
	for q in _parts:
		q["life"] -= dt
		q["v"] += Vector2(0, q["grav"]) * dt
		q["v"] *= 1.0 - q.get("drag", 0.0) * dt
		q["p"] += q["v"] * dt
	_parts = _parts.filter(func(q: Dictionary) -> bool: return q["life"] > 0.0)


func _draw_particles(additive: bool) -> void:
	var ci: CanvasItem = _glow if additive else self
	for q in _parts:
		if q["add"] != additive:
			continue
		var k: float = 1.0 - q["life"] / q["max"]
		var col: Color = q["color"]
		var size: float = q["size"] * (1.0 + q.get("grow", 0.0) * k)
		if additive:
			_light(ci, q["p"], size * 2.5, Color(col, col.a * (1.0 - k)))
		else:
			_disc(q["p"], size, Color(col, col.a * (1.0 - k)))


func _part(p: Vector2, v: Vector2, life: float, size: float, color: Color, add: bool, grav := 0.0, grow := 0.0, drag := 0.0) -> void:
	if _parts.size() > 900:
		return
	_parts.append({"p": p, "v": v, "life": life, "max": life, "size": size, "color": color,
		"add": add, "grav": grav, "grow": grow, "drag": drag})


func _burst(p: Vector2, n: int, color: Color, smin: float, smax: float, life: float, add: bool) -> void:
	for i in n:
		var v := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(smin, smax)
		_part(p, v, life * _rng.randf_range(0.6, 1.0), _rng.randf_range(1.5, 3.5), color, add, 300.0, 0.0, 2.0)


func _flash(p: Vector2, size: float, color: Color) -> void:
	_part(p, Vector2.ZERO, 0.35, size * 0.4, Color(color, 0.9), true)


func _dust(p: Vector2, n: int) -> void:
	for i in n:
		var v := Vector2(_rng.randf_range(-60.0, 60.0), _rng.randf_range(-30.0, -5.0))
		_part(p, v, 0.45, _rng.randf_range(2.0, 3.5), Color(0.75, 0.75, 0.85, 0.5), false, 0.0, 1.2, 3.0)


func _explode(p: Vector2, c: Color, big: bool) -> void:
	var n := 40 if big else 16
	_flash(p, 160.0 if big else 70.0, Color(1.0, 0.8, 0.5))
	for i in n:
		var v := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(80.0, 380.0 if big else 220.0)
		_part(p, v, _rng.randf_range(0.4, 0.9), _rng.randf_range(2.0, 4.0), Color(1.0, _rng.randf_range(0.5, 0.9), 0.3), true, 500.0, 0.0, 1.5)
	for i in (14 if big else 6):
		var v := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(60.0, 260.0) + Vector2(0, -120)
		_part(p, v, _rng.randf_range(0.7, 1.2), _rng.randf_range(2.5, 4.0), c, false, 700.0)
	for i in (12 if big else 5):
		var v := Vector2(_rng.randf_range(-50.0, 50.0), _rng.randf_range(-70.0, -20.0))
		_part(p, v, _rng.randf_range(0.8, 1.4), _rng.randf_range(6.0, 10.0), Color(0.35, 0.33, 0.45, 0.6), false, -20.0, 1.5, 1.0)
	_shake = maxf(_shake, 7.0 if big else 2.5)


## Smoke, exhaust and trails that come from the world's state each frame.
func _spawn_ambient(dt: float) -> void:
	var rate := dt * 60.0
	for w: E.Wreck in sim.wrecks:
		if _rng.randf() < 0.35 * rate:
			_part(w.pos + Vector2(_rng.randf_range(-12.0, 16.0), -10.0), Vector2(_rng.randf_range(-8.0, 8.0), -40.0),
				1.4, _rng.randf_range(4.0, 6.0), Color(0.3, 0.29, 0.38, 0.5), false, -10.0, 1.8)
		if _rng.randf() < 0.08 * rate:
			_part(w.pos + Vector2(_rng.randf_range(-15.0, 15.0), -6.0), Vector2(_rng.randf_range(-60.0, 60.0), -140.0),
				0.5, 1.5, Color(1.0, 0.7, 0.3), true, 500.0)
	var b: E.Bull = sim.bull
	var hot := 1.0 if b.mode in [E.Bull.WINDUP, E.Bull.CHARGE] else b.temper
	# Steam from its nostrils as it gets angry, and dust under a charge.
	if _rng.randf() < (0.04 + 0.5 * hot) * rate:
		_part(b.pos + Vector2(37.0 * b.facing, 0.0), Vector2(b.facing * _rng.randf_range(20.0, 50.0), -14.0), 0.5, 2.5,
			Color(0.9, 0.9, 0.95, 0.5), false, -30.0, 2.5)
	if b.mode == E.Bull.CHARGE:
		_dust(b.pos + Vector2(-20.0 * b.facing, Cfg.BULL_HALF.y), 2)
	elif absf(b.vel) > 4.0 and _rng.randf() < 0.1 * rate:
		_dust(b.pos + Vector2(-16.0 * b.facing, Cfg.BULL_HALF.y), 1)
	for u: E.Unit in sim.units:
		if not u.alive:
			continue
		if u.kind == E.Kind.GREY and u.speedy and u.held_by == null and absf(u.vel.x) > 60.0 and _rng.randf() < WISP_RATE / 60.0 * rate:
			var dir := signf(u.vel.x)
			_wisps.append({"pos": u.pos + Vector2(-dir * 6.0, u.half.y - _rng.randf_range(3.0, 42.0)), "dir": dir, "t": 0.0})
		if u.hovering() and _rng.randf() < 0.6 * rate:
			_part(u.pos + Vector2(0, 22), Vector2(_rng.randf_range(-20.0, 20.0), 120.0), 0.3, 2.0, Color(1.0, 0.6, 0.2), true)
		if u.kind == E.Kind.OVERLORD and u.hp < Cfg.OV_HP:
			_damage_trail(u, rate)
		if u.kind == E.Kind.OVERLORD and u.in_beam and _rng.randf() < 0.5 * rate:
			var bottom := minf(u.pos.y + Cfg.BEAM_RANGE, Cfg.GROUND_Y)
			var q := Vector2(u.pos.x + _rng.randf_range(-Cfg.BEAM_HALF_W, Cfg.BEAM_HALF_W) * 0.8, _rng.randf_range(u.pos.y + 20.0, bottom))
			_part(q, Vector2(0, -90.0), 0.6, 1.6, Cfg.TEAM_COLORS[u.team].lightened(0.6), true)


## A damaged saucer trails smoke from each scorch; badly damaged, it also
## spits sparks.
func _damage_trail(u: E.Unit, rate: float) -> void:
	var dmg := Cfg.OV_HP - u.hp
	var a: Dictionary = _anim.get(u.get_instance_id(), {})
	var p: Vector2 = u.pos + Vector2(0, a.get("bob", 0.0))
	var rot: float = a.get("rot", 0.0)
	var heavy := dmg >= 2
	for k in mini(dmg, SCORCHES.size()):
		var q: Vector2 = p + (SCORCHES[k][0] as Vector2).rotated(rot)
		if _rng.randf() < (0.5 if heavy else 0.3) * rate:
			var shade := _rng.randf_range(0.18, 0.28) if heavy else _rng.randf_range(0.4, 0.5)
			_part(q + Vector2(_rng.randf_range(-3.0, 3.0), -2.0), Vector2(_rng.randf_range(-10.0, 10.0) - u.vel.x * 0.15, -35.0),
				_rng.randf_range(0.9, 1.4), _rng.randf_range(2.5, 4.0) if heavy else _rng.randf_range(2.0, 3.0),
				Color(shade, shade * 0.95, shade * 1.15, 0.55), false, -15.0, 2.0, 0.6)
		if heavy and _rng.randf() < 0.14 * rate:
			for i in _rng.randi_range(2, 4):
				var v := Vector2.from_angle(_rng.randf_range(-PI, 0.0)) * _rng.randf_range(60.0, 170.0)
				_part(q, v, _rng.randf_range(0.2, 0.45), 1.3, Color(1.0, _rng.randf_range(0.7, 0.95), 0.4), true, 650.0)


## Muzzle flashes for bolts fired since last frame.
func _track_bolts() -> void:
	var live := {}
	for b: E.Bolt in sim.bolts:
		var id := b.get_instance_id()
		live[id] = true
		if not _seen_bolts.has(id):
			var c: Color = Cfg.TEAM_COLORS[b.team].lightened(0.4)
			_flash(b.pos, 40.0, c)
			for i in 4:
				_part(b.pos, b.vel.normalized().rotated(_rng.randf_range(-0.6, 0.6)) * _rng.randf_range(80.0, 160.0), 0.2, 1.5, c, true)
	_seen_bolts = live


# --- Helpers ---------------------------------------------------------------

## A filled, smooth-edged circle. draw_circle's antialiased version builds two
## 64-sided polygons with GPU buffers of their own on every call, and none of
## them batch; this is one textured quad, which does.
func _disc(pos: Vector2, radius: float, color: Color) -> void:
	var half := Vector2.ONE * Art.disc_radius(radius) / Art.DISC_FILL
	draw_texture_rect(_disc_tex, Rect2(pos - half, half * 2.0), false, color)


## Draws one of Art's rasterised shapes, which are RS× size, centred on `pos`.
func _stamp(t: Texture2D, pos: Vector2, color: Color) -> void:
	var size := t.get_size() / RS
	draw_texture_rect(t, Rect2(pos - size * 0.5, size), false, color)


func _light(ci: CanvasItem, pos: Vector2, radius: float, color: Color, stretch := Vector2.ONE) -> void:
	var size := Vector2(radius, radius) * 2.0 * stretch
	ci.draw_texture_rect(_dot, Rect2(pos - size * 0.5, size), false, color)


func _light_rect(ci: CanvasItem, r: Rect2, color: Color) -> void:
	ci.draw_rect(r, color)


## Forget animation state for things the sim no longer has.
func _prune_anim() -> void:
	if sim == null:
		_anim.clear()
		return
	var live := {sim.bull.get_instance_id(): true}
	for u: E.Unit in sim.units:
		live[u.get_instance_id()] = true
	for c: E.Cow in sim.cows:
		live[c.get_instance_id()] = true
	for id in _anim.keys():
		if not live.has(id):
			_anim.erase(id)


func _exit_tree() -> void:
	_anim.clear()
