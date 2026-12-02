class_name AtmosphereRig
extends SkyRig
## Art-directed winter sky. Legacy gameplay darkness is evaluated by SkyRig,
## independently of the two continuous celestial lights used for rendering.
const SKY_SHADER := preload("res://world/shaders/winter_sky.gdshader")
const GRADE := preload("res://world/color_grade.gd")
var material := ShaderMaterial.new()
var moon: DirectionalLight3D
var cloud_offset := Vector2.ZERO
var _base_fog := 0.0
var _base_ambient := 0.0
var _base_ambient_color := Color.WHITE
var _hour := 12.0
var aurora := 0.0   # 0..1, set by AmbientLife (sky curtains + a green cast on moonlight and ambient)
const MOON_COLOR := Color(0.58,0.67,0.86)   # S4d: less saturated (night snow read cobalt s .52)

var _dev_sunk := 1.0
var _dev_ambk := 1.0
func setup(sun_light: DirectionalLight3D, environment: Environment, sky_material: ProceduralSkyMaterial) -> void:
	super.setup(sun_light,environment,sky_material)
	material.shader = SKY_SHADER
	material.set_shader_parameter("cloud_fields",preload("res://assets/textures/atmosphere/cloud_fields.png"))
	env.sky.sky_material = material
	env.sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	for a: String in OS.get_cmdline_user_args():   # look-dev overrides (review captures)
		if a.begins_with("exposure="): env.tonemap_exposure = float(a.trim_prefix("exposure="))
		if a.begins_with("twhite="): env.tonemap_white = float(a.trim_prefix("twhite="))
		if a.begins_with("sunk="): _dev_sunk = float(a.trim_prefix("sunk="))
		if a.begins_with("ambk="): _dev_ambk = float(a.trim_prefix("ambk="))
	env.ambient_light_sky_contribution = 0.12   # (was 0.28: the deep-blue sky dye pushed shadowed snow to cobalt)
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.0
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.0
	env.ssao_power = 1.4
	env.ssao_detail = 0.35
	env.ssao_light_affect = 0.05
	env.ssao_ao_channel_affect = 0.0
	# W16: 0.04 left shadow acne on open snow - a faint graph-paper grid of shadow texels (since the 2048 atlas,
	# W8c) across every flat field in sun. 0.08 cleared it in the town A/B; contact shade (W10) covers feet.
	sun.shadow_bias = 0.08
	sun.shadow_normal_bias = 0.65
	for a: String in OS.get_cmdline_user_args():   # look-dev
		if a.begins_with("sbias="): sun.shadow_bias = float(a.trim_prefix("sbias="))
		if a.begins_with("snbias="): sun.shadow_normal_bias = float(a.trim_prefix("snbias="))
		if a == "nosunshadow": sun.shadow_enabled = false
	# P2: tight near cascades. With the default splits over 300 m the first cascade was coarse (~20 cm texels):
	# tree shadows on snow were soft blobs, and the 1.6 soft-filter disk drew a fine diagonal hatch in them.
	sun.directional_shadow_split_1 = 0.04
	sun.directional_shadow_split_2 = 0.12
	sun.directional_shadow_split_3 = 0.35
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 1.0
	moon = DirectionalLight3D.new()
	moon.name = "WinterMoon"
	moon.light_color = Color(0.53,0.66,0.90)
	moon.shadow_enabled = true
	# PF3 (W19l): the moon's shadow re-rendered the forest into 4 cascades out to 180 m (~4 ms a night frame).
	# Moonlight is dim and blurred (shadow_blur 2): 2 cascades to 110 m keep the tree shadows on near snow.
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_max_distance = 110.0
	moon.directional_shadow_split_1 = 0.25
	moon.directional_shadow_blend_splits = true
	for a: String in OS.get_cmdline_user_args():   # A/B: the old 4 x 180 m moon
		if a == "moon4": moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS; moon.directional_shadow_max_distance = 180.0
	moon.shadow_bias = 0.04
	moon.shadow_normal_bias = 0.65
	moon.shadow_blur = 2.0
	add_child(moon)
	Settings.load_all()
	Settings.apply_graphics(get_viewport())   # shadow atlas, soft filter and MSAA follow the graphics preset
	env.ssao_enabled = Settings.ssao_enabled()
	# P2 / R2: painterly grade (desaturated, lavender shadows, warm cream highlights, soft snow shoulder)
	GRADE.apply(env, 0.0 if OS.get_cmdline_user_args().has("nograde") else 1.0)

func _process(delta: float) -> void:
	if weather != null:
		cloud_offset += weather.wind_dir * weather.wind * delta * 0.00018
		material.set_shader_parameter("cloud_offset",cloud_offset)

func set_cloud_offset(offset: Vector2) -> void:
	cloud_offset = offset
	material.set_shader_parameter("cloud_offset",cloud_offset)

func apply_hour(h: float) -> void:
	# The baseline curve still determines enemy perception and building lamp timing.
	gameplay_night_factor = gameplay_darkness_at(h)
	_hour = fposmod(h,24.0)
	var elevation := sin(PI*(_hour-6.0)/12.0)*42.0
	var azimuth := 60.0+(_hour-6.0)*15.0
	sun.rotation_degrees = Vector3(-elevation,azimuth,0.0)
	moon.rotation_degrees = Vector3(elevation*0.90,azimuth+180.0,0.0)
	var day := smoothstep(-7.0,9.0,elevation)
	var warm := (1.0-smoothstep(2.0,24.0,elevation))*smoothstep(-9.0,1.0,elevation)
	var o := weather.overcast if weather != null else 0.0
	var c := weather.coverage if weather != null else 0.35
	var precipitation := weather.precip if weather != null else 0.0
	var gloom := 0.30 * smoothstep(0.5, 1.0, o) + 0.40 * smoothstep(0.0, 0.7, precipitation)   # W25 S4b (see the fill below)
	sun.light_color = Color(1.0,0.95,0.83).lerp(Color(1.0,0.61,0.34),warm)
	sun.light_energy = smoothstep(0.0,7.0,elevation)*(1.45-warm*0.80)*(1.0-o*0.93)   # S4d: dusk snow v .55 vs TLD .29-.30
	sun.light_energy *= 1.0 - smoothstep(0.84, 0.92, o)   # S4b: no hard tree shadows under a snowing lid (TLD)
	sun.light_energy *= _dev_sunk
	sun.visible = sun.light_energy > 0.002
	# W25: clear moonlit nights read (TLD); overcast nights stay black (1 - 0.87 o). Enemy senses use gameplay_night_factor.
	moon.light_energy = (1.0-day)*0.26*(1.0-o*0.87)*smoothstep(0.0,8.0,-elevation)
	moon.visible = moon.light_energy > 0.002
	# P2: day zenith less saturated (0.12,0.31,0.58 read as a digital-blue sky; TLD is a pale, dusty blue)
	# W5: TLD's clear zenith is a pale, chalky blue; (0.18,0.33,0.53) read as a deep digital blue looking up
	var zenith := Color(0.034,0.052,0.115).lerp(Color(0.27,0.38,0.52),day)   # W25: night zenith deep blue, not black
	# W25 S4d: TLD dusk is GOLDEN while the sun is up (tld_20 / ref02: zenith peach h15-18 s.3 v.51, horizon orange
	# h26 s.49 v.68) and only turns plum / violet once it is down (ref01 crimson, tld_22 late dusk). Ours was a blue-
	# violet sky (h244-266) the whole way through. gold = sun above ~3 deg, plum after.
	var gold := smoothstep(-2.5, 4.0, elevation)
	zenith = zenith.lerp(Color(0.20,0.13,0.25).lerp(Color(0.42,0.31,0.27),gold),warm*0.80)
	var horizon := Color(0.074,0.104,0.175).lerp(Color(0.66,0.79,0.88),day)
	horizon = horizon.lerp(Color(0.56,0.30,0.38).lerp(Color(0.66,0.44,0.29),gold),warm*0.85)
	# W25 S4b: TLD overcast / snowing is a NEUTRAL grey (refs tld_14/15/16: sky s .00, snow s .08); the old blue-grey
	# overcast plus the cyan day fill painted a snowstorm pastel blue (snow h209 s.21 v.77)
	var grey := Color(0.070,0.085,0.125).lerp(Color(0.555,0.55,0.535),day)   # a hair warm: the grade's cool shade pushes greys blue
	zenith = zenith.lerp(grey.darkened(0.22),minf(1.0,o*1.05))   # (x0.87 left a blue tint in a full overcast)
	horizon = horizon.lerp(grey.lightened(0.08),minf(1.0,o*1.05))
	var lit := Color(0.10,0.135,0.22).lerp(Color(0.94,0.96,0.97),day)
	lit = lit.lerp(Color(1.0,0.69,0.44),warm*0.8)
	var shade := Color(0.037,0.052,0.10).lerp(Color(0.36,0.46,0.60),day)
	shade = shade.lerp(Color(0.32,0.25,0.39).lerp(Color(0.46,0.32,0.28),gold),warm*0.70)
	lit = lit.lerp(grey.lightened(0.12),o*0.60)
	shade = shade.lerp(grey.darkened(0.17),o*0.70)
	# W25 S4b: the dome dims with the gloom too (a bright sky over a dim storm read as fog-lit pastel)
	var sk := 1.0 - 0.55 * gloom * day
	zenith = Color(zenith.r * sk, zenith.g * sk, zenith.b * sk); horizon = Color(horizon.r * sk, horizon.g * sk, horizon.b * sk)
	lit = Color(lit.r * sk, lit.g * sk, lit.b * sk); shade = Color(shade.r * sk, shade.g * sk, shade.b * sk)
	material.set_shader_parameter("zenith_color",zenith)
	material.set_shader_parameter("horizon_color",horizon)
	material.set_shader_parameter("sunset_color",Color(1.0,0.55,0.25))
	material.set_shader_parameter("cloud_light",lit)
	material.set_shader_parameter("cloud_shadow",shade)
	material.set_shader_parameter("sun_color",sun.light_color)
	material.set_shader_parameter("sun_direction",sun.global_basis.z.normalized())
	material.set_shader_parameter("moon_direction",moon.global_basis.z.normalized())
	material.set_shader_parameter("daylight",day)
	material.set_shader_parameter("twilight",warm)
	material.set_shader_parameter("moon_strength",(1.0-day)*(1.0-o))
	material.set_shader_parameter("coverage",c)
	material.set_shader_parameter("overcast",o)
	# day shadow fill: TLD's shadowed snow on a clear day is a light cyan-blue (~h198 s0.31 v0.79 in the ref), ours
	# read cobalt (h216 s0.56 v0.70). Cyan-er, less saturated fill; night stays deep blue.
	env.ambient_light_color = Color(0.19,0.23,0.32).lerp(Color(0.60,0.75,0.80),day)   # S4d night fill: grey-blue, not cobalt
	env.ambient_light_color = env.ambient_light_color.lerp(Color(0.50,0.47,0.55),warm*0.45)   # S4d: lavender-grey dusk fill (tld_20 snow h240 s.08)
	env.ambient_light_color = env.ambient_light_color.lerp(grey,o*0.85)   # S4b: .60 kept a cyan cast under full cloud
	env.ambient_light_energy = (lerpf(0.17,0.72,day)+o*day*0.20) * (1.0 - 0.35*warm)   # S4d: dusk snow is dim (tld_20 v .30)   # S4d: night .34 -> .17 (tld_24 moonlit snow v .07 in forest; ours .36)   # W25: night 0.23 -> 0.34: walls away from the moon were black slabs
	# W16: under cloud the fill takes its direction from the sky (zenith-bright, dim ground): see winter_sky
	env.ambient_light_sky_contribution = 0.12 + 0.58*o*day
	# W25 S4b: under thick cloud and falling snow the day goes dim and flat (refs: storm snow v .35-.40, sky v .45-.6);
	# ours stayed bright (snow v .77-.81 snowing). Gloom from cover, more from precipitation.
	env.ambient_light_energy *= 1.0 - gloom * day
	sky_gloom = gloom * day
	env.ambient_light_energy *= _dev_ambk
	env.fog_light_color = horizon.lerp(shade,0.12)
	# a storm is a grey-white wall, not a white page: darker fog so the driven snow reads against it
	var storm := 1.0-smoothstep(60.0,500.0,weather.visibility if weather != null else 6000.0)
	env.fog_light_color = env.fog_light_color.lerp(grey.darkened(0.12),storm*0.7)
	var vis := weather.visibility if weather != null else 6000.0
	# aerial haze, or the storm: exponential fog reaching ~95 % at the weather's visibility (3 / vis)
	env.fog_density = maxf((0.00022 + warm*0.00012)*(1.0+o*2.2), 3.0/maxf(vis,1.0))   # P4: thinner clear-day haze (layered ridges)
	if view_cap_m < INF: env.fog_density = maxf(env.fog_density, REACH_FOG / view_cap_m)   # W25 S16: a shorter view, closed by haze
	# in falling snow the sky is hidden by the same fog (fog_sky_affect 0 kept a blue sky above a blizzard)
	env.fog_sky_affect = 1.0-smoothstep(60.0,900.0,vis)
	env.fog_light_energy = 0.8
	# W25 S4c: a TLD blizzard is a BRIGHT whiteout (tld_19 / tld_23: fog v .67-.73) with the near world dark against
	# it; ours was a dim grey wall (v .47: the storm darkening + the S4b gloom) that flattened everything to one tone.
	# Blizzard only (vis < ~90 m): ordinary snowfall keeps the dim grey day (tld_15 / tld_16).
	var bl := 1.0 - smoothstep(25.0, 260.0, vis)   # snowfall (130 m) ~ .4: its sky read .35, darker than tld_15 (.45)
	env.fog_light_color = env.fog_light_color.lerp(grey.lightened(0.10), bl)
	env.fog_light_energy = lerpf(0.8, 1.02, bl * day)   # S6: 1.18 put the open whiteout at v .80 (TLD .67-.73) and the white flakes vanished into it
	# W25 S17: an aurora night lights the air itself - the haze / storm fog takes the arc's green (it is what you see
	# in snowfall: the folds above are veiled, the snow-laden air glows). Sky and fog stay one colour.
	var av := aurora * (1.0 - day)
	if av > 0.0:
		env.fog_light_color = env.fog_light_color.lerp(Color(0.20, 0.46, 0.38), 0.22 * av * (0.5 + 0.5 * (1.0 - aurora_veil())))
	var haze := env.fog_light_color.srgb_to_linear()*env.fog_light_energy
	material.set_shader_parameter("haze_color",Vector3(haze.r,haze.g,haze.b))
	material.set_shader_parameter("whiteout", 1.0 - smoothstep(90.0, STORM_VIS, vis))
	if aurora > 0.0:
		# W25 S17: the aurora's light reaches the ground through cloud and snow too, veiled (aurora_veil: clear 1 ..
		# blizzard .3) - was cut to 0 by any overcast. TLD aurora nights are bright enough to work by and wash the
		# snow mint-teal: a stronger, greener fill and a green cast on the moonlight.
		var a := aurora*(1.0-day)*aurora_veil()
		env.ambient_light_color = env.ambient_light_color.lerp(Color(0.30,0.68,0.56),0.40*a)
		env.ambient_light_energy += 0.09*a
		moon.light_color = MOON_COLOR.lerp(Color(0.46,0.86,0.66),0.45*a)
		moon.light_energy += 0.035*a
		moon.visible = moon.light_energy > 0.002
	else:
		moon.light_color = MOON_COLOR
	material.set_shader_parameter("aurora",aurora)
	_base_fog = env.fog_density
	_base_ambient = env.ambient_light_energy
	_base_ambient_color = env.ambient_light_color

## W25 S16 (Troy: draw only as far as the fog lets you see). The distance at which the fog has swallowed everything
## (99.5 %): exponential fog -ln(0.005) / density; depth fog (storm / room) its end when it closes fully. INF when the
## fog never closes (clear air reaches past the far ridges; the outpost hall thins the storm fog). GameWorld puts the
## camera's far plane here - in snow and storms (~2/3 of the weather) nothing past it is drawn, culled, or shadowed.
const REACH_FOG := 5.3   # -ln(1 - 0.995)
static var view_cap_m := INF   # Settings "View distance": the haze closes by this (INF = the weather alone decides)
func view_reach() -> float:
	if not env.fog_enabled: return INF
	if env.fog_mode == Environment.FOG_MODE_DEPTH:
		return env.fog_depth_end if env.fog_density >= 0.999 else INF
	return REACH_FOG / maxf(env.fog_density, 1e-7)

var hall_fog_mult := 1.0
const STORM_VIS := 600.0   # W25 S4c: depth-mode (hard far wall) fog below this visibility
var world_room_haze: FogVolume = null   # set by GameWorld (W20f)
var room_clear_m := 0.0                 # W20f: the room's half-diagonal (GameWorld), 0 outdoors
func apply_shelter(indoor: float) -> void:
	# Fog remains a world-distance effect through windows. Never clear a storm
	# outside merely because the camera crossed a doorway.
	var k := clampf(indoor,0.0,1.0)
	# W18: except in a big hall (the outpost HQ, 28 m), where storm depth fog filled the room like smoke; there the
	# world sets hall_fog_mult < 1. A 4 m cabin keeps the outdoor storm through its windows, as before.
	# W20f: exponential fog starts at the eye, so a blizzard (18 m visibility, density .17) filled a 4 m cabin with
	# 40 % haze - TLD rooms are clear and the whiteout sits outside the glass. Under a roof the fog switches to depth
	# mode: nothing for the first room_clear_m (the room), then the same storm visibility beyond. Only when the storm
	# is thick enough to show in a room (visibility < 400 m); in light weather the exponential fog stays (no change).
	# (Godot resets fog_density when fog_mode changes: set the mode first, and only when it changes.)
	var vis := 3.0 / maxf(_base_fog, 1e-6)
	var room := k > 0.5 and vis < 400.0 and room_clear_m > 0.0
	# W25 S4c: falling-snow fog has a hard far wall. Exponential fog washes the near world first and never quite
	# closes (Troy: tree outlines still showing deep in a blizzard); TLD's whiteout keeps things within a few metres
	# crisp and dark, then shuts completely (tld_19: tower 3 m clear, trees 15 m ~half, pole 30 m faint, nothing at
	# 45 m+). Below STORM_VIS the fog runs in depth mode, amount = (d / (f vis)) ^ c: at STORM_VIS f / c match the
	# exponential (best fit over 0.05-1.2 vis, max error .064: no pop as the weather blends), easing to the storm shape by 60 m.
	var storm := vis < STORM_VIS
	var mode := Environment.FOG_MODE_DEPTH if (storm or room) else Environment.FOG_MODE_EXPONENTIAL
	if env.fog_mode != mode: env.fog_mode = mode
	if storm or room:
		var t := smoothstep(log(STORM_VIS), log(60.0), log(maxf(vis, 1.0)))
		var f := lerpf(0.915, 2.6, t)
		env.fog_depth_begin = room_clear_m if room else 0.0
		env.fog_depth_end = env.fog_depth_begin + vis * (f if storm else 1.0)
		env.fog_depth_curve = lerpf(0.5475, 0.62, t) if storm else 0.45
		env.fog_density = lerpf(1.0, hall_fog_mult, k) if not room else 1.0
	else:
		env.fog_density = _base_fog * lerpf(1.0, hall_fog_mult, k)
	# W9: Godot has no sky occlusion: the whole outdoor sky ambient (0.8) lit rooms evenly - the store read as a
	# flat stage. Indoors most of the sky term goes; window pools, fill and fire (shadowed, directional) carry it.
	env.ambient_light_energy = _base_ambient * lerpf(1.0,0.70,k)
	env.ambient_light_color = _base_ambient_color.lerp(Color(0.55,0.49,0.41),0.12*k)
	# W8e: indoors the light is mostly fill/bounce, which ignores SSAO (light_affect .05) - rooms read flat with no
	# contact shade under shelves, tables, beds. TLD interiors are heavy in the corners.
	# W19b: SSAO only under a roof. Outdoors its cost is a whole extra normal/roughness pass over the forest
	# (~5 ms of the trail's 31 at 1080p) for contact shade an A/B could not tell apart on snow; indoors it is what
	# makes corners, shelves and beds read (TLD rooms are heavy in the corners). The pipelines are already built
	# (the loading frames render with it on), so the switch at a doorway does not hitch.
	env.ssao_enabled = Settings.ssao_enabled() and (k > 0.02 or Settings.ssao_outdoors())
	env.ssao_light_affect = lerpf(0.05, 0.35, k)
	env.ssao_intensity = lerpf(1.0, 1.7, k)
	# W19h: dust in the air under a roof - the window light turns into shafts (TLD's rooms), the fire a faint haze.
	# Volumetric fog only indoors: outdoors its froxel pass would cost for a haze the depth fog already gives.
	var haze := Settings.interior_haze() and k > 0.25
	env.volumetric_fog_enabled = haze
	if haze:
		var hd := 0.05   # A/B 0 / 0.03 / 0.12: 0.03 invisible, 0.12 fogged the rooms; +0.4-0.5 ms indoors (1080 Ti)
		for a0: String in OS.get_cmdline_user_args():
			if a0.begins_with("haze_d="): hd = float(a0.substr(7))
		env.volumetric_fog_density = 0.0   # W20f: the haze lives in the room's FogVolume (GameWorld._place_room_haze), never the world
		if world_room_haze != null: (world_room_haze.material as FogMaterial).density = hd * k
		env.volumetric_fog_albedo = Color(0.93, 0.90, 0.84)
		env.volumetric_fog_anisotropy = 0.6   # forward scatter: shafts read looking toward the window
		env.volumetric_fog_length = 22.0
		env.volumetric_fog_detail_spread = 2.0
		env.volumetric_fog_ambient_inject = 0.0
		env.volumetric_fog_sky_affect = 0.0
		env.volumetric_fog_emission_energy = 0.0
		env.volumetric_fog_temporal_reprojection_enabled = true

func to_dict() -> Dictionary:
	return {"cloud_offset":[cloud_offset.x,cloud_offset.y]}

func from_dict(data: Dictionary) -> void:
	var phase: Array = data.get("cloud_offset",[0.0,0.0])
	if phase.size() == 2:
		set_cloud_offset(Vector2(float(phase[0]),float(phase[1])))

## W25 S17: how much of the aurora's light gets through the weather (it is far above it): clear 1, cloudy ~.64,
## light snow ~.53, snowfall ~.42, blizzard ~.30.
func aurora_veil() -> float:
	var o := weather.overcast if weather != null else 0.0
	var p := weather.precip if weather != null else 0.0
	return (1.0 - 0.45 * o) * (1.0 - 0.45 * p)

var sky_gloom := 0.0   # W25 S4b: 0..~0.7 day dimming from cloud + snowfall (the sky dims with it)

func snow_tint() -> Color:
	var day := smoothstep(-7.0,9.0,sin(PI*(_hour-6.0)/12.0)*42.0)
	var o := weather.overcast if weather != null else 0.0
	var tint := Color(0.18,0.26,0.40).lerp(Color(0.92,0.95,1.0).lerp(Color(0.68,0.75,0.83),o),day)
	return tint.lerp(Color(0.20,0.46,0.36),0.24*aurora*(1.0-day)*aurora_veil())
