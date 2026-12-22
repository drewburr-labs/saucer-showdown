extends Node
## Discord Rich Presence: shows what this player is doing (in the menus, in an
## online lobby, or which match and how it stands) on their Discord profile.
##
## It talks to the Discord app on this machine over its local IPC: a Unix
## socket on Linux and macOS, a named pipe on Windows. Each message is a frame
## of an opcode and a length (both little-endian uint32) and then JSON.
## All the talking happens on a worker thread, so a slow, missing or restarted
## Discord never holds up a frame; the game only hands it the latest activity.
## Without Discord running it quietly tries again every so often.
##
## It reads the game's state and nothing reads it back; the sim never sees it.

## The Discord application whose name and art the status shows.
const APP_ID := ""
const ICON_URL := "https://raw.githubusercontent.com/drewburr-labs/saucer-showdown/main/docs/discord-icon.png"
const GAME_URL := "https://github.com/drewburr-labs/saucer-showdown/releases/latest"

const CHECK_EVERY := 1.0 # seconds between looks at the game's state
const MIN_GAP := 4.0 # seconds between updates sent; Discord allows about 5 per 20 s
const RETRY_EVERY := 15.0 # seconds between attempts to reach Discord when it isn't there
const READ_TIMEOUT_MS := 3000

const Settings = preload("res://scripts/settings.gd")
const OFFLINE := 0 # main.gd's Role.OFFLINE

enum Op { HANDSHAKE, FRAME, CLOSE, PING, PONG }

## Where to look for Discord's socket or pipe; tests point it at their own.
static var paths_override := PackedStringArray()

var game # main.gd; untyped so tests can hand it a stand-in
var app_id := APP_ID
var min_gap := MIN_GAP # tests shorten these
var retry_every := RETRY_EVERY
var enabled := true # and the player's "discord" setting must be on too

var connected := false # (worker) Discord answered the handshake; read under _mutex
var sent := 0 # (worker) activity updates Discord accepted; read under _mutex

var _thread: Thread
var _mutex := Mutex.new()
var _wake := Semaphore.new()
var _quit := false
var _want: Dictionary = {} # the activity to show; {} clears it
var _want_gen := 0
var _check_t := 0.0
var _last_sent_t := -1000.0
var _last_try_t := -1000.0
var _shown: Dictionary = {} # the activity last handed to the worker
var _match_start := 0 # unix time the current match began, 0 outside one


func _ready() -> void:
	if _thread == null and (app_id == "" or DisplayServer.get_name() == "headless"):
		set_process(false) # tests call start() themselves
		return
	start()


## Start the worker; _ready does this unless the game is headless.
func start() -> void:
	if _thread != null:
		return
	_thread = Thread.new()
	_thread.start(_run)
	set_process(true)


func _process(delta: float) -> void:
	_check_t -= delta
	if _check_t > 0.0:
		return
	_check_t = CHECK_EVERY
	var now := Time.get_ticks_msec() / 1000.0
	var on: bool = enabled and Settings.value("discord") and game != null
	var want: Dictionary = activity_for(snapshot()) if on else {}
	_mutex.lock()
	var up := connected
	_mutex.unlock()
	if want != _shown and now - _last_sent_t >= min_gap:
		_shown = want
		_last_sent_t = now
		_last_try_t = now
		_post(want)
	elif not up and on and now - _last_try_t >= retry_every:
		_last_try_t = now
		_post(_shown)


func _post(activity: Dictionary) -> void:
	_mutex.lock()
	_want = activity
	_want_gen += 1
	_mutex.unlock()
	_wake.post()


func _exit_tree() -> void:
	stop()


func stop() -> void:
	if _thread == null:
		return
	_mutex.lock()
	_quit = true
	_mutex.unlock()
	_wake.post()
	_thread.wait_to_finish()
	_thread = null


# --- What to show ----------------------------------------------------------

## The parts of the game's state the status is made from.
func snapshot() -> Dictionary:
	var online: bool = game.role != OFFLINE
	var team := 0
	var role: int = Settings.value("role")
	if online:
		var me: Dictionary = game.my_entry()
		team = me.get("team", 0)
		role = me.get("role", role)
	if game.in_match and _match_start == 0:
		_match_start = int(Time.get_unix_time_from_system())
	elif not game.in_match:
		_match_start = 0
	return {
		"in_match": game.in_match,
		"online": online,
		"in_lobby": game.in_lobby,
		"role": role,
		"greys": game.greys_per_team,
		"players": game.lobby.size(),
		"room_size": game.room_size(),
		"room": game.room_code,
		"maps_to_win": game.maps_to_win,
		"mine": game.map_wins[team],
		"theirs": game.map_wins[1 - team],
		"winner": -1 if game.match_winner < 0 else (0 if game.match_winner == team else 1),
		"start": _match_start,
	}


## The activity Discord shows for state `s` (see snapshot()).
static func activity_for(s: Dictionary) -> Dictionary:
	var a := {
		"assets": {"large_image": ICON_URL, "large_text": "Saucer Showdown"},
		"buttons": [{"label": "Get the game", "url": GAME_URL}],
	}
	var size := "%dv%d" % [s["greys"] + 1, s["greys"] + 1]
	if s["in_match"]:
		a["details"] = "%s · %s %s" % ["Overlord" if s["role"] == 0 else "Grey", size,
				"online" if s["online"] else "vs bots"]
		var score := "%d–%d" % [s["mine"], s["theirs"]]
		if s["winner"] >= 0:
			a["state"] = ("Won the match " if s["winner"] == 0 else "Lost the match ") + score
		elif s["maps_to_win"] <= 1:
			a["state"] = "Single round"
		else:
			a["state"] = "Round %d of %d · %s" % [s["mine"] + s["theirs"] + 1, 2 * s["maps_to_win"] - 1, score]
		if s["start"] > 0:
			a["timestamps"] = {"start": s["start"]}
	elif s["online"] and s["in_lobby"]:
		a["details"] = "In an online lobby"
		a["state"] = "%s, waiting for players" % size
	else:
		a["details"] = "In the menus"
	if s["online"] and s["in_lobby"] and s["room_size"] > 0:
		# A hash, so the room code itself isn't handed to Discord.
		a["party"] = {"id": "room-%d" % str(s["room"]).hash(), "size": [maxi(1, s["players"]), s["room_size"]]}
	return a


# --- Talking to Discord (worker thread) -------------------------------------

func _run() -> void:
	var link = null
	var done_gen := 0
	while true:
		_wake.wait()
		_mutex.lock()
		var quit := _quit
		var gen := _want_gen
		var act := _want
		_mutex.unlock()
		if quit:
			break
		if link != null and gen == done_gen:
			continue
		if link == null:
			link = _connect()
			if link == null:
				continue
		if _set_activity(link, act):
			done_gen = gen
		else:
			link.close()
			link = null
			_set_connected(false)
	if link != null:
		_set_activity(link, {})
		link.close()
	_set_connected(false)


func _set_connected(on: bool) -> void:
	_mutex.lock()
	connected = on
	_mutex.unlock()


static func ipc_paths() -> PackedStringArray:
	if not paths_override.is_empty():
		return paths_override
	var out := PackedStringArray()
	if OS.get_name() == "Windows":
		for i in 10:
			out.append("\\\\?\\pipe\\discord-ipc-%d" % i)
		return out
	var bases := PackedStringArray()
	for env: String in ["XDG_RUNTIME_DIR", "TMPDIR", "TMP", "TEMP"]:
		var v := OS.get_environment(env)
		if v != "" and not v in bases:
			bases.append(v.trim_suffix("/"))
	if not "/tmp" in bases:
		bases.append("/tmp")
	# Plain installs, then Flatpak and Snap, which keep it in a folder of their own.
	for sub: String in ["", "/app/com.discordapp.Discord", "/snap.discord", "/.flatpak/dev.vencord.Vesktop/xdg-run"]:
		for base: String in bases:
			for i in 10:
				out.append("%s%s/discord-ipc-%d" % [base, sub, i])
	return out


func _connect():
	var listed := {} # folder -> its files: connecting to a missing socket logs an engine error
	for path: String in ipc_paths():
		if not path.begins_with("\\\\"):
			var dir := path.get_base_dir()
			if not listed.has(dir):
				listed[dir] = DirAccess.get_files_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray()
			if not path.get_file() in listed[dir]:
				continue
		var link = PipeLink.new() if path.begins_with("\\\\") else SocketLink.new()
		if not link.open(path):
			continue
		if link.write(frame(Op.HANDSHAKE, {"v": 1, "client_id": app_id})):
			var reply := _read_frame(link)
			if reply.get("op") == Op.FRAME and reply.get("body", {}).get("evt") == "READY":
				_set_connected(true)
				return link
			if reply.get("op") == Op.CLOSE:
				push_warning("Discord refused the presence: %s" % reply.get("body", {}).get("message", ""))
		link.close()
	return null


func _set_activity(link, act: Dictionary) -> bool:
	var nonce := "%d-%d" % [Time.get_ticks_usec(), randi()]
	var args := {"pid": OS.get_process_id()}
	if not act.is_empty():
		args["activity"] = act
	if not link.write(frame(Op.FRAME, {"cmd": "SET_ACTIVITY", "args": args, "nonce": nonce})):
		return false
	for _i in 8: # skip anything else Discord says until our answer
		var reply := _read_frame(link)
		match reply.get("op", -1):
			Op.FRAME:
				var body: Dictionary = reply["body"]
				if body.get("nonce") == nonce:
					if body.get("evt") == "ERROR":
						push_warning("Discord didn't take the presence: %s" % body.get("data", {}).get("message", ""))
					else:
						_mutex.lock()
						sent += 1
						_mutex.unlock()
					return true
			Op.PING:
				link.write(frame(Op.PONG, reply["body"]))
			_:
				return false # closed or gone
	return true


static func frame(op: int, body: Dictionary) -> PackedByteArray:
	var json := JSON.stringify(body).to_utf8_buffer()
	var out := PackedByteArray()
	out.resize(8)
	out.encode_u32(0, op)
	out.encode_u32(4, json.size())
	out.append_array(json)
	return out


## The next frame as {"op", "body"}, or {} if the link failed.
static func _read_frame(link) -> Dictionary:
	var head: PackedByteArray = link.read(8)
	if head.size() < 8:
		return {}
	var n := head.decode_u32(4)
	if n > 1 << 20:
		return {}
	var data: PackedByteArray = link.read(n) if n > 0 else PackedByteArray()
	if data.size() < n:
		return {}
	var body = JSON.parse_string(data.get_string_from_utf8())
	return {"op": head.decode_u32(0), "body": body if body is Dictionary else {}}


## Linux and macOS: Discord's Unix socket.
class SocketLink:
	var _s := StreamPeerUDS.new()

	func open(path: String) -> bool:
		if _s.connect_to_host(path) != OK:
			return false
		var end := Time.get_ticks_msec() + 1000
		while Time.get_ticks_msec() < end:
			_s.poll()
			match _s.get_status():
				StreamPeerSocket.STATUS_CONNECTED:
					return true
				StreamPeerSocket.STATUS_CONNECTING:
					OS.delay_msec(5)
				_:
					return false
		return false

	func write(data: PackedByteArray) -> bool:
		_s.poll()
		return _s.get_status() == StreamPeerSocket.STATUS_CONNECTED and _s.put_data(data) == OK

	func read(n: int) -> PackedByteArray:
		var end := Time.get_ticks_msec() + READ_TIMEOUT_MS
		while Time.get_ticks_msec() < end:
			_s.poll()
			if _s.get_available_bytes() >= n:
				return _s.get_data(n)[1]
			if _s.get_status() != StreamPeerSocket.STATUS_CONNECTED:
				break
			OS.delay_msec(5)
		return PackedByteArray()

	func close() -> void:
		_s.disconnect_from_host()


## Windows: Discord's named pipe, opened like a file. Reads block until Discord
## answers, which it does at once; that's why this runs on its own thread.
class PipeLink:
	var _f: FileAccess

	func open(path: String) -> bool:
		_f = FileAccess.open(path, FileAccess.READ_WRITE)
		return _f != null

	func write(data: PackedByteArray) -> bool:
		_f.store_buffer(data)
		_f.flush()
		return _f.get_error() == OK

	func read(n: int) -> PackedByteArray:
		var data := _f.get_buffer(n)
		return data if data.size() == n else PackedByteArray()

	func close() -> void:
		_f.close()
