extends RefCounted
## Polls local keyboards and gamepads into one small state per device, so the
## game never touches Input directly. Call poll() once per tick.

const InputFrame = preload("res://scripts/sim/input_frame.gd")
const Settings = preload("res://scripts/settings.gd")

const Pads = preload("res://scripts/input/pads.gd")

## Enough gamepads for every seat of a 4v4.
const PADS := 8
const DEVICES := ["kb1", "kb2", "pad0", "pad1", "pad2", "pad3", "pad4", "pad5", "pad6", "pad7"]
## A packet holds every device's state in InputFrame's 5-byte layout, with
## JOIN added to the button byte. It is what a machine sends the host.
const PACKET_BYTES := (2 + PADS) * InputFrame.UNIT_BYTES
const STICK_DEADZONE := 0.25
const AIM_DEADZONE := 0.4
## Fire is under the same thumb as the right stick, so the aim stays this many
## ticks after the stick is let go. Meanwhile it takes a firmer push to aim
## anew, or the stick springing back past its middle would turn the aim round.
const AIM_HOLD := 30
const AIM_AGAIN := 0.7

## The device that plays this machine's own seat. That seat is the packet's
## first place, "kb1" to the host whatever is in it: when a gamepad leads, it
## and the first keyboard trade places in the packet.
var lead := "kb1"
## Whether `lead` can ask for a seat like every other device: in a local game
## Player 1 may have started without one.
var lead_joins := false

var _pad_ids: Array = [] # Godot's id for the gamepad in each of our places, or -1
var _pad_serials: Array = [] # and its serial number, "" if it has none; kept while it's unplugged
var _aims := {} # Godot's pad id -> [aim, ticks since the stick was let go]
var _cur: Dictionary = {}
var _prev: Dictionary = {}
# For each seat in the packet, so a new jump press shows while another is held:
var _jump_keys: Array = [] # the jump keys down in the last packet
var _jump_sent: Array = [] # whether the last packet said jump
var _jump_again: Array = [] # a press is still to be sent, after a tick's gap


func _init() -> void:
	for d in DEVICES:
		_cur[d] = _blank()
		_prev[d] = _blank()
		_jump_keys.append([])
		_jump_sent.append(false)
		_jump_again.append(false)
	for i in PADS:
		_pad_ids.append(-1)
		_pad_serials.append("")


func poll() -> void:
	_place_pads()
	for d in DEVICES:
		_prev[d] = _cur[d]
		_cur[d] = _read(d)


func state(device: String) -> Dictionary:
	return _cur[device]


## Give each connected gamepad a place, which it keeps until it's unplugged.
## One that comes back goes where it was, if we can tell it's the same one;
## any other takes over a place somebody left, so a flat pad can be swapped.
func _place_pads() -> void:
	var ids := _connected()
	for i in PADS:
		if not ids.has(_pad_ids[i]):
			_pad_ids[i] = -1
	for id: int in ids:
		if _pad_ids.has(id):
			continue
		var serial: String = Pads.info(id).get("serial_number", "")
		var at := -1
		for i in PADS:
			if serial != "" and _pad_ids[i] < 0 and _pad_serials[i] == serial:
				at = i
		if at < 0 and id < PADS and _pad_ids[id] < 0:
			at = id
		if at < 0:
			at = _pad_ids.find(-1)
		if at < 0:
			return # more than PADS
		_pad_ids[at] = id
		_pad_serials[at] = serial


## Our name for the gamepad Godot calls `id`, or "" if it has no place.
func pad_device(id: int) -> String:
	_place_pads()
	var at := _pad_ids.find(id)
	return "pad%d" % at if at >= 0 else ""


## What the gamepad in `device`'s place is: "Xbox", "Joy-Con R".
func pad_label(device: String) -> String:
	return Pads.label(_pad_ids[int(device.substr(3))])


func plugged(device: String) -> bool:
	return device.begins_with("kb") or _pad_ids[int(device.substr(3))] >= 0


## Godot's id for gamepad `device`, or -1.
func pad_id(device: String) -> int:
	return _pad_ids[int(device.substr(3))]


## The way `device`'s stick or d-pad was pushed this tick, if it wasn't already
## that way: (-1, 0) for left and so on.
func flicked(device: String) -> Vector2i:
	var way := _way(_cur[device]["move"])
	return way if way != _way(_prev[device]["move"]) else Vector2i.ZERO


static func _way(move: Vector2) -> Vector2i:
	if move.length() < 0.6:
		return Vector2i.ZERO
	return Vector2i(int(signf(move.x)), 0) if absf(move.x) > absf(move.y) else Vector2i(0, int(signf(move.y)))


## Where `device` goes in the packet; see `lead`.
func place(device: String) -> int:
	if device == lead:
		return 0
	return DEVICES.find(lead if device == DEVICES[0] else device)


## True on the tick `device` asks for a seat. The first keyboard has no join
## key, so when it doesn't lead it joins with jump, like a gamepad.
func wants_seat(device: String) -> bool:
	return (device != lead or lead_joins) and pressed(device, "jump" if device == DEVICES[0] else "join")


## True on the tick `device` goes from untouched to touched.
func touched(device: String) -> bool:
	return _active(_cur[device]) and not _active(_prev[device])


func _active(s: Dictionary) -> bool:
	return s["move"] != Vector2.ZERO or s["jump"] or s["action"] or s["beam"] or s["shield"]


## True on the tick `key` went down. Keys: jump, action, beam, shield, join.
func pressed(device: String, key: String) -> bool:
	return _cur[device][key] and not _prev[device][key]


## This tick's state of every device, packed for the host. With `solo`,
## nobody else at this machine can join: every device drives its one seat,
## so a stray Enter or gamepad press can't add a player.
func packet(solo := false) -> PackedByteArray:
	var p := blank_packet()
	if solo:
		_put(p, 0, _merged(), false)
		return p
	for d: String in DEVICES:
		var s: Dictionary = _cur[d]
		_put(p, place(d), s, (d != lead or lead_joins) and s["jump" if d == DEVICES[0] else "join"])
	return p


func _put(p: PackedByteArray, i: int, s: Dictionary, join: bool) -> void:
	InputFrame.put(p, i, s)
	var o := i * InputFrame.UNIT_BYTES + 4
	p[o] = p[o] & ~InputFrame.JUMP | (InputFrame.JUMP if _jump(i, s) else 0) | (InputFrame.JOIN if join else 0)


## Whether to send jump as held for seat `i`. The sim jumps when jump goes
## from up to down, so with one jump key held (W and Up move as well), pressing
## another would do nothing. Such a press lets go for one packet, then holds.
func _jump(i: int, s: Dictionary) -> bool:
	var fresh := false
	for k in s["jump_keys"]:
		fresh = fresh or not _jump_keys[i].has(k)
	_jump_keys[i] = s["jump_keys"]
	var down: bool = s["jump"] or _jump_again[i]
	_jump_again[i] = fresh and _jump_sent[i]
	if _jump_again[i]:
		down = false
	_jump_sent[i] = down
	return down


## Every device's state as one player's: sticks add up, buttons combine.
func _merged() -> Dictionary:
	var out := _blank()
	for d in DEVICES:
		var s: Dictionary = _cur[d]
		out["move"] += s["move"]
		if out["aim"] == Vector2.ZERO:
			out["aim"] = s["aim"]
		for k in ["jump", "action", "beam", "shield"]:
			out[k] = out[k] or s[k]
		for k in s["jump_keys"]:
			out["jump_keys"].append([d, k])
	out["move"] = out["move"].limit_length(1.0)
	return out


static func blank_packet() -> PackedByteArray:
	var p := PackedByteArray()
	p.resize(PACKET_BYTES)
	return p


func _blank() -> Dictionary:
	return {
		"move": Vector2.ZERO, "aim": Vector2.ZERO,
		"jump": false, "action": false, "beam": false, "shield": false, "join": false,
		"jump_keys": [], # which of the keys or buttons bound to jump are down
	}


func _read(device: String) -> Dictionary:
	if device.begins_with("kb"):
		return _keys(device)
	return _pad(_pad_ids[int(device.substr(3))])


## A keyboard player, through the key bindings in Settings.
func _keys(device: String) -> Dictionary:
	var s := _blank()
	s["move"] = Vector2(
		float(_any(Settings.keys(device, "right"))) - float(_any(Settings.keys(device, "left"))),
		float(_any(Settings.keys(device, "down"))) - float(_any(Settings.keys(device, "up"))))
	s["jump_keys"] = Settings.keys(device, "jump").filter(func(k: int) -> bool: return Input.is_physical_key_pressed(k))
	s["jump"] = not s["jump_keys"].is_empty()
	s["action"] = _any(Settings.keys(device, "action"))
	s["beam"] = _any(Settings.keys(device, "beam"))
	s["shield"] = _any(Settings.keys(device, "shield"))
	# Only the second keyboard has a join key: the first is always seated.
	s["join"] = Settings.DEFAULT_KEYS[device].has("join") and _any(Settings.keys(device, "join"))
	return s


func _pad(id: int) -> Dictionary:
	var s := _blank()
	if id < 0:
		return s
	var move := Vector2(Input.get_joy_axis(id, JOY_AXIS_LEFT_X), Input.get_joy_axis(id, JOY_AXIS_LEFT_Y))
	if move.length() < STICK_DEADZONE:
		move = Vector2.ZERO
	move.x += float(_held(id, "right")) - float(_held(id, "left"))
	move.y += float(_held(id, "down")) - float(_held(id, "up"))
	s["move"] = move.limit_length(1.0)
	var aim := Vector2(Input.get_joy_axis(id, JOY_AXIS_RIGHT_X), Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y))
	s["aim"] = _held_aim(id, aim)
	for k in ["jump", "action", "beam", "shield"]:
		s[k] = _held(id, k)
	s["jump_keys"] = Settings.keys("pad", "jump").filter(func(b: int) -> bool: return _button_held(id, b))
	s["join"] = s["jump"] # Start is pause, handled by the menus
	return s


func _held_aim(id: int, stick: Vector2) -> Vector2:
	var last: Array = _aims.get(id, [Vector2.ZERO, 0])
	var letting_go: bool = last[1] > 0 or stick.dot(last[0]) < 0.0
	if stick.length() >= (AIM_AGAIN if letting_go else AIM_DEADZONE):
		_aims[id] = [stick.normalized(), 0]
	elif last[0] != Vector2.ZERO:
		_aims[id] = [last[0], last[1] + 1]
		if last[1] >= AIM_HOLD:
			_aims.erase(id)
	return _aims[id][0] if _aims.has(id) else Vector2.ZERO


func _connected() -> Array:
	return Pads.ids()


## True if anything bound to `action` in Settings is held on gamepad `id`.
func _held(id: int, action: String) -> bool:
	for b: int in Settings.keys("pad", action):
		if _button_held(id, b):
			return true
	return false


func _button_held(id: int, b: int) -> bool:
	if b == Settings.PAD_LT or b == Settings.PAD_RT:
		var instead := Pads.trigger_button(id, b)
		if instead >= 0: # unless the player gave that button a job of its own
			return not _bound(instead) and Input.is_joy_button_pressed(id, instead)
		return Input.get_joy_axis(id, JOY_AXIS_TRIGGER_LEFT if b == Settings.PAD_LT else JOY_AXIS_TRIGGER_RIGHT) > 0.5
	if Pads.is_trigger(id, b) and not _bound(b):
		return false
	return Input.is_joy_button_pressed(id, Pads.button_at(id, b))


## Whether the player bound an action to gamepad button `b` in Settings. The
## defaults don't count: on a single Joy-Con the shoulders are the triggers
## first, so the shield, on LB by default, is only on its face button there.
func _bound(b: int) -> bool:
	for action: String in Settings.DEFAULT_KEYS["pad"]:
		var keys := Settings.keys("pad", action)
		if keys.has(b) and keys != Settings.DEFAULT_KEYS["pad"][action]:
			return true
	return false


func _any(keys: Array) -> bool:
	for k in keys:
		if Input.is_physical_key_pressed(k):
			return true
	return false
