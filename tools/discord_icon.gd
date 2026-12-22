extends SceneTree
## Draws the picture the Discord status shows (docs/discord-icon.png): an
## Overlord's saucer over the night sky. Discord loads it from GitHub, so
## re-run this and push after changing the saucer.
##   godot --headless --path . --script tools/discord_icon.gd

const Cfg = preload("res://scripts/sim/config.gd")
const Art = preload("res://scripts/view/art.gd")

const SIZE := 512
const OUT := "res://docs/discord-icon.png"


func _initialize() -> void:
	var icon := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var sky := Image.new()
	sky.load_svg_from_string(FileAccess.get_file_as_string(Art.DIR + "backdrop.svg"), 1.0)
	var scale := float(SIZE) / sky.get_height()
	sky.load_svg_from_string(FileAccess.get_file_as_string(Art.DIR + "backdrop.svg"), scale)
	icon.blit_rect(sky, Rect2i((sky.get_width() - SIZE) / 2, 0, SIZE, SIZE), Vector2i.ZERO)
	var svg := FileAccess.get_file_as_string(Art.DIR + "saucer.svg")
	var c: Color = Cfg.TEAM_COLORS[0]
	svg = svg.replace(Art.BASE, "#" + c.to_html(false))
	svg = svg.replace(Art.SHADE, "#" + c.darkened(0.45).to_html(false))
	svg = svg.replace(Art.LIGHT, "#" + c.lightened(0.5).to_html(false))
	var saucer := Image.new()
	saucer.load_svg_from_string(svg, 5.0)
	icon.blend_rect(saucer, Rect2i(Vector2i.ZERO, saucer.get_size()), (Vector2i(SIZE, SIZE) - saucer.get_size()) / 2)
	icon.save_png(ProjectSettings.globalize_path(OUT))
	print("Saved ", OUT)
	quit()
