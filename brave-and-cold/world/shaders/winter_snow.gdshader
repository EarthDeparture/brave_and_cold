shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
// W25 S4c: flakes skip the scene fog - in a whiteout the depth fog swallowed every flake past ~8 m, and TLD's
// storm is a screen full of driven snow in front of the white (tld_19). The emitter box (13-24 m) bounds them.
uniform vec3 flake_tint = vec3(0.8,0.86,0.93);
// WX1: wind-driven snow smears into streaks along the wind (a blizzard read as a still white fog with no snow in it)
uniform vec3 wind_vel = vec3(0.0);   // world m/s
uniform float streak = 0.0;          // 0 = round flakes .. 1 = full storm streaks
// The player's torch / weapon light (GameWorld._update_beams): flakes inside the cone catch it. This is how a beam
// reads in falling snow - a sparkling cone of lit flakes - far more than any haze shaft.
global uniform vec4 player_lamp_pos;   // xyz, w = strength (0 off)
global uniform vec4 player_lamp_dir;   // xyz unit, w = cos(half angle)
global uniform float player_lamp_range;
uniform int shelter_count = 0;
uniform vec4 shelter_frames[16]; // centre x,z, cosine and sine of yaw
uniform vec4 shelter_bounds[16]; // local half width/depth, floor and roof heights
varying vec3 flake_position;
varying float lamp_lit;
void vertex() {
	flake_position = MODEL_MATRIX[3].xyz;
	lamp_lit = 0.0;
	if (player_lamp_pos.w > 0.0 && player_lamp_range > 0.0) {
		vec3 L = flake_position - player_lamp_pos.xyz;
		float d = max(length(L), 0.05);
		float c = dot(L / d, player_lamp_dir.xyz);
		float cone = smoothstep(player_lamp_dir.w - 0.02, mix(player_lamp_dir.w, 1.0, 0.55), c);
		float fall = pow(clamp(1.0 - d / player_lamp_range, 0.0, 1.0), 2.0) / (1.0 + 0.05 * d * d);
		lamp_lit = player_lamp_pos.w * cone * fall;
	}
	// a lit flake glints a little bigger, and falling fast through the beam it smears into a short streak
	// (exposure blur) instead of reading as a round bokeh disc
	float lk = clamp(lamp_lit * 2.5, 0.0, 1.0);
	mat4 facing = mat4(
		INV_VIEW_MATRIX[0]*length(MODEL_MATRIX[0].xyz)*(1.0 + 0.25 * lk),
		INV_VIEW_MATRIX[1]*length(MODEL_MATRIX[1].xyz)*(1.0 + 1.3 * lk),
		INV_VIEW_MATRIX[2]*length(MODEL_MATRIX[2].xyz),
		MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	if (streak > 0.001) {
		// view-space billboard stretched along the wind as it crosses the screen (exposure blur)
		vec3 cv = (VIEW_MATRIX * vec4(flake_position, 1.0)).xyz;
		vec3 wv = (VIEW_MATRIX * vec4(wind_vel, 0.0)).xyz;
		vec2 w2 = wv.xy / max(-cv.z, 0.5);   // screen-space angular speed
		float wl = length(w2);
		vec2 ax = wl > 0.0001 ? w2 / wl : vec2(1.0, 0.0);
		vec2 pp = vec2(-ax.y, ax.x);
		float s = length(MODEL_MATRIX[0].xyz);
		float len = 1.0 + streak * min(wl * 2.2, 5.0);   // S4b: 9x read as flying white leaves at 2-5 m
		// S4c: storm flakes are thin bright streaks (tld_19 / tld_23), not fat ovals: narrower and smaller as it blows
		s *= 1.0 - 0.15 * streak;
		// distant storm flakes stay a readable speck / streak (a 3 cm flake is sub-pixel past ~8 m; TLD's storm grain)
		s *= 1.0 + streak * clamp((-cv.z - 3.0) / 5.0, 0.0, 1.8);
		vec2 off = ax * VERTEX.x * s * len + pp * VERTEX.y * s * (1.0 - 0.20 * streak);
		POSITION = PROJECTION_MATRIX * vec4(cv + vec3(off, 0.0), 1.0);
	}
}
void fragment() {
	for (int i=0;i<16;i++) {
		if (i>=shelter_count) { break; }
		vec4 frame = shelter_frames[i];
		vec4 bounds = shelter_bounds[i];
		vec2 relative = flake_position.xz-frame.xy;
		vec2 local = vec2(frame.z*relative.x-frame.w*relative.y,frame.w*relative.x+frame.z*relative.y);
		if (abs(local.x)<bounds.x && abs(local.y)<bounds.y && flake_position.y>bounds.z && flake_position.y<bounds.w) {
			discard;
		}
	}
	float disc = 1.0-smoothstep(0.16,0.50,length(UV-vec2(0.5)));
	float near_fade = smoothstep(1.0,2.8,length(flake_position-CAMERA_POSITION_WORLD));   // S4b: no bokeh blobs right at the lens
	float lit = lamp_lit;
	// flakes a metre or two away in the beam are the brightest thing in it: let them come close when lit
	float cam_d = length(flake_position-CAMERA_POSITION_WORLD);
	float fade_k = mix(near_fade, smoothstep(0.35, 1.3, cam_d), clamp(lit * 3.0, 0.0, 1.0));
	// S4c: driven storm snow reads brighter than the whiteout behind it (tld_19 / tld_23), or it vanishes into the fog
	ALBEDO = flake_tint * (1.0 + 0.45 * streak) + vec3(1.0, 0.95, 0.85) * lit * 4.5;
	ALPHA = clamp(disc * fade_k * (0.70 - 0.15 * min(lit * 2.0, 1.0)) * (1.0 + 0.35 * streak), 0.0, 1.0);   // lit near flakes are soft, out of focus
}
