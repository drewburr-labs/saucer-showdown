extends RefCounted
## Bot brain for one unit. Reads the sim and writes the unit's in_* fields,
## exactly like a human controller would.

const Cfg = preload("res://scripts/sim/config.gd")
const E = preload("res://scripts/sim/entities.gd")
const MapData = preload("res://scripts/sim/map_data.gd")
const FMath = preload("res://scripts/sim/fmath.gd")

# Radians either way; bots shouldn't be snipers, least of all against saucers.
const AIM_ERROR := 0.2
const AIM_ERROR_VS_OVERLORD := 0.45
# Px around a grey's spawn where bot warriors leave it be: about how far one
# runs before its shield is gone, and a bit more.
const SPAWN_GRACE := 400.0

## How well bots play. Every bot takes the sim's skill (Sim.skill).
enum Skill { EASY, NORMAL, HARD }
const SKILL_NAMES := ["Easy", "Normal", "Hard"]
# Per skill, Easy to Hard. Normal is the tuning the game was balanced on.
const AIM_SCALE := [1.8, 1.0, 0.55] # times the aim error
const REACH := [0.7, 0.85, 0.95] # of BOLT_RANGE: how far off they open fire
const SAUCER_SPEED := [0.75, 1.0, 1.0] # how hard bot Overlords push the stick
const SHOT_REST := [0.55, 0.0, 0.0] # seconds, give or take half, between a saucer's shots
const WARRIOR_REST := [0.6, 0.0, 0.0] # the same for grey warriors
const DUEL_PAUSE := [[1.4, 2.6], [0.9, 1.8], [0.5, 1.1]] # between pot-shots at the rival saucer
const BLOCK_CHANCE := [0.1, 0.35, 0.7] # that an Overlord raises its shield for a shot about to hit
const REPLAN := [[8.0, 14.0], [8.0, 14.0], [5.0, 9.0]] # seconds a Grey sticks to a plan

var sim # Sim; untyped to avoid a preload cycle
var u: E.Unit
var rng := RandomNumberGenerator.new()
var skill: int # Skill; the sim's

# Grey workers
var plan := "" # econ | tractor (or the bull, on its rounds) | warrior | speed
var plan_t := 0.0
var air_x := 0.0

# Overlords
var task := "" # hunt | claim | haul | idle
var task_t := 0.0
var task_unit = null
var task_cow = null
var task_station := -1
var via_station := -1
var trigger_t := 0.0 # pause between pot-shots at the rival saucer
var judged_bolt := -1 # newest bolt it has decided whether to block
var rest_t := 0.0 # Easy: pause before the next shot


func _init(p_sim, p_unit: E.Unit, p_seed: int) -> void:
	sim = p_sim
	u = p_unit
	rng.seed = p_seed
	skill = sim.skill
	air_x = u.pos.x


func think() -> void:
	rest_t = maxf(0.0, rest_t - Cfg.TICK)
	u.in_move = Vector2.ZERO
	u.in_aim = Vector2.ZERO
	u.in_jump = false
	u.in_action = false
	u.in_beam = false
	u.in_shield = false
	if not u.alive:
		plan = ""
		task = ""
		return
	if u.kind == E.Kind.OVERLORD:
		_overlord()
	elif u.held_by != null:
		pass
	elif u.warrior:
		_warrior()
	else:
		_worker()


# --- Greys ---------------------------------------------------------------

func _worker() -> void:
	plan_t -= Cfg.TICK
	if plan == "tractor" and plan_t <= 0.0 and sim.herding(u):
		plan_t = 3.0 # the bull is moving for us: stay with it, as a rider stays on
	if plan == "" or plan_t <= 0.0:
		_choose_plan()
	if u.riding:
		return
	var tr: E.Tractor = sim.tractor
	if plan == "tractor":
		if sim.bull_round():
			_herd()
			return
		if tr.rider != null:
			plan = "econ" if tr.rider.team == u.team else "warrior"
		else:
			if _goto(tr.pos, 18.0):
				u.in_action = not u.prev_action
			return
	if u.carrying != null:
		var dest: Vector2 = sim.map.silo_point[u.team]
		if plan == "warrior":
			var s := _nearest_station()
			if s >= 0:
				dest = sim.map.stations[s]
		elif plan == "speed" and not u.speedy:
			dest = sim.map.wormholes[u.team]
		_goto(dest, 6.0)
		return
	if sim.cow_in_reach(u) != null:
		u.in_action = not u.prev_action
	var cow = _nearest_cow()
	if cow != null:
		_goto(cow.pos, 2.0)
	else:
		_goto(Vector2(Cfg.W / 2.0 - 90.0 * sim.tractor_dir(1 - u.team), Cfg.GROUND_Y - u.half.y), 20.0)


## Stand on the far side of the bull, so it walks to our pen. Step back when
## it's about to charge our side, and get out of the way when it does.
func _herd() -> void:
	var b: E.Bull = sim.bull
	var side: float = -sim.tractor_dir(u.team)
	var dx := u.pos.x - b.pos.x
	var ground_y := Cfg.GROUND_Y - u.half.y
	# The bull takes no notice of a Grey with a cow, so put it down.
	u.in_action = u.carrying != null and not u.prev_action
	if skill > Skill.EASY:
		if b.mode in [E.Bull.WINDUP, E.Bull.CHARGE] and signf(dx) == b.charge_dir \
				and absf(dx) < Cfg.BULL_CHARGE_DIST + 90.0:
			_goto(Vector2(b.pos.x + b.charge_dir * 260.0, ground_y), 10.0)
			if b.mode == E.Bull.CHARGE and absf(dx) < 60.0 and u.grounded:
				u.in_jump = not u.prev_jump
			return
		# Our side is the bigger crowd, so it would come for us: give it room to cool.
		if b.temper > 0.8 and b.near >= 2 and -b.push * side >= 0.0:
			_goto(Vector2(b.pos.x + side * (Cfg.BULL_RANGE + 40.0), ground_y), 10.0)
			return
	_goto(Vector2(b.pos.x + side * 55.0, ground_y), 25.0)


func _choose_plan() -> void:
	var tr: E.Tractor = sim.tractor
	var w := {"econ": 5.0, "tractor": 3.0, "warrior": 2.0, "speed": 0.0 if u.speedy else 0.7}
	var at_x: float = tr.pos.x
	if sim.bull_round():
		at_x = sim.bull.pos.x
		var mates := 0
		var foes := 0
		for e: E.Unit in sim.units:
			if e != u and sim.herding(e):
				if e.team == u.team:
					mates += 1
				else:
					foes += 1
		if mates > 0:
			w["tractor"] *= 0.3 # a crowd only makes it angry
		if foes > 0:
			w["tractor"] *= 1.5
			w["warrior"] += 4.0
	elif tr.rider != null:
		w["tractor"] = 0.0
		if tr.rider.team != u.team:
			w["warrior"] += 6.0
	# Pull the tractor (or the bull) back if the other side has made ground with it.
	var enemy_gain: float = (at_x - sim.map.tractor_start.x) * sim.tractor_dir(1 - u.team)
	if enemy_gain > 60.0:
		w["tractor"] *= 2.5
	for mate: E.Unit in sim.units:
		if mate.team == u.team and mate != u and mate.warrior:
			w["warrior"] *= 0.4
	if _nearest_station() < 0:
		w["warrior"] = 0.0
	var total := 0.0
	for k in w:
		total += w[k]
	var roll := rng.randf() * total
	for k in w:
		roll -= w[k]
		if roll <= 0.0:
			plan = k
			break
	plan_t = rng.randf_range(REPLAN[skill][0], REPLAN[skill][1])


func _warrior() -> void:
	var t = _pick_enemy()
	if t == null:
		_goto(Vector2(Cfg.W / 2.0, Cfg.GROUND_Y - u.half.y), 40.0)
		return
	var d: Vector2 = t.pos - u.pos
	var dist := d.length()
	if dist < Cfg.BOLT_RANGE * REACH[skill]:
		_shoot(t, WARRIOR_REST[skill])
	if dist > 150.0 or absf(d.y) > 60.0:
		_goto(t.pos, 100.0)
	# Hop and hover at things overhead.
	if u.grounded and d.y < -40.0 and d.y > -200.0 and absf(d.x) < 140.0:
		u.in_jump = not u.prev_jump
	elif not u.grounded and d.y < -30.0 and u.vel.y > -100.0:
		u.in_jump = true


func _pick_enemy():
	var best = null
	var best_score := INF
	for e: E.Unit in sim.units:
		# Leave the freshly respawned alone, or warriors camp the spawn and
		# pick greys off the moment their shield drops. Bringing a cow home
		# riding the tractor or herding the bull still makes one fair game.
		if e.team == u.team or not e.alive or e.shield_t > 0.0:
			continue
		var on_objective: bool = e.riding or sim.herding(e)
		if e.kind == E.Kind.GREY and e.carrying == null and not on_objective \
				and e.pos.distance_to(sim.spawn_point(e)) < SPAWN_GRACE:
			continue
		var score := u.pos.distance_to(e.pos)
		if on_objective:
			score -= 500.0
		if e.carrying != null:
			score -= 150.0
		if e.kind == E.Kind.OVERLORD:
			score += 120.0
		if score < best_score:
			best_score = score
			best = e
	return best


func _nearest_cow():
	var best = null
	var best_d := INF
	for c: E.Cow in sim.cows:
		if c.state != E.CowState.LOOSE:
			continue
		var d := u.pos.distance_to(c.pos)
		if d < best_d:
			best_d = d
			best = c
	return best


func _nearest_station() -> int:
	var best := -1
	var best_d := INF
	for i in sim.map.stations.size():
		var owner: int = sim.station_owner[i]
		if owner != -1 and owner != u.team:
			continue
		var d := u.pos.distance_to(sim.map.stations[i])
		if d < best_d:
			best_d = d
			best = i
	return best


## Walk, jump and drop across the platform graph towards `target`.
## Returns true once standing within `tol` px of it on the right platform.
func _goto(target: Vector2, tol: float) -> bool:
	var m: MapData = sim.map
	if not u.grounded:
		var dx := air_x - u.pos.x
		u.in_move.x = signf(dx) if absf(dx) > 3.0 else 0.0
		return false
	if u.on_plat < 0: # standing on a saucer wreck
		u.in_move.x = signf(target.x - u.pos.x)
		u.in_jump = not u.prev_jump
		air_x = target.x
		return false
	var tp := m.plat_under(target)
	if u.on_plat == tp:
		var dx := target.x - u.pos.x
		air_x = target.x
		if absf(dx) <= tol:
			return true
		u.in_move.x = signf(dx)
		return false
	var e: MapData.Edge = m.edge(u.on_plat, tp)
	if e == null:
		return false
	var tx := e.nearest(u.pos.x)
	air_x = tx
	if absf(tx - u.pos.x) > 6.0:
		u.in_move.x = signf(tx - u.pos.x)
		return false
	# Hops up or down go straight, so first turn to face where we'll walk after
	# landing, rather than keep looking the way we came to the take-off spot.
	# A light touch turns without really moving.
	var hop := m.next_hop(u.on_plat, tp)
	var then_x := target.x if hop == tp else m.edge(hop, tp).nearest(u.pos.x)
	var want := signf(then_x - u.pos.x)
	if e.kind != MapData.GAP and absf(then_x - u.pos.x) > 6.0 and want != u.facing:
		u.in_move.x = want * 0.3
		return false
	match e.kind:
		MapData.UP:
			u.in_jump = not u.prev_jump
		MapData.DOWN:
			u.in_move.y = 1.0
			u.in_jump = not u.prev_jump
		MapData.GAP:
			u.in_move.x = e.dir
			u.in_jump = not u.prev_jump
			air_x = e.land_x
	return false


# --- Overlords -----------------------------------------------------------

func _overlord() -> void:
	task_t -= Cfg.TICK
	var threat = _objective_threat()
	if threat != null:
		# Nothing matters more than knocking the enemy off the tractor, or away from the bull.
		task = "hunt"
		task_unit = threat
		task_t = 2.0
	elif task == "" or task_t <= 0.0 or not _task_ok():
		_pick_task()

	var move := Vector2.ZERO
	match task:
		"hunt":
			var side := signf(u.pos.x - task_unit.pos.x)
			if side == 0.0:
				side = 1.0
			move = _fly(task_unit.pos + Vector2(140.0 * side, -110.0))
		"claim":
			move = _fly(sim.map.stations[task_station])
		"haul":
			move = _haul()
		_:
			move = _fly(sim.map.overlord_spawn[u.team] + Vector2(0.0, 60.0))

	# Keep away from anything armed that we aren't hunting, and climb: warriors
	# can only hover briefly. A saucer with a cow in its beam is slow, so let go.
	var threatened := false
	for e: E.Unit in sim.units:
		if e.team == u.team or not e.alive or e == task_unit:
			continue
		if not e.warrior and e.kind != E.Kind.OVERLORD:
			continue
		var away: Vector2 = u.pos - e.pos
		if away.length() < 320.0:
			threatened = true
			move += (away.normalized() + Vector2(0.0, -0.4)) * 4.0 * (1.0 - away.length() / 320.0)
			if away.length() < 230.0:
				u.in_beam = false
	# Weave, so a hovering saucer isn't a sitting duck.
	if task == "hunt" or (threatened and u.fire_cd > 0.0):
		move += Vector2(0.35 * FMath.cos_d(sim.time * 3.1 + u.id), 0.7 * FMath.sin_d(sim.time * 4.3 + u.id * 2.0))
	u.in_move = move.limit_length(1.0) * SAUCER_SPEED[skill]

	u.in_shield = _wants_block()

	trigger_t -= Cfg.TICK
	if not u.in_beam:
		var t = _shot_target()
		if t != null and (t.kind != E.Kind.OVERLORD or trigger_t <= 0.0) and _shoot(t, SHOT_REST[skill]):
			if t.kind == E.Kind.OVERLORD and u.fire_cd <= 0.0:
				trigger_t = rng.randf_range(DUEL_PAUSE[skill][0], DUEL_PAUSE[skill][1])


## Whether to raise the shield now: a shot is about to hit, and it's a shot
## this bot reacts to. It decides once for each, so it misses some.
func _wants_block() -> bool:
	if u.guard_cd > 0.0 or u.shield_t > 0.0:
		return false
	for b: E.Bolt in sim.bolts:
		if b.team == u.team or b.id <= judged_bolt:
			continue
		var gap: Vector2 = u.pos - b.pos
		var dir: Vector2 = b.vel / Cfg.BOLT_SPEED
		var ahead := gap.dot(dir)
		if ahead <= 0.0 or ahead > minf(100.0, b.life * Cfg.BOLT_SPEED) or absf(gap.cross(dir)) > u.half.x:
			continue
		judged_bolt = b.id
		if rng.randf() < BLOCK_CHANCE[skill]:
			return true
	return false


## The enemy Grey riding the tractor, or the one herding the bull from closest.
func _objective_threat():
	if not sim.bull_round():
		var rider = sim.tractor.rider
		return rider if rider != null and rider.team != u.team else null
	var best = null
	var best_d := INF
	for e: E.Unit in sim.units:
		if e.team != u.team and sim.herding(e) and absf(e.pos.x - sim.bull.pos.x) < best_d:
			best_d = absf(e.pos.x - sim.bull.pos.x)
			best = e
	return best


func _haul() -> Vector2:
	var t = u.beam_target
	if t == null:
		u.in_beam = absf(task_cow.pos.x - u.pos.x) < 30.0 and task_cow.pos.y > u.pos.y \
				and task_cow.pos.y - u.pos.y < Cfg.BEAM_RANGE
		return _fly(task_cow.pos + Vector2(0.0, -70.0))
	if not (t is E.Cow):
		return Vector2.ZERO # picked up a teammate by accident: let go
	u.in_beam = true
	var hang := Vector2(0.0, Cfg.BEAM_HANG)
	if via_station >= 0 and not t.probed and sim.station_owner[via_station] in [-1, u.team]:
		return _fly(sim.map.stations[via_station] - hang)
	var zone: Rect2 = sim.map.silo_zone[u.team]
	return _fly(zone.get_center() - hang)


func _task_ok() -> bool:
	match task:
		"hunt":
			return task_unit != null and task_unit.alive
		"claim":
			return sim.station_owner[task_station] != u.team
		"haul":
			if u.beam_target != null:
				return true
			return task_cow != null and task_cow.state == E.CowState.LOOSE and sim.cows.has(task_cow)
	return false


func _pick_task() -> void:
	task_unit = null
	task_cow = null
	var options: Array = [["idle", 0.5, null]]
	for e: E.Unit in sim.units:
		if e.team == u.team or not e.alive or e.shield_t > 0.0:
			continue
		if e.kind == E.Kind.OVERLORD:
			options.append(["hunt", 0.25, e])
		elif e.warrior:
			options.append(["hunt", 3.0, e])
		elif e.carrying != null:
			options.append(["hunt", 2.0, e])
	var st := -1
	var st_d := INF
	var rival: E.Unit = sim.overlord(1 - u.team)
	for i in sim.map.stations.size():
		var d := u.pos.distance_to(sim.map.stations[i])
		if rival.alive and rival.pos.distance_to(sim.map.stations[i]) < 280.0:
			continue # not worth a duel
		if sim.station_owner[i] != u.team and d < st_d:
			st_d = d
			st = i
	if st >= 0:
		options.append(["claim", 1.5, st])
	var cow = null
	var cow_d := INF
	for c: E.Cow in sim.cows:
		if c.state == E.CowState.LOOSE and u.pos.distance_to(c.pos) < cow_d:
			cow_d = u.pos.distance_to(c.pos)
			cow = c
	if cow != null:
		options.append(["haul", 4.0, cow])

	var total := 0.0
	for o in options:
		total += o[1]
	var roll := rng.randf() * total
	var pick: Array = options[0]
	for o in options:
		roll -= o[1]
		if roll <= 0.0:
			pick = o
			break
	task = pick[0]
	match task:
		"hunt":
			task_unit = pick[2]
			# Saucer duels are short raids, not fights to the death.
			task_t = 3.0 if task_unit.kind == E.Kind.OVERLORD else 6.0
		"claim":
			task_station = pick[2]
			task_t = 6.0
		"haul":
			task_cow = pick[2]
			task_t = 16.0
			# Half the time, run the cow through a Probe Station first for double value.
			via_station = -1
			if rng.randf() < 0.5:
				via_station = _nearest_station()
		_:
			task_t = 1.5


func _shot_target():
	var best = null
	var best_d: float = Cfg.BOLT_RANGE * REACH[skill]
	for e: E.Unit in sim.units:
		if e.team == u.team or not e.alive or e.shield_t > 0.0:
			continue
		var d := u.pos.distance_to(e.pos)
		if e == task_unit:
			d -= 80.0
		elif e.kind == E.Kind.OVERLORD and d > 150.0:
			continue # only trade shots with her when duelling or cornered
		if d < best_d:
			best_d = d
			best = e
	return best


## Aim at `t` and pull the trigger, unless still resting from the last shot,
## then rest about `rest` seconds after it goes off.
## Returns whether it fired (or will, once the gun cools).
func _shoot(t: E.Unit, rest: float) -> bool:
	if rest_t > 0.0:
		return false
	u.in_aim = _aim_at(t)
	u.in_action = true
	# The sim cools the gun by a tick before it fires, so it goes off this
	# tick if it has a tick or less left.
	if rest > 0.0 and u.fire_cd <= Cfg.TICK + 0.0001:
		rest_t = rng.randf_range(rest * 0.5, rest * 1.5)
	return true


func _aim_at(t: E.Unit) -> Vector2:
	var err: float = (AIM_ERROR_VS_OVERLORD if t.kind == E.Kind.OVERLORD else AIM_ERROR) * AIM_SCALE[skill]
	return FMath.rotated((t.pos - u.pos).normalized(), rng.randf_range(-err, err))


func _fly(dest: Vector2) -> Vector2:
	var d := dest - u.pos
	if d.length() < 6.0:
		return Vector2.ZERO
	return d.limit_length(60.0) / 60.0
