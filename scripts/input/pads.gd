extends RefCounted
## The gamepads plugged in, and what their buttons are called. Godot reports
## every pad's buttons by where they are, under Xbox names: JOY_BUTTON_A is the
## bottom face button, which a PlayStation pad calls Cross. So every pad plays
## the same and only the names shown differ, but for a Switch pad's A and B:
## Switch players expect A to accept and B to go back, and they sit elsewhere.
## button_at() trades buttons so the game's A and B are the ones marked so.

## PS is a PS4 or PS5 pad, the JOYCONs single ones held sideways. Anything
## unknown counts as XBOX.
enum Kind { XBOX, PS3, PS, SWITCH, JOYCON_L, JOYCON_R }
const KIND_NAMES := ["Xbox", "PS3", "PS4", "Switch", "Joy-Con L", "Joy-Con R"]

## Triggers are axes, not buttons; bindings name them with these.
const LT := 100
const RT := 101

const VENDOR_SONY := 0x054c
const VENDOR_NINTENDO := 0x057e
const VENDOR_MICROSOFT := 0x045e
const PRODUCT_DS3 := 0x0268
const PRODUCTS_PS5 := [0x0ce6, 0x0df2] # DualSense and DualSense Edge
const PRODUCT_JOYCON_LEFT := 0x2006
const PRODUCT_JOYCON_RIGHT := 0x2007
## Nintendo's pads whose A and B Godot reports by position: a pair of Joy-Cons
## and the Pro Controllers. Its remakes of old pads already go by the label.
const AB_BY_POSITION := [0x2008, 0x2009, 0x2069]

## What Nintendo's pads are called in label(), by product.
const NINTENDO_LABELS := {
	PRODUCT_JOYCON_LEFT: "Joy-Con L", PRODUCT_JOYCON_RIGHT: "Joy-Con R", 0x2008: "Joy-Con pair", 0x2009: "Switch Pro",
	0x2066: "Joy-Con 2 R", 0x2067: "Joy-Con 2 L", 0x2068: "Joy-Con 2 pair", 0x2069: "Switch 2 Pro",
}

## Short names for the buttons, by JOY_BUTTON_* index.
const NAMES := ["A", "B", "X", "Y", "Back", "Guide", "Start", "L3", "R3", "LB", "RB",
		"D-pad up", "D-pad down", "D-pad left", "D-pad right", "Misc", "Paddle 1", "Paddle 2",
		"Paddle 3", "Paddle 4", "Touchpad"]
const PS_NAMES := {
	JOY_BUTTON_A: "Cross", JOY_BUTTON_B: "Circle", JOY_BUTTON_X: "Square", JOY_BUTTON_Y: "Triangle",
	JOY_BUTTON_BACK: "Share", JOY_BUTTON_GUIDE: "PS", JOY_BUTTON_START: "Options",
	JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1", LT: "L2", RT: "R2",
}
const SWITCH_NAMES := {
	JOY_BUTTON_X: "Y", JOY_BUTTON_Y: "X",
	JOY_BUTTON_BACK: "Minus", JOY_BUTTON_GUIDE: "Home", JOY_BUTTON_START: "Plus",
	JOY_BUTTON_LEFT_SHOULDER: "L", JOY_BUTTON_RIGHT_SHOULDER: "R", LT: "ZL", RT: "ZR",
}

## The left one's buttons have arrows, which turn with it, so they go by where
## they are.
const JOYCON_L_NAMES := {
	JOY_BUTTON_A: "Bottom", JOY_BUTTON_B: "Right", JOY_BUTTON_X: "Left", JOY_BUTTON_Y: "Top",
	JOY_BUTTON_START: "Minus", JOY_BUTTON_LEFT_SHOULDER: "SL", JOY_BUTTON_RIGHT_SHOULDER: "SR", LT: "SL", RT: "SR",
}
## The right one's have letters. Sideways, A is at the bottom, X on the right,
## B on the left and Y at the top, so button_at() trades B and X.
const JOYCON_R_NAMES := {
	JOY_BUTTON_START: "Plus", JOY_BUTTON_LEFT_SHOULDER: "SL", JOY_BUTTON_RIGHT_SHOULDER: "SR", LT: "SL", RT: "SR",
}

## The kind of the pad last used in the menus, whose names the menus show.
static var last_kind: int = Kind.XBOX
## Tests: pads to report instead of the real ones, id -> [name, get_joy_info()].
## Godot can't fake a connected pad.
static var fake := {}


## Ids of the connected pads, lowest first.
static func ids() -> Array:
	var out: Array = fake.keys() if not fake.is_empty() else Array(Input.get_connected_joypads())
	out.sort()
	return out


static func info(id: int) -> Dictionary:
	return fake[id][1] if fake.has(id) else Input.get_joy_info(id)


## The button on pad `id` that plays the part of `code`, or the other way round.
static func button_at(id: int, code: int) -> int:
	if not code in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X]:
		return code
	var k := kind(id)
	if k == Kind.JOYCON_R:
		return {JOY_BUTTON_B: JOY_BUTTON_X, JOY_BUTTON_X: JOY_BUTTON_B}.get(code, code)
	if k != Kind.SWITCH or code == JOY_BUTTON_X:
		return code
	var about := info(id)
	if int(about.get("vendor_id", 0)) == VENDOR_NINTENDO and not int(about.get("product_id", 0)) in AB_BY_POSITION:
		return code
	return JOY_BUTTON_B if code == JOY_BUTTON_A else JOY_BUTTON_A


## The button that stands in for trigger `code` (LT or RT) on pad `id`, or -1.
## A single Joy-Con has no triggers: its SL and SR, which Godot reports as the
## shoulders, are all there is up there.
static func trigger_button(id: int, code: int) -> int:
	if not kind(id) in [Kind.JOYCON_L, Kind.JOYCON_R]:
		return -1
	return JOY_BUTTON_LEFT_SHOULDER if code == LT else JOY_BUTTON_RIGHT_SHOULDER


## Whether shoulder button `code` is pad `id`'s stand-in for a trigger.
static func is_trigger(id: int, code: int) -> bool:
	return code in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER] and trigger_button(id, LT) >= 0


static func kind(id: int) -> int:
	if not ids().has(id):
		return Kind.XBOX
	return kind_of(fake[id][0] if fake.has(id) else Input.get_joy_name(id), info(id))


## Told apart by who made it, or for other makers' pads by the name.
static func kind_of(name: String, about: Dictionary) -> int:
	var vendor := int(about.get("vendor_id", 0))
	var n := name.to_lower()
	if vendor == VENDOR_NINTENDO:
		return {PRODUCT_JOYCON_LEFT: Kind.JOYCON_L, PRODUCT_JOYCON_RIGHT: Kind.JOYCON_R}.get(int(about.get("product_id", 0)), Kind.SWITCH)
	if vendor == VENDOR_SONY and int(about.get("product_id", 0)) == PRODUCT_DS3:
		return Kind.PS3
	for word: String in ["ps3", "playstation(r)3", "playstation 3", "dualshock 3", "sixaxis"]:
		if n.contains(word):
			return Kind.PS3
	if vendor == VENDOR_SONY:
		return Kind.PS
	for word: String in ["ps4", "ps5", "playstation", "dualshock", "dualsense"]:
		if n.contains(word):
			return Kind.PS
	for word: String in ["nintendo", "switch", "joy-con"]:
		if n.contains(word):
			return Kind.SWITCH
	return Kind.XBOX


## What pad `id` is, for a player to read: finer than its kind, which is only
## about its buttons. A pad of a make we don't know goes by its own name, so
## it can be any length.
static func label(id: int) -> String:
	if not ids().has(id):
		return "Gamepad"
	return label_of(fake[id][0] if fake.has(id) else Input.get_joy_name(id), info(id))


static func label_of(name: String, about: Dictionary) -> String:
	var vendor := int(about.get("vendor_id", 0))
	var product := int(about.get("product_id", 0))
	var n := name.to_lower()
	if vendor == VENDOR_NINTENDO and NINTENDO_LABELS.has(product):
		return NINTENDO_LABELS[product]
	match kind_of(name, about):
		Kind.PS3:
			return "PS3"
		Kind.PS:
			return "PS5" if vendor == VENDOR_SONY and product in PRODUCTS_PS5 or n.contains("ps5") or n.contains("dualsense") else "PS4"
	if vendor == VENDOR_MICROSOFT or n.contains("xbox") or n.contains("x-box") or n.contains("xinput"):
		return "Xbox"
	# Its own name, less the words that say nothing: "Nintendo SNES Controller" is "SNES".
	var words := PackedStringArray()
	for word in name.split(" ", false):
		if not word.to_lower() in ["nintendo", "controller", "gamepad", "wireless", "usb"]:
			words.append(word)
	return " ".join(words) if not words.is_empty() else "Gamepad"


## The kinds plugged in, each once; just the last used one when there are none.
static func kinds() -> Array:
	var out := []
	for id: int in ids():
		var k := kind(id)
		if not out.has(k):
			out.append(k)
	out.sort()
	return out if not out.is_empty() else [last_kind]


## What `code` (a JOY_BUTTON_* index, LT or RT) is called on a kind of pad.
static func button_name(code: int, on_kind: int) -> String:
	if on_kind == Kind.PS3 and code == JOY_BUTTON_START:
		return "Start"
	if on_kind == Kind.PS3 and code == JOY_BUTTON_BACK:
		return "Select"
	var own := {Kind.PS3: PS_NAMES, Kind.PS: PS_NAMES, Kind.SWITCH: SWITCH_NAMES,
			Kind.JOYCON_L: JOYCON_L_NAMES, Kind.JOYCON_R: JOYCON_R_NAMES}
	if own.has(on_kind) and own[on_kind].has(code):
		return own[on_kind][code]
	if code == LT:
		return "LT"
	if code == RT:
		return "RT"
	return NAMES[code] if code >= 0 and code < NAMES.size() else "Button %d" % code


## What `code` is called on every kind plugged in: "A", or "A / Cross / B".
static func all_names(code: int) -> String:
	var out := PackedStringArray()
	for k: int in kinds():
		var n := button_name(code, k)
		if not out.has(n):
			out.append(n)
	return " / ".join(out)
