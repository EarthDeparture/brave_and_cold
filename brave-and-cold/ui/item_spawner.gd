class_name ItemSpawner
extends VBoxContainer

signal spawned(message: String)

const MAX_QTY := 999
const CATEGORIES := {"weapon": "Weapons", "ammo": "Ammo", "attachment": "Attachments", "med": "Medical",
	"food": "Food", "tool": "Tools", "clothing": "Clothing", "fuel": "Fuel", "misc": "Misc"}

var world: Node
var player: Player
var qty := 1
var category := "all"
var at_feet := false
var last_msg := ""
var given_log: Array = []
var selected_id := ""

var _split: BoxContainer
var _search: LineEdit
var _grid: VBoxContainer
var _results: ScrollContainer
var _count: Label
var _title: Label
var _preview: ItemIcon
var _details: Label
var _qty: SpinBox
var _spawn: Button
var _copy: Button
var _selection := ButtonGroup.new()
var _rows := {}
var _prev_frozen := false
var _owns_freeze := false


func setup(w: Node, p: Player, survival_kit := Callable(), pistol_kit := Callable(), revolver_kit := Callable()) -> void:
	world = w
	player = p
	theme = AdminUI.theme()
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build(survival_kit, pistol_kit, revolver_kit)
	rebuild()


func _build(survival_kit: Callable, pistol_kit: Callable, revolver_kit: Callable) -> void:
	_split = BoxContainer.new()
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.add_theme_constant_override("separation", 12)
	add_child(_split)
	var catalog := AdminUI.panel(_split, "ITEM SPAWNER")
	(catalog.get_parent() as Control).size_flags_stretch_ratio = 1.55
	_search = LineEdit.new()
	_search.placeholder_text = "Search names and item IDs"
	_search.clear_button_enabled = true
	_search.custom_minimum_size.y = 36
	catalog.add_child(_search)
	_search.text_changed.connect(func(_text: String) -> void: rebuild())
	_search.text_submitted.connect(func(_text: String) -> void:
		if not selected_id.is_empty(): _spawn.grab_focus())
	_search.focus_entered.connect(_on_focus)
	_search.focus_exited.connect(_on_unfocus)
	var filters := OptionButton.new()
	filters.add_item("All categories")
	filters.set_item_metadata(0, "all")
	var kinds := {}
	for id: String in Inventory.ITEMS:
		kinds[Inventory.kind_of(id)] = true
	var order := kinds.keys()
	order.sort()
	for kind: String in order:
		filters.add_item(CATEGORIES.get(kind, kind.capitalize()))
		filters.set_item_metadata(filters.item_count - 1, kind)
	filters.item_selected.connect(func(i: int) -> void: set_category(String(filters.get_item_metadata(i))))
	catalog.add_child(filters)
	_count = AdminUI.note(catalog, "")
	_results = ScrollContainer.new()
	_results.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_results.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_results.custom_minimum_size.y = 180
	_results.follow_focus = true
	catalog.add_child(_results)
	_grid = VBoxContainer.new()
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_results.add_child(_grid)
	if survival_kit.is_valid() and pistol_kit.is_valid():
		AdminUI.label(catalog, "QUICK KITS", 18)
		var kits := AdminUI.flow(catalog)
		AdminUI.button(kits, "Survival kit", survival_kit)
		AdminUI.button(kits, "Service 9 test kit", pistol_kit)
		if revolver_kit.is_valid(): AdminUI.button(kits, ".357 test kit", revolver_kit)
		var quick := AdminUI.flow(catalog)
		for entry in [["Firewood ×10", "wood", 10], ["Rifle rounds ×30", "ammo", 30], ["Matches ×6", "matches", 6]]:
			var id := String(entry[1])
			var count := int(entry[2])
			AdminUI.button(quick, entry[0], func() -> void: give(id, count))
	var inspector := AdminUI.panel(_split, "")
	_title = AdminUI.label(inspector, "", 25)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview = ItemIcon.new()
	_preview.custom_minimum_size.y = 105
	inspector.add_child(_preview)
	_details = AdminUI.note(inspector, "")
	var quantity := HBoxContainer.new()
	quantity.add_theme_constant_override("separation", 10)
	inspector.add_child(quantity)
	AdminUI.label(quantity, "Quantity")
	_qty = SpinBox.new()
	_qty.min_value = 1
	_qty.max_value = MAX_QTY
	_qty.step = 1
	_qty.value = qty
	_qty.get_line_edit().focus_entered.connect(_on_focus)
	_qty.get_line_edit().focus_exited.connect(_on_unfocus)
	_qty.value_changed.connect(func(value: float) -> void: set_qty(int(value)))
	quantity.add_child(_qty)
	AdminUI.button(quantity, "Full stack", func() -> void:
		if not selected_id.is_empty(): set_qty(_stack(selected_id)))
	var dest := AdminUI.flow(inspector)
	var places := ButtonGroup.new()
	for drop in [false, true]:
		var is_drop := bool(drop)
		var b := AdminUI.button(dest, "At feet" if is_drop else "Backpack", func() -> void:
			at_feet = is_drop
			_refresh_action())
		b.toggle_mode = true
		b.button_group = places
		b.set_pressed_no_signal(not is_drop)
	_spawn = AdminUI.button(inspector, "", func() -> void:
		# A mouse click may reach the button before the SpinBox's text loses focus.
		if _qty.get_line_edit().has_focus(): _qty.apply()
		give(selected_id, qty), true)
	_copy = AdminUI.button(inspector, "Copy item ID", func() -> void:
		DisplayServer.clipboard_set(selected_id))


func fit(width: float, compact: bool) -> void:
	_split.vertical = compact
	_preview.custom_minimum_size.y = 66 if compact else 100
	_results.custom_minimum_size.y = 132 if compact or width < 920 else 182


func set_category(value: String) -> void:
	category = value
	rebuild()


func set_qty(value: int) -> void:
	qty = clampi(value, 1, MAX_QTY)
	if _qty != null and not is_equal_approx(_qty.value, float(qty)):
		_qty.value = qty
	_refresh_action()


func _search_key(value: String) -> String:
	return value.to_lower().strip_edges().replace("_", " ").replace("-", " ")


func _name(id: String) -> String:
	return String(Inventory.ITEMS[id].name)


func _stack(id: String) -> int:
	return int(Inventory.ITEMS[id].get("stack", 1))


func _matches_text(id: String, needle: String) -> bool:
	return _search_key(id).contains(needle) or _search_key(_name(id)).contains(needle)


func matches() -> Array[String]:
	var needle := _search_key(_search.text if _search != null else "")
	var related := {}
	if not needle.is_empty():
		for id: String in Inventory.ITEMS:
			if Inventory.is_firearm(id) and _matches_text(id, needle):
				related[RifleDB.ammo_id(id)] = true
	var out: Array[String] = []
	for id: String in Inventory.ITEMS:
		if category != "all" and Inventory.kind_of(id) != category:
			continue
		if needle.is_empty() or _matches_text(id, needle) or related.has(id):
			out.append(id)
	out.sort_custom(func(a: String, b: String) -> bool: return _name(a) < _name(b))
	return out


func rebuild() -> void:
	if _grid == null:
		return
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_rows.clear()
	var ids := matches()
	if not ids.has(selected_id):
		selected_id = ids[0] if not ids.is_empty() else ""
	for id: String in ids:
		var cell := AdminUI.button(_grid, "          %s\n          %s" % [_name(id), id],
			func() -> void: select_item(id))
		cell.alignment = HORIZONTAL_ALIGNMENT_LEFT
		cell.theme_type_variation = "AdminItemRow"
		cell.custom_minimum_size.y = 55
		cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cell.tooltip_text = "%s [%s]" % [_name(id), id]
		cell.toggle_mode = true
		cell.button_group = _selection
		cell.set_pressed_no_signal(id == selected_id)
		_rows[id] = cell
		var icon := ItemIcon.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.id = id
		cell.add_child(icon)
		icon.position = Vector2(5, 5)
		icon.size = Vector2(38, 45)
	_count.text = "%d of %d items" % [ids.size(), Inventory.ITEMS.size()]
	if ids.is_empty():
		AdminUI.note(_grid, "No matching items")
	select_item(selected_id)


func select_item(id: String) -> void:
	var previous := selected_id
	selected_id = id if Inventory.ITEMS.has(id) else ""
	if previous != selected_id and _rows.has(previous):
		(_rows[previous] as Button).set_pressed_no_signal(false)
	if _rows.has(selected_id):
		(_rows[selected_id] as Button).set_pressed_no_signal(true)
	_title.text = _name(id) if not selected_id.is_empty() else "Select an item"
	_preview.id = selected_id
	_preview.queue_redraw()
	_details.text = ""
	if not selected_id.is_empty():
		var data: Dictionary = Inventory.ITEMS[id]
		_details.text = "%s  •  %.3f kg each  •  Stack %d\n%s" % [
			String(data.kind).capitalize(), Inventory.weight_of(id), _stack(id), String(data.get("desc", ""))]
	_refresh_action()


func _refresh_action() -> void:
	if _spawn == null:
		return
	_spawn.disabled = selected_id.is_empty()
	_copy.disabled = selected_id.is_empty()
	_spawn.text = "Spawn %d %s" % [qty, "at feet" if at_feet else "to Backpack"]


func give(id: String, n: int) -> void:
	if not Inventory.ITEMS.has(id) or n <= 0 or n > MAX_QTY:
		return
	var over_limit := false
	if at_feet:
		var p := player.position
		var h := player.ground_at(p.x, p.z)
		if is_nan(h) or absf(p.y - player.eye_h - h) > 0.75:
			_report("Stand on a walkable surface to spawn at feet.")
			return
		var placement: Dictionary = world.call("find_item_drop", id, n)
		if placement.is_empty():
			_report("No clear ground nearby. Move away from the wall or crowded items.")
			return
		var resting: Transform3D = placement.transform
		var pickup := ItemPickup.spawn(world, id, n, resting.origin)
		resting.basis *= Basis(Vector3.UP, pickup.rotation.y)
		pickup.global_transform = resting
		pickup.settle_from(resting.origin + Vector3.UP * .55)
	else:
		world.call("_ensure_gear")
		var inv: Inventory = world.get("inv")
		if inv == null:
			return
		over_limit = not inv.can_add(id, n)
		inv.add(id, n)
	given_log.append({"id": id, "n": n, "feet": at_feet})
	if given_log.size() > 60:
		given_log.pop_front()
	_report("Spawned %d × %s %s%s" % [n, _name(id),
		"at feet" if at_feet else "to Backpack", " • Normal pack limits exceeded" if over_limit else ""])


func _report(message: String) -> void:
	last_msg = message
	spawned.emit(message)
	world.call("_say", message)


func _on_focus() -> void:
	if not _owns_freeze:
		_prev_frozen = player.frozen
		_owns_freeze = true
		player.frozen = true


func _on_unfocus() -> void:
	if _owns_freeze:
		player.frozen = _prev_frozen or player.dead or player.sleeping or player.struggling
		_owns_freeze = false


class ItemIcon extends Control:
	var id := ""

	func _draw() -> void:
		if not id.is_empty():
			var span := minf(size.x, size.y) - 4.0
			DZ.gear_icon(self, id, Rect2((size - Vector2.ONE * span) * 0.5, Vector2.ONE * span))
