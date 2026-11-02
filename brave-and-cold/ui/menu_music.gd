class_name MenuMusic
extends AudioStreamPlayer
## Main-menu theme (Troy's composition). Lives on the Music bus (Options > Music volume), fades in from silence when
## the title screen opens, and fades out when you start / continue (it is re-parented to the tree root so the fade
## finishes across the scene change instead of being cut when the menu is freed). The track ends on ~6 s of decay;
## when it finishes it waits a breath and comes back in with a softer fade (the theme starts at full level).
const STREAM := "res://assets/audio/music/main_theme.mp3"   # the shipped theme (always the fallback)
## A reference / trial theme the player drops in locally (never shipped, never in the repo):
##   %APPDATA%/Godot/app_userdata/brave and cold/music/menu_theme.mp3 (or .ogg / .wav), chosen in Options
const CUSTOM_DIR := "user://music/"
const CUSTOM_NAMES := ["menu_theme.mp3", "menu_theme.ogg", "menu_theme.wav"]
const TRIM_DB := -7.0         # player trim: the master is mixed hot (-17.8 LUFS, peaks -0.2 dBFS); -7 dB puts it at
                              # ~-25 LUFS at full slider, sitting over the menu wind instead of on top of the UI clicks
const CUSTOM_TRIM_DB := -9.5  # a local reference file: measured -15.3 LUFS (2.5 dB hotter than the main theme)
const FADE_IN_S := 4.0
const LOOP_FADE_IN_S := 2.5
const LOOP_GAP_S := 1.5
const FADE_OUT_S := 1.6
static var current: MenuMusic
var gain := 0.0               # 0..1 amplitude envelope (tweened linearly in amplitude, not in dB)
var _fade: Tween
var _leaving := false
var _trim := TRIM_DB


static func ensure_bus() -> void:
	if AudioServer.get_bus_index("Music") != -1: return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, "Music")
	AudioServer.set_bus_send(i, "Master")


func _init() -> void:
	name = "UiSound_MenuMusic"   # (GameAudio leaves UiSound_* players on their own bus)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	ensure_bus()
	bus = "Music"
	current = self
	stream = pick_stream()
	_trim = TRIM_DB if stream == null or stream.resource_path == STREAM else CUSTOM_TRIM_DB
	finished.connect(_on_finished)
	_apply_gain(0.0)
	if stream != null:
		play()
		fade_to(1.0, FADE_IN_S)


static func custom_path() -> String:
	for n in CUSTOM_NAMES:
		if FileAccess.file_exists(CUSTOM_DIR + n): return CUSTOM_DIR + n
	return ""


static func pick_stream() -> AudioStream:
	var s: AudioStream = null
	var cp := custom_path()
	if Settings.menu_theme == "custom" and cp != "":
		if cp.ends_with(".mp3"): s = AudioStreamMP3.load_from_file(cp)
		elif cp.ends_with(".ogg"): s = AudioStreamOggVorbis.load_from_file(cp)
		else: s = AudioStreamWAV.load_from_file(cp)
	if s == null and ResourceLoader.exists(STREAM):
		s = load(STREAM)
	if s is AudioStreamMP3: (s as AudioStreamMP3).loop = false
	if s is AudioStreamOggVorbis: (s as AudioStreamOggVorbis).loop = false
	return s


## Options changed the theme: fade the current one out, swap, fade the new one in.
func switch_theme() -> void:
	if _leaving: return
	await fade_to(0.0, 0.8).finished
	if _leaving or not is_inside_tree(): return
	stream = pick_stream()
	_trim = TRIM_DB if stream == null or stream.resource_path == STREAM else CUSTOM_TRIM_DB
	if stream != null:
		play()
		fade_to(1.0, 2.0)


func _exit_tree() -> void:
	if current == self: current = null


func _apply_gain(g: float) -> void:
	gain = g
	volume_db = _trim + linear_to_db(maxf(g, 0.00001))


func fade_to(target: float, secs: float) -> Tween:
	if _fade != null and _fade.is_valid(): _fade.kill()
	_fade = create_tween()
	_fade.tween_method(_apply_gain, gain, target, maxf(secs, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return _fade


## Start / continue: carry the player over the scene change and fade it out; returns when it is silent.
func leave(secs: float = FADE_OUT_S) -> void:
	if _leaving: return
	_leaving = true
	var root := get_tree().root
	if get_parent() != root:
		var pos := get_playback_position()
		reparent(root)
		if playing == false and stream != null: play(pos)
	var tw := fade_to(0.0, secs)
	await tw.finished
	stop()
	queue_free()


func _on_finished() -> void:
	if _leaving: return
	_apply_gain(0.0)
	await get_tree().create_timer(LOOP_GAP_S).timeout
	if _leaving or not is_inside_tree(): return
	play()
	fade_to(1.0, LOOP_FADE_IN_S)
