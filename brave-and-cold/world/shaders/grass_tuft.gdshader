shader_type spatial;
// W25 S2a: dead grass through the snow (GrassTufts). Straw base -> pale bleached tip, frosted tips, a few
// broken darker stalks; flat soft lighting (normals bent up in the mesh); a slow stiff sway; shrinks into the snow
// at the streaming edge instead of popping (no transparency).
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform vec3 base_col : source_color = vec3(0.50, 0.44, 0.32);   // bleached straw (TLD: pale, low chroma)
uniform vec3 tip_col : source_color = vec3(0.86, 0.83, 0.70);
uniform vec3 frost_col : source_color = vec3(0.86, 0.89, 0.92);
uniform float frost = 0.45;
uniform float sway = 0.035;
uniform float fade_end = 50.0;
uniform float fade_len = 12.0;
uniform vec2 wind_dir = vec2(0.8, 0.6);
varying float v_h;
varying float v_tint;
varying float v_broken;

void vertex() {
	v_h = COLOR.r; v_tint = COLOR.g; v_broken = COLOR.b;
	vec3 org = MODEL_MATRIX[3].xyz;
	float d = length(org - INV_VIEW_MATRIX[3].xyz);
	float k = 1.0 - smoothstep(fade_end - fade_len, fade_end, d);
	VERTEX.y = mix(-0.06, VERTEX.y, k);
	VERTEX.xz *= mix(0.4, 1.0, k);
	float ph = dot(org.xz, vec2(0.37, 0.21));
	float w = sin(TIME * 1.3 + ph) * 0.6 + sin(TIME * 2.9 + ph * 1.7) * 0.4;
	VERTEX.xz += wind_dir * w * sway * v_h * v_h;
}

void fragment() {
	vec3 c = mix(base_col, tip_col, smoothstep(0.05, 0.9, v_h));
	c *= mix(0.82, 1.12, v_tint);                          // stalk to stalk variety
	c = mix(c, c * vec3(0.62, 0.58, 0.52), v_broken * smoothstep(0.4, 1.0, v_h));   // broken / weathered stalks
	c = mix(c, frost_col, frost * smoothstep(0.55, 1.0, v_h) * (0.5 + 0.5 * v_tint));
	c = mix(c * 0.72, c, smoothstep(0.0, 0.25, v_h));    // the snow line: a darker wet base
	ALBEDO = c;
	ROUGHNESS = 1.0;
	BACKLIGHT = vec3(0.35, 0.32, 0.25);
}
