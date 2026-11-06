shader_type spatial;
render_mode cull_disabled;
// P4 far ranges: vertex-coloured lit relief with their own, lighter aerial haze (scene fog x HAZE_SCALE).
uniform vec3 haze_color = vec3(0.7, 0.78, 0.86);
uniform float haze_density = 0.0001;
uniform float haze_floor = 0.0;
uniform float night = 0.0;   // far moonlit snow read brighter than the night sky: dim it and sink it into the haze
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	// P5b: albedo detail - broad tone breakup, and a stand-scale speckle on the forested (dark) slopes, so a ridge
	// seen from the valley floor is not a smooth pale wall
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float lum = dot(COLOR.rgb, vec3(0.3, 0.59, 0.11));
	float broad = 0.80 + 0.40 * vn(wp.xz * 0.004) * vn(wp.xz * 0.011 + 3.7);
	float forest = 1.0 - smoothstep(0.30, 0.60, lum);
	float speck = mix(1.0, 0.60 + 0.80 * vn(wp.xz * 0.09), forest);
	float strata = mix(1.0, 0.75 + 0.5 * vn(vec2(wp.y * 0.08, wp.x * 0.002 + wp.z * 0.002)), smoothstep(0.45, 0.30, lum) * (1.0 - forest));
	ALBEDO = COLOR.rgb * broad * speck * strata;
	ALBEDO *= mix(1.0, 0.42, night);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	float d = length(VERTEX);
	float k = max(max(1.0 - exp(-d * haze_density), haze_floor), 0.45 * night);
	FOG = vec4(haze_color, k);
}
