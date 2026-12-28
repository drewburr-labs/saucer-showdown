extends Node
## Steam, in builds that have it: the player's Steam name, invites to friends,
## and what they're playing on their Steam profile.
##
## It goes through GodotSteam, a plugin only the Steam builds carry (see
## tools/fetch_godotsteam.sh). Everywhere else there's no "Steam" singleton and
## all of this does nothing; the same goes when Steam isn't running.
##
## Online play still goes through the relay. An invite is just the room's code,
## so whoever accepts joins as if they'd typed it. The code goes only to the
## friends the player picks: it's never put on their profile, where every
## friend could join by it.
##
## It reads the game's state and nothing reads it back; the sim never sees it.

## 0 takes the app Steam started us as. To try things before the game has an
## app ID of its own, run it with SteamAppId=480 (Valve's test app) set.
const APP_ID := 0
const INIT_OK := 0
const CHECK_EVERY := 1.0 # seconds between looks at the game's state

const Presence = preload("res://scripts/discord/presence.gd")
const Settings = preload("res://scripts/settings.gd")
const RP = preload("res://relay/relay_protocol.gd")

var game # main.gd; untyped so tests can hand it a stand-in
var api = null # GodotSteam's singleton; tests put a fake here
var on := false # Steam is running and knows us

var _check_t := 0.0
var _shown := {} # rich presence key -> what we last set it to


func _ready() -> void:
	start()


func start() -> void:
	set_process(false)
	if api == null and Engine.has_singleton("Steam"):
		api = Engine.get_singleton("Steam")
	if api == null:
		return
	var got: Dictionary = api.steamInitEx(APP_ID)
	on = got.get("status", -1) == INIT_OK
	if not on:
		print("Playing without Steam: %s" % got.get("verbal", "it didn't start"))
		return
	var name := Settings.clean_name(api.getPersonaName())
	if name != "":
		Settings.default_name = name
	api.join_game_requested.connect(_on_join_requested)
	api.new_launch_url_parameters.connect(_join_from_launch)
	set_process(true)


func _exit_tree() -> void:
	if on:
		on = false
		api.steamShutdown()


func _process(delta: float) -> void:
	api.run_callbacks()
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = CHECK_EVERY
		_show_presence()


# --- Invites ---------------------------------------------------------------

## Whether there's a room to invite friends to, and Steam to do it with.
func can_invite() -> bool:
	return on and game.room_code != ""


## Open Steam's own list of friends, to invite them to our room.
func invite() -> void:
	if can_invite():
		api.activateGameOverlayInviteDialogConnectString(connect_string(game.room_code))


## What an invite carries. Steam adds it to the command line when it has to
## start the game, so it's an argument the game already takes.
static func connect_string(code: String) -> String:
	return "-- --join=%s" % code


## The room code in an invite, or "" if there isn't a proper one. Another
## player's machine wrote it, so nothing else in it counts.
static func code_in(text: String) -> String:
	for word in text.split(" ", false):
		if word.begins_with("--join="):
			return RP.normalize_code(word.trim_prefix("--join="))
	return ""


## An invite was accepted while the game is running.
func _on_join_requested(_friend: int, connect_text: String) -> void:
	_join(code_in(connect_text))


## The room Steam started the game to join. With "Use launch command line" on
## in Steamworks, Steam hands it over this way instead of as an argument.
func _join_from_launch() -> void:
	_join(code_in(api.getLaunchCommandLine()))


## Join the room the game was started for, if Steam has one waiting.
func join_launch_room() -> void:
	if on:
		_join_from_launch()


func _join(code: String) -> void:
	if code != "" and code != game.room_code:
		game.join_invited(code)


# --- The profile -----------------------------------------------------------

func _show_presence() -> void:
	var a := Presence.activity_for(game.presence.snapshot())
	_tell("status", " · ".join([a["details"], a["state"]]) if a.has("state") else a["details"])
	# Friends in the same room are listed together.
	var party: Dictionary = a.get("party", {})
	_tell("steam_player_group", party.get("id", ""))
	_tell("steam_player_group_size", str(party["size"][0]) if not party.is_empty() else "")


func _tell(key: String, text: String) -> void:
	if _shown.get(key, "") != text:
		_shown[key] = text
		api.setRichPresence(key, text)
