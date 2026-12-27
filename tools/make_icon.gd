extends SceneTree
## Draws the game's icon (docs/icon.png, 1024 × 1024, the size Discord asks for): the purple Overlord's
## saucer beaming up a cow over the night farm. It's built from the game's own
## sprites, and the beam and lights are drawn the way arena_view.gd draws
## them. The same picture is the Discord application's icon, uploaded by hand.
## The Mac app's icon (docs/icon_macos.png, which the macOS export preset uses)
## is the same picture on the rounded tile, with a margin, that Mac icons sit on.
##   godot --headless --path . --script tools/make_icon.gd [-- out.png [out_macos.png]]

const Cfg = preload("res://scripts/sim/config.gd")
const Art = preload("res://scripts/view/art.gd")

const SIZE := 1024
const OUT := "res://docs/icon.png"
const OUT_MACOS := "res://docs/icon_macos.png"
const MAC_TILE := 824 # Apple's icon grid: the tile's size on the 1024 canvas
const MAC_CORNER := 185.0
const ZOOM := 8.6 # icon pixels per game pixel
const INK := "#140f26"
const GOLD := "ffd84a"
const TEAM := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else ProjectSettings.globalize_path(OUT)
	var img := Image.new()
	img.load_svg_from_string(icon_svg(), 1.0)
	img.save_png(out)
	print("Saved ", out)
	out = args[1] if args.size() > 1 else ProjectSettings.globalize_path(OUT_MACOS)
	if args.size() != 1:
		mac_icon(img).save_png(out)
		print("Saved ", out)
	quit()


## `img` shrunk onto a rounded tile in the middle of a clear canvas.
static func mac_icon(img: Image) -> Image:
	var tile: Image = img.duplicate()
	tile.convert(Image.FORMAT_RGBA8)
	tile.resize(MAC_TILE, MAC_TILE, Image.INTERPOLATE_LANCZOS)
	var half := MAC_TILE / 2.0
	for y in MAC_TILE:
		for x in MAC_TILE:
			var q := (Vector2(x + 0.5, y + 0.5) - Vector2(half, half)).abs() - Vector2.ONE * (half - MAC_CORNER)
			if q.x > 0.0 and q.y > 0.0:
				var c := tile.get_pixel(x, y)
				c.a *= clampf(MAC_CORNER - q.length() + 0.5, 0.0, 1.0)
				tile.set_pixel(x, y, c)
	var out := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var at := (SIZE - MAC_TILE) / 2
	out.blit_rect(tile, Rect2i(0, 0, MAC_TILE, MAC_TILE), Vector2i(at, at))
	return out


## The inside of a sprite's <svg>, with its gradient ids made unique.
static func _sprite(name: String, team: int) -> String:
	var svg := FileAccess.get_file_as_string(Art.DIR + name + ".svg")
	if team >= 0:
		var c: Color = Cfg.TEAM_COLORS[team]
		svg = svg.replace(Art.BASE, "#" + c.to_html(false))
		svg = svg.replace(Art.SHADE, "#" + c.darkened(0.45).to_html(false))
		svg = svg.replace(Art.LIGHT, "#" + c.lightened(0.5).to_html(false))
	var body := svg.substr(svg.find(">", svg.find("<svg")) + 1)
	body = body.substr(0, body.rfind("</svg>"))
	var re := RegEx.create_from_string("id=\"([A-Za-z0-9_-]+)\"")
	for m in re.search_all(body):
		var id := m.get_string(1)
		body = body.replace("id=\"%s\"" % id, "id=\"%s-%s\"" % [name, id])
		body = body.replace("url(#%s)" % id, "url(#%s-%s)" % [name, id])
	return body


static func _glow(id: String, c: Color) -> String:
	return ("<radialGradient id=\"%s\"><stop offset=\"0\" stop-color=\"#%s\" stop-opacity=\"%.2f\"/>" +
			"<stop offset=\"1\" stop-color=\"#%s\" stop-opacity=\"0\"/></radialGradient>") \
			% [id, c.to_html(false), c.a, c.to_html(false)]


static func icon_svg() -> String:
	var team: Color = Cfg.TEAM_COLORS[TEAM]
	var beam := team.lightened(0.5)
	var s := PackedStringArray()
	s.append("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%d\" viewBox=\"0 0 %d %d\">" % [SIZE, SIZE, SIZE, SIZE])
	s.append("<defs>")
	s.append("<linearGradient id=\"beam\" x1=\"0\" y1=\"0\" x2=\"0\" y2=\"1\"><stop offset=\"0\" stop-color=\"#%s\" stop-opacity=\"0.55\"/><stop offset=\"1\" stop-color=\"#%s\" stop-opacity=\"0.08\"/></linearGradient>" % [beam.to_html(false), beam.to_html(false)])
	s.append(_glow("teamglow", Color(team, 0.45)))
	s.append(_glow("beamglow", Color(beam, 0.6)))
	s.append(_glow("gold", Color(GOLD, 0.95)))
	s.append(_glow("pale", Color(team.lightened(0.6), 0.7)))
	s.append("</defs>")

	# The night farm, scaled to fill the icon's height and centred.
	var k := float(SIZE) / 720.0
	s.append("<g transform=\"translate(%.2f 0) scale(%.4f)\">%s</g>" % [(SIZE - 1280.0 * k) / 2.0, k, _sprite("backdrop", -1)])

	# The rest in game pixels: the saucer's pivot (44, 30) sits at (cx, top).
	var cx := SIZE / 2.0 / ZOOM
	var top := 32.0
	s.append("<g transform=\"scale(%.3f)\">" % ZOOM)
	s.append("<ellipse cx=\"%.1f\" cy=\"%.1f\" rx=\"60\" ry=\"26\" fill=\"url(#teamglow)\"/>" % [cx, top + 14.0])
	# The beam: from the belly, widening and fading towards the ground, with
	# rings rising up it, as in arena_view.gd _draw_beam.
	var by := top + 8.0
	var bottom := SIZE / ZOOM + 2.0
	var hw := Cfg.BEAM_HALF_W * 0.85
	s.append("<path d=\"M%.1f %.1f L%.1f %.1f L%.1f %.1f L%.1f %.1f Z\" fill=\"url(#beam)\"/>" % [cx - 9, by, cx + 9, by, cx + hw, bottom, cx - hw, bottom])
	for ph: float in [0.2, 0.45, 0.7, 0.92]:
		var y := lerpf(bottom, by + 6.0, ph)
		var half := lerpf(hw, 9.0, ph)
		s.append("<ellipse cx=\"%.1f\" cy=\"%.1f\" rx=\"%.1f\" ry=\"%.1f\" fill=\"none\" stroke=\"#%s\" stroke-opacity=\"%.2f\" stroke-width=\"1.2\"/>" % [cx, y, half, half * 0.22, beam.to_html(false), 0.55 * sin(ph * PI)])
	s.append("<ellipse cx=\"%.1f\" cy=\"%.1f\" rx=\"30\" ry=\"30\" fill=\"url(#beamglow)\"/>" % [cx, top + 10.0])
	# A cow on its way up, swaying, legs dangling (legs are drawn in code in game).
	var cow := Vector2(cx + 1.0, top + 62.0)
	s.append("<g transform=\"translate(%.1f %.1f) rotate(-14) scale(0.72)\">" % [cow.x, cow.y])
	for lx: float in [-10.0, -5.0, 6.0, 11.0]:
		var sw := 1.5 if lx < 0 else -1.0
		s.append("<line x1=\"%.1f\" y1=\"2\" x2=\"%.1f\" y2=\"11\" stroke=\"%s\" stroke-width=\"6\" stroke-linecap=\"round\"/>" % [lx, lx + sw, INK])
		s.append("<line x1=\"%.1f\" y1=\"2\" x2=\"%.1f\" y2=\"11\" stroke=\"#e6e8f0\" stroke-width=\"3.4\" stroke-linecap=\"round\"/>" % [lx, lx + sw])
		s.append("<circle cx=\"%.1f\" cy=\"11\" r=\"2.6\" fill=\"#3a2f40\"/>" % (lx + sw))
	s.append("<g transform=\"translate(-22 -22)\">%s</g></g>" % _sprite("cow", -1))
	# The saucer, its lights lit, one gold as they chase round.
	s.append("<g transform=\"translate(%.1f %.1f)\">%s</g>" % [cx - 44.0, top - 30.0, _sprite("saucer", TEAM)])
	var sockets := [Vector2(-28, 5.5), Vector2(-14, 8), Vector2(0, 8.8), Vector2(14, 8), Vector2(28, 5.5)]
	for i in sockets.size():
		var q: Vector2 = Vector2(cx, top) + sockets[i]
		var on := i == 2
		s.append("<circle cx=\"%.1f\" cy=\"%.1f\" r=\"%.1f\" fill=\"url(#%s)\"/>" % [q.x, q.y, 6.0 if on else 4.0, "gold" if on else "pale"])
		s.append("<circle cx=\"%.1f\" cy=\"%.1f\" r=\"2.0\" fill=\"#%s\"/>" % [q.x, q.y, GOLD if on else team.lightened(0.6).to_html(false)])
	s.append("</g></svg>")
	return "\n".join(s)
