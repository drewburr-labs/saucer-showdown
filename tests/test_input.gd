extends SceneTree
## Jump presses while another jump key is held. Gamepad bindings: the defaults, a faked gamepad read through them,
## rebinding on the settings page with a gamepad, and the F1 help naming
## whatever is bound. Uses a scratch settings
## file, so the player's own settings are never touched.
##   godot --headless --path . --script tests/test_input.gd

const Watchdog = preload("res://tests/watchdog.gd")
const Settings = preload("res://scripts/settings.gd")
const LocalInput = preload("res://scripts/input/local_input.gd")
const InputFrame = preload("res://scripts/sim/input_frame.gd")
const SettingsPage = preload("res://scripts/ui/settings_page.gd")
const Pads = preload("res://scripts/input/pads.gd")
const Hud = preload("res://scripts/view/hud.gd")

const SCRATCH := "user://test_input_settings.cfg"
const PAD := 0

## Fails the run, saying where it was, if it takes longer than this; a normal
## run takes under a second.
const TIME_LIMIT := 10

var _failed := 0
var _last := "" # the last check, for the watchdog to name
var _watchdog: Watchdog


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_watchdog = Watchdog.new(TIME_LIMIT, func() -> String: return "after the check \"%s\"" % _last)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	Settings.path = SCRATCH
	Settings._cfg = null
	Settings._keys.clear()

	print("defaults")
	_check(Settings.key_names("pad", Settings.keys("pad", "action")) == "B / RT", "fire is B / RT")
	_check(Settings.key_names("pad", Settings.keys("pad", "beam")) == "X / LT", "beam is X / LT")
	_check(Settings.key_names("pad", Settings.keys("pad", "shield")) == "Y / LB", "shield is Y / LB")
	_check(Settings.key_names("kb1", Settings.keys("kb1", "jump")) == "Space / W", "keyboard names unchanged")

	print("a gamepad reads through its bindings")
	Pads.fake[PAD] = ["Xbox One Controller", {}] # its buttons and axes come from the events sent here
	var input := LocalInput.new()
	_button(JOY_BUTTON_A, true)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_button(JOY_BUTTON_LEFT_SHOULDER, true)
	_button(JOY_BUTTON_DPAD_LEFT, true)
	input.poll()
	var s := input.state("pad0")
	_check(s["jump"] and s["join"], "A jumps and joins")
	_check(s["action"], "right trigger fires")
	_check(s["shield"], "left bumper raises the shield")
	_check(input.packet(true)[4] & InputFrame.SHIELD != 0, "and it goes in the packet")
	_check(s["move"].x < -0.9, "d-pad left moves left")
	_check(not s["beam"], "nothing else held")
	_button(JOY_BUTTON_A, false)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_button(JOY_BUTTON_LEFT_SHOULDER, false)
	_button(JOY_BUTTON_DPAD_LEFT, false)

	print("rebinding with a gamepad on the settings page")
	var page := SettingsPage.new()
	root.add_child(page)
	page.open()
	page._start_rebind("pad.jump")
	_check(page._key_btns["pad.jump"].text == "Press a button…", "cell waits for a button")
	_axis(JOY_AXIS_LEFT_X, -1.0) # a stick nudge binds nothing
	_check(page._rebinding == "pad.jump", "stick doesn't bind")
	_key(KEY_Q) # nor does a key, on a gamepad cell
	_check(page._rebinding == "pad.jump", "key doesn't bind a gamepad cell")
	_button(JOY_BUTTON_Y, true)
	_button(JOY_BUTTON_Y, false)
	_check(page._rebinding == "", "a button finishes it")
	_check(Settings.keys("pad", "jump") == [JOY_BUTTON_Y], "jump is now Y")
	_check(page._key_btns["pad.jump"].text == "Y", "cell shows Y")

	page._start_rebind("pad.beam")
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	_check(Settings.keys("pad", "beam") == [Settings.PAD_LT], "a trigger binds")

	page._start_rebind("pad.action")
	_button(JOY_BUTTON_START, true)
	_button(JOY_BUTTON_START, false)
	_check(page._rebinding == "", "Start cancels")
	_check(Settings.keys("pad", "action") == [JOY_BUTTON_B, Settings.PAD_RT], "cancelled cell keeps its binding")

	page._start_rebind("kb1.jump")
	_button(JOY_BUTTON_X, true)
	_button(JOY_BUTTON_X, false)
	_check(page._rebinding == "kb1.jump", "a button doesn't bind a keyboard cell")
	_key(KEY_E)
	_check(Settings.keys("kb1", "jump") == [KEY_E], "a key does")

	print("the new bindings drive the gamepad, and survive a reload")
	Settings._cfg = null
	Settings._keys.clear()
	_check(Settings.keys("pad", "jump") == [JOY_BUTTON_Y], "saved")
	_button(JOY_BUTTON_A, true)
	input.poll()
	_check(not input.state("pad0")["jump"], "A no longer jumps")
	_button(JOY_BUTTON_A, false)
	_button(JOY_BUTTON_Y, true)
	input.poll()
	_check(input.state("pad0")["jump"], "Y jumps")
	_button(JOY_BUTTON_Y, false)

	print("a jump press counts while another jump key is held")
	Settings.reset_keys()
	# W and Up move as well as jump, so they're often down when Space is pressed.
	_check(_presses([KEY_W, KEY_D], [KEY_SPACE], true) == 1, "Space jumps with W held")
	_check(_presses([KEY_UP, KEY_RIGHT], [KEY_SPACE], true) == 1, "Space jumps with the Up arrow held")
	_check(_presses([KEY_W, KEY_D], [KEY_SPACE], false) == 1, "and with more players allowed")
	_check(_presses([KEY_A], [KEY_SPACE], true) == 1, "one press is one jump with no jump key held")
	_check(_presses([KEY_W], [KEY_D], true) == 0, "a key that doesn't jump adds none")

	_eight_pads()

	print("reset")
	Settings.reset_keys()
	_check(Settings.keys("pad", "jump") == [JOY_BUTTON_A], "back to A")

	print("F1 help names the current bindings")
	var hud := Hud.new()
	var help := hud._help()
	_check(help[0][1] == "WASD move  ·  Space jump  ·  J fire / use  ·  K tractor beam  ·  L shield", "P1 defaults")
	_check(help[1][1] == "Arrows move  ·  Up jump  ·  . fire / use  ·  / tractor beam  ·  , shield  ·  Enter join", "P2 defaults")
	_check(help[2][1] == "Stick move  ·  right stick aim  ·  A jump / join  ·  B fire / use  ·  X tractor beam  ·  Y shield  ·  Start menu", "Pad defaults")
	for a: Array in [["up", KEY_I], ["left", KEY_J], ["down", KEY_K], ["right", KEY_L], ["action", KEY_U]]:
		Settings.set_keys("kb1", a[0], [a[1]])
	Settings.set_keys("kb2", "up", [KEY_KP_8])
	Settings.set_keys("kb2", "beam", [KEY_SEMICOLON])
	Settings.set_keys("pad", "jump", [JOY_BUTTON_LEFT_SHOULDER])
	Settings.set_keys("pad", "action", [Settings.PAD_LT])
	help = hud._help()
	_check(help[0][1].begins_with("IJKL move  ·  Space jump  ·  U fire / use"), "P1 rebound: " + help[0][1])
	_check(help[1][1].begins_with("Kp 8 / Left / Down / Right move  ·  Up jump  ·  . fire / use  ·  ; tractor beam"), "P2 rebound: " + help[1][1])
	_check(help[2][1].begins_with("Stick move  ·  right stick aim  ·  LB jump / join  ·  LT fire / use"), "Pad rebound: " + help[2][1])
	hud.free()
	Settings.reset_keys()

	page.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	print("ALL TESTS PASSED" if _failed == 0 else "%d FAILED" % _failed)
	_watchdog.stop()
	quit(1 if _failed > 0 else 0)


## A pad of each kind, as Godot names them, twice over. Ids needn't start at 0.
func _eight_pads() -> void:
	print("eight gamepads of four kinds")
	Pads.fake.clear()
	Settings.reset_keys()
	var kinds := [
		["Xbox One Controller", {"vendor_id": "1118", "product_id": "746"}],
		["PS3 Controller", {"vendor_id": "1356", "product_id": "616"}],
		["PS4 Controller", {"vendor_id": "1356", "product_id": "2508"}],
		["Nintendo Switch Pro Controller", {"vendor_id": "1406", "product_id": "8201"}],
	]
	for i in 8:
		var about: Dictionary = kinds[i % 4][1].duplicate()
		about["serial_number"] = "s%d" % i
		Pads.fake[i + 3] = [kinds[i % 4][0], about]
	_check(Pads.kinds() == [Pads.Kind.XBOX, Pads.Kind.PS3, Pads.Kind.PS, Pads.Kind.SWITCH], "each kind is told apart")
	_check(Pads.kind_of("Sony PLAYSTATION(R)3 Controller", {}) == Pads.Kind.PS3 and Pads.kind_of("DualShock 4", {}) == Pads.Kind.PS, "by name too")
	var input := LocalInput.new()
	input.poll()
	var places := {}
	for id: int in Pads.fake:
		places[input.pad_device(id)] = id
	_check(places.size() == 8 and not places.has(""), "all eight have a place (%s)" % [places])
	var right := 0
	for d: String in places:
		var jump := JOY_BUTTON_B if Pads.kind(places[d]) == Pads.Kind.SWITCH else JOY_BUTTON_A
		_button_on(places[d], jump, true)
		input.poll()
		var p := input.packet()
		var alone := true
		for o: String in LocalInput.DEVICES:
			alone = alone and (p[input.place(o) * InputFrame.UNIT_BYTES + 4] == (InputFrame.JUMP | InputFrame.JOIN if o == d else 0))
		right += int(alone)
		_button_on(places[d], jump, false)
		input.poll()
		input.packet()
	_check(right == 8, "each one's A or Cross (a Switch pad's is on the right) jumps and joins for it alone (%d)" % right)

	var a := input.pad_device(4)
	var b := input.pad_device(5)
	var four: Array = Pads.fake[4]
	var five: Array = Pads.fake[5]
	Pads.fake.erase(4)
	Pads.fake.erase(5)
	input.poll()
	Pads.fake[4] = five # back in the other order, so Godot swaps their ids
	Pads.fake[5] = four
	input.poll()
	_check(input.pad_device(5) == a and input.pad_device(4) == b, "two that drop out and come back keep their places")

	input.lead = "pad2"
	_check(input.place("pad2") == 0 and input.place("kb1") == LocalInput.DEVICES.find("pad2"), "a gamepad that leads trades places with the keyboard")
	_key_to(KEY_SPACE, true)
	input.poll()
	_check(input.packet()[input.place("kb1") * InputFrame.UNIT_BYTES + 4] & InputFrame.JOIN != 0, "which then joins with jump")
	_key_to(KEY_SPACE, false)

	var hud := Hud.new()
	var help := hud._help()
	_check(help[2] == ["Xbox", "Stick move  ·  right stick aim  ·  A jump / join  ·  B fire / use  ·  X tractor beam  ·  Y shield  ·  Start menu"], "help for Xbox")
	_check(help[3] == ["PS3", "Stick move  ·  right stick aim  ·  Cross jump / join  ·  Circle fire / use  ·  Square tractor beam  ·  Triangle shield  ·  Start menu"], "for PS3")
	_check(help[4] == ["PS4", "Stick move  ·  right stick aim  ·  Cross jump / join  ·  Circle fire / use  ·  Square tractor beam  ·  Triangle shield  ·  Options menu"], "for PS4")
	_check(help[5] == ["Switch", "Stick move  ·  right stick aim  ·  A jump / join  ·  B fire / use  ·  Y tractor beam  ·  X shield  ·  Plus menu"], "for Switch")
	_check(Hud._bound("pad", "jump") == "A / Cross", "one-line prompts name every kind")
	hud.free()
	Pads.fake.clear()

	print("a single Joy-Con, and pads that already go by the label")
	Pads.fake[0] = ["Nintendo Switch Joy-Con (R)", {"vendor_id": "1406", "product_id": "8199"}]
	Pads.fake[1] = ["Nintendo SNES Controller", {"vendor_id": "1406", "product_id": "8215"}]
	# Sideways, Godot's X (left) is the button marked B, and its B (right) the one marked X.
	_check(Pads.kind(0) == Pads.Kind.JOYCON_R and Pads.button_at(0, JOY_BUTTON_A) == JOY_BUTTON_A
			and Pads.button_at(0, JOY_BUTTON_B) == JOY_BUTTON_X and Pads.button_at(0, JOY_BUTTON_X) == JOY_BUTTON_B, "a sideways right Joy-Con goes by its letters")
	_check(Pads.button_name(JOY_BUTTON_B, Pads.Kind.JOYCON_R) == "B", "and is named by them")
	Pads.fake[2] = ["Nintendo Switch Joy-Con (L)", {"vendor_id": "1406", "product_id": "8198"}]
	_check(Pads.kind(2) == Pads.Kind.JOYCON_L and Pads.button_at(2, JOY_BUTTON_B) == JOY_BUTTON_B, "a left one goes by position")
	_check(Pads.button_at(1, JOY_BUTTON_A) == JOY_BUTTON_A, "an SNES pad's A isn't swapped twice")
	input = LocalInput.new()
	for id: int in [0, 2]:
		var on: String = Pads.KIND_NAMES[Pads.kind(id)]
		_check(_does(input, id, JOY_BUTTON_RIGHT_SHOULDER) == ["action"], "SR fires, and only that, on a " + on)
		_check(_does(input, id, JOY_BUTTON_LEFT_SHOULDER) == ["beam"], "SL beams, and only that, on a " + on)
		_check(_does(input, id, JOY_BUTTON_Y) == ["shield"], "its top button raises the shield on a " + on)
		_check(Pads.button_name(Pads.RT, Pads.kind(id)) == "SR" and Pads.button_name(Pads.LT, Pads.kind(id)) == "SL", "and they're named so")
	_check(_does(input, 1, JOY_BUTTON_LEFT_SHOULDER) == ["shield"], "the left bumper raises it on a pad with triggers")
	_check(_does(input, 1, JOY_BUTTON_RIGHT_SHOULDER) == [], "a pad with triggers keeps its shoulders out of it")
	Settings.set_keys("pad", "jump", [JOY_BUTTON_RIGHT_SHOULDER])
	_check(_does(input, 0, JOY_BUTTON_RIGHT_SHOULDER) == ["jump"], "SR bound to jump only jumps")
	Settings.set_keys("pad", "shield", [JOY_BUTTON_LEFT_SHOULDER])
	_check(_does(input, 0, JOY_BUTTON_LEFT_SHOULDER) == ["shield"], "SL bound to the shield only shields")
	Settings.reset_keys()
	Pads.fake.clear()

	print("what each gamepad is called")
	for c: Array in [
		["Xbox One Controller", 0x045e, 0x02ea, "Xbox"], ["XInput Gamepad", 0, 0, "Xbox"], ["PS3 Controller", 0x054c, 0x0268, "PS3"],
		["PS4 Controller", 0x054c, 0x09cc, "PS4"], ["DualSense Wireless Controller", 0x054c, 0x0ce6, "PS5"], ["PS5 Controller", 0, 0, "PS5"],
		["Nintendo Switch Joy-Con (R)", 0x057e, 0x2007, "Joy-Con R"], ["Nintendo Switch Joy-Con (L)", 0x057e, 0x2006, "Joy-Con L"],
		["Nintendo Switch Pro Controller", 0x057e, 0x2009, "Switch Pro"], ["Nintendo SNES Controller", 0x057e, 0x2017, "SNES"],
		["8BitDo Pro 2", 0x2dc8, 0x6003, "8BitDo Pro 2"], ["USB Gamepad", 0x0079, 0x0011, "Gamepad"], ["", 0, 0, "Gamepad"],
	]:
		var called := Pads.label_of(c[0], {"vendor_id": str(c[1]), "product_id": str(c[2])})
		_check(called == c[3], "\"%s\" is \"%s\" (%s)" % [c[0], c[3], called])

	print("the right stick aims, and holds while the thumb moves to fire")
	Pads.fake[PAD] = ["Nintendo Switch Pro Controller", {"vendor_id": "1406", "product_id": "8201"}]
	input = LocalInput.new()
	_axis(JOY_AXIS_RIGHT_Y, -1.0)
	input.poll()
	_check(input.state("pad0")["aim"] == Vector2.UP, "pushed up, it aims up")
	_axis(JOY_AXIS_RIGHT_Y, 0.5) # springs back past the middle
	input.poll()
	_axis(JOY_AXIS_RIGHT_Y, 0.0)
	_button(JOY_BUTTON_A, true) # Godot's A is a Switch pad's B: fire
	input.poll()
	var frame := input.packet()
	var at := input.place("pad0") * InputFrame.UNIT_BYTES
	_check(frame.decode_s8(at + 3) == -127 and frame[at + 4] & InputFrame.ACTION != 0, "let go, it still aims up as fire is pressed")
	_button(JOY_BUTTON_A, false)
	_axis(JOY_AXIS_RIGHT_X, 1.0)
	input.poll()
	_check(input.state("pad0")["aim"] == Vector2.RIGHT, "a new push aims anew at once")
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	for i in LocalInput.AIM_HOLD + 1:
		input.poll()
	_check(input.state("pad0")["aim"] == Vector2.ZERO, "and the aim lets go in the end")
	Pads.fake.clear()


## Which of jump, action, beam and shield holding button `b` on pad `id` does.
func _does(input: LocalInput, id: int, b: JoyButton) -> Array:
	_button_on(id, b, true)
	input.poll()
	var s := input.state(input.pad_device(id))
	_button_on(id, b, false)
	return ["jump", "action", "beam", "shield"].filter(func(k: String) -> bool: return s[k])


func _button_on(id: int, b: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = id
	e.button_index = b
	e.pressed = down
	_send(e)


## How many new jump presses the sim sees each time `keys` are tapped with
## `held` already down. Taps three times; -1 if they don't all come out the same.
func _presses(held: Array, keys: Array, solo: bool) -> int:
	var input := LocalInput.new()
	for k: Key in held:
		_key_to(k, true)
	var down := false
	for i in 3:
		input.poll()
		down = input.packet(solo)[4] & InputFrame.JUMP != 0
	var counts := []
	for tap in 3:
		var n := 0
		for i in 8:
			if i == 0 or i == 4:
				for k: Key in keys:
					_key_to(k, i == 0)
			input.poll()
			var now := input.packet(solo)[4] & InputFrame.JUMP != 0
			n += int(now and not down)
			down = now
		counts.append(n)
	for k: Key in held:
		_key_to(k, false)
	return counts[0] if counts.count(counts[0]) == 3 else -1


func _key_to(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = down
	_send(e)


func _send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _button(b: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = PAD
	e.button_index = b
	e.pressed = down
	_send(e)


func _axis(a: JoyAxis, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = PAD
	e.axis = a
	e.axis_value = v
	_send(e)


func _key(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = true
	_send(e)
	e = e.duplicate()
	e.pressed = false
	_send(e)


func _check(cond: bool, what: String) -> void:
	_last = what
	print("  %s  %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_failed += 1
