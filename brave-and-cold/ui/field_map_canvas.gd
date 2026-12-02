class_name FieldMapCanvas
extends Control
## All overlays use world X/Z metres. Typography and symbols stay fixed during zoom.

signal destination_changed(point: Vector2)
const INK := Color(0.19, 0.23, 0.20)
const RUST := Color(0.62, 0.18, 0.12)
const PAPER := Color(0.89, 0.86, 0.76)
const VISITED := Color(0.18, 0.36, 0.29)
var bounds := Rect2(-1024, -1024, 2048, 2048)
var texture: Texture2D
var road := PackedVector2Array()
var trail := PackedVector2Array()
var places: Array = []
var player_position := Vector2.ZERO
var player_yaw := 0.0
var destination := Vector2.INF
var zoom := 1.0
var center := Vector2.ZERO
var ui_scale := 1.0
var _dragging := false
var _travel := 0.0

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	resized.connect(func() -> void: _clamp_center(); queue_redraw())

func pixels_per_metre() -> float:
	return maxf(0.01, minf((size.x - 32 * ui_scale) / bounds.size.x, (size.y - 32 * ui_scale) / bounds.size.y)) * zoom

func world_to_screen(point: Vector2) -> Vector2:
	return size * 0.5 + (point - center) * pixels_per_metre()

func screen_to_world(point: Vector2) -> Vector2:
	return center + (point - size * 0.5) / pixels_per_metre()

func _clamp_center() -> void:
	var half := size * 0.5 / pixels_per_metre()
	for axis in 2:
		center[axis] = bounds.get_center()[axis] if half[axis] * 2 >= bounds.size[axis] else clampf(center[axis], bounds.position[axis] + half[axis], bounds.end[axis] - half[axis])

func fit_valley() -> void:
	zoom = 1.0
	center = bounds.get_center()
	queue_redraw()

func locate_player() -> void:
	zoom = maxf(zoom, 2.0)
	center = player_position
	_clamp_center()
	queue_redraw()

func zoom_at(factor: float, anchor: Vector2) -> void:
	var before := screen_to_world(anchor)
	zoom = clampf(zoom * factor, 1.0, 6.0)
	center += before - screen_to_world(anchor)
	_clamp_center()
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_at(1.25 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8, event.position)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				grab_focus(); _dragging = true; _travel = 0.0
			else:
				if _dragging and _travel < 6 * ui_scale:
					var point := screen_to_world(event.position)
					if bounds.has_point(point): destination_changed.emit(point)
				_dragging = false
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_dragging = false
			return
		_travel += event.relative.length()
		center -= event.relative / pixels_per_metre()
		_clamp_center(); queue_redraw(); accept_event()
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_EQUAL, KEY_KP_ADD: zoom_at(1.25, size * 0.5)
			KEY_MINUS, KEY_KP_SUBTRACT: zoom_at(0.8, size * 0.5)
			KEY_LEFT: center.x -= 80 * ui_scale / pixels_per_metre()
			KEY_RIGHT: center.x += 80 * ui_scale / pixels_per_metre()
			KEY_UP: center.y -= 80 * ui_scale / pixels_per_metre()
			KEY_DOWN: center.y += 80 * ui_scale / pixels_per_metre()
			_: return
		_clamp_center(); queue_redraw(); accept_event()

func _line(points: PackedVector2Array, color: Color, width: float) -> void:
	if points.size() < 2: return
	var screen := PackedVector2Array()
	for point in points: screen.append(world_to_screen(point))
	draw_polyline(screen, color, width * ui_scale, true)

func _draw() -> void:
	if size.x < 48 * ui_scale or size.y < 48 * ui_scale: return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.095, 0.12, 0.12))
	var map_rect := Rect2(world_to_screen(bounds.position), bounds.size * pixels_per_metre())
	if texture != null: draw_texture_rect(texture, map_rect, false)
	# Survey grid spacing is in metres, rather than tied to texture resolution.
	for coordinate in range(-1000, 1001, 250):
		_line(PackedVector2Array([Vector2(coordinate, bounds.position.y), Vector2(coordinate, bounds.end.y)]), Color(0.28, 0.32, 0.25, 0.16), 1)
		_line(PackedVector2Array([Vector2(bounds.position.x, coordinate), Vector2(bounds.end.x, coordinate)]), Color(0.28, 0.32, 0.25, 0.16), 1)
	_line(road, PAPER, 7)
	_line(road, INK, 3)
	# Trail remains subordinate to the road and is drawn dashed.
	for i in range(0, trail.size() - 1, 2):
		_line(PackedVector2Array([trail[i], trail[i + 1]]), Color(0.39, 0.33, 0.24), 1.6)
	var metres := 100 if zoom >= 3 else 250
	var length := metres * pixels_per_metre()
	var legend_rect := Rect2(14 * ui_scale, 12 * ui_scale, maxf(112 * ui_scale, length + 22 * ui_scale), 91 * ui_scale)
	var occupied: Array[Rect2] = [legend_rect]
	for place: Dictionary in places:
		var point := world_to_screen(place.pos)
		if not Rect2(Vector2.ZERO, size).grow(-12 * ui_scale).has_point(point): continue
		var known := bool(place.get("visited", false))
		draw_circle(point, 5.5 * ui_scale, PAPER)
		draw_arc(point, 5.5 * ui_scale, 0, TAU, 20, VISITED if known else INK, 1.8 * ui_scale, true)
		if known: draw_circle(point, 3 * ui_scale, VISITED)
		_place_label(String(place.name), point, occupied)
	if destination.is_finite():
		var pin := world_to_screen(destination)
		_line(PackedVector2Array([destination + Vector2(-12, 0) / pixels_per_metre() * ui_scale, destination + Vector2(12, 0) / pixels_per_metre() * ui_scale]), RUST, 2)
		draw_line(pin - Vector2(0, 12) * ui_scale, pin + Vector2(0, 12) * ui_scale, RUST, 2 * ui_scale, true)
		draw_arc(pin, 8 * ui_scale, 0, TAU, 24, RUST, 2 * ui_scale, true)
	var here := world_to_screen(player_position)
	if Rect2(Vector2.ZERO, size).has_point(here):
		var triangle := PackedVector2Array()
		for local in [Vector2(0, -12), Vector2(8, 9), Vector2(0, 5), Vector2(-8, 9)]:
			triangle.append(here + local.rotated(-player_yaw) * ui_scale)
		draw_circle(here, 15 * ui_scale, PAPER)
		draw_colored_polygon(triangle, RUST)
	# A fixed overlay stays legible regardless of geographic zoom.
	var font_size := roundi(17 * ui_scale)
	draw_rect(legend_rect, Color(PAPER, 0.94))
	draw_string(DZ.font(), Vector2(26, 39) * ui_scale, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)
	draw_line(Vector2(53, 45) * ui_scale, Vector2(53, 24) * ui_scale, INK, 2 * ui_scale, true)
	draw_colored_polygon(PackedVector2Array([Vector2(53, 20) * ui_scale, Vector2(48, 29) * ui_scale, Vector2(58, 29) * ui_scale]), INK)
	var start := Vector2(24, 71) * ui_scale
	draw_line(start, start + Vector2(length, 0), INK, 3 * ui_scale)
	draw_string(DZ.font(), start + Vector2(0, 23) * ui_scale, "%d m" % metres, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)

func _place_label(value: String, point: Vector2, occupied: Array[Rect2]) -> void:
	var font_size := roundi(18 * ui_scale)
	var extent := DZ.font().get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size) + Vector2(12, 8) * ui_scale
	for offset in [Vector2(12, -extent.y * 0.5), Vector2(-extent.x - 12, -extent.y * 0.5), Vector2(-extent.x * 0.5, 12), Vector2(-extent.x * 0.5, -extent.y - 12)]:
		var rect := Rect2(point + offset, extent)
		if not Rect2(Vector2.ZERO, size).grow(-8 * ui_scale).encloses(rect): continue
		var overlaps := false
		for prior in occupied:
			if prior.grow(3 * ui_scale).intersects(rect): overlaps = true; break
		if overlaps: continue
		occupied.append(rect)
		draw_rect(rect, Color(PAPER, 0.94))
		draw_string(DZ.font(), rect.position + Vector2(6 * ui_scale, DZ.font().get_ascent(font_size) + 3 * ui_scale), value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)
		break
