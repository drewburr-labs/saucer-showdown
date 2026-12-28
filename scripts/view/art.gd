extends RefCounted
## Loads the game's art: the SVG sprites in assets/sprites and the fonts in
## assets/fonts.
##
## Sprites are plain SVG files, imported as "keep" so they ship as-is. At load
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

const DISC_SIZE := 128
const DISC_FILL := 0.96 # how much of the texture's half-width the circle reaches
const FEATHER := 1.25 # width of the soft edge draw_circle adds (Godot's FEATHER_SIZE)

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
