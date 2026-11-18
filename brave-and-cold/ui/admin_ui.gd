class_name AdminUI
extends RefCounted

const INK := Color("#f2ede3")
const DIM := Color("#acbac1")
const EDGE := Color("#45545c")
const PANEL := Color("#151e24")
const AMBER := Color("#fcb44b")
const DARK_INK := Color("#19160f")
const FONT := preload("res://assets/fonts/Barlow_Semi_Condensed/BarlowSemiCondensed-SemiBold.ttf")


static func surface(bg: Color, edge: Color, margin := 8) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = edge
	style.set_border_width_all(1)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, margin)
	return style


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = 18
	t.set_color("font_color", "Label", INK)
	for kind in ["Button", "OptionButton", "LineEdit", "CheckButton"]:
		t.set_color("font_color", kind, INK)
		t.set_color("font_hover_color", kind, INK)
		t.set_color("font_focus_color", kind, INK)
		t.set_color("font_pressed_color", kind, DARK_INK)
		t.set_color("font_disabled_color", kind, Color("#73828a"))
		t.set_stylebox("normal", kind, surface(Color("#253038"), EDGE, 6))
		t.set_stylebox("hover", kind, surface(Color("#33424b"), DIM, 6))
		t.set_stylebox("pressed", kind, surface(AMBER, AMBER, 6))
		t.set_stylebox("disabled", kind, surface(PANEL, EDGE, 6))
		var focus := surface(Color.TRANSPARENT, AMBER, 6)
		focus.draw_center = false
		focus.set_border_width_all(2)
		t.set_stylebox("focus", kind, focus)
	t.set_color("font_pressed_color", "CheckButton", INK)
	t.set_stylebox("pressed", "CheckButton", surface(Color("#382e22"), AMBER, 6))
	t.set_stylebox("hover_pressed", "CheckButton", surface(Color("#493921"), AMBER, 6))
	t.set_type_variation("AdminPrimary", "Button")
	t.set_color("font_color", "AdminPrimary", DARK_INK)
	t.set_color("font_hover_color", "AdminPrimary", DARK_INK)
	t.set_color("font_focus_color", "AdminPrimary", DARK_INK)
	t.set_stylebox("normal", "AdminPrimary", surface(AMBER, AMBER, 8))
	t.set_stylebox("hover", "AdminPrimary", surface(Color("#ffca78"), AMBER, 8))
	t.set_type_variation("AdminItemRow", "Button")
	t.set_color("font_pressed_color", "AdminItemRow", INK)
	t.set_stylebox("pressed", "AdminItemRow", surface(Color("#382e22"), AMBER, 6))
	return t


static func button(parent: Node, title: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 36
	if primary:
		b.theme_type_variation = "AdminPrimary"
	parent.add_child(b)
	b.pressed.connect(action)
	return b


static func label(parent: Node, value: String, font_size := 18, color := INK) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


static func note(parent: Node, value: String) -> Label:
	var l := label(parent, value, 16, DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func panel(parent: Node, title: String) -> VBoxContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", surface(PANEL, EDGE, 12))
	parent.add_child(p)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	p.add_child(content)
	if not title.is_empty():
		label(content, title, 24)
	return content


static func flow(parent: Node) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 6)
	parent.add_child(row)
	return row
