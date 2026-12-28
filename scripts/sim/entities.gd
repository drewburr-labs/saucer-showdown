extends RefCounted
## Plain data for everything the simulation moves around.

enum Kind { OVERLORD, GREY }
enum CowState { LOOSE, CARRIED, BEAMED }


class Unit extends RefCounted:
	var id := 0 # also its index in Sim.units
	var team := 0
	var kind := 1 # Kind
	var slot := 0 # index among the team's greys
	var pos := Vector2.ZERO # centre of the hitbox
	var vel := Vector2.ZERO
	var half := Vector2.ZERO
	var facing := 1.0
	var alive := true
	var respawn_t := 0.0
	var shield_t := 0.0
	var fire_cd := 0.0
	var grounded := false
	var on_plat := -1 # index into MapData.platforms, -1 in the air or on a wreck

	# Overlord
	var lives := 3
	var hp := 3 # hits left before this life is lost
	var beam_target = null # Cow or Unit being lifted
	var guard_t := 0.0 # time left on the shield it raised (shield_t is the one from respawning)
	var guard_cd := 0.0 # time until it can raise it again

	# Grey
	var warrior := false
	var speedy := false
	var hover_fuel := 0.0
	var carrying = null # Cow
	var held_by = null # Overlord beaming this grey
	var drop_t := 0.0
	var drop_held := false # jump is still down from dropping through a platform
	var jump_buf := 0.0 # time left on a jump pressed in the air
	var coyote_t := 0.0 # time left to jump after leaving the ground
	var gate_t := 0.0
	var upgrade_t := 0.0 # time left on a Probe Station turning it into a warrior
	var upgrade_at := -1 # that station's index in MapData.stations

	# Inputs. A human or a bot writes these before every Sim.step().
	var in_move := Vector2.ZERO
	var in_aim := Vector2.ZERO # optional; falls back to in_move, then facing
	var in_jump := false
	var in_action := false # fire (Overlord, warrior) or use (worker)
	var in_beam := false
	var in_shield := false # Overlord: raise the shield
	var prev_jump := false
	var prev_action := false
	var prev_shield := false

	## Whether a warrior's jets are firing, or would be once a jump slows down.
	## The press that dropped it through a platform doesn't count, or the jets
	## would lift it straight back up.
	func hovering() -> bool:
		return warrior and not grounded and in_jump and not drop_held and hover_fuel > 0.0


class Cow extends RefCounted:
	var id := 0 # unique across units, cows, bolts and wrecks
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var half := Vector2.ZERO
	var state := 0 # CowState
	var holder = null # Unit carrying or beaming it
	var probed_by := -1 # the team whose Overlord probed it; only Greys can carry it from then on
	var grounded := false
	var on_plat := -1
	var wander_t := 0.0


class Bolt extends RefCounted:
	var id := 0 # unique across units, cows, bolts and wrecks
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var team := 0
	var from_kind := 0 # Kind of the shooter
	var life := 0.0


class Wreck extends RefCounted:
	var id := 0 # unique across units, cows, bolts and wrecks
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var half := Vector2.ZERO
	var grounded := false
	var on_plat := -1
	var owner = null # the downed Overlord


class Bull extends RefCounted:
	enum { CALM, WINDUP, CHARGE, REST }
	var pos := Vector2.ZERO
	var vel := 0.0 # along the ground
	var facing := 1.0
	var temper := 0.0 # 0 calm .. 1 charges
	var mode := 0
	var mode_t := 0.0
	var charge_dir := 0.0 # while it's calm: where the last shot to hit it came from
	var charge_left := 0.0 # px of the charge still to run
	var near := 0 # Greys spooking it this tick
	var push := 0 # those on its left minus those on its right
