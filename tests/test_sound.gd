extends SceneTree
## The music a match plays: every song exists and loops, each new map gets a
## different song from the last, and rejoining a map keeps the one playing.
##   godot --headless --path . --script tests/test_sound.gd

const Watchdog = preload("res://tests/watchdog.gd")
const Sound = preload("res://scripts/audio/sound.gd")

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
	s.music("menu")
	s.match_music(false)
	_check(Sound.SONGS.has(s._track) and s._track != song, "joining one late from the menus starts a song")

	s.queue_free()
	await process_frame
	_watchdog.stop()
	print("FAILED: %d" % _failed if _failed > 0 else "all sound tests passed")
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_last = what
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failed += 1
