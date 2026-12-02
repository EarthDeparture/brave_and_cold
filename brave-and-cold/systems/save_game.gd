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
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path())) != OK:
		return {}
	var v: Variant = json.data
	if not v is Dictionary:
		return {}
	var version: Variant = v.get("v")
	if not (version is float or version is int) or int(version) != VERSION:
		return {}
	return v


## A file can exist after corruption or after saving a dead player. Only a
## readable world with a living player is a resumable run.
static func can_continue(data: Dictionary) -> bool:
	var player_data: Variant = data.get("player")
	var clock_data: Variant = data.get("clock")
	if not player_data is Dictionary or not clock_data is Dictionary:
		return false
	for key: String in ["day", "hour"]:
		var value: Variant = clock_data.get(key)
		if not (value is float or value is int) or not is_finite(float(value)):
			return false
	for key: String in ["x", "z", "yaw", "pitch", "hp", "stam"]:
		var value: Variant = player_data.get(key)
		if not (value is float or value is int) or not is_finite(float(value)):
			return false
	return float(player_data.hp) > 0.0


## W24 permadeath: the save and its one-step-back copy.
static func delete_run() -> void:
	delete()
	var bak := ProjectSettings.globalize_path(path()) + ".bak"
	if FileAccess.file_exists(bak): DirAccess.remove_absolute(bak)


static func delete() -> void:
	if exists():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path()))
