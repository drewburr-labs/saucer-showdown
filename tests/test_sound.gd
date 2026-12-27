extends SceneTree
## The music a match plays: every song exists and loops, each new map gets a
## different song from the last, songs turned off in Settings never play, and
## listening to one goes back to what was playing. Uses a scratch settings file.
##   godot --headless --path . --script tests/test_sound.gd

const Watchdog = preload("res://tests/watchdog.gd")
const Sound = preload("res://scripts/audio/sound.gd")
const Settings = preload("res://scripts/settings.gd")

const SCRATCH := "user://test_sound_settings.cfg"

## Fails the run, saying where it was, if it takes longer than this; a normal
## run takes under 1 s.
const TIME_LIMIT := 10

var _failed := 0
var _last := "" # the last check, for the watchdog to name
var _watchdog: Watchdog


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_watchdog = Watchdog.new(TIME_LIMIT, func() -> String: return "after the check \"%s\"" % _last)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	Settings.path = SCRATCH
	Settings._cfg = null
	var s := Sound.new()
	root.add_child(s)
	await process_frame

	print("songs")
	for song: String in ["menu"] + Sound.SONGS.keys():
		var st := s._stream("music_" + song) as AudioStreamOggVorbis
		_check(st != null and st.loop, "%s is there and loops" % song)

	print("a song for each map")
	var heard := {}
	var repeats := 0
	for i in 200:
		var was := s._track
		s.match_music(true)
		heard[s._track] = true
		if s._track == was:
			repeats += 1
	_check(repeats == 0, "a new map never repeats the last song")
	_check(heard.size() == Sound.SONGS.size(), "and every song comes up")
	var song := s._track
	s.match_music(false)
	_check(s._track == song, "rejoining a map keeps its song")
	s.menu_music()
	s.match_music(false)
	_check(Sound.SONGS.has(s._track) and s._track != song, "joining one late from the menus starts a song")

	print("songs turned off")
	var off := s._track
	Settings.set_song_on(off, false)
	_check(Settings.DEFAULTS["songs_off"].is_empty(), "turning one off leaves the defaults alone")
	s.songs_changed()
	_check(s._track != off and Sound.SONGS.has(s._track), "turning off the one playing switches to another")
	var played := false
	for i in 100:
		s.match_music(true)
		played = played or s._track == off
	_check(not played, "and it never comes up")
	for other: String in Sound.SONGS:
		Settings.set_song_on(other, other == off)
	s.match_music(true)
	s.match_music(true)
	_check(s._track == off, "the only one on plays every map")
	Settings.set_song_on(off, false)
	s.songs_changed()
	_check(s._track == "", "with all off there's no music")
	s.match_music(false)
	_check(s._track == "", "and rejoining the map doesn't start any")
	Settings.set_song_on("hoedown", true)
	s.songs_changed()
	_check(s._track == "hoedown", "turning one on starts it")

	print("listening")
	s.listen("tractor")
	_check(s._track == "tractor" and s.listening() == "tractor", "plays a song, even one that's off")
	s.listen("showdown")
	s.listen("")
	_check(s._track == "hoedown" and s.listening() == "", "stopping goes back to the match's song")
	s.listen("tractor")
	Settings.set_song_on("battle", true)
	Settings.set_song_on("hoedown", false)
	s.songs_changed()
	_check(s._track == "tractor", "turning songs off doesn't interrupt it")
	s.listen("")
	_check(s._track == "battle", "and the match gets one that's on afterwards")
	s.listen("tractor")
	s.match_music(true)
	_check(s._track == "battle" and s.listening() == "", "a new map ends it")
	s.menu_music()
	s.listen("tractor")
	s.songs_changed()
	s.listen("")
	_check(s._track == "menu", "in the menus it goes back to the menus' music")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	s.queue_free()
	await create_timer(0.2).timeout # the audio thread lets go of the streams
	_watchdog.stop()
	print("FAILED: %d" % _failed if _failed > 0 else "all sound tests passed")
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_last = what
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failed += 1
