class_name MenuPage
extends VBoxContainer
## W19l: one page of a menu (title screen, pause, options). Real-menu navigation:
## - a "‹ <parent>" back arrow above the title, always on screen, names where it goes;
## - the body scrolls (wheel, drag, and keyboard / pad focus follows) so nothing falls off a small window;
## - Esc / pad B / mouse back button go up one level (MenuNav).
## Lay it out with place(): left column from 16 % down to 7 % above the bottom.

signal back_requested

var body: VBoxContainer          # page content goes here
var scroll: ScrollContainer
var back_arrow: Button
var title := ""
var opener: Control              # focus returns here when the page is left

func _init(t: String, parent_label: String, title_size := 44) -> void:
	title = t
	add_theme_constant_override("separation", 8)
	back_arrow = arrow(parent_label, func() -> void: back_requested.emit())
	add_child(back_arrow)
	add_child(MenuStyle.heading(t, title_size))
	add_child(MenuStyle.rule(300))
	var gap := Control.new(); gap.custom_minimum_size = Vector2(0, 12); add_child(gap)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.focus_mode = Control.FOCUS_ALL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	style_scroll(scroll)
	add_child(scroll)
	body = VBoxContainer.new(); body.add_theme_constant_override("separation", 10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pad := MarginContainer.new(); pad.add_theme_constant_override("margin_right", 24)   # room for the scroll bar
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_child(body); scroll.add_child(pad)
	visible = false

## Left column: 16 % down, 6.25 % in, down to 7 % above the bottom edge (scrolls past that).
func place(left_px := -1.0) -> void:
	if not is_inside_tree(): return
	var view := get_viewport_rect().size
	var factor := MenuStyle.ui_scale(get_viewport())
	var left := left_px if left_px >= 0.0 else view.x * 0.0625
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	scale = Vector2.ONE * factor
	position = Vector2(left, view.y * 0.16 - 34.0 * factor)
	size = Vector2(minf(760.0, (view.x - 2.0 * left) / factor), (view.y * 0.93 - position.y) / factor)

func add(c: Control) -> Control:
	body.add_child(c); return c

## The ochre "‹ OPTIONS" arrow (smaller than an item; hover brightens).
static func arrow(parent_label: String, act: Callable) -> Button:
	var b := MenuStyle.item("‹  " + parent_label, act, 17)
	b.name = "BackArrow"
	b.custom_minimum_size = Vector2(0, 30); b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.add_theme_color_override("font_color", MenuStyle.OCHRE)
	b.set_meta("back", true)
	return b

static func style_scroll(s: ScrollContainer) -> void:
	var bar := s.get_v_scroll_bar()
	var track := StyleBoxFlat.new(); track.bg_color = Color(1, 1, 1, 0.03); track.content_margin_left = 2; track.content_margin_right = 2
	var grab := StyleBoxFlat.new(); grab.bg_color = Color(MenuStyle.OCHRE, 0.32); grab.content_margin_left = 2; grab.content_margin_right = 2
	var grab_h := grab.duplicate() as StyleBoxFlat; grab_h.bg_color = Color(MenuStyle.OCHRE, 0.7)
	bar.add_theme_stylebox_override("scroll", track); bar.add_theme_stylebox_override("scroll_focus", track)
	bar.add_theme_stylebox_override("grabber", grab); bar.add_theme_stylebox_override("grabber_highlight", grab_h)
	bar.add_theme_stylebox_override("grabber_pressed", grab_h)
	bar.custom_minimum_size = Vector2(4, 0)

## First focusable control in the body, else the arrow.
func focus_first() -> void:
	for c in body.find_children("*", "Control", true, false):
		var k := c as Control
		if k.focus_mode == Control.FOCUS_ALL and k.is_visible_in_tree() and not (k is ScrollBar) and not (k is Button and (k as Button).text == "BACK"):
			k.grab_focus(); return
	scroll.grab_focus()

## Esc, gamepad B (ui_cancel), the mouse "back" thumb button.
static func is_back(e: InputEvent) -> bool:
	if e.is_action_pressed("ui_cancel"): return true
	return e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_XBUTTON1
