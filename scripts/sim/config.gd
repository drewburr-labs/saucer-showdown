extends RefCounted
## Tuning constants for the prototype. Units are pixels and seconds.

const TICK := 1.0 / 60.0
const W := 1280.0
const H := 720.0
const GROUND_Y := 660.0
const CEIL_Y := 70.0

const TEAM_NAMES := ["Zeta Fleet", "Kepler Collective"]
const TEAM_COLORS := [Color("a66bff"), Color("5fd35f")]

# Win conditions
const OVERLORD_LIVES := 3
const SILO_GOAL := 12

const GRAVITY := 1800.0
const MAX_FALL := 900.0

# Greys
const GREY_HALF := Vector2(11, 15)
const GREY_RUN := 190.0
const GREY_ACCEL := 2400.0
const GREY_JUMP := 640.0 # apex ~114 px; platform tiers are 95 px apart
const JUMP_BUFFER := 0.12 # a jump pressed this long before landing still happens
const COYOTE_TIME := 0.1 # and one pressed this long after running off an edge
const SPEED_BOOST := 1.35
const CARRY_SLOW := 0.85
const PROBED_SLOW := 0.65
const GREY_RESPAWN := 3.0
const HOVER_TIME := 0.7 # a full tank; landing refills it at once
const HOVER_RISE := 120.0
const GATE_DWELL := 0.5 # in a wormhole

# Overlords
const OV_HALF := Vector2(24, 11)
const OV_SPEED := 300.0
const OV_ACCEL := 1500.0
const OV_RESPAWN := 5.0
const OV_HP := 3 # bolts it takes to down a saucer; heals on respawn
const BEAM_SLOW := 0.45
const BEAM_HALF_W := 34.0
const BEAM_RANGE := 190.0
const BEAM_HANG := 44.0
const BEAM_LIFT := 420.0
const WRECK_HALF := Vector2(26, 8)

# Combat
const SHIELD_TIME := 1.5
const OV_SHIELD_TIME := 2.5
# The saucer's own shield, raised with a button: brief, so it has to be timed.
const GUARD_TIME := 0.6 # how long it stays up; it stops every shot that reaches it
const GUARD_RADIUS := 38.0
const GUARD_RECHARGE := 6.0 # after it drops, if it stopped nothing
const GUARD_RECHARGE_BLOCK := 2.0 # and if it stopped a shot
const BOLT_SPEED := 480.0
const BOLT_RANGE := 280.0
const FIRE_CD := 0.45 # warrior ray gun
const OV_FIRE_CD := 0.7 # the saucer's blaster is slower, so duels can be dodged

# Cows
const COW_HALF := Vector2(15, 10)
const COW_SPAWN_EVERY := 8.0
const COW_START := 3
const COW_MAX_PASTURE := 5
const COW_MAX_TOTAL := 12
const COW_WANDER := 22.0
const PROBED_VALUE := 2 # in the silo of the team that probed it
const STOLEN_VALUE := 3 # and in the other team's

# Gates
const GATE_RADIUS := 22.0
# A Probe Station does one job, a warrior or a probed cow, then recharges.
const STATION_RECHARGE := 15.0
const STATION_DWELL := 0.12 # standing in one this long starts the upgrade
const UPGRADE_TIME := 0.9 # held there while it swaps the cow for a gun and armour

# Bull: Greys on foot spook it, and it walks away from whichever side has more of them.
const BULL_HALF := Vector2(26, 17)
const BULL_RANGE := 120.0 # how close a Grey has to be to spook it
const BULL_REACH_Y := 80.0 # and how near the ground its feet have to be
const BULL_SPEEDS := [0.0, 15.0, 22.0, 27.0] # by how many more Greys one side has (3 or more count as 3)
const BULL_ACCEL := 30.0 # it's slow to start and slow to stop
const BULL_TEMPER_UP := 0.1 # a second, for every Grey near it past the first
const BULL_TEMPER_DOWN := 0.25 # a second, with one Grey or none near
const BULL_TEMPER_SHOT := 0.3 # for every shot that hits it, whoever fired
const BULL_WINDUP := 0.7 # it paws the ground this long before it charges
const BULL_CHARGE_SPEED := 260.0
const BULL_CHARGE_DIST := 70.0
const BULL_REST := 1.0 # after a charge it stands and blows
# With one Grey a team (2v2) nobody can crowd it or spare long for it, so it
# walks this much faster and its temper rises this much faster.
const BULL_DUEL_SPEED := 2.0
const BULL_DUEL_TEMPER := 2.0
