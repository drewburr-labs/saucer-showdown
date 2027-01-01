extends RefCounted
## Loads the game's art: the painted sprites in assets/art, the SVG ones in
## assets/sprites, and the fonts in assets/fonts.
##
## The painted ones are PNGs that tools/art draws (see draw() and SHEETS). To
## change one, edit its shape there and run tools/art/render.sh.
##
## The rest are plain SVG files, imported as "keep" so they ship as-is. At load
## time the magenta placeholders (#ff00ff base, #800080 shade, #ff80ff
## highlight) are swapped for a team's colours, and the result is rasterised
## at RS× so it stays sharp when the window is scaled up. Draw them at 1/RS.

const Cfg = preload("res://scripts/sim/config.gd")

const DIR := "res://assets/sprites/"
const RS := 2.0
const BASE := "#ff00ff"
const SHADE := "#800080"
const LIGHT := "#ff80ff"
const NEUTRAL := Color("c9d6ff") # a Probe Station nobody has claimed
const NO_TEAM := 2 # pass as `team` to colour a sprite NEUTRAL

const WIDEST := 2560.0 # how far across backdrop.svg reaches: a 32:9 screen

## How much scenery shows past each end of the arena, on a screen wider than 16:9.
static var side := 0.0

const DISC_SIZE := 128
const DISC_FILL := 0.96 # how much of the texture's half-width the circle reaches
const FEATHER := 1.25 # width of the soft edge draw_circle adds (Godot's FEATHER_SIZE)

const ART_DIR := "res://assets/art/"
## Each painted sprite: a frame's size and pivot in game pixels, how many frames
## go in a row, and whether there's a sheet for each team.
const SHEETS := {
	"cow": [Vector2(62, 48), Vector2(30, 32), 5, false],
	"cow_probed": [Vector2(62, 48), Vector2(30, 32), 5, true], # painted by the team that probed it
	"bull": [Vector2(96, 64), Vector2(44, 40), 6, false],
	"saucer": [Vector2(96, 56), Vector2(48, 32), 1, true],
	"pod": [Vector2(26, 16), Vector2(13, 8), 1, false],
	"barn": [Vector2(284, 194), Vector2(2, 2), 1, false],
	"silo": [Vector2(88, 406), Vector2(4, 4), 1, true],
	"station": [Vector2(56, 18), Vector2(28, -12), 1, false],
	"pen_back": [Vector2(192, 94), Vector2(96, 50), 1, true], # each at PEN_MID or GATE_MID from pen_x; see draw_pen()
	"pen_front": [Vector2(192, 94), Vector2(96, 50), 1, true],
	"pen_gate": [Vector2(90, 94), Vector2(45, 50), 4, true], # swinging from open to shut
	"ground": [Vector2(1312, 74), Vector2(16, 14), 1, false],
	"board": [Vector2(34, 20), Vector2(17, 4), 4, false],
	"steel": [Vector2(34, 20), Vector2(17, 4), 4, false],
	"ridge": [Vector2(34, 20), Vector2(17, 4), 4, false],
	"brace": [Vector2(34, 24), Vector2(6, -8), 2, false], # left and right in wood, then in steel
	"lantern": [Vector2(14, 20), Vector2(7, -9), 1, false],
	"grey0": [Vector2(46, 54), Vector2(23, 52), 10, true],
	"grey1": [Vector2(46, 54), Vector2(23, 52), 10, true],
	"grey2": [Vector2(46, 54), Vector2(23, 52), 10, true],
	"warrior0": [Vector2(56, 60), Vector2(28, 58), 6, true],
	"warrior1": [Vector2(56, 60), Vector2(28, 58), 6, true],
	"warrior2": [Vector2(56, 60), Vector2(28, 58), 6, true],
	"armour0": [Vector2(56, 60), Vector2(28, 58), 1, true],
	"armour1": [Vector2(56, 60), Vector2(28, 58), 1, true],
	"armour2": [Vector2(56, 60), Vector2(28, 58), 1, true],
	"raygun": [Vector2(30, 16), Vector2(6, 8), 1, true], # and one for NO_TEAM
	"wreck": [Vector2(96, 48), Vector2(48, 26), 1, true],
	"neutral": [Vector2(46, 54), Vector2(23, 52), 3, false], # each Grey before it picks a side
	"grey0_big": [Vector2(46, 54), Vector2(23, 52), 7, true],
	"grey1_big": [Vector2(46, 54), Vector2(23, 52), 7, true],
	"grey2_big": [Vector2(46, 54), Vector2(23, 52), 7, true],
}
## The moon lights everything from the right, so sprites that get turned round
## have a second sheet, "_flip", lit from what is then the right.
const TURNS: Array[String] = ["cow", "cow_probed", "bull", "saucer", "pod", "raygun", "wreck",
		"grey0", "grey1", "grey2", "grey0_big", "grey1_big", "grey2_big",
		"warrior0", "warrior1", "warrior2", "armour0", "armour1", "armour2"]
## Frames of the animated ones: [first, how many].
const COW := {"stand": [0, 1], "held": [1, 1], "walk": [2, 8]}
const BULL := {"stand": [0, 1], "walk": [1, 8], "windup": [9, 1], "charge": [10, 8]}
const GREY := {"idle": [0, 6], "run": [6, 10], "rise": [16, 1], "fall": [17, 1], "launch": [18, 1], "raise": [19, 2],
		"lift": [21, 1], "lift_run": [22, 10], "wide": [32, 1], "wave": [33, 6]}
const WARRIOR := {"idle": [0, 6], "run": [6, 10], "hover": [16, 1], "fall": [17, 1]}
const GREY_BIG := {"idle": [0, 1], "wave": [1, 6]}
## How tall each Grey stands, by its slot on the team.
const GREY_TOP: Array[float] = [43.0, 40.5, 48.5]
const WARRIOR_TOP: Array[float] = [46.5, 43.5, 52.0]

static var _cache := {}
static var _disc: Texture2D
static var _title: Font
static var _body: Font


## The sprite `name` (file name without .svg), recoloured for `team`, or with
## the placeholders left alone when team is -1.
static func tex(name: String, team: int = -1) -> Texture2D:
	var key := "%s:%d" % [name, team]
	if _cache.has(key):
		return _cache[key]
	var src := svg(name, team)
	var img := Image.new()
	img.load_svg_from_string(src, RS)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


## The sheet of painted sprite `name`, for `team` if it comes in team colours.
## Pass `turned` when it will be drawn mirrored.
static func sheet(name: String, team := 0, turned := false) -> Texture2D:
	return load(ART_DIR + (name + "_%d" % team if SHEETS[name][3] else name)
			+ ("_flip" if turned and name in TURNS else "") + ".png")


## The frame `phase` (0 to 1, and round again) of the way through an animation
## from COW, BULL or GREY.
static func frame(anim: Array, phase := 0.0) -> int:
	return anim[0] + int(fposmod(phase, 1.0) * anim[1]) % anim[1]


## Draws painted sprite `name` on `ci` with its pivot at `pos`. A negative
## `scale.x` turns it round. `ci` needs a texture_filter that uses mipmaps.
static func draw(ci: CanvasItem, name: String, team: int, at_frame: int, pos: Vector2,
		scale := Vector2.ONE, rot := 0.0, mod := Color.WHITE) -> void:
	var tex := sheet(name, team, scale.x < 0.0)
	ci.draw_set_transform(pos, rot, scale)
	ci.draw_texture_rect_region(tex, Rect2(-SHEETS[name][1], SHEETS[name][0]), cell(tex, name, at_frame), mod)
	ci.draw_set_transform(Vector2.ZERO)


## Where frame `at_frame` of sprite `name` is on its sheet `tex`.
static func cell(tex: Texture2D, name: String, at_frame: int) -> Rect2:
	var cols: int = SHEETS[name][2]
	var size: Vector2 = SHEETS[name][0] * (tex.get_width() / (SHEETS[name][0].x * cols))
	return Rect2(Vector2(at_frame % cols, at_frame / cols) * size, size)


## A white circle to tint and scale, in place of an antialiased draw_circle.
## Mipmapped so small ones stay smooth; draw it from a node whose
## texture_filter uses mipmaps.
static func disc() -> Texture2D:
	if _disc == null:
		var edge := 1.5 / (DISC_SIZE * 0.5)
		var g := Gradient.new()
		g.set_offset(0, DISC_FILL - edge * 0.5)
		g.set_color(0, Color.WHITE)
		g.set_offset(1, DISC_FILL + edge * 0.5)
		g.set_color(1, Color(1, 1, 1, 0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = DISC_SIZE
		gt.height = DISC_SIZE
		var img := gt.get_image()
		img.generate_mipmaps()
		_disc = ImageTexture.create_from_image(img)
	return _disc


## How big to draw disc() to look like an antialiased draw_circle of `radius`:
## out to the middle of its soft edge, which it narrows on circles under a
## pixel wide so they fade away.
static func disc_radius(radius: float) -> float:
	var solid := maxf(0.0, radius - FEATHER * 0.25)
	return solid + FEATHER * 0.5 * (solid if solid < 0.5 else 1.0)


## The sprite's SVG source, recoloured the same way.
static func svg(name: String, team: int = -1) -> String:
	var out := FileAccess.get_file_as_string(DIR + name + ".svg")
	if out == "":
		push_error("Art: can't read %s%s.svg" % [DIR, name])
	if team >= 0:
		var c: Color = NEUTRAL if team == NO_TEAM else Cfg.TEAM_COLORS[team]
		out = out.replace(BASE, "#" + c.to_html(false))
		out = out.replace(SHADE, "#" + c.darkened(0.45).to_html(false))
		out = out.replace(LIGHT, "#" + c.lightened(0.5).to_html(false))
	return out


## A white ring to tint, in place of an antialiased draw_arc of the same
## `radius` and `width`: that builds three polygons with GPU buffers of their
## own on every call. `squash` flattens it to lie on the ground, and `sweep`
## under TAU leaves it open, clockwise from the right. Each shape is kept, so
## only ask for sizes that don't animate.
static func ring(radius: float, width: float, squash := 1.0, sweep := TAU) -> Texture2D:
	var w := _soft_width(width)
	var shape := '<circle r="%f"' % radius
	if sweep < TAU:
		var end := Vector2.from_angle(sweep) * radius
		shape = '<path d="M %f 0 A %f %f 0 %d 1 %f %f"' % [radius, radius, radius, int(sweep > PI), end.x, end.y]
	return _shape(shape + ' fill="none" stroke="#fff" stroke-width="%f"/>' % w, radius + w * 0.5, squash)


## A filled white circle flattened by `squash`, to tint. disc() can't stand in
## for these: its mipmaps blur when it's scaled unevenly.
static func oval(radius: float, squash: float) -> Texture2D:
	var r := disc_radius(radius)
	return _shape('<circle r="%f" fill="#fff"/>' % r, r, squash)


## Rasterises an SVG shape reaching `extent` from its centre, at RS×.
static func _shape(shape: String, extent: float, squash: float) -> Texture2D:
	var key := "%s:%f" % [shape, squash]
	if _cache.has(key):
		return _cache[key]
	var half := Vector2(ceilf(extent) + 1.0, ceilf(extent * squash) + 1.0)
	var img := Image.new()
	img.load_svg_from_string(
			'<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d"><g transform="translate(%d %d) scale(1 %f)">%s</g></svg>'
			% [half.x * 2.0, half.y * 2.0, half.x, half.y, squash, shape], RS)
	img.fix_alpha_edges() # or the clear pixels' black would darken the rim
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


## How wide an antialiased line of `width` looks: Godot narrows it, then adds
## a soft edge to each side.
static func _soft_width(width: float) -> float:
	var solid := width - FEATHER * 0.5
	if width <= FEATHER * 2.0:
		solid = width * 0.5
	elif width <= FEATHER * 4.0:
		solid = remap(width, FEATHER * 2.0, FEATHER * 4.0, width * 0.5, width - FEATHER * 0.5)
	return solid + FEATHER


## Chunky display face for names, scores and banners.
static func title_font() -> Font:
	if _title == null:
		_title = load("res://assets/fonts/LilitaOne-Regular.ttf")
		_title.fallbacks = [body_font()]
	return _title


## Rounded face for everything else.
static func body_font() -> Font:
	if _body == null:
		var fv := FontVariation.new()
		fv.base_font = load("res://assets/fonts/Fredoka-Variable.ttf")
		var ts := TextServerManager.get_primary_interface()
		fv.variation_opentype = {ts.name_to_tag("wght"): 560}
		_body = fv
	return _body
