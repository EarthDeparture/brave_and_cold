class_name SaveGame
extends RefCounted
## Single-slot JSON save in user://. `pending` carries loaded data into the next GameWorld.

const PATH := "user://save.json"
const TEST_PATH := "user://test_save.json"
const VERSION := 1
static var pending: Dictionary = {}
static var admin_checkpoint: Dictionary = {}


## Automated runs (reg "autostart" tests, --script test suites) must never touch the player's save: they autosave
## survival-mode worlds (no lookout story) after 120 s, and one overwrote a real day-3 story save (2026-11-01).
static func is_test_run() -> bool:
	if "autostart" in OS.get_cmdline_user_args():
		return true
	var ml := Engine.get_main_loop()
	return ml != null and ml.get_script() != null   # --script runs a SceneTree subclass; the game runs a plain one


static func path() -> String:
	return TEST_PATH if is_test_run() else PATH


static func exists() -> bool:
	return FileAccess.file_exists(path())


static func write(data: Dictionary) -> bool:
	if not admin_checkpoint.is_empty():
		return false
	data["v"] = VERSION
	var dst := path()
	var tmp := dst + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	var abs_tmp := ProjectSettings.globalize_path(tmp)
	var abs_dst := ProjectSettings.globalize_path(dst)
	if FileAccess.file_exists(dst):
		# keep the previous save one step back (a bad write or a wrong world can be undone by hand)
		DirAccess.copy_absolute(abs_dst, abs_dst + ".bak")
		DirAccess.remove_absolute(abs_dst)
	return DirAccess.rename_absolute(abs_tmp, abs_dst) == OK


static func read() -> Dictionary:
	if not exists():
		return {}
	var v = JSON.parse_string(FileAccess.get_file_as_string(path()))
	if typeof(v) != TYPE_DICTIONARY or int(v.get("v", 0)) != VERSION:
		return {}
	return v


## W24 permadeath: the save and its one-step-back copy.
static func delete_run() -> void:
	delete()
	var bak := ProjectSettings.globalize_path(path()) + ".bak"
	if FileAccess.file_exists(bak): DirAccess.remove_absolute(bak)


static func delete() -> void:
	if exists():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path()))
