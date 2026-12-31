extends SceneTree
## Headless simulation tests.
##   godot --headless --path . --script tests/test_sim.gd

const Cfg = preload("res://scripts/sim/config.gd")
const E = preload("res://scripts/sim/entities.gd")
const Sim = preload("res://scripts/sim/sim.gd")
const Bot = preload("res://scripts/sim/bot.gd")
const MapData = preload("res://scripts/sim/map_data.gd")
const InputFrame = preload("res://scripts/sim/input_frame.gd")
const FMath = preload("res://scripts/sim/fmath.gd")
const Watchdog = preload("res://tests/watchdog.gd")

## Fails the run, saying where it was, if it takes longer than this; a normal
## run takes about 20 s (40 s on a busy machine); most of it is
## the bot soak's 12 full matches.
const TIME_LIMIT := 60

var _failed := 0
var _current := ""
var _sims: Array = []
var _watchdog: Watchdog


func _init() -> void:
	var started := Time.get_ticks_msec()
	_watchdog = Watchdog.new(TIME_LIMIT, func() -> String: return _current)
	_run("nav graph reaches every platform", _test_nav)
	_run("both teams' bots play the map as mirror images", _test_bots_mirrored)
	_run("jumps forgive early and late presses", _test_jump_timing)
	_run("a held down + jump drops a warrior", _test_warrior_drop)
	_run("hover fuel only comes back on landing", _test_hover_fuel)
	_run("bull is herded into a pen by one grey", _test_bull_herd)
	_run("bull stands still between even sides", _test_bull_standoff)
	_run("bull charges the bigger crowd", _test_bull_charge)
	_run("a tractor beam pins the bull", _test_bull_pin)
	_run("shooting the bull angers it", _test_bull_shot)
	_run("bull survives a snapshot", _test_bull_snapshot)
	_run("economic win", _test_economic_win)
	_run("saucer takes three hits", _test_saucer_hp)
	_run("saucer's shield blocks shots and recharges", _test_guard)
	_run("bots block some shots, better ones more", _test_bot_guard)
	_run("military win and saucer wrecks", _test_military_win)
	_run("use picks a cow up and puts it down", _test_pick_up)
	_run("probe station makes a warrior", _test_station)
	_run("enemy-owned station is locked", _test_station_locked)
	_run("a used station recharges", _test_station_recharge)
	_run("an upgrade holds the grey, and can be stopped", _test_upgrade)
	_run("wormhole gives a speed boost", _test_wormhole)
	_run("overlord beams a cow into the silo", _test_beam_deposit)
	_run("tapping the beam is no faster than holding it", _test_haul_speed)
	_run("probed cow is worth two", _test_probed_cow)
	_run("a stolen probed cow is worth three", _test_stolen_cow)
	_run("cow heist out of the beam", _test_heist)
	_run("overlord beams a teammate", _test_beam_teammate)
	_run("worker bot banks a cow on its own", _test_bot_runs_cow)
	_run("warrior bots don't camp the enemy spawn", _test_bot_spares_shield)
	_run("bot matches stay sane", _test_bot_soak)
	_run("deterministic trig matches sin and cos", _test_fmath)
	_run("input frames pack and unpack", _test_input_frame)
	_run("same seed and frames give the same match", _test_lockstep)
	_run("snapshot restores into a fresh sim", _test_snapshot)
	_run("rollback with wrong guesses converges", _test_rollback)
	_run("bot difficulty changes play and survives a snapshot", _test_bot_skill)
	_run("bots have personalities, and they're only leanings", _test_personas)
	_run("easy warrior bots fire slower", _test_easy_fire_rate)
	for s: Sim in _sims:
		s.dispose()
	_watchdog.stop()
	print("\n%s in %.1f s" % ["ALL TESTS PASSED" if _failed == 0 else "%d TEST(S) FAILED" % _failed,
			(Time.get_ticks_msec() - started) / 1000.0])
	quit(1 if _failed > 0 else 0)


func _run(title: String, fn: Callable) -> void:
	_current = title
	var before := _failed
	var from := Time.get_ticks_msec()
	fn.call()
	print("%s  %5.1f s  %s" % ["ok  " if _failed == before else "FAIL", (Time.get_ticks_msec() - from) / 1000.0, title])


func _check(cond: bool, what: String) -> void:
	if not cond:
		_failed += 1
		print("      %s: %s" % [_current, what])


func _sim(p_seed: int, greys: int) -> Sim:
	var s := Sim.new(p_seed, greys)
	_sims.append(s)
	return s


func _steps(sim: Sim, n: int) -> void:
	for i in n:
		sim.step()


## Tap use: held for one tick, then let go.
func _press_use(sim: Sim, u: E.Unit) -> void:
	u.in_action = true
	sim.step()
	u.in_action = false


func _give_cow(sim: Sim, u: E.Unit) -> E.Cow:
	var c: E.Cow = sim._spawn_cow()
	c.pos = u.pos
	_press_use(sim, u)
	return c


# --- Tests ---------------------------------------------------------------

func _test_nav() -> void:
	var m := MapData.new()
	for team in 2:
		for a in m.platforms.size():
			for b in m.platforms.size():
				if a != b:
					_check(m.edge(team, a, b) != null, "no route from platform %d to %d for team %d" % [a, b, team])


## The platform straight across the map from `i`.
func _across(m: MapData, i: int) -> int:
	for j in m.platforms.size():
		if m.platforms[j].y == m.platforms[i].y and m.platforms[j].x0 == Cfg.W - m.platforms[i].x1:
			return j
	return -1


## Neither side of the map may suit its bots better: where one team goes left,
## the other goes right.
func _test_bots_mirrored() -> void:
	var m := MapData.new()
	for a in m.platforms.size():
		for b in m.platforms.size():
			if a == b:
				continue
			var ma := _across(m, a)
			var mb := _across(m, b)
			var what := "from platform %d to %d" % [a, b]
			_check(_across(m, m.next_hop(0, a, b)) == m.next_hop(1, ma, mb), "the teams' routes %s should mirror" % what)
			var e := m.edge(0, a, b)
			var f := m.edge(1, ma, mb)
			_check(e.kind == f.kind and e.dir == -f.dir and absf(e.nearest(300.0) + f.nearest(Cfg.W - 300.0) - Cfg.W) < 0.01, "and so should the hops %s" % what)
			_check(e.kind != MapData.GAP or absf(e.land_x + f.land_x - Cfg.W) < 0.01, "and where they land %s" % what)
	# Two saucers hunting each other from mirrored spots weave as mirror images.
	var sim := _sim(1, 1)
	for team in 2:
		var o := sim.overlord(team)
		o.pos = Vector2(Cfg.W / 2.0 + 100.0 * sim.home_dir(team), 200.0)
		var bot = sim.bots[sim.units.find(o)]
		bot.persona = 0
		bot.task = "hunt"
		bot.task_unit = sim.overlord(1 - team)
		bot.task_t = 99.0
	for i in 8:
		sim.time = i * 0.4
		for team in 2:
			sim.bots[sim.units.find(sim.overlord(team))].think()
		var l := sim.overlord(0).in_move
		var r := sim.overlord(1).in_move
		_check(l.distance_to(Vector2(-r.x, r.y)) < 0.001, "saucers should weave as mirror images, not %s and %s" % [l, r])


## Ticks until the first grey lands, dropped from `pos`.
func _ticks_to_land(pos: Vector2) -> int:
	var sim := _sim(1, 2)
	var u: E.Unit = sim.units[1]
	u.pos = pos
	for t in range(1, 200):
		sim.step()
		if u.grounded:
			return t
	return -1


## Drop a grey from `pos` and tap jump from tick `at` for a few ticks.
## True if it took off after landing.
func _jumped_after_landing(pos: Vector2, land: int, at: int) -> bool:
	var sim := _sim(1, 2)
	var u: E.Unit = sim.units[1]
	u.pos = pos
	for t in range(1, land + 30):
		u.in_jump = t >= at and t < at + 4
		sim.step()
		if t > land and u.vel.y < -Cfg.GREY_JUMP * 0.5:
			return true
	return false


## Walk a grey off the right end of the low step (x 90..250) and tap jump
## `late` ticks after its feet leave. True if it jumped before landing below.
func _jumped_off_edge(late: int) -> bool:
	var sim := _sim(1, 2)
	var u: E.Unit = sim.units[1]
	u.pos = Vector2(240.0, MapData.T1 - u.half.y)
	_steps(sim, 3)
	var left := -1
	for t in 60:
		u.in_move = Vector2.RIGHT
		if left < 0 and not u.grounded:
			left = t
		u.in_jump = left >= 0 and t >= left + late and t < left + late + 4
		sim.step()
		if u.vel.y < -Cfg.GREY_JUMP * 0.5:
			return true
		if left >= 0 and u.grounded:
			return false # landed below; a jump from there isn't the one we mean
	return false


func _test_jump_timing() -> void:
	var from := Vector2(640.0, 300.0)
	var land := _ticks_to_land(from)
	_check(land > 0, "the grey lands")
	_check(_jumped_after_landing(from, land, land + 1), "a press on the ground jumps")
	_check(_jumped_after_landing(from, land, land - 3), "a press just before landing jumps on landing")
	_check(not _jumped_after_landing(from, land, land - 20), "a press long before landing doesn't")
	_check(_jumped_off_edge(0), "a press as the feet leave an edge jumps")
	_check(_jumped_off_edge(4), "so does one a few ticks later")
	_check(not _jumped_off_edge(15), "but not once the grey is properly falling")


func _warrior_at(pos: Vector2) -> Array:
	var sim := _sim(1, 2)
	var u: E.Unit = sim.units[1]
	u.warrior = true
	u.pos = pos
	u.shield_t = 99.0
	return [sim, u]


func _test_warrior_drop() -> void:
	# From the top middle deck, onto the one 95 px below.
	var top := MapData.T4 - Cfg.GREY_HALF.y
	for hold in [1, 4, 12, 60]:
		var a := _warrior_at(Vector2(640.0, top))
		var sim: Sim = a[0]
		var u: E.Unit = a[1]
		_steps(sim, 3)
		for t in 60:
			u.in_move = Vector2.DOWN if t < hold else Vector2.ZERO
			u.in_jump = t < hold
			sim.step()
		_check(u.grounded and u.pos.y > top + 90.0, "held for %d ticks, it lands one deck down" % hold)
	# Pressed a few ticks before landing on the top deck, it still goes through.
	var b := _warrior_at(Vector2(640.0, top - 40.0))
	var bu: E.Unit = b[1]
	for t in 70:
		bu.in_move = Vector2.DOWN if t >= 9 else Vector2.ZERO
		bu.in_jump = t >= 9
		b[0].step()
	_check(bu.grounded and bu.pos.y > top + 90.0, "pressed just before landing, it drops through")
	# A fresh press on the way down hovers.
	var c := _warrior_at(Vector2(640.0, top))
	var cu: E.Unit = c[1]
	_steps(c[0], 3)
	for t in 20:
		cu.in_move = Vector2.DOWN if t < 5 else Vector2.ZERO
		cu.in_jump = t < 5 or t >= 8
		c[0].step()
	_check(cu.hovering() and cu.vel.y < 0.0, "a new press after dropping hovers")


## Hold jump from the ground, up past two decks: the fuel runs out on the way
## and comes back in full the tick after landing, not before.
func _test_hover_fuel() -> void:
	var a := _warrior_at(Vector2(220.0, Cfg.GROUND_Y - Cfg.GREY_HALF.y))
	var sim: Sim = a[0]
	var u: E.Unit = a[1]
	_steps(sim, 3)
	_check(u.hover_fuel == Cfg.HOVER_TIME, "the tank is full on the ground")
	u.in_jump = true
	var last := u.hover_fuel
	var rose := false
	for t in 200:
		sim.step()
		rose = rose or u.hover_fuel > last
		last = u.hover_fuel
		if t > 3 and u.grounded:
			break
	_check(not rose, "flying past a platform doesn't refill it")
	_check(u.grounded and u.hover_fuel <= 0.0, "it lands with the tank dry")
	sim.step()
	_check(u.hover_fuel == Cfg.HOVER_TIME, "and has a full one at once")


func _bull_sim(greys: int) -> Sim:
	var s := Sim.new(1, greys)
	_sims.append(s)
	s.cows.clear()
	return s


## Stand `u` on the ground `dx` px from the bull, as if it kept pace with it.
func _beside_bull(sim: Sim, u: E.Unit, dx: float) -> void:
	u.pos = Vector2(sim.bull.pos.x + dx, Cfg.GROUND_Y - u.half.y)
	u.vel = Vector2.ZERO


func _test_bull_herd() -> void:
	var sim := _bull_sim(1)
	var g := sim.unit_at(1, 1)
	_check(not sim.herding(sim.unit_at(0, 1)), "a grey far from the bull isn't herding it")
	var ticks := 0
	while sim.winner < 0 and ticks < 60 * 90:
		_beside_bull(sim, g, -60.0) # team 1's pen is on the right, so it shoos from the left
		if ticks == 30:
			_check(sim.herding(g) and sim.bull.near == 1 and sim.bull.push == 1, "one grey on its left pushes it right")
		sim.step()
		ticks += 1
	_check(sim.winner == 1 and sim.win_reason == Sim.Win.BULL, "team 1 should win by bull, got %d/%d" % [sim.winner, sim.win_reason])
	_check(sim.time > 10.0, "and it's a slow walk (%.0f s)" % sim.time)
	var big := _bull_sim(3)
	var solo := big.unit_at(1, 1)
	for i in [2, 3]:
		big.unit_at(1, i).warrior = true # or, stood at their spawn, they'd shoo it back out of the pen
	while big.winner < 0 and big.tick < 60 * 90:
		_beside_bull(big, solo, -60.0)
		big.step()
	_check(solo.carrying == null and big.cows.size() > 0, "a herder picks up no cows on its way")
	_check(big.win_reason == Sim.Win.BULL and big.time > sim.time * 1.7, "and slower still in a bigger game (%.0f s against %.0f s)" % [big.time, sim.time])
	_check(sim.bull.temper == 0.0, "one grey alone never angers it")
	var back := _bull_sim(1)
	var h := back.unit_at(1, 1)
	for i in 600:
		_beside_bull(back, h, 60.0)
		back.step()
	_check(back.bull.pos.x < back.map.bull_start.x - 50.0, "from the wrong side it walks to the other team's pen (x %d)" % back.bull.pos.x)


func _test_bull_standoff() -> void:
	var sim := _bull_sim(3)
	var a := sim.unit_at(0, 1)
	var b := sim.unit_at(1, 1)
	var w := sim.unit_at(1, 2)
	var fresh := sim.unit_at(1, 3)
	w.warrior = true
	for i in 180:
		_beside_bull(sim, a, 60.0)
		_beside_bull(sim, b, -60.0)
		_beside_bull(sim, w, -40.0)
		_beside_bull(sim, fresh, -30.0)
		fresh.shield_t = 1.0
		sim.step()
	_check(sim.bull.near == 2 and sim.bull.push == 0, "a warrior and a shielded grey don't count (near %d, push %d)" % [sim.bull.near, sim.bull.push])
	_check(absf(sim.bull.pos.x - sim.map.bull_start.x) < 0.5, "one grey a side holds it still")
	_check(sim.bull.temper > 0.0, "but its temper rises")
	var up := sim.unit_at(0, 2)
	fresh.pos.x = Cfg.W - 40.0
	var slow_temper: float = sim.bull.temper
	var cow: E.Cow = sim._spawn_cow()
	cow.pos = b.pos
	_press_use(sim, b)
	_check(b.carrying == cow, "a grey picks up a cow with use")
	for i in 30:
		_beside_bull(sim, a, 60.0)
		_beside_bull(sim, b, -60.0)
		sim.step()
	_check(sim.bull.near == 1 and sim.bull.push == -1, "and with a cow in its arms it doesn't count (near %d, push %d)" % [sim.bull.near, sim.bull.push])
	_press_use(sim, b)
	sim._remove_cow(cow)
	_check(b.carrying == null, "until it puts the cow down")
	var duel := _bull_sim(1)
	for i in 180:
		_beside_bull(duel, duel.unit_at(0, 1), 60.0)
		_beside_bull(duel, duel.unit_at(1, 1), -60.0)
		duel.step()
	_check(duel.bull.temper > slow_temper * 1.9, "with one grey a team its temper rises twice as fast (%.2f against %.2f)" % [duel.bull.temper, slow_temper])
	for i in 60 * 4:
		if duel.bull.mode != E.Bull.CALM:
			break
		_beside_bull(duel, duel.unit_at(0, 1), 60.0)
		_beside_bull(duel, duel.unit_at(1, 1), -50.0)
		duel.step()
	_check(duel.bull.mode == E.Bull.WINDUP and duel.bull.charge_dir < 0.0, "so a one-on-one standoff ends in a charge at the nearer grey")
	for i in 60:
		_beside_bull(sim, a, 60.0)
		_beside_bull(sim, b, -60.0)
		up.pos = Vector2(sim.bull.pos.x + 30.0, MapData.T1 - up.half.y)
		up.vel = Vector2.ZERO
		sim.step()
	_check(sim.bull.near == 2, "a grey on the deck above doesn't count either (near %d, a %s, b %s, mode %d)" % [sim.bull.near, a.alive, b.alive, sim.bull.mode])


func _test_bull_charge() -> void:
	var sim := _bull_sim(3)
	var l1 := sim.unit_at(1, 1)
	var l2 := sim.unit_at(1, 2)
	var r := sim.unit_at(0, 1)
	var peak: float = sim.bull.pos.x
	var snorted := false
	var charged := false
	var ticks := 0
	while sim.bull.mode != E.Bull.REST and ticks < 60 * 20:
		if sim.bull.mode == E.Bull.CALM:
			_beside_bull(sim, l1, -50.0)
			_beside_bull(sim, l2, -70.0)
			_beside_bull(sim, r, 60.0)
		sim.step()
		peak = maxf(peak, sim.bull.pos.x)
		for ev: Dictionary in sim.events:
			snorted = snorted or ev["type"] == "bull_snort"
			charged = charged or ev["type"] == "bull_charge"
		ticks += 1
	_check(peak > sim.map.bull_start.x + 20.0, "two against one move it their way first (to x %d)" % peak)
	_check(snorted and charged, "then it snorts and charges")
	_check(sim.bull.charge_dir < 0.0, "at the bigger crowd")
	_check(not l1.alive and not l2.alive and r.alive, "and flattens them, not the grey behind it")
	_check(absf(peak - Cfg.BULL_CHARGE_DIST - sim.bull.pos.x) < 1.0, "keeping the ground it ran (x %d from %d)" % [sim.bull.pos.x, peak])
	_check(sim.bull.temper == 0.0, "and it's calm again afterwards")
	# A jump clears a charge.
	var hop := _bull_sim(1)
	var j := hop.unit_at(0, 1)
	hop.bull.mode = E.Bull.CHARGE
	hop.bull.charge_dir = 1.0
	hop.bull.charge_left = Cfg.BULL_CHARGE_DIST
	j.pos = Vector2(hop.bull.pos.x + 50.0, Cfg.GROUND_Y - j.half.y - 70.0)
	j.vel.y = -200.0
	_steps(hop, 20)
	_check(j.alive, "a grey in the air over a charge is safe")


## Hold `ov` still `up` px above the bull and `dx` px to its side.
func _over_bull(sim: Sim, ov: E.Unit, dx: float, up: float) -> void:
	ov.pos = sim.bull.pos + Vector2(dx, -up)
	ov.vel = Vector2.ZERO


func _test_bull_pin() -> void:
	var sim := _bull_sim(3)
	var ov := sim.unit_at(0, 0)
	var g := sim.unit_at(1, 1)
	g.shield_t = 0.0
	for i in 60:
		_beside_bull(sim, g, -60.0)
		sim.step()
	_check(sim.bull.vel > 0.0 and not sim.bull_pinned(), "the bull is walking")
	var x: float = sim.bull.pos.x
	ov.in_beam = true
	for i in 120:
		_beside_bull(sim, g, -60.0)
		_over_bull(sim, ov, 20.0, 120.0)
		sim.step()
	_check(sim.bull_pinned() and sim.bull.pos.x == x, "a beam on it stops it dead (x %.1f from %.1f)" % [sim.bull.pos.x, x])
	_check(sim.bull.pos.y == sim.map.bull_start.y and ov.beam_target == null, "without lifting it")
	for i in 60:
		_beside_bull(sim, g, -60.0)
		_over_bull(sim, ov, 100.0, 120.0)
		sim.step()
	_check(not sim.bull_pinned() and sim.bull.pos.x > x, "a beam beside it doesn't hold it")
	x = sim.bull.pos.x
	g.pos.x = 60.0
	sim.bull.mode = E.Bull.CHARGE
	sim.bull.charge_dir = 1.0
	sim.bull.charge_left = Cfg.BULL_CHARGE_DIST
	for i in 30:
		_over_bull(sim, ov, 0.0, 120.0)
		sim.step()
	_check(absf(sim.bull.pos.x - x - Cfg.BULL_CHARGE_DIST) < 1.0, "and no beam holds a charge")


func _test_bull_shot() -> void:
	for side: float in [-1.0, 1.0]:
		var sim := _bull_sim(3)
		var ov := sim.unit_at(0, 0)
		ov.in_action = true
		ov.in_aim = Vector2(-side, 0.0)
		var shots := 0
		var first := 0.0
		for i in 60 * 12:
			_over_bull(sim, ov, 120.0 * side, 0.0)
			sim.step()
			for ev: Dictionary in sim.events:
				if ev["type"] == "bull_shot":
					shots += 1
					if shots == 1:
						first = sim.bull.temper
			if sim.bull.mode != E.Bull.CALM:
				break
		_check(is_equal_approx(first, Cfg.BULL_TEMPER_SHOT), "a shot raises its temper (%.2f)" % first)
		_check(sim.bull.mode == E.Bull.WINDUP and shots > 2, "enough of them set it off (%d shots)" % shots)
		_check(sim.bull.charge_dir == side, "toward the shooter, with no grey near")


func _test_bull_snapshot() -> void:
	var a := Sim.new(33, 3)
	_sims.append(a)
	var frame := InputFrame.all_bots(a.units.size())
	for i in 900:
		a.step_frame(frame)
	var b := Sim.new(33, 3)
	_sims.append(b)
	b.load_state(a.save_state())
	_check(b.bull.pos == a.bull.pos and b.checksum() == a.checksum(), "a snapshot brings the bull with it")
	for i in 600:
		a.step_frame(frame)
		b.step_frame(frame)
	_check(a.checksum() == b.checksum(), "and both carry on the same")
	_check(a.bull.pos.x != a.map.bull_start.x, "with bots having moved the bull (x %d)" % a.bull.pos.x)


func _test_economic_win() -> void:
	var sim := _sim(1, 1)
	sim.cows.clear()
	var g := sim.unit_at(0, 1)
	g.pos = sim.map.silo_point[0]
	for i in Cfg.SILO_GOAL:
		_check(sim.winner < 0, "should not win before the 12th cow")
		_give_cow(sim, g)
		sim.step()
	_check(sim.silo[0] == Cfg.SILO_GOAL, "silo should hold 12, has %d" % sim.silo[0])
	_check(sim.winner == 0 and sim.win_reason == Sim.Win.ECONOMIC, "team 0 should win economically")


func _test_saucer_hp() -> void:
	var sim := _sim(1, 1)
	sim.cows.clear()
	var o := sim.overlord(0)
	o.shield_t = 0.0
	_check(o.hp == Cfg.OV_HP, "starts at full health")
	for i in Cfg.OV_HP - 1:
		sim.hit(o, "warrior")
		_check(o.alive, "still flying after %d hit(s)" % (i + 1))
	_check(o.hp == 1 and o.lives == Cfg.OVERLORD_LIVES, "hits cost health, not lives")
	_check(sim.events.filter(func(ev: Dictionary) -> bool: return ev["type"] == "hit").size() == Cfg.OV_HP - 1, "each hit is an event")
	sim.hit(o, "warrior")
	_check(not o.alive and o.lives == Cfg.OVERLORD_LIVES - 1, "the last hit downs her")
	_steps(sim, int(Cfg.OV_RESPAWN * 60.0) + 2)
	_check(o.alive and o.hp == Cfg.OV_HP, "respawns at full health")
	var g := sim.unit_at(0, 1)
	g.shield_t = 0.0
	sim.hit(g, "overlord")
	_check(not g.alive, "a grey still goes down in one")


## A bolt from team 1 flying right at `o`, `dist` px off to its left.
func _bolt_at(sim: Sim, o: E.Unit, dist: float, from_kind: int) -> void:
	var b := E.Bolt.new()
	b.id = sim._new_id()
	b.pos = o.pos + Vector2(-dist, 0.0)
	b.vel = Vector2(Cfg.BOLT_SPEED, 0.0)
	b.team = 1 - o.team
	b.from_kind = from_kind
	b.life = 0.5
	sim.bolts.append(b)


func _test_guard() -> void:
	var sim := _sim(1, 1)
	sim.cows.clear()
	var o := sim.overlord(0)
	o.pos = Vector2(400.0, 300.0)
	o.shield_t = 0.5
	o.in_shield = true
	sim.step()
	_check(o.guard_t <= 0.0 and o.guard_cd <= 0.0, "a press under the respawn shield isn't spent")
	o.shield_t = 0.0
	sim.step()
	_check(o.guard_t <= 0.0, "holding the button doesn't raise it")
	o.in_shield = false
	sim.step()

	# One press stops shots from a saucer and a warrior alike.
	o.in_shield = true
	o.in_action = true
	sim.step()
	_check(o.guard_t > 0.0, "a press raises it")
	_check(sim.bolts.is_empty(), "no shooting from behind it")
	_bolt_at(sim, o, 60.0, E.Kind.OVERLORD)
	_bolt_at(sim, o, 90.0, E.Kind.GREY)
	var blocks := 0
	for i in 15:
		sim.step()
		blocks += sim.events.filter(func(ev: Dictionary) -> bool: return ev["type"] == "block").size()
	_check(blocks == 2 and o.hp == Cfg.OV_HP and sim.bolts.is_empty(), "both shots blocked (%d), hp %d" % [blocks, o.hp])
	_check(o.guard_cd <= Cfg.GUARD_TIME + Cfg.GUARD_RECHARGE_BLOCK, "a block shortens the recharge")
	o.in_action = false
	o.in_shield = false
	_steps(sim, int(Cfg.GUARD_TIME * 60.0))
	_check(o.guard_t <= 0.0 and o.guard_cd > 0.0, "it drops, and recharges")
	o.in_shield = true
	sim.step()
	_check(o.guard_t <= 0.0, "it can't be raised while recharging")
	_bolt_at(sim, o, 60.0, E.Kind.GREY)
	_steps(sim, 15)
	_check(o.hp == Cfg.OV_HP - 1, "a shot lands once it's down")
	o.in_shield = false
	_steps(sim, int(Cfg.GUARD_RECHARGE_BLOCK * 60.0))
	o.in_shield = true
	sim.step()
	_check(o.guard_t > 0.0, "ready again soon after a block")

	# Raised for nothing, it takes the long recharge.
	o.in_shield = false
	_steps(sim, int((Cfg.GUARD_TIME + Cfg.GUARD_RECHARGE_BLOCK) * 60.0) + 5)
	_check(o.guard_cd > 0.0, "a miss recharges slower")
	_steps(sim, int((Cfg.GUARD_RECHARGE - Cfg.GUARD_RECHARGE_BLOCK) * 60.0))
	_check(o.guard_cd <= 0.0, "but it does come back")

	var g := sim.unit_at(0, 1)
	g.shield_t = 0.0
	g.in_shield = true
	sim.step()
	_check(g.guard_t <= 0.0, "greys have no shield to raise")


func _test_bot_guard() -> void:
	var blocked := []
	for skill: int in [Bot.Skill.EASY, Bot.Skill.HARD]:
		var sim := Sim.new(5, 1, skill)
		_sims.append(sim)
		var o := sim.overlord(0)
		var n := 0
		for i in 60:
			sim.bolts.clear()
			o.pos = Vector2(400.0, 300.0)
			o.vel = Vector2.ZERO
			o.shield_t = 0.0
			o.guard_t = 0.0
			o.guard_cd = 0.0
			o.prev_shield = false
			o.hp = Cfg.OV_HP
			_bolt_at(sim, o, 110.0, E.Kind.GREY)
			for t in 20:
				sim.bots[o.id].think()
				o.in_move = Vector2.ZERO
				sim.step()
				n += sim.events.filter(func(ev: Dictionary) -> bool: return ev["type"] == "block" and ev["id"] == o.id).size()
		blocked.append(n)
	_check(blocked[0] < 20 and blocked[1] > 25 and blocked[1] < 60, "blocked of 60: Easy %d, Hard %d" % blocked)


func _test_military_win() -> void:
	var sim := _sim(1, 1)
	sim.cows.clear()
	var target := sim.overlord(0)
	var shooter := sim.unit_at(1, 1)
	shooter.warrior = true
	var downs := 0
	var ticks := 0
	while sim.winner < 0 and ticks < 60 * 60:
		var was_alive := target.alive
		shooter.pos = target.pos + Vector2(80.0, 0.0)
		shooter.vel = Vector2.ZERO
		shooter.in_aim = Vector2.LEFT
		shooter.in_action = true
		sim.step()
		if was_alive and not target.alive:
			downs += 1
			_check(sim.wrecks.size() == 1, "a downed saucer leaves a wreck")
		elif target.alive and target.shield_t <= 0.0 and not was_alive:
			pass
		if target.alive and downs > 0 and downs < 3:
			_check(sim.wrecks.is_empty(), "wreck clears when she respawns")
		ticks += 1
	_check(downs == 3, "three downs, got %d" % downs)
	_check(sim.winner == 1 and sim.win_reason == Sim.Win.MILITARY, "team 1 should win militarily")


func _test_pick_up() -> void:
	var sim := _sim(1, 1)
	sim.cows.clear()
	var g := sim.unit_at(0, 1)
	g.pos = Vector2(400.0, Cfg.GROUND_Y - g.half.y)
	g.in_action = true
	_steps(sim, 2)
	var c: E.Cow = sim._spawn_cow()
	c.pos = Vector2(400.0, Cfg.GROUND_Y - c.half.y)
	_steps(sim, 5)
	_check(g.carrying == null, "holding use from before doesn't pick up a cow")
	g.in_action = false
	_steps(sim, 5)
	_check(g.carrying == null, "nor does touching one")
	g.in_action = true
	_steps(sim, 5)
	_check(g.carrying == c and c.holder == g, "pressing use does, and holding on keeps it")
	g.in_action = false
	sim.step()
	g.in_action = true
	_steps(sim, 5)
	_check(g.carrying == null and c.state == E.CowState.LOOSE, "pressing again puts it down, and that press doesn't take it back")


func _test_station() -> void:
	var sim := _sim(1, 1)
	sim.cows.clear()
	var g := sim.unit_at(0, 1)
	g.pos = Vector2(sim.map.stations[0].x, MapData.T4 - g.half.y)
	_give_cow(sim, g)
	_check(g.carrying != null, "grey should be carrying")
	_steps(sim, 75)
	_check(g.warrior, "grey should come out a warrior")
	_check(g.carrying == null and sim.cows.is_empty(), "the cow is spent")
	var c: E.Cow = sim._spawn_cow()
	c.pos = g.pos
	_press_use(sim, g)
	_check(g.carrying == null, "warriors can't carry cows")


func _test_station_locked() -> void:
	var sim := _sim(1, 1)
	sim.cows.clear()
	sim.station_owner[0] = 1
	var g := sim.unit_at(0, 1)
	g.pos = Vector2(sim.map.stations[0].x, MapData.T4 - g.half.y)
	_give_cow(sim, g)
	_steps(sim, 60)
	_check(not g.warrior, "enemy-owned station should not work")
	# The Overlord claims it by touch, and then it does.
	var o := sim.overlord(0)
	o.pos = sim.map.stations[0]
	_steps(sim, 75)
	_check(sim.station_owner[0] == 0, "overlord should claim the station")
	_check(g.warrior, "claimed station should work")


func _test_station_recharge() -> void:
	var sim := _sim(1, 2)
	sim.cows.clear()
	var at := Vector2(sim.map.stations[0].x, MapData.T4 - Cfg.GREY_HALF.y)
	var a := sim.unit_at(0, 1)
	a.pos = at
	_give_cow(sim, a)
	_steps(sim, 75)
	_check(a.warrior and sim.station_cd[0] > 0.0, "making a warrior uses the station up")
	a.pos = sim.spawn_point(a)
	var b := sim.unit_at(0, 2)
	b.pos = at
	_give_cow(sim, b)
	_steps(sim, 75)
	_check(not b.warrior and b.carrying != null, "a used station leaves the next grey its cow")
	# Claiming it doesn't recharge it, and nor can the Overlord probe a cow there.
	var o := sim.overlord(0)
	o.pos = sim.map.stations[0] - Vector2(0, Cfg.BEAM_HANG)
	var c: E.Cow = sim._spawn_cow()
	c.state = E.CowState.BEAMED
	c.pos = sim.map.stations[0]
	c.holder = o
	o.beam_target = c
	o.in_beam = true
	_steps(sim, 10)
	_check(c.probed_by < 0, "a used station doesn't probe")
	o.in_beam = false
	sim.step()
	o.pos = sim.spawn_point(o)
	sim._remove_cow(c)
	_steps(sim, int(Cfg.STATION_RECHARGE / Cfg.TICK))
	_check(b.warrior, "once recharged, it takes the cow of a grey waiting in it")


func _test_upgrade() -> void:
	var sim := _sim(1, 1)
	sim.cows.clear()
	var g := sim.unit_at(0, 1)
	var x: float = sim.map.stations[0].x
	g.pos = Vector2(x - 15.0, MapData.T4 - g.half.y)
	_give_cow(sim, g)
	_steps(sim, 20)
	_check(g.upgrade_t > 0.0 and not g.warrior and g.carrying == null, "the station takes the cow and starts")
	g.in_move = Vector2(1, 0)
	g.in_jump = true
	_steps(sim, 20)
	_check(absf(g.pos.x - x) < 1.0 and g.grounded, "it holds the grey in the middle meanwhile")
	var copy := _sim(9, 1)
	copy.load_state(sim.save_state())
	_steps(sim, 40)
	_steps(copy, 40)
	_check(g.warrior and copy.unit_at(0, 1).warrior, "then lets go of a warrior, after a snapshot too")
	_check(is_equal_approx(copy.station_cd[0], sim.station_cd[0]), "a snapshot keeps the recharge")

	var sim2 := _sim(2, 1)
	sim2.cows.clear()
	var v := sim2.unit_at(0, 1)
	v.pos = Vector2(x, MapData.T4 - v.half.y)
	_give_cow(sim2, v)
	_steps(sim2, 20)
	sim2.hit(v, "warrior")
	_steps(sim2, 240)
	_check(v.alive and not v.warrior and v.upgrade_t == 0.0, "a grey shot mid-upgrade comes back a plain grey")


func _test_wormhole() -> void:
	var sim := _sim(1, 1)
	sim.cows.clear()
	var g := sim.unit_at(0, 1)
	g.pos = Vector2(sim.map.wormholes[0].x, MapData.T1 - g.half.y)
	_give_cow(sim, g)
	_steps(sim, 45)
	_check(g.speedy and g.carrying == null, "grey should get the speed boost and spend the cow")
	sim.kill(g)
	_steps(sim, 240)
	_check(g.alive and not g.speedy, "a grey that goes down loses its speed boost")


func _fly_to(sim: Sim, o: E.Unit, dest: Vector2, max_ticks: int) -> void:
	for i in max_ticks:
		var d := dest - o.pos
		if d.length() < 4.0:
			break
		o.in_move = d.limit_length(40.0) / 40.0
		sim.step()
	o.in_move = Vector2.ZERO


func _test_beam_deposit() -> void:
	var sim := _sim(1, 1)
	sim.cows.clear()
	var o := sim.overlord(0)
	var c: E.Cow = sim._spawn_cow()
	c.pos = Vector2(640, Cfg.GROUND_Y - c.half.y)
	o.pos = c.pos + Vector2(0, -100)
	o.in_beam = true
	_steps(sim, 30)
	_check(o.beam_target == c and c.state == E.CowState.BEAMED, "overlord should lift the cow")
	_fly_to(sim, o, sim.map.silo_zone[0].get_center() - Vector2(0, Cfg.BEAM_HANG), 900)
	_steps(sim, 10)
	_check(sim.silo[0] == 1, "beamed cow should be banked, silo has %d" % sim.silo[0])
	_check(o.beam_target == null, "beam lets go after the deposit")


## How far a saucer gets a cow in two seconds, with the beam on for `on` ticks
## then off for `off`, over and over.
func _haul_dist(on: int, off: int) -> float:
	var sim := _sim(1, 1)
	sim.cows.clear()
	for i in sim.station_cd.size():
		sim.station_cd[i] = 99.0 # nothing gets probed on the way
	var o := sim.overlord(0)
	var c: E.Cow = sim._spawn_cow()
	o.pos = Vector2(250, 90)
	c.pos = o.pos + Vector2(0, Cfg.BEAM_HANG)
	o.in_move = Vector2.RIGHT
	for i in 120:
		o.in_beam = i % (on + off) < on
		sim.step()
	return c.pos.x - 250.0


func _test_haul_speed() -> void:
	var held := _haul_dist(1, 0)
	_check(held > Cfg.OV_SPEED * 2.0 * 0.85, "a saucer hauls a cow at full speed, went %d" % held)
	for on in range(1, 9):
		for off in range(1, 9):
			var tapped := _haul_dist(on, off)
			_check(tapped <= held + 1.0, "tapping the beam (%d on, %d off) shouldn't beat holding it: %d against %d" % [on, off, tapped, held])


func _test_probed_cow() -> void:
	var sim := _sim(1, 1)
	sim.cows.clear()
	var o := sim.overlord(0)
	var c: E.Cow = sim._spawn_cow()
	c.pos = Vector2(640, Cfg.GROUND_Y - c.half.y)
	o.pos = c.pos + Vector2(0, -100)
	o.in_beam = true
	_steps(sim, 30)
	_fly_to(sim, o, sim.map.stations[0] - Vector2(0, Cfg.BEAM_HANG), 900)
	_steps(sim, 10)
	_check(c.probed_by == 0, "cow beamed through a station should be probed")
	_check(sim.station_cd[0] > 0.0, "probing uses the station up")
	_check(o.beam_target == null and c.state == E.CowState.LOOSE, "the beam drops it, and can't lift it again")
	o.in_beam = false
	_steps(sim, 60)
	_check(c.grounded and absf(c.pos.y + c.half.y - MapData.T4) < 1.0, "it lands on the station's plank")
	o.pos = sim.spawn_point(o)
	# A Grey can carry it, and a station won't take it for a warrior.
	var g := sim.unit_at(0, 1)
	g.pos = Vector2(sim.map.stations[1].x, MapData.T4 - g.half.y)
	c.pos = g.pos
	_press_use(sim, g)
	_check(g.carrying == c, "a grey picks it up")
	_steps(sim, 60)
	_check(g.carrying == c and not g.warrior, "a station leaves a probed cow alone")
	g.pos = sim.map.silo_point[0]
	_steps(sim, 3)
	_check(sim.silo[0] == Cfg.PROBED_VALUE, "probed cow should bank for 2, silo has %d" % sim.silo[0])


func _test_stolen_cow() -> void:
	var sim := _sim(1, 1)
	sim.cows.clear()
	var thief := sim.unit_at(1, 1)
	thief.pos = Vector2(sim.map.stations[0].x, MapData.T4 - thief.half.y)
	var c := _give_cow(sim, thief)
	c.probed_by = 0
	var copy := _sim(9, 1)
	copy.load_state(sim.save_state())
	_check(copy.cows[0].probed_by == 0, "a snapshot keeps who probed it")
	thief.pos = sim.map.silo_point[1]
	_steps(sim, 3)
	_check(sim.silo == [0, Cfg.STOLEN_VALUE], "a stolen probed cow should bank for 3, silos have %s" % [sim.silo])


func _test_heist() -> void:
	var sim := _sim(1, 1)
	sim.cows.clear()
	var o := sim.overlord(0)
	var thief := sim.unit_at(1, 1)
	var c: E.Cow = sim._spawn_cow()
	c.pos = Vector2(640, Cfg.GROUND_Y - c.half.y)
	o.pos = Vector2(640, Cfg.GROUND_Y - 60.0)
	o.in_beam = true
	sim.step()
	_check(c.state == E.CowState.BEAMED, "cow should be in the beam")
	thief.pos = Vector2(640, Cfg.GROUND_Y - thief.half.y)
	_steps(sim, 3)
	_check(o.beam_target == c, "touching it isn't enough to steal it")
	_press_use(sim, thief)
	_check(thief.carrying == c, "enemy grey should grab the cow mid-beam")
	_check(o.beam_target == null, "overlord loses the cow")


func _test_beam_teammate() -> void:
	var sim := _sim(1, 1)
	sim.cows.clear()
	var o := sim.overlord(0)
	var g := sim.unit_at(0, 1)
	g.pos = Vector2(400, Cfg.GROUND_Y - g.half.y)
	o.pos = g.pos + Vector2(0, -120)
	o.in_beam = true
	_steps(sim, 30)
	_check(g.held_by == o, "overlord should lift a teammate")
	_fly_to(sim, o, Vector2(640, MapData.T4 - 80.0), 900)
	o.in_beam = false
	_steps(sim, 60)
	_check(g.held_by == null and g.grounded, "dropped teammate lands")
	_check(g.on_plat == sim.map.plat_under(Vector2(640, MapData.T4 - 10.0)), "and lands on the centre probe deck")


func _test_bot_runs_cow() -> void:
	var sim := _sim(3, 1)
	var g := sim.unit_at(0, 1)
	var bot: Bot = sim.bots[g.id]
	bot.plan = "econ"
	bot.plan_t = 999.0
	var ticks := 0
	while sim.silo[0] == 0 and ticks < 60 * 30:
		bot.think()
		sim.step()
		ticks += 1
	_check(sim.silo[0] >= 1, "bot should carry a cow up to the silo within 30 s")


func _test_bot_spares_shield() -> void:
	var sim := _sim(1, 1)
	var w := sim.unit_at(0, 1)
	w.warrior = true
	var bot: Bot = sim.bots[w.id]
	var victim := sim.unit_at(1, 1)
	sim.hit(victim, "warrior")
	_steps(sim, int(Cfg.GREY_RESPAWN * 60.0) + 2)
	_check(victim.alive and victim.shield_t > 0.0, "victim respawns shielded")
	# Stand the warrior right beside the enemy spawn; the enemy saucer is far off.
	w.pos = victim.pos + Vector2(-120.0, 0.0)
	bot.think()
	_check(not w.in_action, "a warrior bot holds fire at a shielded grey")
	victim.shield_t = 0.0
	bot.think()
	_check(not w.in_action, "nor at an unarmed grey still by its spawn")
	_give_cow(sim, victim)
	bot.think()
	_check(w.in_action, "but a grey bringing a cow home is fair game")
	victim.carrying = null
	victim.pos.x -= Bot.SPAWN_GRACE + 20.0
	w.pos = victim.pos + Vector2(120.0, 0.0)
	bot.think()
	_check(w.in_action, "and so is one out in the field")


func _test_bot_soak() -> void:
	var finished := 0
	var total := 0
	var reasons := {}
	for greys in [1, 3]:
		for s in 6:
			total += 1
			var sim := Sim.new(100 + s, greys)
			var frame := InputFrame.all_bots(sim.units.size())
			var ticks := 0
			while sim.winner < 0 and ticks < 60 * 60 * 8:
				sim.step_frame(frame)
				ticks += 1
				if ticks % 600 == 0:
					_sanity(sim)
			if sim.winner >= 0:
				finished += 1
				var r: String = Sim.WIN_NAMES[sim.win_reason]
				reasons[r] = reasons.get(r, 0) + 1
			print("      %dv%d seed %d: %s after %d s  (silo %s, lives %d/%d, bull x %d)" % [
				greys + 1, greys + 1, 100 + s,
				("%s win for team %d" % [Sim.WIN_NAMES[sim.win_reason], sim.winner]) if sim.winner >= 0 else "no result",
				int(sim.time), sim.silo, sim.overlord(0).lives, sim.overlord(1).lives,
				int(sim.bull.pos.x)])
			sim.dispose()
	print("      %d/%d finished inside 8 minutes; wins by type: %s" % [finished, total, reasons])
	_check(finished >= total / 2, "at least half of bot matches should finish inside 8 minutes")


func _sanity(sim: Sim) -> void:
	for u: E.Unit in sim.units:
		_check(u.pos.x >= 0.0 and u.pos.x <= Cfg.W and u.pos.y >= 0.0 and u.pos.y <= Cfg.GROUND_Y + 1.0, "unit %d out of bounds at %s" % [u.id, u.pos])
		if u.carrying != null:
			_check(u.carrying.holder == u and sim.cows.has(u.carrying), "carry link broken on unit %d" % u.id)
	for c: E.Cow in sim.cows:
		_check(c.pos.y <= Cfg.GROUND_Y + 1.0, "cow below the ground at %s" % c.pos)
		_check((c.state == E.CowState.LOOSE) == (c.holder == null), "cow state and holder disagree")
	_check(sim.cows.size() <= Cfg.COW_MAX_TOTAL, "too many cows: %d" % sim.cows.size())


# --- Netcode readiness ---------------------------------------------------

## Frames for a mixed match: units in `humans` get scripted inputs that
## change every few ticks, everyone else is left to the bots.
func _frames(units: int, humans: Array, n: int, p_seed: int) -> Array[PackedByteArray]:
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed
	var out: Array[PackedByteArray] = []
	var held := {}
	for t in n:
		var f := InputFrame.all_bots(units)
		for i: int in humans:
			if t % 12 == 0 or not held.has(i):
				held[i] = {
					"move": Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)),
					"aim": Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) if rng.randf() < 0.3 else Vector2.ZERO,
					"jump": rng.randf() < 0.3, "action": rng.randf() < 0.4, "beam": rng.randf() < 0.3, "shield": rng.randf() < 0.3,
				}
			InputFrame.put(f, i, held[i])
		out.append(f)
	return out


func _test_fmath() -> void:
	var worst := 0.0
	var x := -60.0
	while x < 60.0:
		worst = maxf(worst, absf(FMath.sin_d(x) - sin(x)))
		worst = maxf(worst, absf(FMath.cos_d(x) - cos(x)))
		x += 0.0137
	_check(worst < 1e-6, "sin_d/cos_d off by %s" % worst)
	var v := FMath.rotated(Vector2(3.0, -2.0), 0.7)
	_check(v.distance_to(Vector2(3.0, -2.0).rotated(0.7)) < 1e-5, "rotated() disagrees: %s" % v)


func _test_input_frame() -> void:
	var f := InputFrame.all_bots(4)
	_check(f.size() == 4 * InputFrame.UNIT_BYTES, "frame size")
	InputFrame.put(f, 2, {"move": Vector2(-1.0, 1.0), "aim": Vector2(0.5, -0.25), "jump": true, "beam": true, "shield": true})
	_check(InputFrame.is_bot(f, 1) and InputFrame.is_bot(f, 3), "untouched units stay bots")
	_check(not InputFrame.is_bot(f, 2), "a put unit is human")
	var u := E.Unit.new()
	InputFrame.apply(f, 2, u)
	_check(u.in_move == Vector2(-1.0, 1.0), "full deflection survives exactly: %s" % u.in_move)
	_check(absf(u.in_aim.x - 0.5) < 0.005 and absf(u.in_aim.y + 0.25) < 0.005, "aim within a step: %s" % u.in_aim)
	_check(u.in_jump and u.in_beam and u.in_shield and not u.in_action, "buttons")
	# Packing an already-quantised value gives the same bytes back.
	var g := InputFrame.all_bots(4)
	InputFrame.put(g, 2, {"move": u.in_move, "aim": u.in_aim, "jump": true, "beam": true, "shield": true})
	_check(g == f, "re-packing is stable")


func _test_lockstep() -> void:
	for greys in [1, 3]:
		var a := _sim(77, greys)
		var b := _sim(77, greys)
		var frames := _frames(a.units.size(), [0, a.units.size() - 1], 3000, 5)
		var first_bad := -1
		for t in frames.size():
			a.step_frame(frames[t])
			b.step_frame(frames[t])
			if first_bad < 0 and a.checksum() != b.checksum():
				first_bad = t
		_check(first_bad < 0, "%dv%d: sims split at tick %d" % [greys + 1, greys + 1, first_bad])
		_check(a.save_state() == b.save_state(), "%dv%d: final states differ" % [greys + 1, greys + 1])
		var c := _sim(78, greys)
		for t in 600:
			c.step_frame(frames[t])
		var a600 := _sim(77, greys)
		for t in 600:
			a600.step_frame(frames[t])
		_check(c.checksum() != a600.checksum(), "checksum should tell different seeds apart")


func _test_snapshot() -> void:
	var a := _sim(9, 3)
	var frames := _frames(a.units.size(), [1, 4], 3000, 11)
	for t in 1500:
		a.step_frame(frames[t])
	var snap := a.save_state()
	var b := _sim(9, 3)
	b.load_state(snap)
	_check(b.save_state() == snap, "a loaded state should save back byte for byte")
	_check(b.tick == a.tick and b.cows.size() == a.cows.size(), "tick and cows restored")
	var first_bad := -1
	for t in range(1500, 3000):
		a.step_frame(frames[t])
		b.step_frame(frames[t])
		if first_bad < 0 and a.checksum() != b.checksum():
			first_bad = t
	_check(first_bad < 0, "restored sim split from the original at tick %d" % first_bad)
	# Loading over a live sim keeps the objects that survive.
	var keep: Array = a.cows.duplicate()
	var snap2 := a.save_state()
	for t in 120:
		a.step_frame(InputFrame.all_bots(a.units.size()))
	# A cow banked in those ticks is gone, so the rewind has to make it anew.
	keep = keep.filter(func(c) -> bool: return a.cows.has(c))
	a.load_state(snap2)
	var same := 0
	for c in a.cows:
		if keep.has(c):
			same += 1
	_check(same == keep.size(), "cows should be the same objects after a rewind (%d of %d)" % [same, keep.size()])


func _test_rollback() -> void:
	# `truth` sees every frame on time. `peer` only learns each frame DELAY
	# ticks late: until then it guesses by repeating the last real frame, and
	# when a real frame arrives it rewinds to its last confirmed tick and
	# replays. This is the loop rollback netcode runs.
	const DELAY := 7
	var truth := _sim(22, 3)
	var peer := _sim(22, 3)
	var n := truth.units.size()
	var frames := _frames(n, [0, 3, 5], 1800, 3)
	var truth_sums: Array[int] = []
	for f in frames:
		truth.step_frame(f)
		truth_sums.append(truth.checksum())
	_check(truth.winner < 0, "the match should outlast the test, but ended at tick %d: pick another seed" % truth.tick)

	var confirmed := peer.save_state()
	var bad := -1
	var t0 := Time.get_ticks_usec()
	for t in range(DELAY, frames.size()):
		# Frame t - DELAY has just arrived.
		var known := t - DELAY + 1
		peer.load_state(confirmed)
		peer.step_frame(frames[known - 1])
		if bad < 0 and peer.checksum() != truth_sums[known - 1]:
			bad = known - 1
		confirmed = peer.save_state()
		for k in range(known, t + 1):
			peer.step_frame(frames[known - 1]) # guess
	var us := float(Time.get_ticks_usec() - t0) / (frames.size() - DELAY)
	_check(bad < 0, "confirmed state split from the truth at tick %d" % bad)
	_check(peer.tick == frames.size(), "peer should be predicting at the head (tick %d)" % peer.tick)
	print("      4v4, rewind + %d ticks of replay every tick: %.0f us per tick" % [DELAY, us])


## Out of 400 fresh choices, how many times a bot goes for `what`.
func _choices(bot: Bot, persona: int, what: String) -> int:
	bot.persona = persona
	bot.rng.seed = 5
	var n := 0
	for i in 400:
		if bot.u.kind == E.Kind.OVERLORD:
			bot._pick_task()
			n += int(bot.task == what and (what != "hunt" or bot.task_unit.kind == E.Kind.OVERLORD))
		else:
			bot._choose_plan()
			n += int(bot.plan == what)
	return n


func _test_personas() -> void:
	var seen := {}
	for s in 60:
		var a := _sim(s, 3)
		var who: Array = a.bots.map(func(b: Bot) -> int: return b.persona)
		_check(who == _sim(s, 3).bots.map(func(b: Bot) -> int: return b.persona), "a seed always casts the same bots")
		for team in 2:
			var i := team * 4
			seen["saucer %d" % who[i]] = true
			for k in range(1, 4):
				seen["grey %d" % who[i + k]] = true
				_check(who.slice(i + 1, i + 4).count(who[i + k]) == 1, "no two Greys on a team are alike")
	_check(seen.size() == Bot.SAUCERS.size() + Bot.GREYS.size(), "everyone turns up sooner or later")
	var from := _sim(3, 3)
	var to := _sim(4, 3)
	to.load_state(from.save_state())
	_check(to.bots.map(func(b: Bot) -> int: return b.persona) == from.bots.map(func(b: Bot) -> int: return b.persona), "a snapshot keeps who the bots are")
	# Each leans its own way, but still does the other jobs.
	var sim := _sim(1, 1)
	var saucer: Bot = sim.bots[0]
	var grey: Bot = sim.bots[1]
	for i in Bot.GREYS.size():
		for plan in ["econ", "bull", "warrior", "speed"]:
			_check(_choices(grey, i, plan) >= 10, "a %s should sometimes go for %s" % [Bot.GREYS[i]["name"], plan])
	for i in Bot.SAUCERS.size():
		for task in ["haul", "claim", "hunt"]:
			_check(_choices(saucer, i, task) >= 1, "a %s should sometimes %s" % [Bot.SAUCERS[i]["name"], task])
	for lean: Array in [[grey, "Farmhand", "econ"], [grey, "Herder", "bull"], [grey, "Gunner", "warrior"], [saucer, "Ace", "hunt"], [saucer, "Rancher", "haul"]]:
		var list: Array = Bot.SAUCERS if lean[0] == saucer else Bot.GREYS
		for i in list.size():
			if list[i]["name"] == lean[1]:
				_check(_choices(lean[0], i, lean[2]) > _choices(lean[0], 0, lean[2]) * 1.1, "a %s should lean towards %s" % [lean[1], lean[2]])
	# The bull slipping away matters to all of them.
	for i in Bot.GREYS.size():
		sim.bull.pos = sim.map.bull_start
		var calm := _choices(grey, i, "bull")
		sim.bull.pos.x += 200.0 # towards the other team's crop circle
		_check(_choices(grey, i, "bull") > calm * 1.3, "a %s should help push the bull back" % Bot.GREYS[i]["name"])


func _test_bot_skill() -> void:
	var hi := Sim.new(1, 1, 7)
	var lo := Sim.new(1, 1, -3)
	_sims.append_array([hi, lo])
	_check(hi.skill == Bot.Skill.HARD and lo.skill == Bot.Skill.EASY, "an out-of-range skill is clamped")
	_check(_sim(1, 1).skill == Bot.Skill.NORMAL, "bots play on Normal unless told otherwise")
	var sums := []
	for skill: int in [Bot.Skill.EASY, Bot.Skill.HARD]:
		var a := Sim.new(21, 3, skill)
		var b := Sim.new(21, 3, skill)
		_sims.append_array([a, b])
		_check(a.bots.all(func(bot: Bot) -> bool: return bot.skill == skill), "every bot takes the sim's skill")
		var f := InputFrame.all_bots(a.units.size())
		for t in 900:
			a.step_frame(f)
		sums.append(a.checksum())
		b.load_state(a.save_state())
		for t in 600:
			a.step_frame(f)
			b.step_frame(f)
		_check(a.checksum() == b.checksum(), "%s bots carry on the same after a snapshot" % Bot.SKILL_NAMES[skill])
	_check(sums[0] != sums[1], "Easy and Hard bots play differently")


## Shots one bot warrior fires in 20 s at a grey that never goes down.
func _warrior_shots(skill: int) -> int:
	var sim := Sim.new(7, 1, skill)
	_sims.append(sim)
	sim.cows.clear()
	var w := sim.unit_at(0, 1)
	w.warrior = true
	var target := sim.unit_at(1, 1)
	var bot: Bot = sim.bots[w.id]
	var shots := 0
	for i in 60 * 20:
		target.alive = true
		target.shield_t = 0.0
		target.pos = Vector2(640, Cfg.GROUND_Y - Cfg.GREY_HALF.y)
		w.pos = target.pos + Vector2(-100.0, 0.0)
		w.vel = Vector2.ZERO
		bot.think()
		var cd := w.fire_cd
		sim.step()
		if w.fire_cd > cd:
			shots += 1
	return shots


func _test_easy_fire_rate() -> void:
	var easy := _warrior_shots(Bot.Skill.EASY)
	var normal := _warrior_shots(Bot.Skill.NORMAL)
	_check(normal >= 40, "a Normal warrior fires about as fast as its gun cools (%d shots)" % normal)
	_check(easy < normal * 0.8, "an Easy warrior pauses between shots (%d vs %d)" % [easy, normal])
