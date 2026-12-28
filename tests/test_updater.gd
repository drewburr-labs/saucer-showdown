extends SceneTree
## Headless tests for the updater's version and asset logic.
## Run: godot --headless --path . --script tests/test_updater.gd

const Watchdog = preload("res://tests/watchdog.gd")
const Updater = preload("res://scripts/update/updater.gd")

## Fails the run, saying where it was, if it takes longer than this; a normal
## run takes well under a second.
const TIME_LIMIT := 10

var _failed := 0
var _last := "" # the last check, for the watchdog to name
var _watchdog: Watchdog


func _init() -> void:
	_watchdog = Watchdog.new(TIME_LIMIT, func() -> String: return "after the check \"%s\"" % _last)
	# [candidate, current, should update]
	var cases := [
		["v0.2.0", "v0.1.0", true],
		["v0.1.0", "v0.1.0", false],
		["v0.1.0", "v0.2.0", false],
		["v0.10.0", "v0.9.3", true],
		["v1.0.0", "v0.99.99", true],
		["0.2.0", "v0.1.9", true],
		["v0.2", "v0.1.5", true],
		["v0.2.0", "v0.2", false],
		["v1.0.0", "v1.0.0-beta1", true],
		["v1.0.0-beta1", "v1.0.0", false],
		["v1.0.0+build7", "v1.0.0", false],
		["v0.3.0", "v0.4.0-beta", false],
		["nightly-2", "v0.1.0", true],
	]
	for c: Array in cases:
		_check(Updater.is_newer(c[0], c[1]) == c[2], "is_newer(%s, %s) should be %s" % c)

	_check(Updater.parse_version("v1.2.3") == [1, 2, 3, ""], "parse v1.2.3")
	_check(Updater.parse_version("1.2.3-rc.1") == [1, 2, 3, "rc.1"], "parse pre-release")
	_check(Updater.parse_version("latest").is_empty(), "words are not versions")
	_check(Updater.parse_version("1.2.3.4").is_empty(), "four parts are not a version")
	_check(Updater.parse_version("1.-2.3").is_empty(), "negative parts are not a version")

	var assets := [
		{"name": "notes.txt", "browser_download_url": "https://example.test/notes.txt", "size": 3},
		{"name": "saucer-showdown-v0.2.0-windows.zip", "browser_download_url": "https://example.test/w.zip", "size": 10, "digest": "sha256:abc"},
		{"name": "saucer-showdown-v0.2.0-linux.zip", "browser_download_url": "https://example.test/l.zip", "size": 20, "digest": null},
	]
	var win := Updater.pick_asset(assets, "windows")
	_check(win.get("url") == "https://example.test/w.zip" and win.get("sha256") == "abc" and win.get("size") == 10, "windows asset")
	var lin := Updater.pick_asset(assets, "linux")
	_check(lin.get("url") == "https://example.test/l.zip" and lin.get("sha256") == "", "linux asset without a digest")
	_check(Updater.pick_asset(assets, "macos").is_empty(), "no macOS asset")
	assets.append({"name": "saucer-showdown-v0.2.0-macos.zip", "browser_download_url": "https://example.test/m.zip", "size": 30})
	_check(Updater.pick_asset(assets, "macos").get("url") == "https://example.test/m.zip", "macOS asset")
	_check(Updater.pick_asset([], "linux").is_empty(), "empty release")

	_test_presets()
	_test_retry()
	_test_pending()
	_test_bundle()

	_check(Updater.quote_cmd_args(PackedStringArray(["--headless", "--", "--relay=1.2.3.4"])) \
			== " \"--headless\" \"--\" \"--relay=1.2.3.4\"", "relaunch arguments are quoted for cmd")
	_check(Updater.quote_cmd_args(PackedStringArray(["--a", "100%"])) == "", "a % drops the arguments")
	_check(Updater.quote_cmd_args(PackedStringArray(["C:\\dir\\"])) == "", "a trailing backslash drops the arguments")
	_check(Updater.quote_cmd_args(PackedStringArray()) == "", "no arguments")

	print("ALL TESTS PASSED" if _failed == 0 else "%d FAILED" % _failed)
	_watchdog.stop()
	quit(1 if _failed > 0 else 0)


## A Steam build is its platform's normal build plus the "steam" feature, which
## is what switches the updater off; the normal ones must not have it.
func _test_presets() -> void:
	var cfg := ConfigFile.new()
	_check(cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg loads")
	var by_name := {}
	for section in cfg.get_sections():
		if cfg.has_section_key(section, "name"):
			by_name[cfg.get_value(section, "name")] = section
	for pair: Array in [["Linux", "Steam Linux"], ["Windows Desktop", "Steam Windows"]]:
		_check(by_name.has(pair[0]) and by_name.has(pair[1]), "presets %s and %s exist" % pair)
		if not (by_name.has(pair[0]) and by_name.has(pair[1])):
			continue
		var normal: String = by_name[pair[0]]
		var steam: String = by_name[pair[1]]
		_check(cfg.get_value(normal, "custom_features") == "", "%s has no extra features" % pair[0])
		_check(cfg.get_value(steam, "custom_features") == "steam", "%s has the steam feature" % pair[1])
		for key in cfg.get_section_keys(normal):
			if key not in ["name", "runnable", "custom_features", "export_path"]:
				_check(cfg.get_value(steam, key, null) == cfg.get_value(normal, key), "%s has the same %s as %s" % [pair[1], key, pair[0]])
		for key in cfg.get_section_keys(normal + ".options"):
			_check(cfg.get_value(steam + ".options", key, null) == cfg.get_value(normal + ".options", key), "%s has the same %s as %s" % [pair[1], key, pair[0]])


## The update button after a failure asks again, but not within RETRY_MS of the failure.
func _test_retry() -> void:
	var up := Updater.new() # not in the tree: these paths never reach the network
	up.state = Updater.State.FAILED
	up.error = "no linux build in release v0.2.0"
	_check(up.status_text().contains(up.error), "a failure says what went wrong")
	up._failed_at = Time.get_ticks_msec()
	up.install()
	_check(up.state == Updater.State.FAILED and up.status_text().contains(up.error),
			"Pressing again right after a failure keeps showing it")
	up._failed_at = Time.get_ticks_msec() - Updater.RETRY_MS - 1
	up.install()
	_check(up.state != Updater.State.FAILED and up._retry, "Pressing again a moment after a failure retries")

	up.state = Updater.State.IDLE
	up._note = ""
	up._failed_at = Time.get_ticks_msec()
	up.install()
	_check(up._note == "", "Pressing again right after a failed check doesn't ask again")
	up._failed_at = Time.get_ticks_msec() - Updater.RETRY_MS - 1
	up.install()
	_check(up._note != "", "Pressing again a moment after a failed check asks again")
	up.free()


## After an install restarts the game, a build that isn't the version it
## installed reports the failure instead of offering the same update again.
func _test_pending() -> void:
	var path := "user://test_update_pending"
	var feed := JSON.stringify({"tag_name": "v0.2.0", "assets": [
		{"name": "saucer-showdown-v0.2.0-%s.zip" % Updater.platform(), "browser_download_url": "https://example.test/u.zip", "size": 10},
	]}).to_utf8_buffer()

	var up := Updater.new()
	up.version = "v0.2.0"
	_write(path, "v0.2.0")
	up.check_pending(path)
	_check(not FileAccess.file_exists(path), "the pending mark is used once")
	_check(up.status_text() == "Updated to v0.2.0", "a finished install says so")
	up.free()

	up = Updater.new()
	up.version = "v0.1.0"
	_write(path, "v0.2.0")
	up.check_pending(path)
	up.state = Updater.State.CHECKING
	up._on_checked(HTTPRequest.RESULT_SUCCESS, 200, feed)
	_check(up.state == Updater.State.FAILED and up.status_text().contains("couldn't replace"),
			"an install that didn't take is reported, not offered again")
	up.state = Updater.State.CHECKING
	up._on_checked(HTTPRequest.RESULT_SUCCESS, 200, feed)
	_check(up.state == Updater.State.AVAILABLE, "the next check offers it again")
	up.free()

	up = Updater.new()
	up.version = "v0.1.0"
	up.check_pending(path) # no mark: an ordinary start
	up.state = Updater.State.CHECKING
	up._on_checked(HTTPRequest.RESULT_SUCCESS, 200, feed)
	_check(up.state == Updater.State.AVAILABLE, "without a mark the update is just offered")
	up.free()


## A Mac app is swapped whole: nothing of the old one is left, the player's name
## for it stays, and a bad download leaves the old one alone.
func _test_bundle() -> void:
	_check(Updater.bundle_of("/Applications/My Game.app/Contents/MacOS/Saucer Showdown") == "/Applications/My Game.app", "the .app an executable is in")
	_check(Updater.bundle_of("/usr/games/saucer-showdown") == "", "an executable outside an .app")

	var root := ProjectSettings.globalize_path("user://test_bundle_%d" % OS.get_process_id())
	var app := root.path_join("My Game.app")
	var exe := app.path_join("Contents/MacOS/Saucer Showdown")
	var stale := app.path_join("Contents/Resources/stale.txt")
	for file: String in [exe, stale]:
		DirAccess.make_dir_recursive_absolute(file.get_base_dir())
		_write(file, "old")

	var zip := root.path_join("bad.zip")
	_zip(zip, {"readme.txt": "no app"})
	_check(Updater.swap_bundle(zip, app) != "", "a zip with no app in it is refused")
	_check(FileAccess.get_file_as_string(exe) == "old", "and the old app stays")

	zip = root.path_join("good.zip")
	_zip(zip, {
		"Saucer Showdown.app/Contents/MacOS/Saucer Showdown": "new",
		"Saucer Showdown.app/Contents/Resources/Saucer Showdown.pck": "data",
	})
	_check(Updater.swap_bundle(zip, app) == "", "a good zip installs")
	_check(FileAccess.get_file_as_string(exe) == "new", "the new app is in place, under the old name")
	_check(not FileAccess.file_exists(stale), "nothing of the old app is left inside it")
	if OS.get_name() != "Windows":
		_check(FileAccess.get_unix_permissions(exe) == Updater.EXEC_PERMISSIONS, "it can be run")
	_check(not DirAccess.dir_exists_absolute(root.path_join(Updater.BUNDLE_STAGING)), "the scratch folder is gone")
	Updater._remove_tree(root)


func _zip(path: String, files: Dictionary) -> void:
	var z := ZIPPacker.new()
	z.open(path)
	for file: String in files:
		z.start_file(file)
		z.write_file(str(files[file]).to_utf8_buffer())
		z.close_file()
	z.close()


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _check(ok: bool, what: String) -> void:
	_last = what
	if not ok:
		_failed += 1
		printerr("FAIL: ", what)
