extends Node2D
## Game shell. Offline and online play run the same loop:
##  1. Every machine samples its local devices into one input packet per tick
##     and hands it to the host. Offline, this machine is the host.
##  2. The host applies seat changes and, once it has everyone's input for a
##     tick, packs it into a confirmed InputFrame and sends it to everyone.
##  3. Every machine runs its sim at the "present", ahead of the last
##     confirmed frame. For ticks not yet confirmed it predicts: its own input
##     is known, everyone else is assumed to still be doing what they last did.
##     When a confirmed frame disagrees with a prediction, it rewinds to the
##     saved state of that tick and replays up to the present (rollback).
## So all machines end up running the identical match, and nobody waits for
## the network unless the present gets MAX_AHEAD ticks past the confirmed
## frames. Offline, every frame is confirmed at once and nothing is predicted.
## Restarts, pause and the score are the host's call.
##
## Outside a match the game sits in the menus (menus.gd) with a bot match
## playing behind them. Online, the room waits in the lobby between matches:
## everyone names themselves and picks a seat (a team, and whether they fly
## its Overlord or play a Grey), the host picks the team size and how well the
## bots play, and the match starts once everyone says they're ready. When the
## match is decided everyone votes: if they all want to play again it starts
## over with the same seats, otherwise (or after BACK_TO_LOBBY) everyone comes
## back to the lobby. Offline the one machine's vote decides.
##
## Local games have a lobby too, in the same `lobby` list: Player 1 (whatever
## opened it), each other gamepad or half of the keyboard that joins, and each
## phone, if phones are let in (scripts/phone/). See "Local games" below.

const Cfg = preload("res://scripts/sim/config.gd")
const E = preload("res://scripts/sim/entities.gd")
const Sim = preload("res://scripts/sim/sim.gd")
const Bot = preload("res://scripts/sim/bot.gd")
const InputFrame = preload("res://scripts/sim/input_frame.gd")
const LocalInput = preload("res://scripts/input/local_input.gd")
const NetPeer = preload("res://scripts/net/net_peer.gd")
const RelayLink = preload("res://scripts/net/relay_link.gd")
const RP = preload("res://relay/relay_protocol.gd")
const ArenaView = preload("res://scripts/view/arena_view.gd")
const Sound = preload("res://scripts/audio/sound.gd")
const Hud = preload("res://scripts/view/hud.gd")
const Menus = preload("res://scripts/ui/menus.gd")
const Settings = preload("res://scripts/settings.gd")
const Updater = preload("res://scripts/update/updater.gd")
const Presence = preload("res://scripts/discord/presence.gd")
const SteamLink = preload("res://scripts/steam/steam.gd")
const Phones = preload("res://scripts/phone/phones.gd")
const DEVICE_LABEL_MAX := 14 # letters; a lobby row has to fit a name beside it

enum Role { OFFLINE, HOST, CLIENT }
const Msg = NetPeer.Msg
## What each place in an input packet belongs to. Phones only play local games,
## so what goes over the network never has theirs.
const PLACES := LocalInput.DEVICES + Phones.DEVICES

const LOCAL := NetPeer.HOST_ID # the host's own peer id, online or off
const ONLINE_DELAY := 2 # ticks (~33 ms) of input delay online; it makes rollbacks shallower
const MAX_AHEAD := 12 # ticks (200 ms) the present may run past the confirmed frames
const SUM_EVERY := 60 # clients report a checksum this often
const SYNC_EVERY := 30 # host tells clients how early their inputs arrive this often
const TARGET_LEAD := 1.0 # ticks early a client's input should reach the host
const WAIT_NOTICE := 30 # ticks stalled before the HUD says so
const PING_EVERY := 60 # clients time a round trip to the host this often
const NEXT_ROUND := 600 # ticks after a round is won (not the match) before the next one starts on its own
const BACK_TO_LOBBY := 600 # ticks after a match is won before everyone goes back on their own, unless all voted to play again
const BANNER_HOLD := 90 # ticks the win pop-up shows before the match board, ignoring presses so a held key can't skip it or vote
const TEAM_SIZES := [1, 2, 3] # greys per team: 2v2, 3v3, 4v4
const MATCH_LENGTHS := [1, 2, 3] # map wins that take the match: a single map, best of 3, best of 5
## What a player plays: a team's one Overlord (its saucer), or one of its Greys.
const OVERLORD := 0
const GREY := 1
const ROLE_NAMES := ["Overlord", "Grey"]

var sim: Sim # the match, or the bots playing behind the menus
var in_match := false
var humans: Dictionary = {} # host: "peer:device" -> {"team": int, "idx": int}; idx 0 is the Overlord
var greys_per_team := 1 # 1 = 2v2, 2 = 3v3, 3 = 4v4
var bot_skill: int = Bot.Skill.NORMAL # Bot.Skill: ours offline or hosting, the host's as a client
var lobby: Array = [] # online: [{"id": peer id, "name": String, "team": int, "role": OVERLORD or GREY, "slot": which Grey, "wants": peer id asked to swap seats with, or 0, "ready": bool}], in join order
var in_lobby := false # online: the host has us in its room
var player_name := "" # what this machine's player is called online
var maps_to_win := 2 # map wins that take the match: ours offline or hosting, the host's as a client
var map_wins := [0, 0]
var map_results: Array = [] # each decided map of this match, in order: [winning team, Sim.Win]
var match_winner := -1
var win_confirmed := false # sim.winner is set and every frame up to it is confirmed
var replay_votes: Array = [] # peer ids that voted to play the decided match again
var my_vote := 0 # this machine's vote on the decided match: 1 play again, -1 back to the lobby, 0 not yet
var paused := false
var show_help := false # the controls overlay, toggled with F1
var local_lobby := false # offline: in the Play local lobby, or a match started from it
var phones: Phones # set while phones can join a local game
var updater: Updater
var presence: Presence
var steam: SteamLink

var role := Role.OFFLINE
var net: NetPeer # a RelayLink when going through the relay
var relay_address := "%s:%d" % [RP.HOST_NAME, RP.PORT] # --relay=HOST[:PORT] overrides it
var room_code := "" # the relay room we host or joined
var ping_ms := -1 # client: round trip to the host, relay included
var input_delay := 0
var fingerprint := 0 # proves to the host that we run the same sim; 0 until needed
var fake_lag_ms := 0 # testing aid: delay every packet we send (--lag=N)
var net_status := "" # one line for the HUD
var you := "" # this machine's players, e.g. "P2"
var notice := "" # a passing message for the HUD
var notice_t := 0.0
var waiting_t := 0 # ticks the present has been held up by the network
var rollbacks := 0 # times the present was rewound and replayed
var resyncs := 0 # host: clients put back in step after a checksum mismatch or a lossy reconnect
var record_sums := false # tests: keep every final tick's checksum in sums_log
var sums_log := {} # "epoch:tick" -> checksum

var _epoch := 0
var _seed := 0
var _win_ticks := 0
var _next_sent := false
var _input = LocalInput.new() # untyped so tests can script it
var _view: ArenaView
var _sound: Sound
var _hud: Hud
var _menu: Menus
var _host_port := NetPeer.PORT
var _join_addr := ""

# The timeline, on every machine. The present is sim.tick.
var _cframes := {} # tick -> confirmed frame
var _confirmed := 0 # frames for every tick before this are confirmed
var _verified := 0 # every tick before this was stepped with its confirmed frame, so the state here is final
var _used := {} # tick -> frame the present was stepped with
var _states := {} # tick -> sim state before stepping that tick, for ticks not yet verified
var _local := {} # tick -> this machine's input packet for it
var _lead_idle := true # this machine's own player hasn't touched anything this match
var _next_input := 0 # next tick to sample local input for
var _last_cframe := PackedByteArray() # newest confirmed frame: the basis of predictions
var _solo := true # local: Player 1 is the only one playing at this machine, so every keyboard and gamepad is theirs
var _my_seats: Array = [] # [unit id, device index] for players at this machine
var _shown: Array = [] # [tick, type, team, pos] effects already shown, so replays don't repeat them

# Host only
var _peers := {} # peer id -> {"greeted", "from" (first tick it owes input for), "inputs" {tick: packet}, "lead", "leads"}
var _prev_buttons := {} # "peer:device" -> button byte in the last frame
var _sums := {} # tick -> checksum, to check clients against

# Client only
var _started := false
var _drift := 0 # ticks to gain (+) or lose (-) to keep our inputs arriving on time


func _ready() -> void:
	randomize()
	bot_skill = Settings.value("bot_skill")
	maps_to_win = _saved_maps_to_win()
	_view = ArenaView.new()
	add_child(_view)
	_sound = Sound.new()
	add_child(_sound)
	_hud = Hud.new()
	_hud.game = self
	add_child(_hud)
	updater = Updater.new()
	add_child(updater)
	updater.check()
	presence = Presence.new()
	presence.game = self
	add_child(presence)
	steam = SteamLink.new()
	steam.game = self
	add_child(steam) # before the name below, which may be the Steam one
	_menu = Menus.new()
	_menu.game = self
	add_child(_menu)
	Settings.apply_all()
	_peers[LOCAL] = _peer_state(true)
	player_name = Settings.player_name()
	_start_attract()
	_read_cmdline()


func _read_cmdline() -> void:
	var host_now := false
	for a: String in OS.get_cmdline_user_args():
		if a == "--host":
			host_now = true
		elif a.begins_with("--join="):
			_join_addr = a.trim_prefix("--join=")
		elif a.begins_with("--port="):
			_host_port = int(a.trim_prefix("--port="))
		elif a.begins_with("--lag="):
			fake_lag_ms = int(a.trim_prefix("--lag="))
		elif a.begins_with("--relay="):
			relay_address = a.trim_prefix("--relay=")
		elif a.begins_with("--local"):
			start_local(clampi(int(a.trim_prefix("--local=")), 1, 3) if a.contains("=") else 1)
	if host_now:
		host_lan(_host_port)
	elif _join_addr != "":
		join(_join_addr)
	else:
		steam.join_launch_room()


# --- Going online --------------------------------------------------------

## Host through the relay; a room code arrives shortly. Returns "" or what
## went wrong.
func host() -> String:
	close_local()
	if role != Role.OFFLINE:
		leave()
	_ensure_fingerprint()
	var link := RelayLink.new()
	link.lag_ms = fake_lag_ms
	var err := link.host_relay(_split_host(relay_address), _split_port(relay_address, RP.PORT))
	if err != OK:
		return "Couldn't reach the relay server (%s)." % error_string(err)
	net = link
	role = Role.HOST
	room_code = ""
	input_delay = ONLINE_DELAY
	_open_lobby()
	net_status = "Opening a room…"
	return ""


## Host directly on this machine (LAN, or a forwarded port). Returns "" or
## what went wrong.
func host_lan(port: int = NetPeer.PORT) -> String:
	close_local()
	if role != Role.OFFLINE:
		leave()
	_ensure_fingerprint()
	net = NetPeer.new()
	net.lag_ms = fake_lag_ms
	var err := net.host(port)
	if err != OK:
		net = null
		return "Couldn't host on port %d (%s)." % [port, error_string(err)]
	role = Role.HOST
	_host_port = port
	input_delay = ONLINE_DELAY
	_open_lobby()
	_say("Hosting. Friends join at %s" % _host_address())
	return ""


## Join by room code (through the relay), or by "address[:port]" for a
## direct host. Returns "" or what went wrong.
func join(where: String) -> String:
	close_local()
	if role != Role.OFFLINE:
		leave()
	where = where.strip_edges()
	if where == "":
		return "Type the room code first."
	_ensure_fingerprint()
	var code := RP.normalize_code(where)
	if code != "":
		var link := RelayLink.new()
		link.lag_ms = fake_lag_ms
		var err := link.join_relay(_split_host(relay_address), _split_port(relay_address, RP.PORT), code)
		if err != OK:
			return "Couldn't reach the relay server (%s)." % error_string(err)
		net = link
		room_code = code
	else:
		net = NetPeer.new()
		net.lag_ms = fake_lag_ms
		var err := net.join(_split_host(where), _split_port(where, NetPeer.PORT))
		if err != OK:
			net = null
			return "Couldn't start connecting (%s)." % error_string(err)
		room_code = ""
	role = Role.CLIENT
	_join_addr = where
	_started = false
	_end_local_match()
	_epoch = -1
	input_delay = ONLINE_DELAY
	paused = false
	ping_ms = -1
	net_status = "Joining %s…" % (room_code if room_code != "" else where)
	return ""


## Join the room of an invite the player accepted outside the game, leaving
## whatever is going on here for it.
func join_invited(code: String) -> void:
	var err := join(code)
	_menu.show_page("online") # says how joining is going
	if err != "":
		_say(err)


func _split_host(address: String) -> String:
	return address.get_slice(":", 0) if address.count(":") == 1 else address


func _split_port(address: String, fallback: int) -> int:
	return int(address.get_slice(":", 1)) if address.count(":") == 1 else fallback


## Leave the room (or close it, as host) and go back to the menus.
func leave() -> void:
	_go_offline("")


func _go_offline(reason: String) -> void:
	if net != null:
		net.close()
		net = null
	role = Role.OFFLINE
	input_delay = 0
	net_status = ""
	room_code = ""
	ping_ms = -1
	_started = false
	in_lobby = false
	lobby.clear()
	bot_skill = Settings.value("bot_skill")
	maps_to_win = _saved_maps_to_win()
	for id: int in _peers.keys():
		if id != LOCAL:
			_drop_peer(id)
	if reason != "":
		_say(reason)
	_stop_match()


## Host: a fresh room with just us in it, sitting in the lobby.
func _open_lobby() -> void:
	_end_local_match()
	in_lobby = true
	lobby = [{"id": LOCAL, "name": player_name, "team": 0, "role": OVERLORD, "slot": 0, "wants": 0, "ready": false}]


func _end_local_match() -> void:
	if in_match:
		_stop_match()


func _ensure_fingerprint() -> void:
	if fingerprint == 0:
		fingerprint = NetPeer.sim_fingerprint()


func _host_address() -> String:
	var lan := NetPeer.lan_addresses()
	var a: String = lan[0] if lan.size() > 0 else "this machine's address"
	return a if _host_port == NetPeer.PORT else "%s:%d" % [a, _host_port]


# --- Matches -------------------------------------------------------------

## Straight into a local match with just Player 1, as the Overlord or a Grey
## (the saved choice when not given), without stopping in the lobby.
func start_local(greys: int, as_role := -1) -> void:
	close_local()
	if as_role in [OVERLORD, GREY]:
		Settings.set_value("role", as_role)
	open_local(false)
	greys_per_team = greys
	start_local_match()


## Host: everyone in the lobby takes the seat they picked.
func start_match() -> void:
	if role != Role.HOST or in_match:
		return
	humans.clear()
	for e: Dictionary in lobby:
		humans[_key(e["id"], "kb1")] = {"team": e["team"], "idx": unit_idx(e)}
		e["ready"] = false # next time round, everyone says so again
	_start_match()
	_send_lobby()


## Which of their team's units a lobby entry plays, as in Sim.unit_at().
static func unit_idx(e: Dictionary) -> int:
	return 0 if e["role"] == OVERLORD else 1 + e["slot"]


func _start_match() -> void:
	in_match = true
	paused = false
	_prev_buttons.clear()
	_new_match()


## Host or offline: the match is over (or abandoned); back to the lobby or menu.
func end_match() -> void:
	if role == Role.CLIENT or not in_match:
		return
	_stop_match()
	_send_lobby()


func _stop_match() -> void:
	in_match = false
	paused = false
	humans.clear()
	if phones != null:
		phones.paused_by = ""
	if local_lobby:
		_fit_lobby()
	map_wins = [0, 0]
	map_results = []
	match_winner = -1
	replay_votes.clear()
	my_vote = 0
	_start_attract()


# --- Local games ---------------------------------------------------------
# A local game's players are entries in `lobby`, as online, but each is a
# device here: Player 1 is LOCAL, the others at this machine DEVICE_ID + their
# place in an input packet, and phones Phones.FIRST_ID + theirs. "num" is the
# n of "Player n".

const DEVICE_ID := 200
## How long after a question comes or goes on a player's row their A and B do
## nothing, in ms: they were pressing them for something else.
const ANSWER_DELAY := 400

# The gamepads' markers in the lobby: player id -> [team, role, id of the
# player in that seat or 0 if it's open]. With none, it's on their own seat.
var _points := {}
var _questions := {} # player id -> [who's asking for their seat or 0, since when in ms]


## Open the Play local lobby, with Player 1 in the seat they had last time and
## (if `with_phones`) phones let in if they were. Returns "" or what went wrong
## with the phones; the lobby is open either way.
func open_local(with_phones := true) -> String:
	close_local()
	if role != Role.OFFLINE:
		leave()
	_end_local_match()
	local_lobby = true
	_input.lead_joins = true
	var greys: int = Settings.value("team_size")
	greys_per_team = greys if greys in TEAM_SIZES else 2
	lobby.clear()
	var r: int = GREY if Settings.value("role") == GREY else OVERLORD
	var mine := _add_player(LOCAL, "")
	_put(mine, clampi(Settings.value("team"), 0, 1), r, Settings.value("slot"))
	return open_phones() if with_phones and Settings.value("phones") else ""


func close_local() -> void:
	close_phones()
	if not local_lobby:
		return
	local_lobby = false
	_input.lead_joins = false
	lobby.clear()
	_points.clear()
	_questions.clear()
	_end_local_match()


## Let phones join (see scripts/phone/phones.gd). Returns "" or what went wrong.
func open_phones() -> String:
	if not local_lobby or phones != null:
		return ""
	var p := Phones.new()
	p.game = self
	var err := p.start()
	if err == "":
		phones = p
	return err


## Stop phones joining, and let go of any that have.
func close_phones() -> void:
	if phones == null:
		return
	for e: Dictionary in lobby.duplicate():
		if is_phone(seat_key(e["id"])):
			remove_player(e["id"])
	phones.stop()
	phones = null


## Start the match with everyone in the lobby in the seat they picked. Returns
## "" or why not.
func start_local_match() -> String:
	var playing := lobby.filter(func(e: Dictionary) -> bool: return here(e["id"]))
	if playing.is_empty():
		return "Nobody has a seat yet: take one to play."
	humans.clear()
	_solo = _entry(LOCAL).size() > 0
	for e: Dictionary in lobby:
		if e in playing:
			humans[seat_key(e["id"])] = {"team": e["team"], "idx": unit_idx(e)}
		if e["id"] >= DEVICE_ID:
			_solo = false
		e["ready"] = false
		e["wants"] = 0
	_points.clear()
	_questions.clear()
	_start_match()
	return ""


## The humans key of player `id` in a local game.
func seat_key(id: int) -> String:
	return _key(LOCAL, PLACES[0] if id == LOCAL else (LocalInput.DEVICES[id - DEVICE_ID] if id >= DEVICE_ID \
			else Phones.DEVICES[id - Phones.FIRST_ID]))


func _id_of(key: String) -> int:
	var device := key.get_slice(":", 1)
	if is_phone(key):
		return Phones.FIRST_ID + Phones.DEVICES.find(device)
	var place := LocalInput.DEVICES.find(device)
	return LOCAL if place == 0 else DEVICE_ID + place


static func is_phone(key: String) -> bool:
	return key.contains(":phone")


## Whether a local player's device is there; only a phone's might not be.
func here(id: int) -> bool:
	return id < Phones.FIRST_ID or id >= DEVICE_ID or (phones != null and phones.here(id))


func _entry(id: int) -> Dictionary:
	for e: Dictionary in lobby:
		if e["id"] == id:
			return e
	return {}


## Player `id` of a local game, new to the lobby and without a seat yet.
func _add_player(id: int, name: String) -> Dictionary:
	var num := 1 if id == LOCAL else 2
	while lobby.any(func(e: Dictionary) -> bool: return e["num"] == num):
		num += 1
	var e := {"id": id, "name": name if name != "" else "Player %d" % num, "num": num, "team": -1, "role": GREY, "slot": 0, "wants": 0, "ready": false}
	lobby.append(e)
	return e


## A phone or another device here joins: it gets a seat in the lobby, on a
## bigger team size if every one is taken. Mid-match a phone picks an open seat
## itself, so its team is -1 until then.
func add_player(id: int, name := "") -> void:
	var e := _add_player(id, name)
	if not in_match:
		_fit_lobby()
	_say("%s joined." % e["name"])


func remove_player(id: int) -> void:
	unsit(id, false)
	lobby.erase(_entry(id))
	_drop_swaps(id)
	_points.erase(id)
	_questions.erase(id)


## Player 1 gives up their seat, to a bot or whoever wants it. Picking an open
## seat gets them back in.
func leave_seat() -> void:
	if local_lobby and not in_match:
		remove_player(LOCAL)


## Give every player a seat of their own: the one they had if it's still
## theirs, else one on the smaller team, its Overlord first.
func _fit_lobby() -> void:
	while lobby.size() > room_size() and greys_per_team < TEAM_SIZES.max():
		greys_per_team += 1
	var everyone := lobby
	lobby = []
	var seatless := []
	for e: Dictionary in everyone:
		if e["team"] >= 0 and seat_free(e["team"], e["role"], e["slot"]):
			lobby.append(e)
		else:
			seatless.append(e)
	for e: Dictionary in seatless:
		var team := 0 if _team_count(0) <= _team_count(1) else 1
		_put(e, team, _free_role(team, OVERLORD))
		lobby.append(e)
	lobby.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return everyone.find(a) < everyone.find(b))


## What the devices here do in the lobby, besides Player 1's, which works the
## menus. A gamepad's stick points its marker at a seat, and its buttons do the
## rest (see pad_in_lobby()). Player 1 may be using Enter and the arrows, so
## half a keyboard makes do with its fire key, which joins and then tries the
## next seat, and its beam key, which leaves. Asked for their seat, everyone
## says yes with the first of their two buttons and no with the second.
func _step_lobby() -> void:
	for device: String in LocalInput.DEVICES:
		var id: int = DEVICE_ID + _input.place(device)
		if device == _input.lead:
			continue
		var e := _entry(id)
		if device.begins_with("kb"):
			if _input.pressed(device, "action"):
				if e.is_empty():
					_join_lobby(id)
				elif not _answered(id, true):
					_next_seat(e)
			elif not e.is_empty() and _input.pressed(device, "beam") and not _answered(id, false):
				if e["wants"] != 0:
					_ask_swap(id, 0)
				else:
					_leave_lobby(e)
		elif not e.is_empty():
			if not _input.plugged(device):
				_leave_lobby(e)
				continue
			var way: Vector2i = _input.flicked(device)
			if way != Vector2i.ZERO:
				_point_toward(e, way)


## A gamepad other than Player 1's pressed the button that accepts, or the one
## that goes back. They answer whoever asks for its player's seat; otherwise
## they pick the seat it points at or bring the marker home; and with the
## marker home they say ready, or take that back and then leave.
func pad_in_lobby(device: String, accept: bool) -> void:
	var id: int = DEVICE_ID + _input.place(device)
	var e := _entry(id)
	if e.is_empty():
		if accept:
			_join_lobby(id)
		return
	if _answered(id, accept):
		return
	var at := point_of(id)
	if accept:
		if e["wants"] != 0:
			return # still waiting for an answer
		if at.is_empty():
			_set_ready(id, true)
		elif can_pick(e, at):
			if at[2] == 0:
				_set_seat(id, at[0], at[1], at[3])
			else:
				_ask_swap(id, at[2])
	elif not at.is_empty() or e["wants"] != 0:
		_points.erase(id)
		_ask_swap(id, 0)
	elif settled(id):
		_set_ready(id, false)
	else:
		_leave_lobby(e)


## Whether player `id` of a local game is ready, which settles their seat: they
## can't move or swap, or be asked to, until they take it back.
func settled(id: int) -> bool:
	return local_lobby and _entry(id).get("ready", false)


## Whether `device` is at this machine, in its lobby, and not Player 1's.
func is_guest(device: String) -> bool:
	return local_lobby and not in_match and device != "" and device != _input.lead


func guest_place(device: String) -> int:
	return _input.place(device)


## What local player `id` plays with: "phone", "gamepad" or "keyboard".
func device_name(id: int) -> String:
	if is_phone(seat_key(id)):
		return "phone"
	for d: String in LocalInput.DEVICES:
		if _input.place(d) == (0 if id == LOCAL else id - DEVICE_ID):
			return "gamepad" if d.begins_with("pad") else "keyboard"
	return ""


## The same for the lobby to show, by make or model where we can tell:
## "Joy-Con R", "iPhone". Never longer than DEVICE_LABEL_MAX.
func device_label(id: int) -> String:
	var out := device_name(id)
	if out == "phone" and phones != null:
		out = phones.label(id)
	elif out == "gamepad":
		for d: String in LocalInput.DEVICES:
			if _input.place(d) == (0 if id == LOCAL else id - DEVICE_ID):
				out = _input.pad_label(d)
	return out if out.length() <= DEVICE_LABEL_MAX else out.left(DEVICE_LABEL_MAX - 1).strip_edges() + "…"


func pad_device(pad: int) -> String:
	return _input.pad_device(pad)


## What local player `id`'s buttons for yes and no are called, or [] if they
## have none (phones, and Player 1, who has the menus).
func answer_keys(id: int) -> Array:
	if id == LOCAL or is_phone(seat_key(id)):
		return []
	for d: String in LocalInput.DEVICES:
		if _input.place(d) != id - DEVICE_ID:
			continue
		if d.begins_with("pad"):
			var kind: int = Settings.Pads.kind(_input.pad_id(d))
			return [Settings.Pads.button_name(JOY_BUTTON_A, kind), Settings.Pads.button_name(JOY_BUTTON_B, kind)]
		return ["action", "beam"].map(func(a: String) -> String: return Settings.key_names(d, [Settings.keys(d, a)[0]]))
	return []


func _join_lobby(id: int) -> void:
	if make_room():
		add_player(id)
	else:
		_say("Every seat is taken.")


func _leave_lobby(e: Dictionary) -> void:
	remove_player(e["id"])
	_say("%s left." % e["name"])


## A team's seats, its Overlord's first: [team, role, id of the player in it or
## 0, slot]. A Grey's slot says which of the team's Greys it is, and so what it
## looks like.
func seats_of(team: int) -> Array:
	var out := []
	for r: int in [OVERLORD, GREY]:
		for slot in seats_for(r):
			var id := 0
			for e: Dictionary in lobby:
				if e["team"] == team and e["role"] == r and e["slot"] == slot:
					id = e["id"]
			out.append([team, r, id, slot])
	return out


## The seat player `id`'s marker is on, as in seats_of(), or [] if that's their
## own, or the one they pointed at has changed hands.
func point_of(id: int) -> Array:
	var at: Array = _points.get(id, [])
	return at if not at.is_empty() and at in seats_of(at[0]) else []


## A guest's stick went `way`: their marker moves one seat over in the lineup,
## which has the saucers above and every Grey in a row below, the teams facing
## each other. That takes back anything they'd asked.
func _point_toward(e: Dictionary, way: Vector2i) -> void:
	if settled(e["id"]):
		return
	var at := point_of(e["id"])
	if at.is_empty():
		at = [e["team"], e["role"], e["id"], e["slot"]]
	var to := []
	if way.y != 0:
		var r := OVERLORD if way.y < 0 else GREY
		if r == at[1]:
			return
		var home: bool = r == GREY and e["role"] == GREY and e["team"] == at[0]
		to = seats_of(at[0])[0 if r == OVERLORD else 1 + (e["slot"] if home else greys_per_team / 2)]
	else:
		var theirs := seats_of(1).filter(func(o: Array) -> bool: return o[1] == at[1])
		theirs.reverse()
		var row := seats_of(0).filter(func(o: Array) -> bool: return o[1] == at[1]) + theirs
		to = row[clampi(row.find(at) + way.x, 0, row.size() - 1)]
	if to == at:
		return
	if to[2] == e["id"]:
		_points.erase(e["id"])
	else:
		_points[e["id"]] = to
	_ask_swap(e["id"], 0)


## Whether player `e` would gain anything from seat `at`, and can get it.
func can_pick(e: Dictionary, at: Array) -> bool:
	return at[2] != e["id"] and not settled(e["id"]) and (at[2] == 0 or here(at[2]) and not settled(at[2]))


## Who's asking local player `id` for their seat, or 0. One at a time: the next
## has to wait for an answer to the first.
func asker(id: int) -> int:
	return _question(id)[0]


## Whether a question for player `id` has just come or gone.
func just_asked(id: int) -> bool:
	return Time.get_ticks_msec() - _question(id)[1] < ANSWER_DELAY


func _question(id: int) -> Array:
	var q: Array = _questions.get(id, [0, -ANSWER_DELAY])
	if q[0] != 0 and _entry(q[0]).get("wants", 0) == id:
		return q
	var next := 0
	for o: Dictionary in lobby:
		if o["wants"] == id:
			next = o["id"]
			break
	if next != q[0]:
		q = [next, Time.get_ticks_msec()]
		_questions[id] = q
	return q


## Player `id` pressed their button for yes or no. False if nobody's asking, so
## it's for something else.
func _answered(id: int, yes: bool) -> bool:
	if just_asked(id):
		return true
	var who := asker(id)
	if who == 0:
		return false
	answer_swap(id, who, yes)
	return true


## Local player `id` says whether they'll swap seats with `other`, who asked.
func answer_swap(id: int, other: int, yes: bool) -> void:
	var e := _entry(id)
	var o := _entry(other)
	if in_match or e.is_empty() or o.is_empty() or o["wants"] != id:
		return
	if yes:
		_ask_swap(id, other)
		_say("%s and %s swapped seats." % [e["name"], o["name"]])
	else:
		_ask_swap(other, 0)
		_say("%s is keeping their seat." % e["name"])


## Half a keyboard's fire key: the next open seat, or with none open, ask the
## next player, and past the last nobody.
func _next_seat(e: Dictionary) -> void:
	var seats := seats_of(0) + seats_of(1)
	var at := seats.find([e["team"], e["role"], e["id"], e["slot"]])
	for k in range(1, seats.size()):
		var to: Array = seats[(at + k) % seats.size()]
		if to[2] == 0:
			_set_seat(e["id"], to[0], to[1], to[3])
			return
	var ids := []
	for o: Dictionary in lobby:
		if can_pick(e, [o["team"], o["role"], o["id"], o["slot"]]):
			ids.append(o["id"])
	var next: int = ids.find(e["wants"]) + 1
	_ask_swap(e["id"], ids[next] if next < ids.size() else 0)


## Whether one more player fits in a local game. If not, a phone that has
## dropped out loses its place.
func make_room() -> bool:
	return lobby.size() < 2 * (1 + TEAM_SIZES.max()) or (phones != null and phones.forget_one())


## The units bots are playing, for a phone to pick from: [team, role, slot].
func open_seats() -> Array:
	var out := []
	for team in 2:
		for idx in 1 + greys_per_team:
			if _idx_open(team, idx):
				out.append([team, OVERLORD if idx == 0 else GREY, maxi(0, idx - 1)])
	return out


func _idx_open(team: int, idx: int) -> bool:
	return idx <= greys_per_team and not humans.values().any(func(h: Dictionary) -> bool: return h["team"] == team and h["idx"] == idx)


## Mid-match: phone `id` takes over a bot's seat, or with `any`, another on the
## same team if that one is taken.
func sit_phone(id: int, team: int, r: int, slot: int, any := false) -> void:
	if not in_match:
		return
	var idx := 0 if r == OVERLORD else 1 + slot
	if any:
		for k: int in [idx] + range(1, 1 + greys_per_team) + [0]:
			if _idx_open(team, k):
				idx = k
				break
	if idx < 0 or not _idx_open(team, idx):
		return
	var e := _entry(id)
	e["team"] = team
	e["role"] = OVERLORD if idx == 0 else GREY
	e["slot"] = maxi(0, idx - 1)
	humans[seat_key(id)] = {"team": team, "idx": idx}
	_refresh_labels()


## Mid-match: a player has gone, so a bot takes over.
func unsit(id: int, say := true) -> void:
	var key := seat_key(id)
	if not in_match or not humans.has(key):
		return
	humans.erase(key)
	_prev_buttons.erase(key)
	replay_votes.erase(id)
	_refresh_labels()
	if say:
		_say("%s's phone dropped out; a bot takes over." % _name_of(id))
	_replay_if_agreed()


## Pausing from a phone opens the menu here, and any phone can close it again.
func pause_from_phone(name: String, on: bool) -> void:
	if not in_match or win_confirmed:
		return
	if on and not _menu.is_open():
		phones.paused_by = name
		_menu.pause()
	elif not on and _menu.is_open():
		_menu.unpause()


func next_from_phone() -> void:
	if in_match and win_confirmed and _win_ticks > BANNER_HOLD and match_winner < 0:
		_advance_map()


func vote_from_phone(id: int, again: bool) -> void:
	if _win_ticks > BANNER_HOLD:
		_vote(id, again)


## Bots playing a 4v4 behind the menus. It never touches the network.
func _start_attract() -> void:
	if sim != null:
		sim.dispose()
	sim = Sim.new(randi(), 3, Bot.Skill.NORMAL)
	_view.sim = sim
	_view.labels = {}
	_sound.sim = sim
	_sound.quiet = true
	_sound.menu_music()
	win_confirmed = false
	waiting_t = 0
	you = ""
	_shown.clear()


func _step_attract() -> void:
	if sim.winner >= 0:
		_start_attract()
	sim.step_frame(InputFrame.all_bots(sim.units.size()))
	if not sim.events.is_empty():
		_view.add_events(sim.events)
		_sound.add_events(sim.events)


func _new_match() -> void:
	map_wins = [0, 0]
	map_results = []
	match_winner = -1
	_new_map()


## Host or offline: everyone voted to play the decided match again, so it
## starts over with the same seats.
func _replay() -> void:
	_new_match()
	_say("Rematch! " + map_intro())


func _new_map() -> void:
	_epoch += 1
	_seed = randi()
	_begin(_seed, greys_per_team, bot_skill, PackedByteArray())
	for id: int in _peers:
		if id != LOCAL and _peers[id]["greeted"]:
			_send_start(id)


## The settings page's battle songs: one turned on or off, and playing one.
func songs_changed() -> void:
	_sound.songs_changed()


func listen(song: String) -> void:
	_sound.listen(song)


func listening() -> String:
	return _sound.listening()


## Set up a map from its seed, or from the host's snapshot when joining late.
func _begin(p_seed: int, greys: int, skill: int, snapshot: PackedByteArray) -> void:
	if sim != null:
		sim.dispose()
	greys_per_team = greys
	bot_skill = skill
	sim = Sim.new(p_seed, greys, skill)
	if not snapshot.is_empty():
		sim.load_state(snapshot)
	_cframes.clear()
	_used.clear()
	_states.clear()
	_local.clear()
	_shown.clear()
	_confirmed = sim.tick
	_verified = sim.tick
	_next_input = sim.tick
	win_confirmed = false
	_win_ticks = 0
	_next_sent = false
	replay_votes.clear()
	my_vote = 0
	waiting_t = 0
	_drift = 0
	_view.sim = sim
	_sound.sim = sim
	_sound.quiet = false
	_sound.match_music(sim.tick < 30)
	if sim.tick < 30: # not a late join or a resync
		_sound.go()
		_say(map_intro())
	if role != Role.CLIENT:
		_sums.clear()
		for id: int in _peers:
			_peers[id]["inputs"].clear()
			_peers[id]["from"] = sim.tick
		# Re-seat humans; a smaller team may not have their old slot.
		var seats := humans.duplicate()
		humans.clear()
		for key: String in seats:
			_seat(key, seats[key]["team"], seats[key]["idx"])
		_refresh_labels()
	_last_cframe = _idle_frame()


## Host: send `peer` the match as it stands at the last final tick, plus the
## confirmed frames since, so it can join or get back in step.
func _send_start(peer: int) -> void:
	var state: PackedByteArray = _states[_verified] if _verified < sim.tick else sim.save_state()
	net.send(peer, [Msg.START, _epoch, _seed, greys_per_team, bot_skill, map_wins[0], map_wins[1], match_winner, state, paused, maps_to_win, map_results])
	for t in range(_verified, _confirmed):
		net.send(peer, [Msg.FRAME, _epoch, t, _cframes[t]])


func _advance_map() -> void:
	if match_winner >= 0:
		end_match()
	else:
		_new_map()


# --- The tick ------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	_input.poll()
	if phones != null:
		phones.poll()
	_sound.ducked = in_match and _menu.is_open()
	Settings.set_in_menu(paused or _menu.is_open())
	notice_t = maxf(0.0, notice_t - Cfg.TICK)
	if net != null:
		_net_events()
	if not in_match:
		_lead_idle = true
		if local_lobby and _menu.page() == "local":
			_step_lobby()
		_step_attract()
		if role == Role.HOST and in_lobby and everyone_ready():
			start_match()
		if role == Role.CLIENT and in_lobby and Engine.get_physics_frames() % PING_EVERY == 0:
			net.send(LOCAL, [Msg.PING, Time.get_ticks_msec()])
		if net != null:
			net.flush()
		_update_status()
		return
	_check_full()
	if role != Role.CLIENT:
		_assemble()
	_reconcile()

	# Normally one tick per physics tick; a client that runs early or late
	# against the host drops or adds one every other tick until it's on time.
	var steps := 1
	if _drift != 0 and Engine.get_physics_frames() % 2 == 0:
		steps = 2 if _drift > 0 else 0
		_drift -= signi(_drift)
	var stalled := false
	for i in steps:
		if not _advance():
			stalled = sim.tick - _confirmed >= MAX_AHEAD
			break
	waiting_t = waiting_t + 1 if stalled and role != Role.OFFLINE else 0

	_check_win()
	if role == Role.HOST and Engine.get_physics_frames() % SYNC_EVERY == 0:
		_send_sync()
	if role == Role.CLIENT and _started and Engine.get_physics_frames() % PING_EVERY == 0:
		net.send(LOCAL, [Msg.PING, Time.get_ticks_msec()])
	if net != null:
		net.flush()
	_update_status()


## Move the present on one tick. Returns false if it can't right now.
func _advance() -> bool:
	if paused or (role == Role.OFFLINE and _menu.is_open()) or sim.winner >= 0:
		return false
	if role == Role.CLIENT and not _started:
		return false
	if sim.tick - _confirmed >= MAX_AHEAD:
		return false # too far past what's confirmed: wait for the network
	while _next_input <= sim.tick + input_delay:
		var packet := _local_packet()
		_local[_next_input] = packet
		if role == Role.CLIENT:
			net.send(LOCAL, [Msg.INPUT, _epoch, _next_input, packet])
		else:
			_peers[LOCAL]["inputs"][_next_input] = packet
		_next_input += 1
	if role != Role.CLIENT:
		_assemble()
		_reconcile()
		if sim.winner >= 0:
			return false
	var t := sim.tick
	var confirmed := _cframes.has(t)
	var f: PackedByteArray = _cframes[t] if confirmed else _predict(t)
	var final := confirmed and t == _verified
	if not final:
		_states[t] = sim.save_state()
	_used[t] = f
	sim.step_frame(f)
	_show_events(t, sim.events, false)
	if final:
		_verify_to(t + 1)
	return true


## Our best guess at tick t: everyone keeps doing what they last did, except
## the players at this machine, whose input we already have.
func _predict(t: int) -> PackedByteArray:
	var f := _last_cframe.duplicate()
	var packet = _local.get(t)
	if packet == null:
		return f
	for s: Array in _my_seats:
		var dst: int = s[0] * InputFrame.UNIT_BYTES
		var src: int = s[1] * InputFrame.UNIT_BYTES
		if dst + 4 >= f.size():
			continue
		for k in 4:
			f[dst + k] = packet[src + k]
		f[dst + 4] = packet[src + 4] & InputFrame.PLAY_BUTTONS
	return f


## Check the present against newly confirmed frames; rewind and replay from
## the first tick that was predicted wrong.
func _reconcile() -> void:
	var v := _verified
	var limit := mini(_confirmed, sim.tick)
	while v < limit and _used[v] == _cframes[v]:
		v += 1
	if v >= limit:
		if v > _verified:
			_verify_to(v)
		return
	rollbacks += 1
	var present := sim.tick
	sim.load_state(_states[v])
	for k in range(v, present):
		var f: PackedByteArray = _cframes[k] if _cframes.has(k) else _predict(k)
		_states[k] = sim.save_state()
		_used[k] = f
		sim.step_frame(f)
		_show_events(k, sim.events, true)
		if sim.winner >= 0:
			break # the replay ended the map sooner than the prediction did
	for k: int in _states.keys():
		if k >= sim.tick:
			_states.erase(k)
			_used.erase(k)
	_verify_to(mini(_confirmed, sim.tick))


## Ticks up to `v` are final: report their checksums and forget their history.
func _verify_to(v: int) -> void:
	for m in range(_verified + 1, v + 1):
		var report := m % SUM_EVERY == 0 and role != Role.OFFLINE
		if report or record_sums:
			var s := Sim.hash_state(_states[m]) if m < sim.tick else sim.checksum()
			if record_sums:
				sums_log["%d:%d" % [_epoch, m]] = s
			if report and role == Role.HOST:
				_sums[m] = s
				_sums.erase(m - SUM_EVERY * 20)
			elif report:
				net.send(LOCAL, [Msg.SUM, _epoch, m, s])
	for k in range(_verified, v):
		_states.erase(k)
		_used.erase(k)
		_cframes.erase(k)
		_local.erase(k)
	_verified = v


## Host: turn every tick that all players have sent input for into a
## confirmed frame.
func _assemble() -> void:
	var seats_changed := false
	while _all_inputs_in(_confirmed):
		var t := _confirmed
		var packets := {}
		for id: int in _peers:
			var p: Dictionary = _peers[id]
			if p["greeted"] and t >= p["from"]:
				packets[id] = p["inputs"][t]
				p["inputs"].erase(t)
		# Joins first, so a new player plays from this very tick.
		for id: int in packets:
			var packet: PackedByteArray = packets[id]
			for d in packet.size() / InputFrame.UNIT_BYTES:
				var key := _key(id, PLACES[d])
				var b: int = packet[d * InputFrame.UNIT_BYTES + 4]
				var pressed: int = b & ~int(_prev_buttons.get(key, 0))
				_prev_buttons[key] = b
				if not humans.has(key) and pressed & InputFrame.JOIN:
					_join(key)
					seats_changed = true
		var frame := InputFrame.all_bots(sim.units.size())
		for key: String in humans:
			var id := int(key.get_slice(":", 0))
			var dst := _unit_of(key).id * InputFrame.UNIT_BYTES
			frame[dst + 4] = 0 # a human with no packet this tick stands still
			if not packets.has(id):
				continue
			var packet: PackedByteArray = packets[id]
			var src := PLACES.find(key.get_slice(":", 1)) * InputFrame.UNIT_BYTES
			for k in 4:
				frame[dst + k] = packet[src + k]
			frame[dst + 4] = packet[src + 4] & InputFrame.PLAY_BUTTONS
		_confirm(t, frame)
		if net != null:
			net.send(0, [Msg.FRAME, _epoch, t, frame])
	if seats_changed:
		_refresh_labels()


func _all_inputs_in(t: int) -> bool:
	for id: int in _peers:
		var p: Dictionary = _peers[id]
		if p["greeted"] and t >= p["from"] and not p["inputs"].has(t):
			return false
	return true


func _confirm(t: int, frame: PackedByteArray) -> void:
	_cframes[t] = frame
	_confirmed = t + 1
	_last_cframe = frame


## A frame where the seated humans stand still and bots drive the rest.
func _idle_frame() -> PackedByteArray:
	var f := InputFrame.all_bots(sim.units.size())
	for id: int in _view.labels:
		if id < sim.units.size():
			f[id * InputFrame.UNIT_BYTES + 4] = 0
	return f


## Hand a tick's events to the view. A replayed tick skips the effects it
## already showed the first time round (give or take a few ticks and pixels).
func _show_events(t: int, events: Array, replay: bool) -> void:
	var fresh := []
	for ev: Dictionary in events:
		var seen := false
		if replay:
			for s: Array in _shown:
				if s[1] == ev["type"] and s[2] == ev.get("team", -1) and absi(s[0] - t) <= 4 \
						and s[3].distance_to(ev["pos"]) < 48.0:
					seen = true
					break
		if not seen:
			fresh.append(ev)
			_shown.append([t, ev["type"], ev.get("team", -1), ev["pos"]])
	if not fresh.is_empty():
		_view.add_events(fresh)
		_sound.add_events(fresh)
	while not _shown.is_empty() and _shown[0][0] < _verified - 10:
		_shown.pop_front()


func _check_win() -> void:
	if sim.winner < 0 or _verified < sim.tick:
		return
	if not win_confirmed:
		win_confirmed = true
		map_wins[sim.winner] += 1
		map_results.append([sim.winner, sim.win_reason])
		if map_wins[sim.winner] >= maps_to_win:
			match_winner = sim.winner
		_sound.win(match_winner >= 0)
	_win_ticks += 1
	if match_winner >= 0 and _win_ticks > BACK_TO_LOBBY and role != Role.CLIENT:
		end_match()
		return
	if match_winner < 0 and _win_ticks > NEXT_ROUND and role != Role.CLIENT:
		_advance_map()
		return
	# Ignore the first second so a held key can't skip the banner.
	if _win_ticks <= BANNER_HOLD:
		return
	if match_winner >= 0:
		if _wants_next():
			vote(true)
		elif _wants_lobby():
			vote(false)
		return
	if not _wants_next():
		return
	if role == Role.CLIENT:
		if not _next_sent:
			net.send(LOCAL, [Msg.NEXT, _epoch])
			_next_sent = true
	else:
		_advance_map()


## Whether anyone besides Player 1 can play at this machine. In a local game
## that's settled in the lobby, so a stray press can't add a player to a match
## someone started alone; online, "extra_players" says.
func _others_join() -> bool:
	return not _solo if local_lobby else Settings.value("extra_players")


func _local_packet() -> PackedByteArray:
	var p: PackedByteArray = LocalInput.blank_packet() if _menu.is_open() else _input.packet(not _others_join())
	if phones != null:
		p.append_array(phones.packet())
	return p


## Whatever last pressed a button in the menus plays this machine's own seat:
## a gamepad that starts the match is Player 1, not an extra player beside an
## idle keyboard.
func menu_used(event: InputEvent) -> void:
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed:
		Settings.Pads.last_kind = Settings.Pads.kind(pad.device)
	if in_match or local_lobby: # (Player 1 stays whoever opened the local lobby)
		return
	var click := event as InputEventMouseButton
	if click != null and click.pressed:
		_input.lead = "kb1"
	elif event.is_action_pressed("ui_accept"):
		var device: String = _input.pad_device(pad.device) if pad != null else "kb1"
		if device != "":
			_input.lead = device


## Someone at this machine wants in but every seat is taken. If the keyboard
## holds one and nobody has touched it all match (it was only used to click
## Start), a gamepad takes that seat, so eight gamepads can fill a 4v4.
func _check_full() -> void:
	if paused or _menu.is_open() or sim.winner >= 0 or not _others_join():
		return
	if _input.touched(_input.lead):
		_lead_idle = false
	if _view.labels.size() < sim.units.size():
		return
	for device: String in LocalInput.DEVICES:
		if not _input.wants_seat(device) or _has_seat(_input.place(device)):
			continue
		if _lead_idle and _input.lead == "kb1" and device.begins_with("pad") and _has_seat(0):
			_input.lead = device
			_lead_idle = false
		else:
			_say("Every seat is taken." + (" A 4v4 has room for 8 players." if greys_per_team < 3 else ""))
		return


## Whether the device at `place` in our packets plays a unit.
func _has_seat(place: int) -> bool:
	return _my_seats.any(func(s: Array) -> bool: return s[1] == place)


func _wants_next() -> bool:
	if _menu.is_open():
		return false
	for device: String in LocalInput.DEVICES:
		if _input.pressed(device, "join") or _input.pressed(device, "jump"):
			return true
	return false


## Fire, once the match is decided: back to the lobby rather than play again.
func _wants_lobby() -> bool:
	if _menu.is_open():
		return false
	for device: String in LocalInput.DEVICES:
		if _input.pressed(device, "action"):
			return true
	return false


## This machine's vote once the match is decided: play it again (`replay`),
## or go back to the lobby. It replays only if every player in the room votes
## to; one vote for the lobby, or BACK_TO_LOBBY ticks without everyone's
## vote, takes everyone back.
func vote(replay: bool) -> void:
	if not in_match or match_winner < 0 or not win_confirmed or _win_ticks <= BANNER_HOLD:
		return
	if phones != null and not LOCAL in voters():
		return # nobody at this machine is playing; it's up to the phones
	var v := 1 if replay else -1
	if v == my_vote:
		return
	my_vote = v
	if role == Role.CLIENT:
		net.send(LOCAL, [Msg.VOTE, _epoch, replay])
	else:
		_vote(LOCAL, replay)


## Host or offline: peer `id` voted. (A client holds back its vote for
## BANNER_HOLD ticks itself; here, its win may have only just been confirmed.)
func _vote(id: int, replay: bool) -> void:
	if not in_match or match_winner < 0 or not win_confirmed:
		return
	if not replay:
		end_match()
		return
	if not id in replay_votes:
		replay_votes.append(id)
	if not _replay_if_agreed():
		_send_votes()


## Host or offline: replay the match if everyone has voted to. Returns
## whether it did.
func _replay_if_agreed() -> bool:
	if not in_match or match_winner < 0 or replay_votes.is_empty():
		return false
	for id: int in voters():
		if not id in replay_votes:
			return false
	_replay()
	return true


## Who votes on playing the match again: one vote per machine in the room, or
## per phone.
func voters() -> Array:
	if phones != null:
		var voting := []
		for key: String in humans:
			var id := _id_of(key) if is_phone(key) else LOCAL # keyboards and gamepads vote as one
			if not id in voting:
				voting.append(id)
		return voting if not voting.is_empty() else [LOCAL]
	if role == Role.OFFLINE:
		return [LOCAL]
	var ids := []
	for e: Dictionary in lobby:
		ids.append(e["id"])
	return ids


## Host: tell everyone who has voted to play again.
func _send_votes() -> void:
	if role != Role.HOST or net == null or not in_match:
		return
	net.send(0, [Msg.VOTES, _epoch, replay_votes.duplicate()])


## Host: tell each client how many ticks early its inputs have been arriving.
func _send_sync() -> void:
	for id: int in _peers:
		var p: Dictionary = _peers[id]
		if id == LOCAL or not p["greeted"] or p["leads"] == 0:
			continue
		net.send(id, [Msg.SYNC, p["lead"] / p["leads"]])
		p["lead"] = 0.0
		p["leads"] = 0


# --- Network messages ----------------------------------------------------

func _net_events() -> void:
	for ev: Array in net.poll():
		match ev[0]:
			"join":
				if role == Role.HOST:
					_peers[ev[1]] = _peer_state(false)
			"leave":
				if role == Role.HOST and _peers.has(ev[1]):
					var had := _name_of(ev[1])
					var seated := _labels_of(ev[1]) != ""
					_drop_peer(ev[1])
					_refresh_labels()
					_send_lobby()
					if not _replay_if_agreed():
						_send_votes()
					if had != "":
						_say("%s left; a bot takes over." % had if seated else "%s left." % had)
			"room":
				room_code = ev[1]
				_say("Room %s is open. Friends pick Play online and type the code in." % room_code)
			"connected":
				net.send(LOCAL, [Msg.HELLO, NetPeer.PROTOCOL, updater.version, fingerprint, player_name])
				net_status = "Connected, waiting for the host…"
			"resuming":
				_say("Lost the relay server. Reconnecting…")
			"resumed":
				_say("Reconnected.")
				if not ev[1]:
					_catch_up()
			"refused":
				_go_offline(ev[1])
			"failed":
				if net is RelayLink:
					_go_offline("Couldn't reach the relay server at %s." % relay_address)
				else:
					_go_offline("Couldn't reach a host at %s." % _join_addr)
			"closed":
				if role == Role.HOST:
					_go_offline("Lost the connection to the relay server.")
				else:
					_go_offline("The host closed the game." if in_lobby else "The host turned us away.")
			"msg":
				if role == Role.HOST:
					_host_msg(ev[1], ev[2])
				else:
					_client_msg(ev[2])
		if net == null:
			return


## Our link to the relay broke and came back, and messages may have been lost
## on the way. A lost FRAME or INPUT would stall lockstep for good, so start
## over from what the host has: the host sends every player everything again,
## and a client asks it to.
func _catch_up() -> void:
	if role == Role.HOST:
		for id: int in _peers:
			if id != LOCAL and _peers[id]["greeted"]:
				_resync(id)
		_refresh_labels()
		_send_lobby()
		_send_votes()
	elif role == Role.CLIENT:
		if in_lobby:
			net.send(LOCAL, [Msg.RESYNC])
		else: # our HELLO may be what went missing
			net.send(LOCAL, [Msg.HELLO, NetPeer.PROTOCOL, updater.version, fingerprint, player_name])


## Host: forget what this player sent and give it the match afresh, as if it
## had just joined.
func _resync(id: int) -> void:
	var p: Dictionary = _peers[id]
	p["inputs"].clear()
	p["from"] = _confirmed
	if in_match:
		_send_start(id)


func _host_msg(id: int, m: Array) -> void:
	if not _peers.has(id):
		return
	var p: Dictionary = _peers[id]
	match m[0]:
		Msg.HELLO:
			if p["greeted"] or m.size() < 2 or not m[1] is int:
				return
			# Check the version before the shape, so an older build is told why.
			if m[1] != NetPeer.PROTOCOL or not NetPeer.valid(m, [TYPE_INT, TYPE_STRING, TYPE_INT, TYPE_STRING]) \
					or m[3] != fingerprint:
				var theirs: String = m[2] if m.size() > 2 and m[2] is String else "an older version"
				net.send(id, [Msg.REJECT, "The host runs %s and you run %s. Everyone needs the same version." % [updater.version, theirs]])
				return
			if lobby.size() >= room_size():
				net.send(id, [Msg.REJECT, "That room is full: %d of %d players for a %s." % [lobby.size(), room_size(), size_name(greys_per_team)]])
				return
			var name := Settings.clean_name(m[4])
			if name == "":
				name = "Player %d" % (lobby.size() + 1)
			var team := 0 if _team_count(0) <= _team_count(1) else 1
			var r := _free_role(team, OVERLORD, id)
			var e := {"id": id, "name": name, "wants": 0, "ready": false}
			_put(e, team, r)
			lobby.append(e)
			p["greeted"] = true
			p["from"] = _confirmed
			if in_match:
				# Mid-match: straight into a free seat on the smaller team.
				_send_start(id)
				_seat(_key(id, "kb1"), team, unit_idx(e))
				_refresh_labels()
			_send_lobby()
			_say("%s joined." % name)
		Msg.TEAM:
			if p["greeted"] and NetPeer.valid(m, [TYPE_INT, TYPE_INT, TYPE_INT]):
				_set_seat(id, m[1], m[2], m[3])
		Msg.SWAP:
			if p["greeted"] and NetPeer.valid(m, [TYPE_INT]):
				_ask_swap(id, m[1])
		Msg.NAME:
			if p["greeted"] and NetPeer.valid(m, [TYPE_STRING]):
				_rename(id, m[1])
		Msg.READY:
			if p["greeted"] and NetPeer.valid(m, [TYPE_BOOL]):
				_set_ready(id, m[1])
		Msg.VOTE:
			if p["greeted"] and NetPeer.valid(m, [TYPE_INT, TYPE_BOOL]) and m[1] == _epoch:
				_vote(id, m[2])
		Msg.INPUT:
			if not in_match or not p["greeted"] or not NetPeer.valid(m, [TYPE_INT, TYPE_INT, TYPE_PACKED_BYTE_ARRAY]):
				return
			var t: int = m[2]
			if m[1] != _epoch or m[3].size() != LocalInput.PACKET_BYTES:
				return
			if t >= maxi(_confirmed, p["from"]) and t < _confirmed + 600 and not p["inputs"].has(t):
				p["inputs"][t] = m[3]
				p["lead"] += float(t - sim.tick)
				p["leads"] += 1
		Msg.NEXT:
			if in_match and p["greeted"] and NetPeer.valid(m, [TYPE_INT]) and m[1] == _epoch \
					and win_confirmed and _win_ticks > BANNER_HOLD and match_winner < 0:
				_advance_map()
		Msg.PING:
			if p["greeted"] and NetPeer.valid(m, [TYPE_INT]):
				net.send(id, [Msg.PONG, m[1]])
		Msg.RESYNC:
			if p["greeted"]:
				resyncs += 1
				_resync(id)
				_refresh_labels()
				_send_lobby()
				_send_votes()
		Msg.SUM:
			if not in_match or not p["greeted"] or not NetPeer.valid(m, [TYPE_INT, TYPE_INT, TYPE_INT]):
				return
			if m[1] == _epoch and _sums.has(m[2]) and _sums[m[2]] != m[3]:
				# Out of step: send the client the current state to carry on from.
				resyncs += 1
				push_warning("peer %d desynced at tick %d; resyncing" % [id, m[2]])
				_send_start(id)


func _client_msg(m: Array) -> void:
	match m[0]:
		Msg.REJECT:
			if NetPeer.valid(m, [TYPE_STRING]):
				_go_offline(m[1])
		Msg.START:
			if not NetPeer.valid(m, [TYPE_INT, TYPE_INT, TYPE_INT, TYPE_INT, TYPE_INT, TYPE_INT, TYPE_INT,
					TYPE_PACKED_BYTE_ARRAY, TYPE_BOOL, TYPE_INT, TYPE_ARRAY]) or not m[3] in TEAM_SIZES or not valid_skill(m[4]) \
					or not m[10] in MATCH_LENGTHS or not _valid_results(m[11]):
				return
			var resync: bool = _started and m[1] == _epoch
			if not in_match:
				in_match = true
			_epoch = m[1]
			_seed = m[2]
			map_wins = [m[5], m[6]]
			map_results = m[11]
			match_winner = m[7]
			paused = m[9]
			maps_to_win = m[10]
			_begin(m[2], m[3], m[4], m[8])
			if resync:
				_say("Back in step with the host.")
			_started = true
		Msg.FRAME:
			if NetPeer.valid(m, [TYPE_INT, TYPE_INT, TYPE_PACKED_BYTE_ARRAY]) and _started \
					and m[1] == _epoch and m[2] == _confirmed \
					and m[3].size() == sim.units.size() * InputFrame.UNIT_BYTES:
				_confirm(m[2], m[3])
		Msg.SEATS:
			# The host sends these just before START, so take them in the lobby too.
			if NetPeer.valid(m, [TYPE_ARRAY]):
				_apply_seats(m[1])
		Msg.LOBBY:
			if not NetPeer.valid(m, [TYPE_INT, TYPE_INT, TYPE_BOOL, TYPE_ARRAY, TYPE_INT]) or not m[1] in TEAM_SIZES \
					or not valid_skill(m[2]) or not m[5] in MATCH_LENGTHS:
				return
			var list := []
			for e in m[4]:
				if e is Array and e.size() == 7 and e[0] is int and e[1] is String and e[2] is int and e[2] in [0, 1] \
						and e[3] is int and e[3] in [OVERLORD, GREY] and e[4] is int and e[5] is bool \
						and e[6] is int and e[6] >= 0 and e[6] < TEAM_SIZES.max():
					list.append({"id": e[0], "name": e[1], "team": e[2], "role": e[3], "wants": e[4], "ready": e[5], "slot": e[6]})
			lobby = list
			in_lobby = true
			if not in_match:
				greys_per_team = m[1]
				bot_skill = m[2]
				maps_to_win = m[5]
			elif not m[3]:
				# The host ended the match: back to the lobby.
				_started = false
				_stop_match()
		Msg.PAUSE:
			if NetPeer.valid(m, [TYPE_BOOL]):
				paused = m[1]
		Msg.VOTES:
			if NetPeer.valid(m, [TYPE_INT, TYPE_ARRAY]) and _started and m[1] == _epoch:
				replay_votes = m[2].filter(func(v) -> bool: return v is int)
		Msg.PONG:
			if NetPeer.valid(m, [TYPE_INT]):
				var rtt: int = Time.get_ticks_msec() - m[1]
				ping_ms = rtt if ping_ms < 0 else (ping_ms * 3 + rtt) / 4
		Msg.SYNC:
			if NetPeer.valid(m, [TYPE_FLOAT]) and _started:
				# Close half the gap each time, so the correction can't overshoot.
				_drift = clampi(roundi((TARGET_LEAD - m[1]) * 0.5), -15, 15)


func _peer_state(greeted: bool) -> Dictionary:
	return {"greeted": greeted, "from": _confirmed, "inputs": {}, "lead": 0.0, "leads": 0}


func _drop_peer(id: int) -> void:
	_peers.erase(id)
	for i in range(lobby.size() - 1, -1, -1):
		if lobby[i]["id"] == id:
			lobby.remove_at(i)
	_drop_swaps(id)
	var prefix := "%d:" % id
	for key: String in humans.keys():
		if key.begins_with(prefix):
			humans.erase(key)
	for key: String in _prev_buttons.keys():
		if key.begins_with(prefix):
			_prev_buttons.erase(key)


# --- Lobby ---------------------------------------------------------------

## Players a room holds at the current team size.
func room_size() -> int:
	return 2 * (1 + greys_per_team)


static func size_name(greys: int) -> String:
	return "%dv%d" % [greys + 1, greys + 1]


func team_count(team: int) -> int:
	return _team_count(team)


func _team_count(team: int) -> int:
	var n := 0
	for e: Dictionary in lobby:
		if e["team"] == team:
			n += 1
	return n


## This machine's peer id in the lobby.
func my_id() -> int:
	return net.id() if net != null else LOCAL


## How many of a team's seats are for `r`: one Overlord, the rest Greys.
func seats_for(r: int) -> int:
	return 1 if r == OVERLORD else greys_per_team


## Players on `team` playing `r`, leaving out `except_id`.
func _role_count(team: int, r: int, except_id := -1) -> int:
	var n := 0
	for e: Dictionary in lobby:
		if e["team"] == team and e["role"] == r and e["id"] != except_id:
			n += 1
	return n


## `want` if `team` has that seat free for `id`, else its other role, else -1.
func _free_role(team: int, want: int, id := -1) -> int:
	for r: int in [want, 1 - want]:
		if _role_count(team, r, id) < seats_for(r):
			return r
	return -1


## Whether nobody but `id` is in a seat the current team size has.
func seat_free(team: int, r: int, slot: int, id := -1) -> bool:
	return slot >= 0 and slot < seats_for(r) and not lobby.any(func(e: Dictionary) -> bool:
		return e["team"] == team and e["role"] == r and e["slot"] == slot and e["id"] != id)


## Put lobby entry `e` in a seat: Grey `slot` if that's free, else the first
## that is. There must be one.
func _put(e: Dictionary, team: int, r: int, slot := 0) -> void:
	if not seat_free(team, r, slot, e["id"]):
		slot = 0
		while slot < seats_for(r) - 1 and not seat_free(team, r, slot, e["id"]):
			slot += 1
	e["team"] = team
	e["role"] = r
	e["slot"] = slot


## This machine's lobby entry, or {} when not in one.
func my_entry() -> Dictionary:
	var me := my_id()
	for e: Dictionary in lobby:
		if e["id"] == me:
			return e
	return {}


## Ask to play for `team`, keeping our role if that seat is free there. The
## host has the last word, and a full team says no.
func pick_team(team: int) -> String:
	var mine := my_entry()
	var r := _free_role(team, mine.get("role", OVERLORD), my_id())
	if r < 0 and in_lobby and not in_match:
		return "%s is full." % Cfg.TEAM_NAMES[team]
	return pick_seat(team, r)


## Ask for a seat: `team`'s Overlord, or one of its Greys, by `slot` or (-1) any
## that's free. Returns "" or why not.
func pick_seat(team: int, r: int, slot := -1) -> String:
	if not (in_lobby or local_lobby) or in_match or not team in [0, 1] or not r in [OVERLORD, GREY]:
		return ""
	if _role_count(team, r, my_id()) >= seats_for(r):
		return "%s's %s seat%s taken." % [Cfg.TEAM_NAMES[team], ROLE_NAMES[r],
				" is" if seats_for(r) == 1 else "s are all"]
	if slot >= 0 and not seat_free(team, r, slot, my_id()):
		return "That seat is taken."
	if role == Role.CLIENT:
		net.send(LOCAL, [Msg.TEAM, team, r, slot])
	else:
		if local_lobby:
			if _entry(LOCAL).is_empty():
				_put(_add_player(LOCAL, ""), team, r, maxi(0, slot))
			_set_seat(LOCAL, team, r, slot)
			Settings.set_value("team", team)
			Settings.set_value("role", r)
			Settings.set_value("slot", _entry(LOCAL)["slot"])
		else:
			_set_seat(LOCAL, team, r, slot)
	return ""


func _set_seat(id: int, team: int, r: int, slot := -1) -> void:
	if in_match or not team in [0, 1] or not r in [OVERLORD, GREY] or _role_count(team, r, id) >= seats_for(r) or settled(id):
		return
	if slot != -1 and not seat_free(team, r, slot, id):
		return
	for e: Dictionary in lobby:
		if e["id"] == id and (e["team"] != team or e["role"] != r or slot != -1 and e["slot"] != slot):
			_put(e, team, r, maxi(0, slot))
			_drop_swaps(id)
			_points.erase(id)
			_send_lobby()


## Ask to trade seats with player `other`, or with 0 take the ask back. When
## every seat is taken this is the only way to move: two players who each ask
## for the other's seat swap. Returns "" or why not.
func ask_swap(other: int) -> String:
	if not (in_lobby or local_lobby) or in_match:
		return ""
	if other != 0 and _name_of(other) == "":
		return "They've left."
	if role == Role.CLIENT:
		net.send(LOCAL, [Msg.SWAP, other])
	else:
		_ask_swap(LOCAL, other)
	return ""


## Host: `id` asks to swap with `other` (0 to take it back); if `other` has
## already asked for `id`'s seat, they swap now.
func _ask_swap(id: int, other: int) -> void:
	if in_match or settled(id) or settled(other):
		return
	var me: Dictionary = {}
	var them: Dictionary = {}
	for e: Dictionary in lobby:
		if e["id"] == id:
			me = e
		elif e["id"] == other:
			them = e
	if me.is_empty():
		return
	if them.is_empty():
		if me["wants"] != 0:
			me["wants"] = 0
			_send_lobby()
		return
	if them["wants"] == id:
		for k: String in ["team", "role", "slot"]:
			var was: int = me[k]
			me[k] = them[k]
			them[k] = was
		_drop_swaps(id)
		_drop_swaps(other)
		_points.erase(id)
		_points.erase(other)
	elif me["wants"] != other:
		me["wants"] = other
	else:
		return
	_send_lobby()


## Forget the asks to swap with `id` and its own, now its seat has changed.
func _drop_swaps(id: int) -> void:
	for e: Dictionary in lobby:
		if e["id"] == id or e["wants"] == id:
			e["wants"] = 0


## Host: change the team size (greys per team). Returns "" or why not.
func set_team_size(greys: int) -> String:
	if role == Role.CLIENT or in_match or not greys in TEAM_SIZES:
		return ""
	if lobby.size() > 2 * (1 + greys):
		return "%d players won't fit in a %s." % [lobby.size(), size_name(greys)]
	if greys != greys_per_team:
		_unready_all()
	greys_per_team = greys
	if local_lobby:
		Settings.set_value("team_size", greys)
	for e: Dictionary in lobby:
		e["wants"] = 0
	# Greys over the new size move, newest first: to their own team's Overlord
	# seat if it's free, else to the other team.
	for team in 2:
		for i in range(lobby.size() - 1, -1, -1):
			if _role_count(team, GREY) <= greys:
				break
			var e: Dictionary = lobby[i]
			if e["team"] != team or e["role"] != GREY:
				continue
			if _role_count(team, OVERLORD) == 0:
				_put(e, team, OVERLORD)
			else:
				_put(e, 1 - team, _free_role(1 - team, GREY, e["id"]))
	# And those left close ranks.
	for e: Dictionary in lobby:
		if e["slot"] >= seats_for(e["role"]):
			_put(e, e["team"], e["role"])
	_send_lobby()
	return ""


## Say this player is ready to start (or isn't any more). The match starts
## as soon as everyone in the room is ready.
func set_ready(on: bool) -> void:
	if not in_lobby or in_match:
		return
	if role == Role.CLIENT:
		net.send(LOCAL, [Msg.READY, on])
	else:
		_set_ready(LOCAL, on)


func _set_ready(id: int, on: bool) -> void:
	if in_match:
		return
	for e: Dictionary in lobby:
		if e["id"] == id and e.get("ready", false) != on:
			e["ready"] = on
			if settled(id):
				_drop_swaps(id)
				_points.erase(id)
			_send_lobby()


## Host: the room's settings changed, so everyone says again that they're
## happy to start with them.
func _unready_all() -> void:
	for e: Dictionary in lobby:
		e["ready"] = false


## Everyone in the room is ready to start.
func everyone_ready() -> bool:
	if lobby.is_empty():
		return false
	for e: Dictionary in lobby:
		if not e.get("ready", false):
			return false
	return true


## Host or offline: how well the bots play, from the next map on. It's saved
## for next time too. Returns "" or why not.
func set_bot_skill(skill: int) -> String:
	if role == Role.CLIENT:
		return "The host picks how well the bots play."
	if not valid_skill(skill):
		return ""
	if skill != bot_skill and not in_match:
		_unready_all()
	bot_skill = skill
	Settings.set_value("bot_skill", skill)
	_send_lobby()
	return ""


## A START's map history: at most a best of 5's worth of [team, Sim.Win] pairs.
static func _valid_results(a: Array) -> bool:
	if a.size() > 2 * MATCH_LENGTHS.max() - 1:
		return false
	for r in a:
		if not (r is Array and r.size() == 2 and r[0] is int and r[0] in [0, 1] \
				and r[1] is int and r[1] in [Sim.Win.MILITARY, Sim.Win.ECONOMIC, Sim.Win.BULL]):
			return false
	return true


static func valid_skill(skill: int) -> bool:
	return skill >= Bot.Skill.EASY and skill <= Bot.Skill.HARD


## Host or offline: how many map wins take the match (1 for a single map, 2
## for best of 3, 3 for best of 5), from the next match on. It's saved for
## next time too. Returns "" or why not.
func set_maps_to_win(n: int) -> String:
	if role == Role.CLIENT:
		return "The host picks the match length."
	if not n in MATCH_LENGTHS:
		return ""
	if in_match:
		return "The match length can't change during a match."
	if n != maps_to_win:
		_unready_all()
	maps_to_win = n
	Settings.set_value("maps_to_win", n)
	_send_lobby()
	return ""


static func _saved_maps_to_win() -> int:
	var n = Settings.value("maps_to_win")
	return n if n is int and n in MATCH_LENGTHS else 2


## The match length for people: "Single round", "Best of 3", "Best of 5".
static func match_name(n: int) -> String:
	return "Single round" if n <= 1 else "Best of %d" % (2 * n - 1)


## What the match is, and where it stands, for the notice as a map starts.
func map_intro() -> String:
	if maps_to_win <= 1:
		return "Single round: win it to take the match."
	var played: int = map_wins[0] + map_wins[1]
	var lead := "Round %d of a best of %d" % [played + 1, 2 * maps_to_win - 1]
	if map_wins[0] == maps_to_win - 1 and map_wins[1] == maps_to_win - 1:
		return "Deciding round! %s: whoever wins it takes the match." % lead
	return "%s: first to %d round wins takes the match." % [lead, maps_to_win]


## Set this player's name, for now and (if `save`) next time too. The default
## name isn't saved, so it keeps following the player's Steam name.
func set_player_name(text: String, save := true) -> void:
	var name := Settings.clean_name(text)
	if save:
		Settings.set_value("name", name if name != Settings.default_name else "")
	player_name = name if name != "" else Settings.default_name
	if role == Role.CLIENT:
		if in_lobby:
			net.send(LOCAL, [Msg.NAME, player_name])
	elif in_lobby:
		_rename(LOCAL, player_name)


func _rename(id: int, text: String) -> void:
	var name := Settings.clean_name(text)
	if name == "":
		return
	for e: Dictionary in lobby:
		if e["id"] == id and e["name"] != name:
			e["name"] = name
			_refresh_labels()
			_send_lobby()


func _name_of(id: int) -> String:
	for e: Dictionary in lobby:
		if e["id"] == id:
			return e["name"]
	return ""


func via_relay() -> bool:
	return net is RelayLink


func menu_open() -> bool:
	return _menu.is_open()


## Host: tell everyone who is in the room.
func _send_lobby() -> void:
	if role != Role.HOST or net == null:
		return
	var entries := []
	for e: Dictionary in lobby:
		entries.append([e["id"], e["name"], e["team"], e["role"], e["wants"], e.get("ready", false), e["slot"]])
	net.send(0, [Msg.LOBBY, greys_per_team, bot_skill, in_match, entries, maps_to_win])


## Host or offline: pause or unpause the match for everyone.
func set_paused(on: bool) -> void:
	if role == Role.CLIENT or not in_match or paused == on:
		return
	paused = on
	if net != null:
		net.send(0, [Msg.PAUSE, paused])


# --- Seats (host and offline) -------------------------------------------

func _key(peer: int, device: String) -> String:
	return "%d:%s" % [peer, device]


func _unit_of(key: String) -> E.Unit:
	return sim.unit_at(humans[key]["team"], humans[key]["idx"])


func _join(key: String) -> void:
	if local_lobby and _entry(_id_of(key)).is_empty() and not make_room():
		return
	var count := [0, 0]
	for k: String in humans:
		count[humans[k]["team"]] += 1
	_seat(key, 0 if count[0] < count[1] else 1, 0)
	if local_lobby and humans.has(key):
		var e := _entry(_id_of(key))
		if e.is_empty():
			e = _add_player(_id_of(key), "")
		e["team"] = humans[key]["team"]
		e["role"] = OVERLORD if humans[key]["idx"] == 0 else GREY
		e["slot"] = maxi(0, humans[key]["idx"] - 1)


## Give `key` the first free unit on `team`, starting the search at `want`.
func _seat(key: String, team: int, want: int) -> void:
	var size := 1 + greys_per_team
	var taken := {}
	for k: String in humans:
		if k != key and humans[k]["team"] == team:
			taken[humans[k]["idx"]] = true
	for k in size:
		var idx := (want + k) % size
		if not taken.has(idx):
			humans[key] = {"team": team, "idx": idx}
			return
	humans.erase(key) # team is full of humans


## Label the seated players and tell everyone who is where. Online a
## player shows by name (a second player at the same machine as "Name 2");
## offline as P1, P2...
func _refresh_labels() -> void:
	if not in_match:
		return
	var entries := []
	var per_peer := {}
	for key: String in humans:
		if local_lobby:
			var e := _entry(_id_of(key))
			entries.append([_unit_of(key).id, e["name"] if is_phone(key) else "P%d" % e["num"], LOCAL, key.get_slice(":", 1)])
			continue
		var peer := int(key.get_slice(":", 0))
		per_peer[peer] = per_peer.get(peer, 0) + 1
		var label := _name_of(peer) if per_peer[peer] == 1 else "%s %d" % [_name_of(peer), per_peer[peer]]
		entries.append([_unit_of(key).id, label, peer, key.get_slice(":", 1)])
	_apply_seats(entries)
	if net != null:
		net.send(0, [Msg.SEATS, entries])


func _apply_seats(entries: Array) -> void:
	var labels := {}
	var mine := PackedStringArray()
	_my_seats.clear()
	var me := net.id() if net != null else LOCAL
	for e in entries:
		if not (e is Array and e.size() == 4 and e[0] is int and e[1] is String and e[2] is int and e[3] is String):
			continue
		labels[e[0]] = e[1]
		var device := PLACES.find(e[3])
		if e[2] == me and device >= 0:
			mine.append(e[1])
			_my_seats.append([e[0], device])
	_view.labels = labels
	you = ", ".join(mine)


func _labels_of(peer: int) -> String:
	var out := PackedStringArray()
	for key: String in humans:
		if key.begins_with("%d:" % peer):
			out.append(_view.labels.get(_unit_of(key).id, ""))
	return ", ".join(out)


# --- HUD text and keys ---------------------------------------------------

func _say(text: String) -> void:
	notice = text
	notice_t = 5.0


func _update_status() -> void:
	match role:
		Role.OFFLINE:
			net_status = "Join on your phone: %s" % phones.host() if phones != null and in_match else ""
		Role.HOST:
			var n := 0
			for id: int in _peers:
				if id != LOCAL and _peers[id]["greeted"]:
					n += 1
			if net is RelayLink:
				net_status = "Room %s  ·  %d joined" % [room_code, n] if room_code != "" else "Opening a room…"
			else:
				net_status = "Hosting at %s  ·  %d joined" % [_host_address(), n]
		Role.CLIENT:
			if in_lobby:
				var where := "Room %s" % room_code if room_code != "" else "Online"
				net_status = "%s  ·  %s" % [where, "%d ms" % ping_ms if ping_ms >= 0 else "…"]


## Esc (the in-game menu) is handled by the menus.
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_F1:
			if in_match:
				show_help = not show_help
		KEY_F3:
			if not in_match:
				return
			if role != Role.OFFLINE:
				_say("Spectating is for local games.")
				return
			if not _entry(LOCAL).size():
				return
			var k1 := _key(LOCAL, "kb1")
			if humans.has(k1):
				humans.erase(k1)
			else:
				_seat(k1, _entry(LOCAL)["team"], unit_idx(_entry(LOCAL)))
			_refresh_labels()


func _exit_tree() -> void:
	if phones != null:
		phones.stop()
	if net != null:
		net.close()
	if sim != null:
		sim.dispose()
