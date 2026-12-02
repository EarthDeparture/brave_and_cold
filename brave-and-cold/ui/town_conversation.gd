class_name TownConversation
extends CanvasLayer
## Optional live exchange. No pause, quest gate or inventory transaction.
var life: Node3D
var actor: TownResident
var is_open := false
var _panel: Panel
var _title: Label
var _line: Label
var _topics: GridContainer
var _close: Button
var _hint: Label
var _prior_ui := false
var _prior_mouse := Input.MOUSE_MODE_CAPTURED
var _health := 0.0
var _phase := 0
var greetings := ResidentGreetings.new()
var _greeting: Label
var _voice: AudioStreamPlayer3D

func _ready() -> void:
	layer=58; visible=false
	_panel=Panel.new(); add_child(_panel)
	var style:=StyleBoxFlat.new();style.bg_color=Color(.035,.05,.06,.96);style.border_color=Color(.38,.43,.40)
	style.set_border_width_all(1);style.content_margin_left=22;style.content_margin_right=22;style.content_margin_top=16;style.content_margin_bottom=16
	_panel.add_theme_stylebox_override("panel",style)
	_title=UiKit.label("",23);_title.clip_text=true;_panel.add_child(_title)
	_close=UiKit.button("X",40);_close.tooltip_text="Leave conversation (Esc)";_close.pressed.connect(close);_panel.add_child(_close)
	_line=UiKit.label("",21);_line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;_line.clip_text=true;_panel.add_child(_line)
	_greeting=UiKit.label("",17,Color(.81,.86,.82));_greeting.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;_greeting.clip_text=true;_panel.add_child(_greeting)
	_topics=GridContainer.new();_topics.add_theme_constant_override("h_separation",12);_panel.add_child(_topics)
	_hint=UiKit.label("Esc / X to leave • time continues",14,Color(.65,.70,.67));_panel.add_child(_hint)
	get_viewport().size_changed.connect(_layout);_layout()

func _layout() -> void:
	var size:=get_viewport().get_visible_rect().size
	var width:=minf(940,size.x-36);_topics.columns=3 if width>=880 else 1
	var extra := 50.0 if _greeting.text != "" else 0.0
	var additional := 50.0 if _topics.columns == 3 and _topics.get_child_count() > 3 else (45.0 if _topics.columns == 1 and _topics.get_child_count() > 3 else 0.0)
	var height:=(270.0 if _topics.columns==3 else 370.0) + extra + additional
	_panel.size=Vector2(width,height);_panel.position=Vector2((size.x-width)/2,maxf(12,size.y-height-28))
	_title.position=Vector2(22,16);_title.size=Vector2(width-100,34)
	_close.position=Vector2(width-62,12);_close.size=Vector2(40,40)
	_line.position=Vector2(22,60);_line.size=Vector2(width-44,110)
	_greeting.position=Vector2(22,60);_greeting.size=Vector2(width-44,46)
	_line.position.y += extra
	_topics.position=Vector2(22,178+extra);_topics.size=Vector2(width-44,44 if _topics.columns==3 else 140)
	_hint.position=Vector2(22,height-34);_hint.size=Vector2(width-44,22)

func open(resident: TownResident) -> void:
	if not is_instance_valid(resident):return
	if is_open or life.world.player.ui_open or life.world.player.dead or resident.phase>=TownResidentState.Phase.UNRESPONSIVE: return
	actor=resident;_phase=actor.phase;_health=life.world.player.health
	_prior_ui=life.world.player.ui_open;_prior_mouse=Input.mouse_mode
	life.world.player.ui_open=true;Input.mouse_mode=Input.MOUSE_MODE_VISIBLE;actor.talking=true
	var data: Dictionary=life.dialogue[actor.resident_id]
	_title.text=String(data.name)+" • "+String(data.role)
	_line.text=life.line_for(actor,"greeting")
	for child: Node in _topics.get_children():_topics.remove_child(child);child.queue_free()
	for topic: Dictionary in data.topics:
		var id:=String(topic.id);var button:=UiKit.button(String(topic.label),0)
		button.pressed.connect(func() -> void: choose(id));_topics.add_child(button)
	if actor.resident_id == "rowan" and actor.phase == TownResidentState.Phase.ILL and life.world.inv.count("outbreak_treatment") > 0:
		var treatment := UiKit.button("Offer outbreak treatment",0)
		treatment.pressed.connect(func() -> void: _stop_voice(); life.world._say(life.treat_rowan()); close())
		_topics.add_child(treatment)
	var met := bool(life.history.record(actor.resident_id).get("met",false))
	life.history.remember(actor.resident_id,"greeting")
	actor.acknowledge("greeting")
	is_open=true;visible=true;_layout();_layout.call_deferred()
	_welcome(met)

func _welcome(met: bool) -> void:
	_stop_voice()
	if actor.resident_id == "rowan" and bool(life.history.record("rowan").get("outbreak_treated",false)): return
	var entry := greetings.select(actor.resident_id, actor.phase, life._lday(), met, Time.get_ticks_msec())
	if entry.is_empty(): return
	_greeting.text = "“" + String(entry.text) + "”"
	var clip := greetings.stream(entry)
	# A live dispatch must remain intelligible. Keep the written greeting and
	# skip its voice rather than queueing it to interrupt the next topic.
	if clip != null and not _radio_busy():
		_voice = AudioStreamPlayer3D.new()
		_voice.name = "ConversationGreeting"
		_voice.stream = clip; _voice.volume_db = -7
		_voice.unit_size = 2; _voice.max_distance = 8
		actor.add_child(_voice); _voice.position = Vector3(0,1.55,0)
		var speaker := _voice
		speaker.finished.connect(func() -> void:
			if _voice == speaker: _voice = null
			speaker.queue_free())
		_voice.play()
	_layout.call_deferred()

func _radio_busy() -> bool:
	return life.world.opening != null and life.world.opening.walkie != null and life.world.opening.walkie.playing

func _stop_voice() -> void:
	if is_instance_valid(_voice):
		_voice.stop(); _voice.queue_free()
	_voice = null
	if _greeting != null: _greeting.text = ""

func choose(topic: String) -> void:
	if not is_open or not is_instance_valid(actor): return
	_stop_voice()
	_line.text=life.line_for(actor,topic);life.history.remember(actor.resident_id,topic);_layout.call_deferred()
	actor.acknowledge(topic)

func close() -> void:
	if not is_open:return
	_stop_voice()
	is_open=false;visible=false
	if is_instance_valid(actor):actor.talking=false;actor.end_exchange()
	if is_instance_valid(life) and is_instance_valid(life.world.player):life.world.player.ui_open=_prior_ui
	Input.mouse_mode=_prior_mouse

func _process(_delta: float) -> void:
	if not is_open:return
	if is_instance_valid(_voice) and _radio_busy():
		_voice.stop(); _voice.queue_free(); _voice = null
	if not is_instance_valid(actor) or actor.is_queued_for_deletion() or actor.is_dead() or not actor.talking or actor.phase!=_phase or actor._stagger>0 or life.world.player.dead or life.world.player.health<_health-.01 or actor.global_position.distance_to(life.world.player.position)>4.0:close()

func _input(event: InputEvent) -> void:
	if is_open and event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		close();get_viewport().set_input_as_handled()
func _exit_tree() -> void:close()
