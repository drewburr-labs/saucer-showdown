extends SceneTree
## Saves a screenshot of every menu page, to check UI changes. Needs a display
## (use xvfb-run on a headless box):
##   xvfb-run -a godot --path . --script tools/menu_shots.gd -- out_dir

var _main: Node
var _out := "user://menu_shots"
var _steps: Array = []
var _wait := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	_main = load("res://main.tscn").instantiate()
	root.add_child(_main)
	var m = _main
	_steps = [
		["home", func() -> void: pass],
		["local", func() -> void:
			m.open_local(false)
			m._menu.show_page("local")],
		["local_friends", func() -> void:
			m.open_phones()
			var pads = m.get("_input").Pads
			pads.fake = {1: ["Nintendo Switch Joy-Con (R)", {"vendor_id": "1406", "product_id": "8199"}],
					2: ["Extraordinarily Long Brand Gamepad", {}], 3: ["PS4 Controller", {}]}
			for p in [["Wwwwwwwwwwwwwwww", "Samsung Galaxy"], ["Sam", "iPhone"], ["Marcus", "Pixel 8 Pro"]]:
				var slot: int = m.lobby.size() - 1
				m.phones._slots[slot] = {"token": "", "device": p[1], "client": -1, "lost": 0, "queue": [], "cur": [0, 0, 0]}
				m.add_player(100 + slot, p[0])
			m.add_player(205)
			m.add_player(203)
			m.add_player(201)
			m.pick_seat(0, 1, 0)
			for t in [[101, 1, 0, 0], [102, 0, 1, 2], [205, 1, 1, 1], [203, 0, 0, 0]]:
				m._set_seat(t[0], t[1], t[2], t[3])
			m._points[201] = [1, 1, 0, 2]
			for e in m.lobby.slice(1):
				e["ready"] = e["id"] in [102, 203]], # (keyboards never are)
		["online", func() -> void:
			m.get("_input").Pads.fake = {}
			m.close_local()
			m._menu.show_page("online")],
		["howto_0", func() -> void: m._menu._open_howto("home")],
		["settings_sound", func() -> void:
			m._menu._close_howto()
			m._menu._open_settings("home")],
		["settings_songs", func() -> void: m._menu._settings._tabs.current_tab = 1],
		["settings_display", func() -> void: m._menu._settings._tabs.current_tab = 2],
		["settings_controls", func() -> void: m._menu._settings._tabs.current_tab = 3],
		["lobby", func() -> void:
			m._menu._close_settings()
			m.player_name = "Drew"
			m.host_lan(24699)
			m.room_code = "KX4PZ"
			m.greys_per_team = 2
			for e in [[11, "Sam", 1, 0, 0, true, 0], [12, "Priya", 0, 1, 0, false, 1], [13, "Jo", 1, 1, 0, true, 0]]:
				m.lobby.append({"id": e[0], "name": e[1], "team": e[2], "role": e[3], "ready": e[5], "slot": e[6]})],
		["lobby_start", func() -> void:
			for e in m.lobby:
				m._neutral(e)],
		["lobby_steam", func() -> void: m.steam.on = true], # as if Steam were running
		["match_settings", func() -> void: m._menu.show_page("match")],
		["lobby_full", func() -> void:
			m._menu.show_page("lobby")
			m.steam.on = false
			for e in [[14, "Marcus", 1, 1, m.LOCAL, false, 1], [15, "Lee", 0, 1, 0, true, 0]]:
				m.lobby.append({"id": e[0], "name": e[1], "team": e[2], "role": e[3], "ready": e[5], "slot": e[6]})
			m._put(m.lobby[0], 0, 0)
			m._put(m.lobby[1], 1, 0)
			m._put(m.lobby[2], 0, 1, 1)
			m.lobby[0]["ready"] = true
			m.lobby[1]["ready"] = true],
		["match", func() -> void:
			m.lobby.resize(1)
			m.start_match()
			m.show_help = false],
		["pause", func() -> void: m._menu._open_pause()],
	]
	# One shot per How to play section after the first.
	var at := 5
	for i in range(1, 10):
		_steps.insert(at, ["howto_%d" % i, func() -> void: m._menu._howto.select(i)])
		at += 1


func _process(_delta: float) -> bool:
	_wait += 1
	if _wait < 40:
		return false
	_wait = 0
	if _steps.is_empty():
		return true
	var step: Array = _steps[0]
	if step.size() == 2:
		step[1].call()
		step.append(true)
		return false
	var path := "%s/%s.png" % [_out, step[0]]
	root.get_texture().get_image().save_png(path)
	print("saved ", path)
	_steps.pop_front()
	return false
