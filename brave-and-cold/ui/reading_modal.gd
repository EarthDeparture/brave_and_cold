class_name ReadingModal
extends CanvasLayer
## Focused reading pauses the world and restores its previous input state.
var is_open := false
var player: Player
var hud: Hud
var _panel: Panel
var _body: RichTextLabel
var _title: Label
var _close: Button
var _hint: Label
var _prior_paused := false
var _prior_ui := false
var _prior_hide := false
var _prior_mouse := Input.MOUSE_MODE_CAPTURED
## W25 S17 (Troy: the lookout desk listed a dozen papers in the action menu; nobody wants to scroll through them).
## A stack of papers opens as ONE reader with a page list down the side: each page's own read action runs only
## when that page is shown (capture: its open() call is recorded instead of opening a second modal).
var _capture := false
var _cap: Array = []
var _pages: Array = []        # [label, Callable]
var _page := 0
var _side: VBoxContainer
var _page_btns: Array = []

func _init() -> void:
	layer=60;process_mode=Node.PROCESS_MODE_ALWAYS;visible=false

func _ready() -> void:
	var dim:=ColorRect.new();dim.color=Color(.015,.018,.021,.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT);dim.mouse_filter=Control.MOUSE_FILTER_STOP;add_child(dim)
	_panel=Panel.new();add_child(_panel)
	var paper:=StyleBoxFlat.new();paper.bg_color=Color(.84,.80,.68);paper.border_color=Color(.33,.36,.29)
	paper.set_border_width_all(2);paper.content_margin_left=28;paper.content_margin_right=28;paper.content_margin_top=22;paper.content_margin_bottom=22
	_panel.add_theme_stylebox_override("panel",paper)
	_title=UiKit.label("",26,Color(.12,.16,.14));_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;_title.add_theme_constant_override("outline_size",0);_panel.add_child(_title)
	_close=UiKit.button("X",44);_close.alignment=HORIZONTAL_ALIGNMENT_CENTER;_close.tooltip_text="Close service log (Esc)"
	_close.pressed.connect(close);_panel.add_child(_close)
	_body=RichTextLabel.new();_body.bbcode_enabled=false;_body.scroll_active=true;_body.selection_enabled=true
	_body.size_flags_vertical=Control.SIZE_EXPAND_FILL;_body.custom_minimum_size=Vector2(0,120)
	_body.add_theme_font_override("normal_font",DZ.font());_body.add_theme_font_size_override("normal_font_size",21)
	_body.add_theme_color_override("default_color",Color(.10,.13,.12));_panel.add_child(_body)
	_hint=UiKit.label("Esc or X to close • play is paused while reading",15,Color(.30,.34,.29));_hint.add_theme_constant_override("outline_size",0)
	_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;_panel.add_child(_hint)
	_side=VBoxContainer.new();_side.add_theme_constant_override("separation",6);_panel.add_child(_side)
	get_viewport().size_changed.connect(_layout);_layout()

func _layout() -> void:
	var screen:=get_viewport().get_visible_rect().size
	var extent:=Vector2(minf(840,screen.x-40),minf(650,screen.y-40))
	_panel.size=extent;_panel.position=(screen-extent)*.5
	_title.position=Vector2(28,22);_title.size=Vector2(extent.x-112,52)
	_close.position=Vector2(extent.x-72,18);_close.size=Vector2(44,44)
	var side_w:=210.0 if _pages.size()>1 else 0.0
	_side.visible=side_w>0.0;_side.position=Vector2(28,82);_side.size=Vector2(side_w-16,extent.y-144)
	_body.position=Vector2(28+side_w,82);_body.size=Vector2(extent.x-56-side_w,extent.y-144)
	_hint.position=Vector2(28,extent.y-48);_hint.size=Vector2(extent.x-56,26)

func open(title: String, text: String, actor: Player, overlay: Hud) -> void:
	if _capture:_cap=[title,text];return
	if is_open or actor.dead or actor.struggling or actor.ui_open:return
	player=actor;hud=overlay
	_prior_paused=get_tree().paused;_prior_mouse=Input.mouse_mode;_prior_ui=player.ui_open;_prior_hide=hud.hide_ui
	_title.text=title;_body.text=text;_body.scroll_to_line(0)
	is_open=true;visible=true;player.ui_open=true;hud.hide_ui=true
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE;get_tree().paused=true;_layout();_layout.call_deferred()

## Several papers in one reader: pages = [[label, read_callable], ...]
func open_pages(pages: Array, actor: Player, overlay: Hud) -> void:
	if pages.is_empty() or is_open or actor.dead or actor.struggling or actor.ui_open:return
	_pages=pages
	for b in _page_btns:(b as Node).queue_free()
	_page_btns.clear()
	for i in pages.size():
		var b:=UiKit.button(String(pages[i][0]),16);b.clip_text=true;b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size=Vector2(0,40);b.pressed.connect(show_page.bind(i));_side.add_child(b);_page_btns.append(b)
	var t:Array=_read(0)
	open(t[0],t[1],actor,overlay)
	_page=0;_mark()
	_hint.text="Esc or X to close • ↑ ↓ or click a page • play is paused while reading"

func _read(i: int) -> Array:
	_capture=true;_cap=[]
	(_pages[i][1] as Callable).call()
	_capture=false
	return _cap if _cap.size()==2 else [String(_pages[i][0]),""]

func show_page(i: int) -> void:
	if _pages.is_empty():return
	_page=clampi(i,0,_pages.size()-1)
	var t:Array=_read(_page)
	_title.text=t[0];_body.text=t[1];_body.scroll_to_line(0);_mark()

func _mark() -> void:
	for i in _page_btns.size():(_page_btns[i] as Button).modulate=Color(1,1,1,1.0 if i==_page else .62)

func close() -> void:
	if not is_open:return
	_pages=[];_side.visible=false;_hint.text="Esc or X to close • play is paused while reading"
	is_open=false;visible=false
	if is_instance_valid(player):player.ui_open=_prior_ui
	if is_instance_valid(hud):hud.hide_ui=_prior_hide
	Input.mouse_mode=_prior_mouse;get_tree().paused=_prior_paused

func _input(event: InputEvent) -> void:
	if not is_open:return
	if event is InputEventKey:
		if event.pressed and not event.echo and event.keycode==KEY_ESCAPE:close()
		elif event.pressed and _pages.size()>1 and event.keycode in [KEY_DOWN,KEY_S,KEY_RIGHT]:show_page(_page+1)
		elif event.pressed and _pages.size()>1 and event.keycode in [KEY_UP,KEY_W,KEY_LEFT]:show_page(_page-1)
		get_viewport().set_input_as_handled()

func _exit_tree() -> void:
	if is_open:close()
