extends AudioStreamPlayer3D
## One phase-coherent speaker-pair source. Room/slab isolation prevents underground music bleeding outside.
const TRACK:="res://assets/audio/music/bunker_dnb_theme.wav"
const ROOM:=Rect2(-2,20,6,5)
const FLOOR_Y:=-8.0
var bunker:Node3D
var _target_db:=-80.0
var _query_tick:=0.0

func configure(host:Node3D)->void:
 bunker=host;name="ComputerSpeakerMusic";position=Vector3(0,.11,.085)
 GameAudio._ensure_world_bus();bus=GameAudio.WORLD_BUS
 var song:AudioStreamWAV=(load(TRACK) as AudioStreamWAV).duplicate()
 song.loop_mode=AudioStreamWAV.LOOP_FORWARD;song.loop_begin=0;song.loop_end=roundi(song.get_length()*song.mix_rate)
 stream=song;pitch_scale=1.0;volume_db=-80;unit_size=3.0;max_distance=14.0;attenuation_filter_db=-18;attenuation_filter_cutoff_hz=18000
 update_listener();play()

func listener_mix(eye:Vector3,eye_height:=1.65)->Dictionary:
 var local:Vector3=bunker.to_local(eye)
 if not bunker.in_void(eye) or absf(local.y-eye_height-FLOOR_Y)>1.2:return {"db":-80.0,"cutoff":1400.0}
 if ROOM.has_point(Vector2(local.x,local.z-bunker.room_shift_z())):return {"db":-12.0,"cutoff":18000.0}
 var offset:=eye-global_position;var distance:=offset.length()
 if distance>max_distance:return {"db":-80.0,"cutoff":1400.0}
 var blocked:bool=distance>.01 and bunker.ray_t(global_position,offset/distance,distance)<distance-.12
 return {"db":-38.0 if blocked else -20.0,"cutoff":1400.0 if blocked else 12000.0}

func update_listener()->void:
 _target_db=-80
 if bunker==null or bunker.world_ref==null or bunker.world_ref.get("player")==null:return
 var player:Node3D=bunker.world_ref.player
 var mix:Dictionary=listener_mix(player.global_position,float(player.eye_h))
 _target_db=float(mix.db)+linear_to_db(maxf(Settings.music,.0001)) if Settings.music>.001 else -80.0
 attenuation_filter_cutoff_hz=float(mix.cutoff)

func _process(delta:float)->void:
 _query_tick-=delta
 if _query_tick<=0:_query_tick=.2;update_listener()
 volume_db=move_toward(volume_db,_target_db,delta*120)
