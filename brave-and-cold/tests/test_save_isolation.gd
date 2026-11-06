extends SceneTree
## Tests never write the player's save; a story save that lost its lookout block gets the story back; saves keep a
## one-step backup and record their mode.
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1; print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func run() -> void:
	check(SaveGame.is_test_run() and SaveGame.path() == SaveGame.TEST_PATH, "a --script run saves to %s, not the player's slot" % SaveGame.path())
	var real := ProjectSettings.globalize_path(SaveGame.PATH)
	var before := FileAccess.get_modified_time(SaveGame.PATH) if FileAccess.file_exists(SaveGame.PATH) else -1
	SaveGame.write({"probe": 1})
	SaveGame.write({"probe": 2})
	var after := FileAccess.get_modified_time(SaveGame.PATH) if FileAccess.file_exists(SaveGame.PATH) else -1
	check(before == after, "the player's save.json is untouched by a test write")
	check(int(SaveGame.read().get("probe", 0)) == 2 and FileAccess.file_exists(SaveGame.TEST_PATH + ".bak"), "writes land in the test slot with a one-step .bak")
	var GW = load("res://world/game_world.gd")
	check(GW.story_enabled({}, false, {}), "new game: story on")
	check(GW.story_enabled({}, true, {"clock": {}}), "a save that lost its lookout block gets the story rebuilt")
	check(not GW.story_enabled({}, true, {"mode": "survival"}), "a real survival save stays survival")
	check(not GW.story_enabled({"opening": "survival"}, false, {}), "opening=survival runs stay survival")
	check(GW.story_enabled({}, true, {"opening": {}, "mode": "story"}), "a story save keeps its story")
	var cfg_before := FileAccess.get_modified_time(Settings.PATH) if FileAccess.file_exists(Settings.PATH) else -1
	Settings.load_all(); Settings.save_all()
	var cfg_after := FileAccess.get_modified_time(Settings.PATH) if FileAccess.file_exists(Settings.PATH) else -1
	check(Settings.path() == Settings.TEST_PATH and cfg_before == cfg_after, "a test run reads and writes %s, never the player's settings.cfg" % Settings.path())
	SaveGame.delete()
	print("SAVE_ISOLATION_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
