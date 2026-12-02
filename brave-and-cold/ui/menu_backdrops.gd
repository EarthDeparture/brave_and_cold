class_name MenuBackdrops
extends Control
## Shared menu/loading gallery. Owns every timer and tween so scene handoff
## preserves the current photograph and rotation. Live 3D is an optional slot.
signal changed(index: int)
const IMAGES := [
	"res://assets/ui/menu_backdrops/lookout_golden.jpg",
	"res://assets/ui/menu_backdrops/hamlet_dusk.jpg",
	"res://assets/ui/menu_backdrops/valley_last_light.jpg",
	"res://assets/ui/menu_backdrops/northern_aurora.jpg",
	"res://assets/ui/menu_backdrops/lake_aurora.jpg",
	"res://assets/ui/menu_backdrops/tower_aurora.jpg",
]
const HOLD_S := 42.0
const FADE_S := 5.0
const PHOTO_MOTION := """shader_type canvas_item;
uniform float zoom = 1.0;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec2 sample_uv = (UV - vec2(0.66, 0.5)) / zoom + vec2(0.66, 0.5);
	COLOR = texture(TEXTURE, sample_uv) * tint;
}
"""
var _photo_shader: Shader
var layers: Array[TextureRect] = []
var current := 0
var timer: Timer
var live_view: SubViewport
var live_index := -1
var _fade: Tween
var _drifts: Dictionary = {}
var snow: Array[CPUParticles2D] = []
var _weather_tint: Tween

func _ready() -> void:
	name = "MenuBackdrops"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for path: String in IMAGES:
		if ResourceLoader.exists(path): _layer(load(path) as Texture2D)
	if layers.is_empty(): return
	current = randi() % layers.size()
	layers[current].modulate.a = 1
	_drift(layers[current])
	_add_snow(140, Vector2(1.2, 2.6), Vector2(40, 80), .42, 18.0)
	_add_snow(36, Vector2(4, 8), Vector2(90, 160), .26, 13.0)
	_tint_snow(true)
	timer = Timer.new(); timer.wait_time = HOLD_S; timer.autostart = true
	add_child(timer)
	timer.timeout.connect(func() -> void: show_index((current + 1) % layers.size()))
	resized.connect(_resize_live)
	get_viewport().size_changed.connect(_resize_live)
	get_viewport().size_changed.connect(_resize_snow)
	_resize_snow()

func _add_snow(amount: int, flake_size: Vector2, speed: Vector2, alpha: float, life: float) -> void:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient; texture.width = 32; texture.height = 32
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(.5, .5); texture.fill_to = Vector2(.5, 0)
	var particles := CPUParticles2D.new()
	particles.name = "FarSnow" if snow.is_empty() else "NearSnow"
	particles.texture = texture
	particles.amount = amount; particles.lifetime = life; particles.preprocess = life
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	particles.direction = Vector2(.28, 1); particles.spread = 10
	particles.gravity = Vector2(4, 0)
	particles.initial_velocity_min = speed.x; particles.initial_velocity_max = speed.y
	particles.scale_amount_min = flake_size.x / 32; particles.scale_amount_max = flake_size.y / 32
	particles.color = Color(1, 1, 1, alpha)
	# A fixed, small particle budget; scale the whole weather field with height.
	add_child(particles); snow.append(particles)

func _resize_snow() -> void:
	var extent := get_viewport_rect().size
	var factor := maxf(extent.y / 1080.0, .1)
	for particles in snow:
		particles.scale = Vector2.ONE * factor
		particles.position = Vector2(extent.x * .45, -30 * factor)
		particles.emission_rect_extents = Vector2(extent.x * .75 / factor, 10)

func _tint_snow(instant := false) -> void:
	# Reflected light, kept close to white: no opaque green flakes over the sky.
	var tint := Color(.94, .97, 1)
	if current in [0, 1, 2]: tint = Color(1, .91, .79)
	elif current in [3, 4, 5]: tint = Color(.79, 1, .93)
	if _weather_tint != null: _weather_tint.kill()
	if not instant: _weather_tint = create_tween().set_parallel()
	for particles in snow:
		if instant: particles.modulate = tint
		else: _weather_tint.tween_property(particles, "modulate", tint, FADE_S)

func _layer(texture: Texture2D) -> TextureRect:
	var layer := TextureRect.new(); layer.texture = texture
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.modulate.a = 0
	add_child(layer); layers.append(layer)
	return layer

func _resize_live() -> void:
	if live_view == null: return
	var extent := get_viewport_rect().size
	var scale := minf(1.0, 1920.0 / maxf(extent.x, 1))
	live_view.size = Vector2i(maxi(320, roundi(extent.x * scale)), maxi(180, roundi(extent.y * scale)))

func create_live_view() -> SubViewport:
	live_view = SubViewport.new()
	live_view.own_world_3d = true
	live_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(live_view)
	_resize_live()
	return live_view

func add_live_slot() -> void:
	if live_view == null or live_index >= 0: return
	live_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# Warm the render target before exposing it in a transition.
	for frame in 3: await get_tree().process_frame
	live_index = layers.size()
	_layer(live_view.get_texture())
	show_index(live_index)

func show_index(index: int, instant := false) -> void:
	if layers.is_empty(): return
	index = clampi(index, 0, layers.size() - 1)
	if index == current: return
	if _fade != null: _fade.kill()
	var old := layers[current]
	var next := layers[index]
	# Interrupted fades must never leave a third image visible.
	for layer in layers:
		if layer != old and layer != next: layer.modulate.a = 0
	move_child(next, old.get_index())
	next.modulate.a = 0 if not instant else 1
	_drift(next)
	if index == live_index and live_view != null:
		live_view.process_mode = Node.PROCESS_MODE_INHERIT
		live_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	current = index
	_tint_snow(instant)
	changed.emit(current)
	if instant:
		old.modulate.a = 0; _suspend_hidden_live()
	else:
		_fade = create_tween()
		_fade.set_parallel(true)
		_fade.tween_property(old, "modulate:a", 0.0, FADE_S).set_trans(Tween.TRANS_SINE)
		_fade.tween_property(next, "modulate:a", 1.0, FADE_S).set_trans(Tween.TRANS_SINE)
		_fade.set_parallel(false)
		_fade.tween_callback(_suspend_hidden_live)

func _suspend_hidden_live() -> void:
	if live_view != null and current != live_index:
		live_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		live_view.process_mode = Node.PROCESS_MODE_DISABLED

func _drift(layer: TextureRect) -> void:
	if _drifts.has(layer): (_drifts[layer] as Tween).kill()
	layer.scale = Vector2.ONE
	# Live footage already has its own camera motion. Photographs move in UV
	# space, avoiding Control pixel snapping and fractional rectangle resizes.
	if layer.texture is ViewportTexture: return
	if _photo_shader == null:
		_photo_shader = Shader.new(); _photo_shader.code = PHOTO_MOTION
	var material := layer.material as ShaderMaterial
	if material == null:
		material = ShaderMaterial.new(); material.shader = _photo_shader; layer.material = material
	material.set_shader_parameter("zoom", 1.0)
	var tween := create_tween()
	tween.tween_method(func(value: float) -> void: material.set_shader_parameter("zoom", value), 1.0, 1.045, HOLD_S + FADE_S).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_drifts[layer] = tween

## The real world is about to load. Keep the gallery/tweens, release the 3D
## slice, and retain the selected photograph rather than reloading its texture.
func prepare_loading(fallback := 0) -> void:
	if timer != null:
		timer.wait_time = 12.0
		timer.start()
	if live_view == null: return
	if _fade != null: _fade.kill()
	if current == live_index:
		show_index(fallback, true)
	elif live_index >= 0:
		layers[live_index].modulate.a = 0
	# Starting during a photo-to-photo fade must not strand its outgoing layer.
	for i in layers.size(): layers[i].modulate.a = 1.0 if i == current else 0.0
	if live_index >= 0:
		var layer: TextureRect = layers.pop_back()
		if _drifts.has(layer): (_drifts[layer] as Tween).kill(); _drifts.erase(layer)
		remove_child(layer); layer.queue_free()
	live_view.queue_free(); live_view = null; live_index = -1
	if timer != null: timer.start()
