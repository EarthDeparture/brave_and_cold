class_name ResidentGreetings
extends RefCounted
## Session-only presentation state: never changes story time, topics, stock or saves.
const DATA := "res://data/resident_greetings.json"
const COOLDOWN_MS := 30000
var entries: Dictionary = {}
var _last_ms: Dictionary = {}
var _last_clip: Dictionary = {}
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	entries = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	_rng.randomize()

func select(id: String, phase: int, day: int, met: bool, now_ms: int) -> Dictionary:
	if phase >= TownResidentState.Phase.UNRESPONSIVE or not entries.has(id): return {}
	if _last_ms.has(id) and now_ms - int(_last_ms[id]) < COOLDOWN_MS: return {}
	var context := "ordinary"
	if phase == TownResidentState.Phase.ILL: context = "ill"
	elif phase == TownResidentState.Phase.WORRIED: context = "worried"
	elif day >= 3: context = "urgent"
	var pools: Dictionary = entries[id].lines
	var options: Array = pools.get(context, pools.ordinary).duplicate()
	# First contact must not pretend the NPC has already met the player.
	options = options.filter(func(line: Dictionary) -> bool: return met or not bool(line.get("returning", false)))
	var alternatives := options.filter(func(line: Dictionary) -> bool: return line.id != _last_clip.get(id, ""))
	if not alternatives.is_empty(): options = alternatives
	if options.is_empty(): return {}
	var selected: Dictionary = options[_rng.randi_range(0, options.size() - 1)]
	_last_ms[id] = now_ms; _last_clip[id] = selected.id
	return selected.duplicate()

func stream(line: Dictionary) -> AudioStream:
	var path := "res://assets/audio/resident_greetings/" + String(line.get("id", "")) + ".wav"
	if ResourceLoader.exists(path): return load(path) as AudioStream
	# Supports source-tree tests before the editor's first audio import.
	if FileAccess.file_exists(path): return AudioStreamWAV.load_from_file(path)
	return null
