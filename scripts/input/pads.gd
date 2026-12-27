extends RefCounted
## The gamepads plugged in, and what their buttons are called. Godot reports
## every pad's buttons by where they are, under Xbox names: JOY_BUTTON_A is the
## bottom face button, which a PlayStation pad calls Cross. So every pad plays
## the same and only the names shown differ, but for a full Switch pad's A and
## B: Switch players expect A to accept and B to go back, and there they sit
## the other way round. button_at() trades them, so the game's A is its A.

enum Kind { XBOX, PS3, PS, SWITCH, JOYCON } # PS is a PS4 or PS5 pad, JOYCON a single one held sideways; anything unknown counts as XBOX
const KIND_NAMES := ["Xbox", "PS3", "PS4", "Switch", "Joy-Con"]

## Triggers are axes, not buttons; bindings name them with these.
const LT := 100
const RT := 101

const VENDOR_SONY := 0x054c
const VENDOR_NINTENDO := 0x057e
const PRODUCT_DS3 := 0x0268
const PRODUCT_JOYCON_LEFT := 0x2006
const PRODUCT_JOYCON_RIGHT := 0x2007
## Nintendo's pads whose A and B Godot reports by position: a pair of Joy-Cons
## and the Pro Controllers. Its remakes of old pads already go by the label.
const AB_BY_POSITION := [0x2008, 0x2009, 0x2069]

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

## By where they are: the left one's buttons have arrows, and the right one's
## letters turn with it.
const JOYCON_NAMES := {
	JOY_BUTTON_A: "Bottom", JOY_BUTTON_B: "Right", JOY_BUTTON_X: "Left", JOY_BUTTON_Y: "Top",
	JOY_BUTTON_START: "Plus / Minus", JOY_BUTTON_LEFT_SHOULDER: "SL", JOY_BUTTON_RIGHT_SHOULDER: "SR",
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
	if code != JOY_BUTTON_A and code != JOY_BUTTON_B or kind(id) != Kind.SWITCH:
		return code
	var about := info(id)
	if int(about.get("vendor_id", 0)) == VENDOR_NINTENDO and not int(about.get("product_id", 0)) in AB_BY_POSITION:
		return code
	return JOY_BUTTON_B if code == JOY_BUTTON_A else JOY_BUTTON_A


static func kind(id: int) -> int:
	if not ids().has(id):
		return Kind.XBOX
	return kind_of(fake[id][0] if fake.has(id) else Input.get_joy_name(id), info(id))


## Told apart by who made it, or for other makers' pads by the name.
static func kind_of(name: String, about: Dictionary) -> int:
	var vendor := int(about.get("vendor_id", 0))
	var n := name.to_lower()
	if vendor == VENDOR_NINTENDO:
		return Kind.JOYCON if int(about.get("product_id", 0)) in [PRODUCT_JOYCON_LEFT, PRODUCT_JOYCON_RIGHT] else Kind.SWITCH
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
	var own := {Kind.PS3: PS_NAMES, Kind.PS: PS_NAMES, Kind.SWITCH: SWITCH_NAMES, Kind.JOYCON: JOYCON_NAMES}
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
