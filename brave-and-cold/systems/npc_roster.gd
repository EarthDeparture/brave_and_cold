class_name NpcRoster
extends RefCounted
## The universal NPC base, runtime side. Every NPC body is the same 45-bone modular human built by tools/blender/npc
## (npc_core + wardrobe + defs/<id>.json); what differs per NPC at runtime lives in data/npc_roster.json, written by the
## same generator from each definition's "runtime" block - one source of truth. Story behaviour (who works the store,
## who flees to the clinic) stays in TownLife; this is only the body: model, RNG seed, pace, scale, idle posture.
const PATH := "res://data/npc_roster.json"
const DEFAULT := {"model": "", "seed": 900, "walk_speed": 0.85, "pause_s": 2.0, "scale": 1.0,
	"idle_arm": 0.07, "idle_elbow": 0.26, "breath": 1.0}
static var _npcs: Dictionary = {}
static var _loaded := false

static func entry(id: String) -> Dictionary:
	if not _loaded:
		_loaded = true
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		if d is Dictionary: _npcs = (d as Dictionary).get("npcs", {})
	var e: Dictionary = DEFAULT.duplicate()
	e.merge(_npcs.get(id, {}), true)
	if String(e.model) == "": e.model = "res://assets/resident_presence/%s.glb" % id
	return e

static func ids() -> Array:
	entry("")
	return _npcs.keys()
