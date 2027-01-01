extends SceneTree
## Synthesises every sound effect and music track in assets/sounds/. Nothing is
## recorded: each sound is a recipe of oscillators, noise, filters and echoes
## below, so to change one, edit its recipe and run this again.
##
##   godot --headless --path . --script tools/make_sounds.gd [-- name ...]
##
## With names, only those sounds are made. Effects are written as 16-bit mono
## WAV. Music and fanfares are stereo Ogg Vorbis, encoded with ffmpeg (which
## must be on PATH). Afterwards run `godot --headless --path . --import`.
## Every sound is normalised; scripts/audio/sound.gd sets how loud each plays.

const SR := 44100
const OUT := "res://assets/sounds/"
const TAIL := 3.0 # seconds of echo a music loop wraps back onto its start

enum W { SINE, TRI, SAW, SQUARE, NOISE }
enum F { LP, BP, HP }

const SOUNDS := [
	"shot_saucer", "shot_ray", "hit", "shield_up", "shield_block", "boom_big", "boom_small", "jump", "land",
	"moo1", "moo2", "pickup", "beam_loop", "deposit",
	"bull_snort", "bull_charge", "gate",
	"heist", "upgrade", "powerup", "speed", "probe", "claim", "respawn_saucer", "respawn_grey",
	"ui_move", "ui_click", "go", "win_map", "win_match", "music_menu", "music_battle",
	"music_hoedown", "music_showdown", "music_tractor",
]

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var want := OS.get_cmdline_user_args()
	for name: String in SOUNDS:
		if want.is_empty() or want.has(name):
			var t := Time.get_ticks_msec()
			_rng.seed = hash(name)
			call("_" + name)
			print("%-16s %5d ms" % [name, Time.get_ticks_msec() - t])
	quit()


# --- Effects ---------------------------------------------------------------

func _shot_saucer() -> void:
	var b := _buf(0.4)
	b = _tone(b, 0.0, 0.22, 1100.0, 170.0, W.SQUARE, 0.5, 0.002, 0.08, {"curve": 0.6, "pw": 0.35})
	b = _tone(b, 0.0, 0.22, 1650.0, 260.0, W.SAW, 0.25, 0.002, 0.06, {"curve": 0.6})
	b = _filt(b, F.LP, 6000.0, 1200.0, 0.9, 0.22)
	var n := _tone(_buf(0.4), 0.0, 0.05, 1.0, 1.0, W.NOISE, 0.4, 0.001, 0.015)
	b = _mix(b, _filt(n, F.HP, 2000.0))
	_wav("shot_saucer", _echo(b, 0.07, 0.3, 0.3))


func _shot_ray() -> void:
	var b := _buf(0.3)
	b = _tone(b, 0.0, 0.13, 2300.0, 520.0, W.TRI, 0.6, 0.001, 0.05, {"curve": 0.5})
	b = _tone(b, 0.0, 0.13, 1150.0, 260.0, W.SQUARE, 0.18, 0.001, 0.04, {"curve": 0.5, "pw": 0.25})
	b = _filt(b, F.LP, 7000.0)
	_wav("shot_ray", _echo(b, 0.05, 0.25, 0.25))


## A clang of inharmonic partials, a crack of noise and a low zap.
func _hit() -> void:
	var b := _buf(0.7)
	for p: Array in [[440.0, 0.5, 0.25], [1013.0, 0.35, 0.18], [1587.0, 0.3, 0.12], [2341.0, 0.2, 0.08], [3120.0, 0.15, 0.05]]:
		b = _tone(b, 0.0, 0.7, p[0], p[0], W.SINE, p[1], 0.001, p[2])
	var n := _tone(_buf(0.7), 0.0, 0.08, 1.0, 1.0, W.NOISE, 0.7, 0.001, 0.02)
	b = _mix(b, _filt(n, F.BP, 3000.0, -1.0, 0.8))
	var z := _tone(_buf(0.7), 0.0, 0.14, 600.0, 110.0, W.SQUARE, 0.3, 0.001, 0.05)
	b = _mix(b, _filt(z, F.LP, 2500.0))
	_wav("hit", b)


## A saucer raising its shield: a quick rising hum.
func _shield_up() -> void:
	var b := _tone(_buf(0.5), 0.0, 0.3, 260.0, 780.0, W.TRI, 0.5, 0.01, 0.0, {"curve": 0.5, "rel": 0.15})
	b = _tone(b, 0.0, 0.3, 390.0, 1170.0, W.SINE, 0.3, 0.01, 0.0, {"curve": 0.5, "rel": 0.15})
	_wav("shield_up", _echo(b, 0.05, 0.25, 0.25))


## A shot stopped by the shield: a bright glassy ping over a soft thud.
func _shield_block() -> void:
	var b := _buf(0.7)
	for p: Array in [[1320.0, 0.5, 0.22], [1980.0, 0.35, 0.16], [3530.0, 0.15, 0.08]]:
		b = _tone(b, 0.0, 0.7, p[0], p[0], W.SINE, p[1], 0.001, p[2])
	b = _tone(b, 0.0, 0.15, 320.0, 140.0, W.TRI, 0.5, 0.001, 0.06)
	_wav("shield_block", _echo(b, 0.07, 0.3, 0.3))


## A saucer going down: a noise blast closing into rumble, a falling thump and
## crackle.
func _boom_big() -> void:
	var b := _tone(_buf(2.0), 0.0, 2.0, 1.0, 1.0, W.NOISE, 1.0, 0.002, 0.45)
	b = _filt(b, F.LP, 4500.0, 140.0, 0.9, 1.3)
	b = _tone(b, 0.0, 0.9, 110.0, 30.0, W.SINE, 0.9, 0.002, 0.28, {"curve": 0.4})
	var c := _buf(2.0)
	for i in 45:
		var t := pow(_rng.randf(), 1.6) * 1.0
		c = _tone(c, t, 0.012, 1.0, 1.0, W.NOISE, _rng.randf_range(0.2, 0.6) * (1.0 - t), 0.0005, 0.004)
	b = _mix(b, _filt(c, F.BP, 2500.0, -1.0, 0.7))
	_wav("boom_big", _clip(b, 1.6))


## A grey zapped: a falling buzz and a pop.
func _boom_small() -> void:
	var b := _tone(_buf(0.6), 0.0, 0.26, 900.0, 90.0, W.SQUARE, 0.4, 0.001, 0.1, {"curve": 0.5})
	b = _filt(b, F.LP, 3000.0)
	var n := _tone(_buf(0.6), 0.0, 0.5, 1.0, 1.0, W.NOISE, 0.7, 0.001, 0.08)
	b = _mix(b, _filt(n, F.LP, 3000.0, 400.0, 0.7, 0.3))
	b = _tone(b, 0.02, 0.1, 420.0, 150.0, W.SINE, 0.5, 0.001, 0.04)
	_wav("boom_small", b)


func _jump() -> void:
	var b := _tone(_buf(0.2), 0.0, 0.15, 280.0, 640.0, W.SQUARE, 0.4, 0.002, 0.08, {"curve": 0.7, "pw": 0.25})
	_wav("jump", _filt(b, F.LP, 3500.0))


func _land() -> void:
	var b := _tone(_buf(0.15), 0.0, 0.15, 1.0, 1.0, W.NOISE, 0.6, 0.001, 0.03)
	b = _filt(b, F.LP, 600.0)
	b = _tone(b, 0.0, 0.1, 120.0, 60.0, W.SINE, 0.6, 0.001, 0.04)
	_wav("land", b)


func _moo1() -> void:
	_wav("moo1", _moo(1.3, 1.0, 1.0))


func _moo2() -> void:
	_wav("moo2", _moo(1.6, 0.85, 0.75))


## A moo: a growly, nasal voice that starts as a closed-mouth "mm", opens
## into a "waa" as it swells and rises, then sags and closes. `k` scales the
## pitch; `open` how wide the mouth gets.
func _moo(dur: float, k: float, open := 1.0) -> PackedFloat32Array:
	var pitch := [[0.0, 98.0 * k], [0.14, 142.0 * k], [0.5, 138.0 * k], [0.82, 116.0 * k], [1.0, 88.0 * k]]
	var o := {"pts": pitch, "vib": [5.0, 0.2], "vib_delay": 0.25, "rel": 0.15, "trem": [27.0, 0.3],
		"amp_pts": [[0.0, 0.0], [0.1, 0.35], [0.28, 1.0], [0.7, 0.85], [1.0, 0.0]]}
	var src := _tone(_buf(dur + 0.1), 0.0, dur, 1.0, 1.0, W.SAW, 0.7, 0.01, 0.0, o)
	# A quieter voice an octave down: the rough, chesty part of a moo.
	var sub := pitch.map(func(p: Array) -> Array: return [p[0], p[1] * 0.5])
	var o2 := o.duplicate()
	o2["pts"] = sub
	src = _tone(src, 0.0, dur, 1.0, 1.0, W.SAW, 0.18, 0.01, 0.0, o2)
	src = _filt(src, F.LP, 1600.0) # a voice, not a buzzer: the harmonics fall away
	var mouth := [[0.0, 300.0], [0.25, 300.0 + 380.0 * open], [0.7, 260.0 + 320.0 * open], [1.0, 320.0]]
	var f2 := [[0.0, 750.0], [0.25, 750.0 + 380.0 * open], [0.7, 700.0 + 300.0 * open], [1.0, 780.0]]
	var b := _filt(src.duplicate(), F.BP, 0.0, -1.0, 3.0, -1.0, mouth)
	b = _mix(b, _filt(src.duplicate(), F.BP, 0.0, -1.0, 4.0, -1.0, f2), 0.45)
	b = _mix(b, _filt(src, F.LP, 280.0), 0.6) # the "mm" through the nose
	b = _filt(_filt(b, F.LP, 2200.0), F.LP, 2200.0)
	var br := _tone(_buf(dur + 0.1), 0.0, dur, 1.0, 1.0, W.NOISE, 0.02, 0.2, 0.0, {"rel": 0.3})
	return _mix(b, _filt(br, F.BP, 900.0, -1.0, 1.0))


## The bull has had enough: a short, low bellow with a snort of breath over it.
func _bull_snort() -> void:
	var b := _moo(0.65, 0.55, 0.6)
	var n := _tone(_buf(0.75), 0.05, 0.4, 1.0, 1.0, W.NOISE, 0.5, 0.02, 0.12)
	b = _mix(b, _filt(n, F.BP, 520.0, -1.0, 1.2), 0.8)
	_wav("bull_snort", _clip(b, 1.5))


## The charge: hooves drumming faster and faster over a rush of dirt.
func _bull_charge() -> void:
	var b := _buf(0.6)
	var t := 0.0
	for i in 8:
		b = _tone(b, t, 0.09, 100.0, 42.0, W.SINE, 0.9, 0.001, 0.03, {"curve": 0.5})
		t += 0.075 - 0.004 * i
	var n := _tone(_buf(0.6), 0.0, 0.5, 1.0, 1.0, W.NOISE, 0.5, 0.02, 0.16)
	b = _mix(b, _filt(n, F.LP, 900.0, 300.0, 0.8, 0.4), 0.7)
	_wav("bull_charge", _clip(b, 1.4))


## A bull pen's gate: dry hinges creak as it swings, then it bangs against the post,
## bounces and settles. The bang is at arena_view.gd's GATE_TIME, the bounce GATE_BOUNCE later.
func _gate() -> void:
	# The creak: a stick-slip ratchet that quickens with the gate, through a wooden box.
	var c := _buf(1.0)
	var t := 0.02
	while t < 0.43:
		var k := t / 0.45
		c = _tone(c, t, 0.02, 620.0 + 260.0 * k, 540.0 + 200.0 * k, W.SAW, 0.25 + 0.25 * k, 0.001, 0.006)
		t += (0.021 - 0.012 * k) * _rng.randf_range(0.85, 1.15)
	c = _mix(_filt(c.duplicate(), F.BP, 780.0, 1150.0, 3.0, 0.45), _filt(c, F.BP, 340.0, -1.0, 2.0), 0.6)
	var b := _mix(_buf(1.0), c, 0.55)
	# The bangs: a low knock, the planks' own ring, and the latch's click.
	for hit: Array in [[0.45, 1.0], [0.61, 0.4]]:
		var at: float = hit[0]
		var v: float = hit[1]
		b = _tone(b, at, 0.3, 150.0, 82.0, W.SINE, 1.1 * v, 0.001, 0.06, {"curve": 0.5})
		b = _tone(b, at, 0.2, 318.0, 300.0, W.TRI, 0.5 * v, 0.001, 0.035)
		b = _tone(b, at, 0.1, 745.0, 730.0, W.SINE, 0.25 * v, 0.001, 0.018)
		var n := _tone(_buf(1.0), at, 0.06, 1.0, 1.0, W.NOISE, 0.7 * v, 0.001, 0.012)
		b = _mix(b, _filt(n, F.BP, 1500.0, -1.0, 0.8))
	b = _tone(b, 0.625, 0.08, 2150.0, 2100.0, W.SINE, 0.12, 0.001, 0.02)
	_wav("gate", _clip(b, 1.3))


func _pickup() -> void:
	var b := _tone(_buf(0.3), 0.0, 0.06, 1047.0, 1047.0, W.SQUARE, 0.35, 0.001, 0.05)
	b = _tone(b, 0.055, 0.12, 1568.0, 1568.0, W.SQUARE, 0.35, 0.001, 0.05)
	_wav("pickup", _echo(_filt(b, F.LP, 6000.0), 0.06, 0.3, 0.3))


## A one-second hum that loops: whole numbers of cycles of every partial and
## of the tremolo, so the seam is clean.
func _beam_loop() -> void:
	var b := _buf(1.25)
	for p: Array in [[110.0, 0.35], [165.0, 0.18], [220.0, 0.2], [441.0, 0.06]]:
		b = _tone(b, 0.0, 1.25, p[0], p[0], W.SINE, p[1], 0.0001, 0.0, {"rel": 0.0, "trem": [8.0, 0.35]})
	b = _tone(b, 0.0, 1.25, 880.0, 880.0, W.SINE, 0.05, 0.0001, 0.0, {"rel": 0.0, "trem": [4.0, 0.8]})
	var n := _tone(_buf(1.25), 0.0, 1.25, 1.0, 1.0, W.NOISE, 0.25, 0.0001, 0.0, {"rel": 0.0})
	b = _mix(b, _filt(n, F.BP, 700.0, -1.0, 2.0))
	_wav("beam_loop", _loopify(b, 1.0))


## Cha-ching: two quick coin bleeps and a bell shimmer.
func _deposit() -> void:
	var b := _tone(_buf(0.8), 0.0, 0.075, 988.0, 988.0, W.SQUARE, 0.35, 0.001, 0.0)
	b = _tone(b, 0.07, 0.5, 1319.0, 1319.0, W.SQUARE, 0.35, 0.001, 0.15)
	b = _tone(b, 0.07, 0.6, 2637.0, 2637.0, W.SINE, 0.12, 0.001, 0.2)
	b = _tone(b, 0.07, 0.6, 3951.0, 3951.0, W.SINE, 0.06, 0.001, 0.12)
	_wav("deposit", _echo(_filt(b, F.LP, 7000.0), 0.09, 0.3, 0.25))


## A swipe of noise and a two-tone alarm.
func _heist() -> void:
	var n := _tone(_buf(0.75), 0.0, 0.35, 1.0, 1.0, W.NOISE, 0.6, 0.05, 0.12)
	var b := _filt(n, F.BP, 400.0, 3500.0, 1.5, 0.3)
	var a := _buf(0.75)
	for i in 3:
		var f := 880.0 if i % 2 == 0 else 660.0
		a = _tone(a, 0.1 + i * 0.12, 0.12, f, f, W.SQUARE, 0.25, 0.002, 0.0, {"rel": 0.01})
	_wav("heist", _mix(b, _filt(a, F.LP, 4000.0)))


## A Probe Station at work, timed to Cfg.UPGRADE_TIME: the cow drops into the
## slot, its light hums up to the sign, and the gun and armour clank on.
func _upgrade() -> void:
	var b := _tone(_buf(1.3), 0.0, 0.26, 320.0, 760.0, W.TRI, 0.3, 0.01, 0.12, {"curve": 0.6})
	b = _tone(b, 0.27, 0.12, 210.0, 70.0, W.SINE, 0.7, 0.001, 0.05)
	b = _tone(b, 0.29, 0.42, 165.0, 660.0, W.SAW, 0.2, 0.03, 0.0, {"curve": 1.4, "trem": [24.0, 0.5], "rel": 0.05})
	b = _filt(b, F.LP, 3200.0)
	for p: Array in [[523.0, 0.35, 0.12], [1187.0, 0.25, 0.09], [1933.0, 0.15, 0.06]]:
		b = _tone(b, 0.74, 0.4, p[0], p[0], W.SINE, p[1], 0.001, p[2])
	var n := _tone(_buf(1.3), 0.74, 0.06, 1.0, 1.0, W.NOISE, 0.5, 0.001, 0.015)
	b = _mix(b, _filt(n, F.BP, 2400.0, -1.0, 0.8))
	_wav("upgrade", _echo(b, 0.07, 0.25, 0.25))


## Becoming a warrior: a quick rising arpeggio.
func _powerup() -> void:
	var b := _buf(1.0)
	var notes := [72, 76, 79, 84, 88, 91]
	for i in notes.size():
		var f := _hz(notes[i])
		b = _tone(b, i * 0.055, 0.12 if i < notes.size() - 1 else 0.3, f, f, W.SQUARE, 0.3, 0.001, 0.06 if i < notes.size() - 1 else 0.12, {"pw": 0.25})
	_wav("powerup", _echo(_filt(b, F.LP, 6000.0), 0.11, 0.35, 0.35))


func _speed() -> void:
	var b := _tone(_buf(0.75), 0.0, 0.45, 220.0, 1760.0, W.SAW, 0.35, 0.005, 0.2, {"curve": 0.7, "vib": [18.0, 0.6]})
	var n := _tone(_buf(0.75), 0.0, 0.45, 1.0, 1.0, W.NOISE, 0.4, 0.02, 0.15)
	b = _mix(b, _filt(n, F.BP, 800.0, 5000.0, 1.2, 0.4))
	_wav("speed", _filt(b, F.LP, 6000.0))


## The probe: an alien warble.
func _probe() -> void:
	var b := _tone(_buf(0.9), 0.0, 0.7, 520.0, 900.0, W.SINE, 0.5, 0.02, 0.35, {"vib": [22.0, 4.0]})
	b = _tone(b, 0.0, 0.7, 260.0, 260.0, W.TRI, 0.25, 0.02, 0.3, {"vib": [11.0, 2.0]})
	_wav("probe", _echo(b, 0.12, 0.3, 0.3))


## A station claimed: two bells a fifth apart.
func _claim() -> void:
	var b := _buf(1.3)
	for n: Array in [[659.0, 0.0], [988.0, 0.09]]:
		for p: Array in [[1.0, 0.5, 0.5], [2.76, 0.2, 0.25], [5.4, 0.08, 0.1]]:
			var f: float = n[0] * p[0]
			b = _tone(b, n[1], 1.2, f, f, W.SINE, p[1], 0.001, p[2])
	_wav("claim", _echo(b, 0.15, 0.35, 0.3))


## A saucer warping back in.
func _respawn_saucer() -> void:
	var b := _tone(_buf(0.85), 0.0, 0.65, 180.0, 1400.0, W.SINE, 0.4, 0.1, 0.0, {"curve": 1.5, "trem": [16.0, 0.5], "rel": 0.15})
	b = _tone(b, 0.0, 0.65, 360.0, 2800.0, W.TRI, 0.12, 0.1, 0.0, {"curve": 1.5, "rel": 0.15})
	var n := _tone(_buf(0.85), 0.0, 0.7, 1.0, 1.0, W.NOISE, 0.15, 0.3, 0.2)
	b = _mix(b, _filt(n, F.HP, 6000.0))
	_wav("respawn_saucer", _echo(b, 0.08, 0.3, 0.3))


func _respawn_grey() -> void:
	var b := _tone(_buf(0.3), 0.0, 0.16, 400.0, 1200.0, W.TRI, 0.4, 0.002, 0.08)
	b = _tone(b, 0.12, 0.1, 1600.0, 1600.0, W.SINE, 0.3, 0.001, 0.04)
	_wav("respawn_grey", b)


func _ui_move() -> void:
	_wav("ui_move", _tone(_buf(0.06), 0.0, 0.05, 1700.0, 1700.0, W.SINE, 0.5, 0.001, 0.012))


func _ui_click() -> void:
	var b := _tone(_buf(0.14), 0.0, 0.045, 660.0, 660.0, W.SQUARE, 0.3, 0.001, 0.02)
	b = _tone(b, 0.035, 0.07, 990.0, 990.0, W.SQUARE, 0.3, 0.001, 0.025)
	_wav("ui_click", _filt(b, F.LP, 5000.0))


## A map starting: a swell into two chimes.
func _go() -> void:
	var n := _tone(_buf(1.7), 0.0, 1.0, 1.0, 1.0, W.NOISE, 0.4, 0.8, 0.0, {"rel": 0.15})
	var b := _filt(n, F.BP, 300.0, 4000.0, 1.5, 0.95)
	var s := _buf(1.7)
	for m: int in [57, 64, 69]:
		s = _tone(s, 0.0, 1.0, _hz(m), _hz(m), W.SAW, 0.12, 0.85, 0.0, {"rel": 0.12})
	b = _mix(b, _filt(s, F.LP, 400.0, 2500.0, 0.9, 0.95))
	for c: Array in [[81, 0.95], [88, 1.1]]:
		for p: Array in [[1.0, 0.4, 0.35], [2.76, 0.15, 0.15]]:
			var f: float = _hz(c[0]) * p[0]
			b = _tone(b, c[1], 0.6, f, f, W.SINE, p[1], 0.001, p[2])
	_wav("go", _echo(b, 0.13, 0.3, 0.25))


# --- Fanfares --------------------------------------------------------------

func _win_map() -> void:
	var span := 3.0
	var lead := _buf(span)
	var chord := _buf(span)
	var drums := _buf(span)
	var cym := _buf(span)
	for n: Array in [[67, 0.0, 0.13], [72, 0.13, 0.13], [76, 0.26, 0.13], [79, 0.39, 0.25], [76, 0.64, 0.13], [79, 0.77, 1.5]]:
		lead = _brass(lead, n[1], n[2], n[0], 0.5)
	for m: int in [60, 64, 67]:
		chord = _brass(chord, 0.77, 1.5, m, 0.3)
	for t: float in [0.0, 0.77]:
		drums = _tone(drums, t, 0.6, 100.0, 78.0, W.SINE, 0.8, 0.002, 0.2)
	cym = _tone(cym, 0.77, 2.0, 1.0, 1.0, W.NOISE, 0.4, 0.002, 0.6)
	cym = _filt(cym, F.HP, 5000.0)
	_ogg("win_map", _stereo(span, [[lead, 0.5, -0.1], [chord, 0.4, 0.15], [drums, 0.5, 0.0], [cym, 0.25, 0.0]], 0.35))


## The match: up the triad, then a flat-six, flat-seven, home cadence.
func _win_match() -> void:
	var span := 4.8
	var lead := _buf(span)
	var chord := _buf(span)
	var drums := _buf(span)
	var cym := _buf(span)
	var notes := [[67, 0.0, 0.12], [72, 0.12, 0.12], [76, 0.24, 0.12], [79, 0.36, 0.36], [76, 0.72, 0.12],
		[79, 0.84, 0.5], [80, 1.34, 0.36], [82, 1.7, 0.36], [84, 2.06, 2.0]]
	for n: Array in notes:
		lead = _brass(lead, n[1], n[2], n[0], 0.5)
	for c: Array in [[[60, 64, 67], 0.36, 0.98], [[56, 60, 63], 1.34, 0.36], [[58, 62, 65], 1.7, 0.36], [[60, 64, 67, 72], 2.06, 2.0]]:
		for m: int in c[0]:
			chord = _brass(chord, c[1], c[2], m, 0.25)
	for t: float in [0.0, 0.36, 1.34, 1.7, 2.06]:
		drums = _tone(drums, t, 0.7, 100.0, 76.0, W.SINE, 0.8, 0.002, 0.22)
	for t: float in [0.36, 2.06]:
		cym = _tone(cym, t, 2.5, 1.0, 1.0, W.NOISE, 0.4, 0.002, 0.7)
	cym = _filt(cym, F.HP, 5000.0)
	_ogg("win_match", _stereo(span, [[lead, 0.5, -0.1], [chord, 0.4, 0.15], [drums, 0.5, 0.0], [cym, 0.25, 0.0]], 0.35))


## Two detuned saws whose filter opens as the note speaks.
func _brass(s: PackedFloat32Array, t: float, dur: float, m: int, amp: float) -> PackedFloat32Array:
	var f := _hz(m)
	var n := _buf(dur + 0.05)
	for d: float in [-6.0, 6.0]:
		var g := f * pow(2.0, d / 1200.0)
		n = _tone(n, 0.0, dur, g, g, W.SAW, amp * 0.5, 0.03, 0.0, {"rel": minf(0.08, dur * 0.4),
			"vib": [5.5, 0.12], "vib_delay": 0.25, "phase": _rng.randf()})
	n = _filt(n, F.LP, 500.0, 3200.0, 0.8, 0.09)
	return _add_at(s, n, t)


# --- Music -----------------------------------------------------------------
# Each track loops: notes are written onto one loop length plus a tail, and
# the tail (echoes and reverb) is folded back onto the start.

## The menus: an unhurried night on the farm, with a theremin.
func _music_menu() -> void:
	var beat := 60.0 / 92.0
	var bars := 16
	var span := bars * 4 * beat
	var total := span + TAIL
	var pad := _buf(total)
	var bass := _buf(total)
	var arp := _buf(total)
	var lead := _buf(total)
	var kick := _buf(total)
	var shaker := _buf(total)
	var chords := [[57, 60, 64], [53, 57, 60, 64], [60, 64, 67], [55, 59, 62],
		[57, 60, 64], [53, 57, 60, 64], [50, 53, 57, 60], [52, 56, 59]]
	var arp_order := [0, 1, 2, 3, 1, 2, 3, 2]
	for bar in bars:
		var ch: Array = chords[bar % 8]
		var t0 := bar * 4 * beat
		for m: int in ch:
			pad = _pad(pad, t0, 4 * beat + 0.3, m, 0.07)
		var root: int = ch[0] - 12
		for n: Array in [[0.0, 1.5, root], [2.0, 1.0, root], [3.5, 0.5, root + 7]]:
			var f := _hz(n[2])
			bass = _tone(bass, t0 + n[0] * beat, n[1] * beat, f, f, W.SINE, 0.6, 0.01, 0.6, {"rel": 0.08})
			bass = _tone(bass, t0 + n[0] * beat, n[1] * beat, f * 2.0, f * 2.0, W.TRI, 0.12, 0.01, 0.3, {"rel": 0.08})
		var tones: Array = [ch[0] + 12, ch[1] + 12, ch[2] + 12, ch[0] + 24]
		for i in 8:
			var f := _hz(tones[arp_order[i]])
			arp = _tone(arp, t0 + i * 0.5 * beat, 0.4 * beat, f, f, W.SQUARE, 0.25, 0.003, 0.12, {"pw": 0.3})
		for i in 8:
			shaker = _tone(shaker, t0 + i * 0.5 * beat, 0.08, 1.0, 1.0, W.NOISE, 0.5 if i % 2 == 1 else 0.25, 0.01, 0.03)
		if bar >= 4:
			for k: Array in [[0.0, 0.8], [2.0, 0.55]]:
				kick = _kick(kick, t0 + k[0] * beat, k[1])
	var melody := [
		[4, 0, 2, 76], [4, 2, 1, 74], [4, 3, 1, 72],
		[5, 0, 3, 69], [5, 3, 1, 72],
		[6, 0, 2, 74], [6, 2, 1, 77], [6, 3, 1, 76],
		[7, 0, 2, 76], [7, 2, 2, 71],
		[8, 0, 1.5, 69], [8, 1.5, 0.5, 72], [8, 2, 2, 76],
		[9, 0, 2, 77], [9, 2, 1, 76], [9, 3, 1, 72],
		[10, 0, 2, 76], [10, 2, 2, 79],
		[11, 0, 3, 74], [11, 3, 1, 71],
		[12, 0, 2, 72], [12, 2, 1, 71], [12, 3, 1, 69],
		[13, 0, 2, 72], [13, 2, 2, 69],
		[14, 0, 1, 65], [14, 1, 1, 69], [14, 2, 2, 74],
		[15, 0, 3, 76],
	]
	var prev := 0.0
	for n: Array in melody:
		var t: float = (n[0] * 4 + n[1]) * beat
		var f := _hz(n[3])
		var from := prev if prev > 0.0 else f
		lead = _tone(lead, t, n[2] * beat + 0.05, from, f, W.SINE, 0.5, 0.06, 0.0,
			{"glide_t": 0.09, "vib": [5.5, 0.3], "vib_delay": 0.18, "rel": 0.15})
		lead = _tone(lead, t, n[2] * beat + 0.05, from * 2.0, f * 2.0, W.TRI, 0.06, 0.06, 0.0,
			{"glide_t": 0.09, "vib": [5.5, 0.3], "vib_delay": 0.18, "rel": 0.15})
		prev = f
	pad = _filt(pad, F.LP, 1300.0)
	arp = _filt(arp, F.LP, 2800.0)
	shaker = _filt(shaker, F.HP, 5000.0)
	var mixed := _stereo(total, [[pad, 0.5, 0.0], [bass, 0.55, 0.0], [lead, 0.45, 0.1],
		[kick, 0.45, 0.0], [shaker, 0.1, 0.3]], 0.3, [[arp, 0.25, 0.375 * beat * 2.0]])
	_ogg("music_menu", _fold(mixed, span))


## A match: driving bass, drums and a square-wave lead.
func _music_battle() -> void:
	var beat := 60.0 / 136.0
	var bars := 16
	var span := bars * 4 * beat
	var total := span + TAIL
	var pad := _buf(total)
	var bass := _buf(total)
	var arp := _buf(total)
	var lead := _buf(total)
	var drum := _buf(total)
	var snare := _buf(total)
	var hat := _buf(total)
	var EM := [52, 55, 59]
	var C := [48, 52, 55]
	var D := [50, 54, 57]
	var B := [47, 51, 54]
	var prog := [EM, EM, C, D, EM, EM, C, B, C, D, EM, EM, C, D, B, B]
	var bass_steps := [0, 0, 12, 0, 0, 12, 0, 7]
	for bar in bars:
		var ch: Array = prog[bar]
		var t0 := bar * 4 * beat
		for m: int in ch:
			pad = _pad(pad, t0, 4 * beat + 0.2, m, 0.05)
		var root: int = ch[0] - 12
		for i in 8:
			var f := _hz(root + bass_steps[i])
			bass = _tone(bass, t0 + i * 0.5 * beat, 0.45 * beat, f, f, W.SAW, 0.45, 0.003, 0.14, {"rel": 0.03})
			bass = _tone(bass, t0 + i * 0.5 * beat, 0.45 * beat, f * 0.5, f * 0.5, W.SINE, 0.5, 0.003, 0.2, {"rel": 0.03})
		var tones: Array = [ch[0] + 12, ch[1] + 12, ch[2] + 12, ch[0] + 24]
		var av := 0.28 if bar < 8 else 0.18
		for i in 16:
			var f := _hz(tones[i % 4])
			arp = _tone(arp, t0 + i * 0.25 * beat, 0.2 * beat, f, f, W.SQUARE, av, 0.002, 0.07, {"pw": 0.25})
		for b in 4:
			drum = _kick(drum, t0 + b * beat, 0.9)
			if b % 2 == 1:
				drum = _snare_body(drum, t0 + b * beat, 0.8)
				snare = _snare(snare, t0 + b * beat, 0.8)
		for i in 16:
			hat = _tone(hat, t0 + i * 0.25 * beat, 0.06, 1.0, 1.0, W.NOISE, 0.6 if i % 2 == 1 else 0.3, 0.001, 0.018)
		if bar == bars - 1:
			for i in 4:
				drum = _snare_body(drum, t0 + (3.0 + i * 0.25) * beat, 0.35 + i * 0.12)
				snare = _snare(snare, t0 + (3.0 + i * 0.25) * beat, 0.35 + i * 0.12)
	var melody := [
		[8, 0, 1, 79], [8, 1, 0.5, 76], [8, 1.5, 0.5, 79], [8, 2, 1, 81], [8, 3, 1, 79],
		[9, 0, 1, 78], [9, 1, 0.5, 74], [9, 1.5, 0.5, 78], [9, 2, 2, 81],
		[10, 0, 1.5, 83], [10, 1.5, 0.5, 81], [10, 2, 1, 79], [10, 3, 1, 78],
		[11, 0, 3, 76],
		[12, 0, 1, 79], [12, 1, 0.5, 76], [12, 1.5, 0.5, 79], [12, 2, 1, 84], [12, 3, 1, 83],
		[13, 0, 1, 81], [13, 1, 0.5, 78], [13, 1.5, 0.5, 81], [13, 2, 2, 86],
		[14, 0, 2, 83], [14, 2, 1, 81], [14, 3, 1, 78],
		[15, 0, 2, 78], [15, 2, 1, 75], [15, 3, 1, 71],
	]
	for n: Array in melody:
		var t: float = (n[0] * 4 + n[1]) * beat
		var f := _hz(n[3])
		var d: float = n[2] * beat * 0.95
		lead = _tone(lead, t, d, f, f, W.SQUARE, 0.3, 0.01, 0.0, {"pw": 0.5, "vib": [6.0, 0.2], "vib_delay": 0.2, "rel": 0.05})
		lead = _tone(lead, t, d, f * 1.003, f * 1.003, W.SAW, 0.2, 0.01, 0.0, {"vib": [6.0, 0.2], "vib_delay": 0.2, "rel": 0.05})
	pad = _filt(pad, F.LP, 1800.0)
	bass = _filt(bass, F.LP, 750.0, -1.0, 1.2)
	arp = _filt(arp, F.LP, 3200.0)
	lead = _filt(lead, F.LP, 2800.0)
	snare = _filt(snare, F.HP, 1200.0)
	hat = _filt(hat, F.HP, 7000.0)
	var mixed := _stereo(total, [[pad, 0.25, 0.0], [bass, 0.6, 0.0], [lead, 0.4, -0.1],
		[drum, 0.75, 0.0], [snare, 0.45, 0.05], [hat, 0.14, 0.35]], 0.18, [[arp, 0.22, 0.75 * beat]])
	_ogg("music_battle", _fold(mixed, span))


## A match on the farm: a hoedown, with banjo rolls, a fiddle, stomps and claps.
## It's in a minor key, more outlaw than barn dance: written in G and played in
## D, a fourth lower, so the tunes stay warm.
func _music_hoedown() -> void:
	var beat := 60.0 / 132.0
	var key := -5
	var bars := 32
	var span := bars * 4 * beat
	var total := span + TAIL
	var banjo := _buf(total)
	var fiddle := _buf(total)
	var bass := _buf(total)
	var strum := _buf(total)
	var drum := _buf(total)
	var clap := _buf(total)
	var shaker := _buf(total)
	var GM := [55, 58, 62]
	var CM := [48, 51, 55]
	var D := [50, 54, 57]
	var EB := [51, 55, 58]
	var FA := [53, 57, 60]
	var prog := [GM, GM, CM, GM, GM, EB, D, GM, GM, GM, CM, GM, GM, EB, D, GM,
		EB, CM, GM, D, EB, CM, D, D, GM, GM, FA, CM, GM, GM, D, D]
	# The banjo's tune falls on the accents of a 3-3-2 roll, six notes a bar.
	var accents := [0, 3, 6, 8, 11, 14]
	var tune := [
		[70, 74, 75, 74, 70, 69], [67, 69, 70, 67, 63, 62], [72, 75, 79, 75, 72, 69], [70, 69, 67, 62, 63, 67],
		[70, 74, 75, 74, 70, 69], [67, 70, 75, 79, 75, 70], [69, 74, 78, 75, 74, 69], [70, 69, 67, 62, 67, 67],
	]
	var breakdown := [
		[67, 70, 70, 74, 70, 67], [67, 70, 70, 62, 65, 67], [69, 72, 77, 75, 72, 69], [67, 72, 75, 72, 67, 63],
		[67, 70, 70, 74, 70, 67], [79, 75, 74, 70, 70, 67], [66, 69, 74, 78, 74, 69], [74, 72, 69, 66, 69, 62],
	]
	for bar in bars:
		var ch: Array = prog[bar]
		var t0 := bar * 4 * beat
		var part := bar / 8 # banjo, fiddle, fiddle down low, breakdown
		var line: Array = []
		if part == 0:
			line = tune[bar]
		elif part == 3:
			line = breakdown[bar - 24]
		var fills := [ch[1] if ch[1] >= 55 else ch[1] + 12, ch[2] if ch[2] >= 55 else ch[2] + 12, 67]
		for i in 16:
			var at := accents.find(i)
			var m: int = fills[i % 3]
			var v := 0.4
			if at >= 0:
				v = 0.6
				if not line.is_empty():
					m = line[at]
					v = 0.95
			banjo = _pluck(banjo, t0 + i * 0.25 * beat, 0.6, m + key, v, 0.25, 1.0)
		# Boom-chick: root, chord, fifth, chord.
		var root: int = ch[0] - 12 if ch[0] > 50 else ch[0]
		for b in 4:
			if part == 3 and bar < 28 and b != 0:
				continue
			var m: int = root if b % 2 == 0 else root - 5
			if b == 3 and bar % 4 == 3:
				m = root + 2
			if b % 2 == 0 or bar % 4 == 3:
				var f := _hz(m + key)
				bass = _tone(bass, t0 + b * beat, 0.9 * beat, f, f, W.SINE, 0.7, 0.006, 0.35, {"rel": 0.05})
				bass = _tone(bass, t0 + b * beat, 0.9 * beat, f * 2.0, f * 2.0, W.TRI, 0.25, 0.004, 0.16, {"rel": 0.05})
		if part < 3 or bar >= 28:
			for i in 4:
				for k in 3:
					var m: int = ch[k] + (12 if ch[k] < 55 else 0)
					strum = _pluck(strum, t0 + (i + 0.5) * beat + k * 0.007, 0.18, m + key, 0.5, 0.25, 0.25)
		for b in 4:
			drum = _kick(drum, t0 + b * beat, 0.85 if b % 2 == 0 else 0.45)
			if b % 2 == 1:
				clap = _clap(clap, t0 + b * beat, 0.9)
			elif part >= 2:
				clap = _clap(clap, t0 + (b + 1.5) * beat, 0.4)
		if part == 3 and bar >= 30:
			for i in 8:
				clap = _clap(clap, t0 + i * 0.5 * beat, 0.3 + 0.05 * i)
		for i in 16:
			shaker = _tone(shaker, t0 + i * 0.25 * beat, 0.06, 1.0, 1.0, W.NOISE, [0.35, 0.2, 0.7, 0.2][i % 4], 0.006, 0.02)
	var melody := [
		[8, 0, 0.5, 74], [8, 0.5, 0.5, 75], [8, 1, 0.5, 79], [8, 1.5, 0.5, 75], [8, 2, 1, 74], [8, 3, 0.5, 70], [8, 3.5, 0.5, 74],
		[9, 0, 0.5, 70], [9, 0.5, 0.5, 69], [9, 1, 1, 67], [9, 2, 0.5, 69], [9, 2.5, 0.5, 70], [9, 3, 1, 74],
		[10, 0, 0.5, 75], [10, 0.5, 0.5, 79], [10, 1, 0.5, 84], [10, 1.5, 0.5, 79], [10, 2, 1, 75], [10, 3, 0.5, 72], [10, 3.5, 0.5, 75],
		[11, 0, 1, 74], [11, 1, 0.5, 70], [11, 1.5, 0.5, 74], [11, 2, 2, 79],
		[12, 0, 0.5, 74], [12, 0.5, 0.5, 75], [12, 1, 0.5, 79], [12, 1.5, 0.5, 75], [12, 2, 1, 74], [12, 3, 0.5, 70], [12, 3.5, 0.5, 74],
		[13, 0, 0.5, 79], [13, 0.5, 0.5, 81], [13, 1, 1, 82], [13, 2, 0.5, 81], [13, 2.5, 0.5, 79], [13, 3, 1, 75],
		[14, 0, 0.5, 78], [14, 0.5, 0.5, 81], [14, 1, 0.5, 78], [14, 1.5, 0.5, 75], [14, 2, 1, 74], [14, 3, 0.5, 72], [14, 3.5, 0.5, 69],
		[15, 0, 0.5, 70], [15, 0.5, 0.5, 74], [15, 1, 0.5, 70], [15, 1.5, 0.5, 69], [15, 2, 2, 67],
		[16, 0, 1.5, 82, 79], [16, 1.5, 0.5, 81], [16, 2, 1, 79, 75], [16, 3, 1, 75, 70],
		[17, 0, 1.5, 79, 75], [17, 1.5, 0.5, 75], [17, 2, 2, 72, 67],
		[18, 0, 1.5, 74, 70], [18, 1.5, 0.5, 75], [18, 2, 1, 79, 74], [18, 3, 1, 82, 79],
		[19, 0, 3, 81, 78], [19, 3, 0.5, 79], [19, 3.5, 0.5, 78],
		[20, 0, 1.5, 82, 79], [20, 1.5, 0.5, 86], [20, 2, 1, 87, 82], [20, 3, 1, 86],
		[21, 0, 1.5, 84, 79], [21, 1.5, 0.5, 82], [21, 2, 1, 79, 75], [21, 3, 1, 75, 72],
		[22, 0, 1, 78, 74], [22, 1, 1, 81, 78], [22, 2, 1, 86, 81], [22, 3, 1, 84, 78],
		[23, 0, 2, 81, 78], [23, 2, 0.5, 78], [23, 2.5, 0.5, 75], [23, 3, 0.5, 74], [23, 3.5, 0.5, 78],
	]
	for n: Array in melody:
		var down := key - (12 if n[0] >= 16 else 0) # the second tune is on the low strings
		for k in range(3, n.size()):
			fiddle = _bow(fiddle, (n[0] * 4 + n[1]) * beat, n[2] * beat, n[k] + down, 0.5 if k == 3 else 0.3)
	# Bowed shuffles build the breakdown back up to the start.
	for bar in range(28, 32):
		for i in 16:
			if i % 4 == 1:
				continue
			for m: int in ([67, 74] if bar < 30 else [69, 74]):
				fiddle = _bow(fiddle, (bar * 4 + i * 0.25) * beat, 0.22 * beat, m + key, 0.14 + 0.06 * (bar - 28) + (0.12 if i % 4 == 2 else 0.0))
	banjo = _mix(_filt(_filt(banjo.duplicate(), F.HP, 100.0), F.LP, 1500.0), _filt(banjo, F.BP, 400.0, -1.0, 1.2), 0.5)
	fiddle = _filt(_filt(fiddle, F.HP, 150.0), F.LP, 1700.0)
	strum = _filt(_filt(strum, F.HP, 150.0), F.LP, 1600.0)
	clap = _filt(clap, F.BP, 800.0, -1.0, 0.8)
	shaker = _filt(_filt(shaker, F.HP, 4000.0), F.LP, 7000.0)
	var mixed := _stereo(total, [[banjo, 0.95, -0.25], [fiddle, 0.42, 0.2], [bass, 0.55, 0.0],
		[strum, 0.65, 0.35], [drum, 0.55, 0.0], [clap, 1.5, -0.05], [shaker, 0.07, 0.4]], 0.09)
	_ogg("music_hoedown", _fold(mixed, span))


## A match at high noon: twanging guitar over a gallop, an ocarina, low brass,
## and a theremin for the saucers.
func _music_showdown() -> void:
	var beat := 60.0 / 144.0
	var bars := 32
	var span := bars * 4 * beat
	var total := span + TAIL
	var guitar := _buf(total)
	var strum := _buf(total)
	var bass := _buf(total)
	var ocarina := _buf(total)
	var breath := _buf(total)
	var brass := _buf(total)
	var choir := _buf(total)
	var saucer := _buf(total)
	var drum := _buf(total)
	var snare := _buf(total)
	var DM := [50, 53, 57]
	var F_ := [53, 57, 60]
	var C := [48, 52, 55]
	var BB := [46, 50, 53]
	var A := [45, 49, 52]
	var GM := [43, 46, 50]
	var prog := [DM, DM, C, DM, DM, F_, A, DM, DM, C, BB, A, DM, C, BB, A,
		F_, C, GM, DM, F_, C, A, A, DM, DM, BB, BB, GM, GM, A, A]
	for bar in bars:
		var ch: Array = prog[bar]
		var t0 := bar * 4 * beat
		var part := bar / 8 # guitar, ocarina, brass, stand-off
		var root: int = ch[0] - 12 if ch[0] > 47 else ch[0]
		for b in 4:
			var f := _hz(root if b % 2 == 0 else root + 7)
			if part == 3 and b % 2 == 1:
				continue
			bass = _tone(bass, t0 + b * beat, 0.85 * beat, f, f, W.TRI, 0.7, 0.005, 0.3, {"rel": 0.05})
			bass = _tone(bass, t0 + b * beat, 0.4 * beat, f * 2.0, f * 2.0, W.SAW, 0.12, 0.003, 0.08, {"rel": 0.03})
		# The gallop: a beat, then two quick ones, on muted strings and snare.
		for b in 4:
			for g: Array in [[0.0, 0.45], [0.5, 0.6], [0.75, 0.75]]:
				var t: float = t0 + (b + g[0]) * beat
				var soft := 0.5 if part == 3 else 1.0
				if g[0] > 0.0 or part != 3:
					for k in 3:
						strum = _pluck(strum, t + k * 0.004, 0.12, ch[k] + 12, g[1] * 0.6 * soft, 0.25, 0.14)
				snare = _tone(snare, t, 0.12, 1.0, 1.0, W.NOISE, g[1] * 0.4 * soft, 0.001, 0.025)
			if part != 3 or b == 0:
				drum = _kick(drum, t0 + b * beat, 0.9 if b % 2 == 0 else 0.5)
			if b % 2 == 1 and part != 3:
				drum = _snare_body(drum, t0 + b * beat, 0.7)
				snare = _snare(snare, t0 + b * beat, 0.75)
		if part == 2 or bar >= 28:
			for m: int in ch:
				choir = _choir(choir, t0, 4 * beat, m + 12, 0.12)
		if bar >= 30: # a roll back into the start
			for i in 16:
				var v := 0.15 + 0.025 * (i + 16 * (bar - 30))
				snare = _snare(snare, t0 + i * 0.25 * beat, v)
				if i % 2 == 0:
					drum = _snare_body(drum, t0 + i * 0.25 * beat, v)
		if bar % 8 == 0: # a big low drum opens each part
			drum = _tone(drum, t0, 1.4, 82.0, 73.4, W.SINE, 0.7, 0.002, 0.45)
	var riff := [
		[0, 0, 1, 62], [0, 1, 0.5, 65], [0, 1.5, 0.5, 64], [0, 2, 1.5, 62], [0, 3.5, 0.5, 60],
		[1, 0, 1, 57], [1, 1, 0.5, 60], [1, 1.5, 0.5, 57], [1, 2, 2, 62],
		[2, 0, 1, 64], [2, 1, 0.5, 67], [2, 1.5, 0.5, 65], [2, 2, 1.5, 64], [2, 3.5, 0.5, 62],
		[3, 0, 1, 60], [3, 1, 0.5, 57], [3, 1.5, 0.5, 60], [3, 2, 2, 62],
		[4, 0, 1, 62], [4, 1, 0.5, 65], [4, 1.5, 0.5, 67], [4, 2, 1.5, 69], [4, 3.5, 0.5, 67],
		[5, 0, 1, 65], [5, 1, 0.5, 69], [5, 1.5, 0.5, 67], [5, 2, 2, 65],
		[6, 0, 1, 64], [6, 1, 0.5, 65], [6, 1.5, 0.5, 64], [6, 2, 1, 61], [6, 3, 1, 57],
		[7, 0, 4, 62],
		[9, 2, 0.5, 64], [9, 2.5, 0.5, 62], [9, 3, 1, 60], [11, 2, 0.5, 61], [11, 2.5, 0.5, 64], [11, 3, 1, 57],
		[13, 2, 0.5, 64], [13, 2.5, 0.5, 62], [13, 3, 1, 60],
		[24, 0, 0.5, 50], [24, 0.5, 0.5, 50], [24, 1, 1, 53], [24, 2, 2, 57],
		[25, 0, 0.5, 56], [25, 0.5, 0.5, 55], [25, 1, 1, 53], [25, 2, 2, 50],
		[26, 0, 0.5, 50], [26, 0.5, 0.5, 50], [26, 1, 1, 53], [26, 2, 2, 58],
		[27, 0, 1, 57], [27, 1, 1, 53], [27, 2, 2, 50],
		[28, 0, 1, 55], [28, 1, 1, 58], [28, 2, 2, 62],
		[29, 0, 1, 62], [29, 1, 1, 58], [29, 2, 2, 55],
		[30, 0, 1, 57], [30, 1, 1, 61], [30, 2, 2, 64],
		[31, 0, 0.5, 67], [31, 0.5, 0.5, 65], [31, 1, 0.5, 64], [31, 1.5, 0.5, 61], [31, 2, 2, 57],
	]
	for n: Array in riff:
		guitar = _pluck(guitar, (n[0] * 4 + n[1]) * beat, n[2] * beat + 0.25, n[3], 1.0, 0.4, 2.2)
	var tune := [
		[8, 0, 1.5, 81], [8, 1.5, 0.5, 82], [8, 2, 0.5, 81], [8, 2.5, 0.5, 79], [8, 3, 1, 77],
		[9, 0, 3, 79], [9, 3, 0.5, 77], [9, 3.5, 0.5, 76],
		[10, 0, 1.5, 77], [10, 1.5, 0.5, 79], [10, 2, 0.5, 77], [10, 2.5, 0.5, 76], [10, 3, 1, 74],
		[11, 0, 3, 76], [11, 3, 1, 73],
		[12, 0, 1.5, 81], [12, 1.5, 0.5, 82], [12, 2, 0.5, 81], [12, 2.5, 0.5, 84], [12, 3, 1, 86],
		[13, 0, 2, 84], [13, 2, 1, 82], [13, 3, 1, 79],
		[14, 0, 1, 82], [14, 1, 1, 81], [14, 2, 1, 79], [14, 3, 1, 77],
		[15, 0, 2, 76], [15, 2, 0.5, 76], [15, 2.5, 0.5, 77], [15, 3, 0.5, 79], [15, 3.5, 0.5, 76],
	]
	var prev := _hz(69)
	for n: Array in tune: # written an octave up
		var t: float = (n[0] * 4 + n[1]) * beat
		var f := _hz(n[3] - 12)
		var d: float = n[2] * beat
		for h: Array in [[1.0, W.SINE, 0.45], [1.0, W.TRI, 0.2], [2.0, W.SINE, 0.06]]:
			ocarina = _tone(ocarina, t, d, prev * h[0], f * h[0], h[1], h[2], 0.035, 0.0,
				{"glide_t": 0.05, "vib": [5.4, 0.2], "vib_delay": 0.16, "rel": 0.06})
		breath = _tone(breath, t, d, 1.0, 1.0, W.NOISE, 0.3, 0.02, 0.0, {"rel": 0.06})
		prev = f
	var call_ := [
		[16, 0, 1.5, 77, 72], [16, 1.5, 0.5, 79, 76], [16, 2, 2, 81, 77],
		[17, 0, 1.5, 79, 76], [17, 1.5, 0.5, 77, 74], [17, 2, 2, 76, 72],
		[18, 0, 1.5, 74, 70], [18, 1.5, 0.5, 76, 72], [18, 2, 1, 77, 74], [18, 3, 1, 79, 74],
		[19, 0, 3, 77, 74], [19, 3, 0.5, 76, 72], [19, 3.5, 0.5, 74, 70],
		[20, 0, 1.5, 77, 72], [20, 1.5, 0.5, 79, 76], [20, 2, 1, 81, 77], [20, 3, 1, 84, 81],
		[21, 0, 1.5, 84, 79], [21, 1.5, 0.5, 82, 79], [21, 2, 2, 79, 76],
		[22, 0, 1, 81, 76], [22, 1, 0.5, 79, 76], [22, 1.5, 0.5, 77, 74], [22, 2, 1, 76, 73], [22, 3, 1, 73, 69],
		[23, 0, 3.5, 76, 73],
	]
	for n: Array in call_:
		var t: float = (n[0] * 4 + n[1]) * beat
		brass = _brass(brass, t, n[2] * beat * 0.95, n[3] - 12, 0.5)
		brass = _brass(brass, t, n[2] * beat * 0.95, n[4] - 12, 0.32)
	brass = _filt(brass, F.LP, 1900.0)
	prev = _hz(57)
	for n: Array in [[24, 69], [25, 74], [26, 77], [27, 74], [28, 79], [29, 82], [30, 81], [31, 85]]:
		var f := _hz(n[1] - 12)
		saucer = _tone(saucer, n[0] * 4 * beat, (3.5 if n[0] == 31 else 4.0) * beat + 0.03, prev, f, W.SINE, 0.4, 0.05, 0.0,
			{"glide_t": 0.35, "vib": [6.0, 0.35], "vib_delay": 0.3, "rel": 0.08})
		prev = f
	# The guitar's amp: a little grit, a fast tremolo and a slap of echo.
	guitar = _clip(_filt(_filt(guitar, F.HP, 80.0), F.LP, 2100.0), 1.5)
	for i in guitar.size():
		guitar[i] *= 0.78 + 0.22 * sin(TAU * 7.2 * i / SR)
	guitar = _echo(guitar, 0.11, 0.2, 0.2)
	strum = _filt(_filt(strum, F.HP, 160.0), F.LP, 2000.0)
	ocarina = _mix(ocarina, _filt(breath, F.BP, 1100.0, -1.0, 2.0), 0.08)
	choir = _voice(choir)
	snare = _filt(_filt(snare, F.HP, 700.0), F.LP, 5000.0)
	var mixed := _stereo(total, [[guitar, 0.65, -0.15], [strum, 0.6, 0.35], [bass, 0.5, 0.0],
		[ocarina, 0.4, 0.1], [brass, 0.75, 0.15], [choir, 0.17, -0.2], [saucer, 0.28, -0.3],
		[drum, 0.62, 0.0], [snare, 0.8, 0.05]], 0.14)
	_ogg("music_showdown", _fold(mixed, span))


## A match in the mud: a shuffling blues stomp, with a growling guitar, a
## harmonica and a cowbell.
func _music_tractor() -> void:
	var beat := 60.0 / 126.0
	var bars := 32
	var span := bars * 4 * beat
	var total := span + TAIL
	var guitar := _buf(total)
	var bass := _buf(total)
	var harp := _buf(total)
	var brass := _buf(total)
	var drum := _buf(total)
	var snare := _buf(total)
	var bell := _buf(total)
	var shaker := _buf(total)
	# Semitones from E for each bar's chord.
	var prog := [0, 0, 5, 0, -5, 5, 0, -5, 0, 0, 5, 0, -5, 5, 0, -5,
		3, -2, 5, 0, 3, -2, -5, -5, 0, 0, 0, 0, 0, 0, -5, -5]
	var riffs := [
		[[0, 0.67, 40], [0.67, 0.33, 52], [1, 0.67, 50], [1.67, 0.33, 52], [2, 0.67, 43], [2.67, 0.33, 45], [3, 1, 40]],
		[[0, 0.67, 40], [0.67, 0.33, 52], [1, 0.67, 50], [1.67, 0.33, 52], [2, 0.67, 55], [2.67, 0.33, 52], [3, 0.67, 50], [3.67, 0.33, 47]],
	]
	for bar in bars:
		var up: int = prog[bar]
		var t0 := bar * 4 * beat
		var part := bar / 8 # riff, harmonica, chorus, call and answer
		if part == 2:
			for at: Array in [[0.0, 1.5], [1.67, 0.33], [2.0, 1.0], [3.0, 0.67], [3.67, 0.33]]: # power chords
				for k: int in [0, 7, 12]:
					guitar = _pluck(guitar, t0 + at[0] * beat, at[1] * beat, 40 + up + k, 0.55, 0.45, 1.8)
		elif part < 3 or bar % 2 == 0 or bar >= 30:
			for n: Array in riffs[bar % 2]:
				guitar = _pluck(guitar, t0 + n[0] * beat, n[1] * beat + 0.04, n[2] + up, 1.0, 0.45, 1.8)
		var root := 28 + up + (12 if up < 0 else 0)
		for b in 4:
			if part == 3 and bar < 30 and b > 0:
				continue
			for at: Array in [[0.0, 0.6], [0.67, 0.3]]:
				var f := _hz(root + (12 if at[0] > 0.0 and b % 2 == 1 else 0))
				bass = _tone(bass, t0 + (b + at[0]) * beat, at[1] * beat, f, f, W.SINE, 0.6, 0.005, 0.4, {"rel": 0.03})
				bass = _tone(bass, t0 + (b + at[0]) * beat, at[1] * beat, f * 2.0, f * 2.0, W.TRI, 0.3, 0.005, 0.25, {"rel": 0.03})
		for b in 4:
			drum = _kick(drum, t0 + b * beat, 0.95 if b % 2 == 0 else 0.5)
			if b == 2:
				drum = _kick(drum, t0 + 1.67 * beat, 0.6)
			if b % 2 == 1:
				drum = _snare_body(drum, t0 + b * beat, 0.9)
				snare = _snare(snare, t0 + b * beat, 0.8)
				snare = _clap(snare, t0 + b * beat, 0.6)
			if part >= 2 and b % 2 == 0:
				for p: Array in [[555.0, 0.3], [835.0, 0.2]]:
					bell = _tone(bell, t0 + b * beat, 0.2, p[0], p[0], W.TRI, p[1], 0.001, 0.05)
			for at: float in [0.0, 0.67]:
				shaker = _tone(shaker, t0 + (b + at) * beat, 0.09, 1.0, 1.0, W.NOISE, 0.3 if at == 0.0 else 0.5, 0.01, 0.03)
		if bar == 31:
			for i in 6:
				drum = _snare_body(drum, t0 + (2.0 + i / 3.0) * beat, 0.4 + 0.1 * i)
				snare = _snare(snare, t0 + (2.0 + i / 3.0) * beat, 0.3 + 0.1 * i)
	var tune := [
		[8, 0.67, 0.33, 62], [8, 1, 1.67, 64], [8, 2.67, 0.33, 67], [8, 3, 1, 64],
		[9, 0, 0.67, 62], [9, 0.67, 0.33, 62], [9, 1, 2.5, 59],
		[10, 0.67, 0.33, 64], [10, 1, 1.67, 67], [10, 2.67, 0.33, 69], [10, 3, 1, 67],
		[11, 0, 0.67, 64], [11, 0.67, 0.33, 62], [11, 1, 2.5, 64],
		[12, 0.67, 0.33, 69], [12, 1, 1.67, 71], [12, 2.67, 0.33, 69], [12, 3, 1, 66],
		[13, 0, 0.67, 67], [13, 0.67, 0.33, 64], [13, 1, 2, 69], [13, 3, 1, 67],
		[14, 0, 0.67, 64], [14, 0.67, 0.33, 62], [14, 1, 0.67, 59], [14, 1.67, 0.33, 62], [14, 2, 2, 64],
		[15, 0, 1, 59], [15, 1, 1, 62], [15, 2, 1.9, 66],
		[16, 0, 2, 71], [16, 2, 1, 69], [16, 3, 1, 67], [17, 0, 3, 69], [17, 3, 1, 66],
		[18, 0, 2, 64], [18, 2, 1, 69], [18, 3, 1, 73], [19, 0, 3.5, 71],
		[20, 0, 2, 71], [20, 2, 1, 74], [20, 3, 1, 71], [21, 0, 3, 69], [21, 3, 1, 66],
		[22, 0, 2, 66], [22, 2, 1, 69], [22, 3, 1, 71], [23, 0, 3.5, 66],
		[25, 1, 0.67, 59], [25, 1.67, 0.33, 62], [25, 2, 1.6, 64],
		[27, 0.67, 0.33, 67], [27, 1, 0.67, 64], [27, 1.67, 0.33, 62], [27, 2, 1.6, 59],
		[29, 1, 0.67, 64], [29, 1.67, 0.33, 67], [29, 2, 1.8, 69],
		[30, 0, 3.8, 71], [31, 0, 2, 66],
	]
	for n: Array in tune:
		var t: float = (n[0] * 4 + n[1]) * beat
		var chorus: bool = n[0] >= 16 and n[0] < 24 # low brass leads, the harmonica under it
		var f := _hz(n[3] - (12 if chorus else 0))
		for d: float in [1.0, 1.004]: # reeds, bent up into the note
			harp = _tone(harp, t, n[2] * beat * 0.95, f * 0.95 * d, f * d, W.SAW, 0.28, 0.03, 0.0,
				{"glide_t": 0.09, "trem": [5.5, 0.3], "rel": 0.06})
		if chorus:
			brass = _brass(brass, t, n[2] * beat * 0.95, n[3] - 12, 0.45)
	guitar = _filt(_clip(_filt(guitar, F.HP, 70.0), 3.0), F.LP, 1800.0)
	bass = _filt(bass, F.LP, 500.0)
	harp = _mix(_filt(harp.duplicate(), F.LP, 1500.0), _filt(harp, F.BP, 900.0, -1.0, 1.5), 0.5)
	brass = _filt(brass, F.LP, 1500.0)
	snare = _filt(_filt(snare, F.HP, 600.0), F.LP, 4500.0)
	bell = _filt(bell, F.LP, 1800.0)
	shaker = _filt(_filt(shaker, F.HP, 3500.0), F.LP, 7000.0)
	var mixed := _stereo(total, [[guitar, 0.44, -0.2], [bass, 0.4, 0.0], [harp, 0.65, 0.2], [brass, 0.7, 0.1],
		[drum, 0.7, 0.0], [snare, 0.75, 0.0], [bell, 0.4, 0.35], [shaker, 0.12, 0.4]], 0.1)
	_ogg("music_tractor", _fold(mixed, span))


## A plucked string (Karplus-Strong): a burst of noise going round a delay line
## one wave long, losing its top as it goes. `bright` 0 to 1 is how hard the
## pick is, `ring` the seconds it takes to die away.
func _pluck(s: PackedFloat32Array, t: float, dur: float, m: int, amp: float, bright: float, ring: float) -> PackedFloat32Array:
	var f := _hz(m)
	var period := SR / f
	var size := int(period - 0.6)
	var d := period - size - 0.5 # the rest of the period, made up by an allpass
	var c := (1.0 - d) / (1.0 + d)
	var keep := pow(10.0, -3.0 / (f * ring))
	var line := PackedFloat32Array()
	line.resize(size)
	var y := 0.0
	var mean := 0.0
	for i in size:
		y += (_rng.randf_range(-1.0, 1.0) - y) * bright
		line[i] = y
		mean += y / size
	# Picked a fifth of the way along, which thins out every fifth harmonic.
	var burst := line.duplicate()
	var level := 0.0
	for i in size:
		line[i] = burst[i] - mean - 0.7 * (burst[(i + size - size / 5) % size] - mean)
		level += line[i] * line[i]
	var g := amp * 0.35 / sqrt(maxf(level / size, 0.000001))
	var i0 := int(t * SR)
	var n := mini(int(dur * SR), s.size() - i0)
	var fade := int(0.03 * SR)
	var idx := 0
	var last := 0.0
	var ax := 0.0
	var ay := 0.0
	for i in n:
		var x := line[idx]
		var lp := (x + last) * 0.5 * keep
		last = x
		ay = c * (lp - ay) + ax
		ax = lp
		line[idx] = ay
		idx += 1
		if idx >= size:
			idx = 0
		s[i0 + i] += x * g * (1.0 if n - i > fade else float(n - i) / fade)
	return s


## A bowed string, sliding up into the note.
func _bow(s: PackedFloat32Array, t: float, dur: float, m: int, amp: float) -> PackedFloat32Array:
	var f := _hz(m)
	for d: float in [-5.0, 4.0]:
		var g := f * pow(2.0, d / 1200.0)
		s = _tone(s, t, dur, g * 0.955, g, W.SAW, amp * 0.5, 0.025, 0.0,
			{"glide_t": 0.05, "vib": [6.2, 0.25], "vib_delay": 0.14, "rel": minf(0.05, dur * 0.4), "phase": _rng.randf()})
	return s


## Singers on one note, before _voice() gives them an "ah".
func _choir(s: PackedFloat32Array, t: float, dur: float, m: int, amp: float) -> PackedFloat32Array:
	var f := _hz(m)
	for d: Array in [[-11.0, 4.7], [3.0, 5.3], [10.0, 5.9]]:
		var g: float = f * pow(2.0, d[0] / 1200.0)
		s = _tone(s, t, dur, g, g, W.SAW, amp, 0.12, 0.0, {"vib": [d[1], 0.25], "rel": 0.15, "phase": _rng.randf()})
	return s


func _voice(b: PackedFloat32Array) -> PackedFloat32Array:
	var out := _filt(b.duplicate(), F.BP, 750.0, -1.0, 4.0)
	out = _mix(out, _filt(b.duplicate(), F.BP, 1150.0, -1.0, 5.0), 0.7)
	return _mix(out, _filt(b, F.BP, 2700.0, -1.0, 6.0), 0.3)


## Hands clapping, not quite together.
func _clap(s: PackedFloat32Array, t: float, v: float) -> PackedFloat32Array:
	for k: Array in [[0.0, 0.7, 0.006], [0.011, 0.6, 0.006], [0.021, 1.0, 0.06]]:
		s = _tone(s, t + k[0], k[2] * 4.0, 1.0, 1.0, W.NOISE, v * k[1], 0.0005, k[2])
	return s


func _pad(s: PackedFloat32Array, t: float, dur: float, m: int, amp: float) -> PackedFloat32Array:
	var f := _hz(m)
	for d: float in [-8.0, 0.0, 8.0]:
		var g := f * pow(2.0, d / 1200.0)
		s = _tone(s, t, dur, g, g, W.SAW, amp, 0.35, 0.0, {"rel": 0.5, "phase": _rng.randf()})
	return s


func _kick(s: PackedFloat32Array, t: float, v: float) -> PackedFloat32Array:
	s = _tone(s, t, 0.4, 150.0, 42.0, W.SINE, v, 0.001, 0.14, {"curve": 0.3})
	return _tone(s, t, 0.006, 1.0, 1.0, W.NOISE, v * 0.3, 0.0005, 0.002)


## A snare's rattle, as noise to be filtered with the rest of its stem.
func _snare(s: PackedFloat32Array, t: float, v: float) -> PackedFloat32Array:
	return _tone(s, t, 0.25, 1.0, 1.0, W.NOISE, v, 0.001, 0.07)


## A snare's tonal body, which goes in with the kicks.
func _snare_body(s: PackedFloat32Array, t: float, v: float) -> PackedFloat32Array:
	return _tone(s, t, 0.12, 200.0, 170.0, W.TRI, v * 0.35, 0.001, 0.05)


# --- Building blocks -------------------------------------------------------

func _buf(sec: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(sec * SR))
	b.fill(0.0)
	return b


func _hz(m: int) -> float:
	return 440.0 * pow(2.0, (m - 69) / 12.0)


## Adds an oscillator to `b`: `f0` gliding to `f1` Hz over `dur` seconds from
## `t0`, shaped by a linear attack and an exponential decay (0 = sustain).
## Options: "curve" glide shape, "glide_t" glide over this long and then hold,
## "pts" [[fraction, hz], ...] pitch contour instead, "amp_pts" [[fraction,
## level], ...] loudness contour, "vib" [rate, semitones] and "vib_delay",
## "trem" [rate, depth], "pw" pulse width, "rel" fade at the end, "phase" start
## phase.
func _tone(b: PackedFloat32Array, t0: float, dur: float, f0: float, f1: float, w: int, amp: float,
		att := 0.005, dec := 0.0, o := {}) -> PackedFloat32Array:
	var i0 := int(t0 * SR)
	var n := mini(int(dur * SR), b.size() - i0)
	var vib: Array = o.get("vib", [0.0, 0.0])
	var vib_rate: float = vib[0]
	var vib_depth: float = vib[1]
	var vib_delay: float = o.get("vib_delay", 0.0)
	var trem: Array = o.get("trem", [0.0, 0.0])
	var trem_rate: float = trem[0]
	var trem_depth: float = trem[1]
	var pw: float = o.get("pw", 0.5)
	var curve: float = o.get("curve", 1.0)
	var glide_t: float = o.get("glide_t", dur)
	var rel: float = o.get("rel", minf(0.02, dur * 0.5))
	var pts: Array = o.get("pts", [])
	var amp_pts: Array = o.get("amp_pts", [])
	var ph: float = o.get("phase", 0.0)
	var glide := f1 != f0
	var ratio := f1 / f0
	var att_s := maxf(att, 1.0 / SR)
	for i in n:
		var t := float(i) / SR
		var f := f0
		if not pts.is_empty():
			f = _contour(pts, t / dur, true)
		elif glide:
			f = f0 * pow(ratio, pow(minf(t / glide_t, 1.0), curve))
		if vib_depth > 0.0 and t > vib_delay:
			f *= pow(2.0, vib_depth * sin(TAU * vib_rate * (t - vib_delay)) / 12.0)
		var dt := f / SR
		ph += dt
		ph -= floorf(ph)
		var s: float
		if w == W.SINE:
			s = sin(TAU * ph)
		elif w == W.TRI:
			s = 1.0 - 4.0 * absf(ph - 0.5)
		elif w == W.SAW:
			s = 2.0 * ph - 1.0 - _blep(ph, dt)
		elif w == W.SQUARE:
			s = (1.0 if ph < pw else -1.0) + _blep(ph, dt) - _blep(fposmod(ph - pw, 1.0), dt)
		else:
			s = _rng.randf_range(-1.0, 1.0)
		var env := 1.0 if t >= att_s else t / att_s
		if dec > 0.0 and t > att_s:
			env *= exp(-(t - att_s) / dec)
		if not amp_pts.is_empty():
			env *= _contour(amp_pts, t / dur, false)
		if trem_depth > 0.0:
			env *= 1.0 - trem_depth * (0.5 - 0.5 * cos(TAU * trem_rate * t))
		var left := dur - t
		if rel > 0.0 and left < rel:
			env *= left / rel
		b[i0 + i] += s * env * amp
	return b


## The value of a [[fraction, value], ...] contour at fraction `x`, eased
## exponentially between points (for pitches and cutoffs) or linearly.
func _contour(pts: Array, x: float, expo: bool) -> float:
	var k := 1
	while k < pts.size() - 1 and pts[k][0] < x:
		k += 1
	var a: Array = pts[k - 1]
	var c: Array = pts[k]
	var u := clampf((x - a[0]) / (c[0] - a[0]), 0.0, 1.0)
	return a[1] * pow(c[1] / a[1], u) if expo else lerpf(a[1], c[1], u)


## Smooths the corners of a saw or square so high notes don't alias.
func _blep(t: float, dt: float) -> float:
	if t < dt:
		t /= dt
		return t + t - t * t - 1.0
	if t > 1.0 - dt:
		t = (t - 1.0) / dt
		return t * t + t + t + 1.0
	return 0.0


## A state-variable filter over `b`; the cutoff sweeps from c0 to c1 Hz over
## `sweep` seconds (or the whole buffer) and then holds. Or it follows `pts`,
## a [[fraction, hz], ...] contour over the whole buffer.
func _filt(b: PackedFloat32Array, mode: int, c0: float, c1 := -1.0, q := 0.707, sweep := -1.0, pts := []) -> PackedFloat32Array:
	if c1 <= 0.0:
		c1 = c0
	var moving := c1 != c0 or not pts.is_empty()
	var n := b.size()
	var sn := float(n) if sweep <= 0.0 else sweep * SR
	var k := 1.0 / q
	var ic1 := 0.0
	var ic2 := 0.0
	var a1 := 0.0
	var a2 := 0.0
	var a3 := 0.0
	for i in n:
		if i == 0 or (moving and i % 16 == 0 and i <= sn + 16):
			var fc := c0 * pow(c1 / c0, minf(i / sn, 1.0)) if pts.is_empty() else _contour(pts, i / sn, true)
			fc = clampf(fc, 10.0, SR * 0.45)
			var g := tan(PI * fc / SR)
			a1 = 1.0 / (1.0 + g * (g + k))
			a2 = g * a1
			a3 = g * a2
		var v0 := b[i]
		var v3 := v0 - ic2
		var v1 := a1 * ic1 + a2 * v3
		var v2 := ic2 + a2 * ic1 + a3 * v3
		ic1 = 2.0 * v1 - ic1
		ic2 = 2.0 * v2 - ic2
		if mode == F.LP:
			b[i] = v2
		elif mode == F.BP:
			b[i] = v1
		else:
			b[i] = v0 - k * v1 - v2
	return b


func _mix(a: PackedFloat32Array, b: PackedFloat32Array, gain := 1.0) -> PackedFloat32Array:
	for i in mini(a.size(), b.size()):
		a[i] += b[i] * gain
	return a


func _add_at(s: PackedFloat32Array, n: PackedFloat32Array, t: float) -> PackedFloat32Array:
	var i0 := int(t * SR)
	for i in mini(n.size(), s.size() - i0):
		s[i0 + i] += n[i]
	return s


## Feedback echo mixed in at `mix`.
func _echo(b: PackedFloat32Array, time: float, fb: float, mix: float) -> PackedFloat32Array:
	var d := int(time * SR)
	var w := PackedFloat32Array()
	w.resize(b.size())
	w.fill(0.0)
	for i in range(d, b.size()):
		w[i] = b[i - d] + fb * w[i - d]
	return _mix(b, w, mix)


func _clip(b: PackedFloat32Array, drive: float) -> PackedFloat32Array:
	for i in b.size():
		b[i] = tanh(b[i] * drive)
	return b


## Crossfades the last part of `b` (past `sec`) into its start, so it loops.
func _loopify(b: PackedFloat32Array, sec: float) -> PackedFloat32Array:
	var n := int(sec * SR)
	var xf := b.size() - n
	for i in xf:
		var k := float(i) / xf
		b[i] = b[i] * k + b[n + i] * (1.0 - k)
	b.resize(n)
	return b


## Mixes mono stems [buffer, gain, pan] into [left, right], with a shared
## reverb at `wet` and stems [buffer, gain, delay] that ping-pong between sides.
func _stereo(sec: float, stems: Array, wet: float, pingpong := []) -> Array:
	var l := _buf(sec)
	var r := _buf(sec)
	var send := _buf(sec)
	for st: Array in stems:
		var b: PackedFloat32Array = st[0]
		var gl: float = st[1] * cos((st[2] + 1.0) * PI / 4.0) * sqrt(2.0)
		var gr: float = st[1] * sin((st[2] + 1.0) * PI / 4.0) * sqrt(2.0)
		for i in mini(b.size(), l.size()):
			l[i] += b[i] * gl
			r[i] += b[i] * gr
			send[i] += b[i] * st[1]
	for st: Array in pingpong:
		var b: PackedFloat32Array = st[0]
		var g: float = st[1]
		var d := int(st[2] * SR)
		var odd := _buf(sec)
		var even := _buf(sec)
		for i in mini(b.size(), l.size()):
			if i >= d:
				odd[i] = b[i - d] + 0.45 * even[i - d]
				even[i] = 0.45 * odd[i - d]
			l[i] += (b[i] + odd[i] * 0.6) * g
			r[i] += (b[i] + even[i] * 0.6) * g
			send[i] += b[i] * g
	var rv := _reverb(send)
	for i in l.size():
		l[i] += rv[0][i] * wet
		r[i] += rv[1][i] * wet
	return [l, r]


## A small Schroeder reverb: four damped combs, then two allpasses; the right
## side's delays are a little longer.
func _reverb(src: PackedFloat32Array) -> Array:
	var outs := []
	var n := src.size()
	for ch in 2:
		var o := PackedFloat32Array()
		o.resize(n)
		o.fill(0.0)
		for dl: int in [1116, 1277, 1422, 1617]:
			var line := PackedFloat32Array()
			line.resize(dl + ch * 23)
			line.fill(0.0)
			var size := line.size()
			var idx := 0
			var store := 0.0
			for i in n:
				var y := line[idx]
				store = y * 0.7 + store * 0.3
				line[idx] = src[i] * 0.06 + store * 0.84
				idx += 1
				if idx >= size:
					idx = 0
				o[i] += y
		for dl: int in [556, 341]:
			var line := PackedFloat32Array()
			line.resize(dl + ch * 23)
			line.fill(0.0)
			var size := line.size()
			var idx := 0
			for i in n:
				var y := line[idx]
				var x := o[i]
				o[i] = y - x
				line[idx] = x + y * 0.5
				idx += 1
				if idx >= size:
					idx = 0
		outs.append(o)
	return outs


## Folds everything past `sec` back onto the start, for a seamless loop.
func _fold(lr: Array, sec: float) -> Array:
	var n := int(sec * SR)
	for ch in 2:
		var b: PackedFloat32Array = lr[ch]
		for i in range(n, b.size()):
			b[i - n] += b[i]
		b.resize(n)
		lr[ch] = b
	return lr


func _norm(b: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var m := 0.0
	for x in b:
		m = maxf(m, absf(x))
	if m > 0.0:
		var g := peak / m
		for i in b.size():
			b[i] *= g
	return b


func _wav(name: String, b: PackedFloat32Array) -> void:
	_save(OUT + name + ".wav", [_norm(b, 0.9)])


## Writes a stereo pair through a temporary WAV into Ogg Vorbis.
func _ogg(name: String, lr: Array) -> void:
	var m := 0.0
	for ch in 2:
		for x in lr[ch]:
			m = maxf(m, absf(x))
	for ch in 2:
		var b: PackedFloat32Array = lr[ch]
		for i in b.size():
			b[i] = tanh(b[i] / m * 1.1) / tanh(1.1) * 0.9
		lr[ch] = b
	var wav := ProjectSettings.globalize_path("user://%s.wav" % name)
	_save(wav, lr)
	var out := []
	var code := OS.execute("ffmpeg", ["-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "5",
		ProjectSettings.globalize_path(OUT + name + ".ogg")], out, true)
	DirAccess.remove_absolute(wav)
	if code != 0:
		push_error("ffmpeg failed for %s: %s" % [name, "".join(out)])


func _save(path: String, chans: Array) -> void:
	var stereo := chans.size() == 2
	var l: PackedFloat32Array = chans[0]
	var r: PackedFloat32Array = chans[1] if stereo else l
	var step := 4 if stereo else 2
	var data := PackedByteArray()
	data.resize(l.size() * step)
	for i in l.size():
		data.encode_s16(i * step, int(clampf(l[i], -1.0, 1.0) * 32767.0))
		if stereo:
			data.encode_s16(i * step + 2, int(clampf(r[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = stereo
	w.data = data
	var err := w.save_to_wav(path)
	if err != OK:
		push_error("couldn't save %s: %s" % [path, error_string(err)])
