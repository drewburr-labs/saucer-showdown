extends Node2D
## Top bar (Overlord lives and hull, silo count, tractor route, map score), plus the
## win screen (see win_screen.gd) and the controls overlay.

const Cfg = preload("res://scripts/sim/config.gd")
const Sim = preload("res://scripts/sim/sim.gd")
const E = preload("res://scripts/sim/entities.gd")
const Art = preload("res://scripts/view/art.gd")
const WinScreen = preload("res://scripts/view/win_screen.gd")
const Settings = preload("res://scripts/settings.gd")
const Pads = preload("res://scripts/input/pads.gd")

const INK := Color("140f26")
const PANEL := Color(0.04, 0.03, 0.12, 0.82)
const BAR_H := 62.0
const UI_GOLD := Color("ffd84a") # the menus' gold (UiKit.GOLD)

## The controls overlay below the rows for P1, P2 and Pad, which _help()
## builds from the current bindings.
const HELP := [
	["", ""],
	["", "Overlord (saucer): flies, shoots, beams cows or teammates, claims Probe Stations by touch. Its shield blocks shots."],
	["", "Grey: carries cows. Use next to a cow to pick it up, or the tractor to ride it."],
	["", "Greys shoo the bull by standing beside it. Down + jump drops through a platform."],
	["", "Stand in a Probe Station with a cow to become a warrior; in a wormhole for a speed boost."],
	["", ""],
	["Win", "Shoot down the rival Overlord 3 times (3 hits each), bank 12 cows, or get the tractor or the bull home."],
	["", ""],
	["", "F1 help  ·  F3 spectate bots (local)  ·  Esc menu"],
]

## Punctuation keys, which help reads better as the symbol than the name.
const SYMBOLS := {
	KEY_PERIOD: ".", KEY_COMMA: ",", KEY_SLASH: "/", KEY_BACKSLASH: "\\", KEY_SEMICOLON: ";",
	KEY_APOSTROPHE: "'", KEY_BRACKETLEFT: "[", KEY_BRACKETRIGHT: "]", KEY_MINUS: "-",
	KEY_EQUAL: "=", KEY_QUOTELEFT: "`",
}

var game # Main
var _font: Font
var _title: Font
var _t := 0.0
var _last_hp := [-1, -1]
var _hp_flash := [0.0, 0.0] # per team, counts down after a hit
var _win_t := 0.0 # seconds since this map's win was confirmed


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_font = Art.body_font()
	_title = Art.title_font()


func _process(delta: float) -> void:
	_t += delta
	_win_t = _win_t + delta if game != null and game.in_match and game.win_confirmed else 0.0
	for team in 2:
		_hp_flash[team] = maxf(0.0, _hp_flash[team] - delta)
	queue_redraw()


func _draw() -> void:
	if game == null or game.sim == null or not game.in_match:
		return
	var sim: Sim = game.sim
	_draw_bar()
	for team in 2:
		_draw_team(sim, team)
	_draw_route(sim)

	if game.win_confirmed:
		WinScreen.draw(self, game, sim, _win_t, game.BANNER_HOLD / 60.0)
	elif game.paused and not game.menu_open():
		_draw_paused()
	elif game.waiting_t > game.WAIT_NOTICE:
		_draw_waiting()
	if game.show_help:
		_draw_help()
	else:
		_text(_font, Vector2(0, Cfg.H - 10), "F1 controls  ·  Esc menu", 13, Color(1, 1, 1, 0.5), HORIZONTAL_ALIGNMENT_CENTER, Cfg.W)
	_draw_net()
	_draw_update()


func _draw_bar() -> void:
	draw_rect(Rect2(0, 0, Cfg.W, BAR_H), PANEL)
	for i in 8:
		draw_rect(Rect2(0, BAR_H + i, Cfg.W, 1), Color(0, 0, 0, 0.18 * (1.0 - i / 8.0)))
	for team in 2:
		var c: Color = Cfg.TEAM_COLORS[team]
		var x0 := 0.0 if team == 0 else Cfg.W * 0.5
		draw_rect(Rect2(x0, BAR_H - 3, Cfg.W * 0.5, 3), Color(c, 0.85))
	# Centre plate for the score and route
	var plate := PackedVector2Array([Vector2(452, 0), Vector2(828, 0), Vector2(808, BAR_H + 10), Vector2(472, BAR_H + 10)])
	draw_colored_polygon(plate, Color(0.07, 0.05, 0.18, 0.95))
	draw_polyline(PackedVector2Array([Vector2(452, 0), Vector2(472, BAR_H + 10), Vector2(808, BAR_H + 10), Vector2(828, 0)]), Color(1, 1, 1, 0.18), 2.0, true)


func _draw_team(sim: Sim, team: int) -> void:
	var c: Color = Cfg.TEAM_COLORS[team]
	var left := team == 0
	var x := 18.0 if left else Cfg.W - 18.0 - 420.0
	var align := HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT
	_text(_title, Vector2(x, 27), Cfg.TEAM_NAMES[team], 23, c.lightened(0.15), align, 420.0, true)

	# Overlord lives, as little saucers
	var lives: int = sim.overlord(team).lives
	var saucer := Art.tex("saucer", team)
	for i in Cfg.OVERLORD_LIVES:
		var px := (x + 20.0 + 34.0 * i) if left else (x + 420.0 - 20.0 - 34.0 * i)
		var alive := i < lives
		var s := 0.36 / Art.RS
		draw_set_transform(Vector2(px, 45), 0.0, Vector2(s, s))
		draw_texture(saucer, -Vector2(44, 30) * Art.RS, Color.WHITE if alive else Color(0.45, 0.45, 0.55, 0.4))
		draw_set_transform(Vector2.ZERO)
		if not alive:
			draw_line(Vector2(px - 9, 39), Vector2(px + 9, 51), Color("ff5a7a"), 2.5, true)

	_draw_hull(sim, team, x, left)

	# Silo pips
	var banked: int = sim.silo[team]
	for i in Cfg.SILO_GOAL:
		var px := (x + 172.0 + 12.0 * i) if left else (x + 420.0 - 172.0 - 12.0 * i - 10.0)
		var r := Rect2(px, 37, 10, 16)
		draw_rect(r.grow(1.5), INK)
		if i < banked:
			draw_rect(r, c)
			draw_rect(Rect2(px + 1, 38, 3, 14), Color(1, 1, 1, 0.35))
		else:
			draw_rect(r, Color(c, 0.18))
	var cow := Art.tex("cow")
	var cx := (x + 322.0) if left else (x + 420.0 - 322.0 - 30.0)
	draw_set_transform(Vector2(cx + 15, 45), 0.0, Vector2(0.55, 0.55) / Art.RS)
	draw_texture(cow, -Vector2(22, 22) * Art.RS)
	draw_set_transform(Vector2.ZERO)
	var count := "%d/%d" % [banked, Cfg.SILO_GOAL]
	var tx := (cx + 34.0) if left else (cx - 74.0)
	_text(_title, Vector2(tx, 53), count, 19, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT, 70.0, true)


## The current saucer's health, as segments beside the lives. While she's
## down it refills with the respawn countdown.
func _draw_hull(sim: Sim, team: int, x: float, left: bool) -> void:
	var o = sim.overlord(team)
	var hp: int = o.hp if o.alive else 0
	if _last_hp[team] >= 0 and hp < _last_hp[team]:
		_hp_flash[team] = 0.35
	_last_hp[team] = hp
	var seg := 14.0
	var gap := 2.0
	var w := seg * Cfg.OV_HP + gap * (Cfg.OV_HP - 1)
	var x0 := (x + 112.0) if left else (x + 420.0 - 112.0 - w)
	var r := Rect2(x0, 39, w, 12)
	var shake: Vector2 = Vector2(sin(_t * 80.0), 0.0) * 2.0 * (_hp_flash[team] / 0.35)
	r.position += shake
	draw_rect(r.grow(2.0), INK)
	var col := Color("7dffb0")
	if hp == 2:
		col = Color("ffd84a")
	elif hp <= 1:
		col = Color("ff5a7a").lerp(Color("ffb0c0"), 0.5 + 0.5 * sin(_t * 10.0))
	var refill := 0.0
	if not o.alive:
		refill = clampf(1.0 - o.respawn_t / Cfg.OV_RESPAWN, 0.0, 1.0) * Cfg.OV_HP
	for i in Cfg.OV_HP:
		# Fill from the side nearest the lives, so hits eat from the outside in.
		var k := i if left else Cfg.OV_HP - 1 - i
		var sr := Rect2(r.position.x + (seg + gap) * k, r.position.y, seg, r.size.y)
		if i < hp:
			draw_rect(sr, col)
			draw_rect(Rect2(sr.position.x, sr.position.y + 1, sr.size.x, 3), Color(1, 1, 1, 0.35))
		else:
			draw_rect(sr, Color(0.25, 0.22, 0.35, 0.6))
			var part := clampf(refill - i, 0.0, 1.0)
			if part > 0.0:
				var pw := sr.size.x * part
				var px := sr.position.x if left else sr.end.x - pw
				draw_rect(Rect2(px, sr.position.y, pw, sr.size.y), Color(1, 1, 1, 0.22))
	if _hp_flash[team] > 0.0:
		draw_rect(r.grow(2.0), Color(1, 1, 1, 0.6 * _hp_flash[team] / 0.35), false, 2.0)


func _draw_route(sim: Sim) -> void:
	var x0 := 500.0
	var x1 := 780.0
	var y := 52.0
	var a: float = sim.map.crop_x[0]
	var b: float = sim.map.crop_x[1]
	draw_line(Vector2(x0, y), Vector2(x1, y), INK, 7.0, true)
	draw_line(Vector2(x0, y), Vector2(x1, y), Color("3b3f5c"), 3.0, true)
	var bull: bool = sim.bull_round()
	var k := clampf(((sim.bull.pos.x if bull else sim.tractor.pos.x) - a) / (b - a), 0.0, 1.0)
	var tp := Vector2(lerpf(x0, x1, k), y)
	draw_line(Vector2(x0, y), Vector2(tp.x, y), Color(Cfg.TEAM_COLORS[0], 0.6), 3.0, true)
	draw_line(Vector2(tp.x, y), Vector2(x1, y), Color(Cfg.TEAM_COLORS[1], 0.6), 3.0, true)
	for team in 2:
		var c: Color = Cfg.TEAM_COLORS[team]
		var e := Vector2(x0 if team == 0 else x1, y)
		draw_set_transform(e, 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, 12.0, INK, true, -1.0, true)
		draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 24, c, 3.0, true)
		draw_circle(Vector2.ZERO, 3.5, c, true, -1.0, true)
		draw_set_transform(Vector2.ZERO)
	var pulse := 0.6 + 0.4 * sin(_t * 8.0)
	if bull:
		# Glows in the colour of the team it's walking home to, and red as its temper rises.
		var bl: E.Bull = sim.bull
		if bl.mode == E.Bull.CALM and absf(bl.vel) > 1.0:
			draw_circle(tp + Vector2(0, -4), 15.0, Color(Cfg.TEAM_COLORS[0 if bl.vel < 0.0 else 1], 0.35 * pulse), true, -1.0, true)
		var heat := 1.0 if bl.mode in [E.Bull.WINDUP, E.Bull.CHARGE] else bl.temper
		var s := 0.4 / Art.RS
		draw_set_transform(tp + Vector2(0, -6), 0.0, Vector2(s * bl.facing, s))
		draw_texture(Art.tex("bull"), -Vector2(34, 30) * Art.RS, Color.WHITE.lerp(Color(1.0, 0.45, 0.4), heat))
		draw_set_transform(Vector2.ZERO)
	else:
		var rider = sim.tractor.rider
		var face := -1.0 if sim.tractor.dir < 0.0 else 1.0
		if rider != null:
			draw_circle(tp + Vector2(0, -4), 15.0, Color(Cfg.TEAM_COLORS[rider.team], 0.35 * pulse), true, -1.0, true)
		var s := 0.32 / Art.RS
		draw_set_transform(tp + Vector2(0, -6), 0.0, Vector2(s * face, s))
		draw_texture(Art.tex("tractor"), -Vector2(44, 38) * Art.RS)
		draw_set_transform(Vector2.ZERO)
	_draw_score(x0, x1)
	var clock := "%d:%02d" % [int(sim.time) / 60, int(sim.time) % 60]
	_text(_font, Vector2(x0, 31), clock, 13, Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0 - 4.0)


## The match format and map number on the left of the plate, and the map
## score in the middle with a pip per map win needed, filled as they're won.
func _draw_score(x0: float, x1: float) -> void:
	var need: int = game.maps_to_win
	var dim := Color(1, 1, 1, 0.55)
	_text(_font, Vector2(x0 - 22.0, 19), game.match_name(need).to_upper(), 12, Color(UI_GOLD, 0.9), HORIZONTAL_ALIGNMENT_LEFT, 90.0)
	if need <= 1:
		_text(_title, Vector2(x0, 33), "FINAL", 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, x1 - x0, true)
		return
	var played: int = game.map_wins[0] + game.map_wins[1] + (0 if game.win_confirmed else 1)
	_text(_font, Vector2(x0 - 22.0, 35), "ROUND %d" % played, 13, dim, HORIZONTAL_ALIGNMENT_LEFT, 90.0)
	var cx := (x0 + x1) * 0.5
	var score := "%d  –  %d" % [game.map_wins[0], game.map_wins[1]]
	_text(_title, Vector2(x0, 31), score, 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, x1 - x0, true)
	# Pips for each team, outward from the score: the map wins the match takes.
	for team in 2:
		var c: Color = Cfg.TEAM_COLORS[team]
		var side := -1.0 if team == 0 else 1.0
		for i in need:
			var p := Vector2(cx + side * (60.0 + 13.0 * i), 22.0)
			draw_circle(p, 5.5, INK, true, -1.0, true)
			if i < game.map_wins[team]:
				draw_circle(p, 4.0, c.lightened(0.15), true, -1.0, true)
			else:
				draw_arc(p, 4.0, 0.0, TAU, 16, Color(c, 0.7), 1.5, true)


## Once the match is decided: how to vote, how the vote stands, and how long
## until everyone goes back anyway.
func _vote_line() -> String:
	var left := maxi(1, ceili((game.BACK_TO_LOBBY - game._win_ticks) / 60.0))
	if game.phones != null:
		return "Vote on your phone   ·   %d / %d want a rematch   ·   back to the lobby in %d" % [
				game.replay_votes.size(), game.voters().size(), left]
	var back := "%s or %s: back to the lobby" % [_bound("kb1", "action"), _bound("pad", "action")]
	var parts := PackedStringArray()
	if game.my_vote > 0:
		parts.append("You want a rematch")
	else:
		parts.append("%s or %s: play again" % [_bound("kb1", "jump"), _bound("pad", "jump")])
	parts.append(back)
	var voters: int = game.voters().size()
	if voters > 1:
		parts.append("%d / %d want a rematch" % [game.replay_votes.size(), voters])
	parts.append("lobby in %d" % left)
	return "   ·   ".join(parts)


func _draw_paused() -> void:
	draw_rect(Rect2(0, 0, Cfg.W, Cfg.H), Color(0.0, 0.0, 0.05, 0.45))
	_text(_title, Vector2(0, 350), "PAUSED", 64, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, Cfg.W, true, 10)
	var hint := "The host paused the game" if game.role == game.Role.CLIENT else "Esc to resume"
	_text(_font, Vector2(0, 386), hint, 18, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_CENTER, Cfg.W)


func _draw_waiting() -> void:
	var blink := 0.6 + 0.3 * sin(_t * 4.0)
	_text(_title, Vector2(0, 360), "WAITING FOR PLAYERS…", 30, Color(1, 1, 1, blink), HORIZONTAL_ALIGNMENT_CENTER, Cfg.W, true, 8)


## Online status in the bottom-left corner, and passing notices under the bar.
func _draw_net() -> void:
	var line: String = game.net_status
	if game.role != game.Role.OFFLINE:
		line += "  ·  you: %s" % (game.you if game.you != "" else "watching")
	if line != "":
		_text(_font, Vector2(12, Cfg.H - 10), line, 13, Color(1, 1, 1, 0.6), HORIZONTAL_ALIGNMENT_LEFT, 560.0)
	if game.notice_t <= 0.0 or game.notice == "" or game.win_confirmed:
		return # (the win screen covers the map, so what was said during it is old news)
	var a := minf(1.0, game.notice_t)
	var w := _font.get_string_size(game.notice, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15).x + 36.0
	var r := Rect2((Cfg.W - w) * 0.5, BAR_H + 54, w, 30)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.03, 0.12, 0.92 * a)
	sb.border_color = Color(1, 1, 1, 0.35 * a)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(15)
	draw_style_box(sb, r)
	_text(_font, Vector2(0, r.position.y + 21), game.notice, 15, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, Cfg.W)


## Every row of the controls overlay, naming each action's first binding.
func _help() -> Array:
	var kb := "%s move  ·  %s jump  ·  %s fire / use  ·  %s tractor beam  ·  %s shield"
	return [
		["P1", kb % [_moves("kb1"), _bound("kb1", "jump"), _bound("kb1", "action"), _bound("kb1", "beam"), _bound("kb1", "shield")]],
		["P2", kb % [_moves("kb2"), _bound("kb2", "jump"), _bound("kb2", "action"), _bound("kb2", "beam"), _bound("kb2", "shield")]
				+ "  ·  %s join" % _bound("kb2", "join")],
	] + _pad_help() + HELP


## A row for each kind of gamepad plugged in, since they name their buttons
## differently: just "Pad" if they're all alike.
static func _pad_help() -> Array:
	var kinds := Pads.kinds()
	var rows := []
	for k: int in kinds:
		rows.append([Pads.KIND_NAMES[k] if kinds.size() > 1 else "Pad",
				"Stick move  ·  %s%s jump / join  ·  %s fire / use  ·  %s tractor beam  ·  %s shield  ·  %s menu" % [
				"" if k in [Pads.Kind.JOYCON_L, Pads.Kind.JOYCON_R] else "right stick aim  ·  ",
				_pad_bound("jump", k), _pad_bound("action", k), _pad_bound("beam", k), _pad_bound("shield", k), Pads.button_name(JOY_BUTTON_START, k)]])
	return rows


static func _pad_bound(action: String, kind: int) -> String:
	return Pads.button_name(Settings.keys("pad", action)[0], kind)


## The first key or button bound to `action` on `device`, as help shows it. A
## button goes by its name on every kind of gamepad plugged in.
static func _bound(device: String, action: String) -> String:
	var code: int = Settings.keys(device, action)[0]
	if device == "pad":
		return Pads.all_names(code)
	return SYMBOLS.get(code, OS.get_keycode_string(code))


## A keyboard's four move keys in one word where they read as one: "WASD",
## "Arrows", or else "I / J / K / L".
static func _moves(device: String) -> String:
	var keys := PackedStringArray()
	for action: String in ["up", "left", "down", "right"]:
		keys.append(_bound(device, action))
	if keys == PackedStringArray(["Up", "Left", "Down", "Right"]):
		return "Arrows"
	for k in keys:
		if k.length() != 1:
			return " / ".join(keys)
	return "".join(keys)


func _draw_help() -> void:
	var help := _help()
	var w := 1000.0
	var row := 23.0
	var h := row * help.size() + 30.0
	var r := Rect2((Cfg.W - w) * 0.5, Cfg.H - h - 26.0, w, h)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.03, 0.12, 0.9)
	sb.border_color = Color(1, 1, 1, 0.16)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	draw_style_box(sb, r)
	for i in help.size():
		var y := r.position.y + 30.0 + row * i
		var tag: String = help[i][0]
		if tag != "":
			var tw := 84.0
			var kr := Rect2(r.position.x + 22.0, y - 16.0, tw, 21.0)
			var ks := StyleBoxFlat.new()
			ks.bg_color = Color("ffd84a") if tag == "Win" else Color(1, 1, 1, 0.14)
			ks.set_corner_radius_all(6)
			draw_style_box(ks, kr)
			_text(_title, Vector2(kr.position.x, y), tag, 15, INK if tag == "Win" else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, tw)
		_text(_font, Vector2(r.position.x + 118.0, y), help[i][1], 15, Color(1, 1, 1, 0.92))


func _draw_update() -> void:
	var up = game.updater
	if up == null:
		return
	_text(_font, Vector2(0, Cfg.H - 10), up.version, 12, Color(1, 1, 1, 0.45), HORIZONTAL_ALIGNMENT_RIGHT, Cfg.W - 12.0)
	var status: String = up.status_text()
	if status == "":
		return
	var w := _font.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15).x + 36.0
	var r := Rect2((Cfg.W - w) * 0.5, BAR_H + 16, w, 30)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.03, 0.12, 0.92)
	sb.border_color = Color("ffd166")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(15)
	draw_style_box(sb, r)
	_text(_font, Vector2(0, r.position.y + 21), status, 15, Color("ffd166"), HORIZONTAL_ALIGNMENT_CENTER, Cfg.W)


func _text(font: Font, pos: Vector2, s: String, size: int, color: Color,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0,
		outline := false, outline_size := 6) -> void:
	if outline:
		draw_string_outline(font, pos, s, align, width, size, outline_size, INK)
	draw_string(font, pos, s, align, width, size, color)
