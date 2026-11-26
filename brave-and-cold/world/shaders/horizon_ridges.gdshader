shader_type spatial;
render_mode cull_disabled;
// P4 far ranges: vertex-coloured lit relief with their own, lighter aerial haze (scene fog x HAZE_SCALE).
uniform vec3 haze_color = vec3(0.7, 0.78, 0.86);
uniform float haze_density = 0.0001;
uniform float haze_floor = 0.0;
uniform float night = 0.0;
uniform float haze_cap = 0.42;   // W25 S6b: clear-air haze ceiling; raised at dusk so the ranges take the warm sky (tld_20)   // far moonlit snow read brighter than the night sky: dim it and sink it into the haze
const float FRINGE_FOOT = 6.0 / 28.0;   // FRINGE_DOWN / (DOWN + UP)
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	// P5b: albedo detail - broad tone breakup, and a stand-scale speckle on the forested (dark) slopes, so a ridge
	// seen from the valley floor is not a smooth pale wall
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (COLOR.a < 0.5) {
		// W6 crest fringe: spruce tips every ~4.5 m, random heights, whorl notches; the foot always solid
		float cell = floor(UV.x / 6.0);
		float fx = fract(UV.x / 6.0) - 0.5;
		float ht = 0.42 + 0.26 * h21(vec2(cell, 3.1)) + 0.32 * vn(vec2(UV.x / 38.0, 2.0));   // single tips + stand-scale groups (a far crest reads as bumps)
		float v = clamp((UV.y - FRINGE_FOOT) / max(ht - FRINGE_FOOT, 0.01), 0.0, 1.0);
		float notch = 0.12 * step(0.5, fract(v * 5.0));
		float half_w = 0.66 * (1.0 - v) * (1.0 - notch) + 0.04;   // neighbours overlap: a closed canopy, not posts
		float jit = (h21(vec2(cell, 1.7)) - 0.5) * 0.3;
		// none over the glades: there the strip read as dark dashes drawn across the snow
		float gl = smoothstep(0.55, 0.72, vn(wp.xz * 0.0065 + 4.2) * 0.75 + vn(wp.xz * 0.02 + 8.8) * 0.25);
		if (gl > 0.3 || (UV.y > FRINGE_FOOT && (abs(fx - jit) > half_w || v >= 1.0))) discard;
		vec3 spruce = vec3(0.026, 0.032, 0.034) * (0.8 + 0.4 * h21(vec2(cell, 9.0)));   // = the stand face mean: no dark dashes where a strip crosses it
		spruce = mix(spruce, vec3(0.20, 0.21, 0.24), 0.18 * step(0.6, h21(vec2(cell, 5.0))) * step(0.5, fract(v * 5.0 + 0.25)));   // snow on boughs
		ALBEDO = spruce * mix(1.0, 0.42, night);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		float d0 = length(VERTEX);
		FOG = vec4(haze_color, max(max(1.0 - exp(-d0 * haze_density), haze_floor), 0.45 * night));
	} else {
	float lum = dot(COLOR.rgb, vec3(0.3, 0.59, 0.11));
	float broad = 0.80 + 0.40 * vn(wp.xz * 0.004) * vn(wp.xz * 0.011 + 3.7);
	float forest = (1.0 - smoothstep(0.30, 0.60, lum)) * step(0.9, COLOR.a);   // W25 S5: alpha .75 = backdrop peaks (dark rock / blue snow, never a forest stand)
	float speck = mix(1.0, 0.60 + 0.80 * vn(wp.xz * 0.09), forest);
	float strata = mix(1.0, 0.75 + 0.5 * vn(vec2(wp.y * 0.08, wp.x * 0.002 + wp.z * 0.002)), smoothstep(0.45, 0.30, lum) * (1.0 - forest) * step(0.9, COLOR.a));   // (no strata on the peaks: banded them)
	ALBEDO = COLOR.rgb * broad * mix(speck, 1.0, forest) * strata;
	// W6 stand texture: the near ring (600 m from the hamlet) read as a pale grey crumpled sheet - vertex colours
	// are linear, so FOREST 0.12 showed as mid grey, and the speckle was a crumple, not trees. TLD's forested
	// hills: dark spruce crowns packed with snow showing between, thinning in patches. Crown cells ~6 m, fading
	// to their average once a cell is under ~2 px (no shimmer from the lookout).
	{
		vec2 q = wp.xz * 0.17 + vec2(wp.y * 0.05, 0.0);
		float cr = vn(q) * 0.7 + vn(q * 2.3 + 5.1) * 0.3;
		float thin = vn(wp.xz * 0.012 + 1.3);                       // glades and thin patches (40-80 m)
		// W18 R1: seen from above (radar knoll, the air) a stand opens up - the snow floor shows between crowns, as
		// the tile's real forest does. At the grazing angles of the valley floor it stays a closed dark wall.
		float top = smoothstep(0.25, 0.85, clamp(dot(NORMAL, VIEW), 0.0, 1.0));
		float cover = mix(0.24, 0.50, thin) + 0.30 * top;
		float crown = smoothstep(cover - 0.06, cover + 0.06, cr);
		float px = length(fwidth(q));
		float avg = 1.0 - cover;                                       // mean crown coverage
		crown = mix(crown, avg, smoothstep(0.35, 0.9, px));
		vec3 spruce = vec3(0.010, 0.016, 0.015) * (0.75 + 0.5 * vn(wp.xz * 0.05 + 9.0));
		vec3 gap = mix(vec3(0.13, 0.14, 0.16), vec3(0.40, 0.42, 0.46), top * 0.7) * (0.8 + 0.2 * broad);   // snow in crown shade (lit floor from above)
		vec3 stand = mix(gap, spruce, crown);
		// open glades / old burns: the bright snow patches that make a TLD hillside read as forest, not paint
		float glade = smoothstep(0.55, 0.72, vn(wp.xz * 0.0065 + 4.2) * 0.75 + vn(wp.xz * 0.02 + 8.8) * 0.25);
		stand = mix(stand, vec3(0.42, 0.44, 0.48) * broad, glade * 0.85 * (1.0 - 0.55 * crown * smoothstep(0.66, 0.58, glade)));   // ragged, tree-dotted edges
		// a flat face has no canopy self-shadow: the albedo carries it (lit ~3x by sun + sky, it read as pale grey)
		ALBEDO = mix(ALBEDO, stand, forest);
	}
	ALBEDO *= mix(1.0, 0.42, night);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	float d = length(VERTEX);
	// W25 S5: clear-air haze capped (.42): the 10-14 km backdrop peaks washed to white paper; TLD's far ranges keep
	// their rock / snow value pattern under a blue veil (tld_11 / 12). Storms (haze_floor) and night still bury them.
	float k = max(max(min(1.0 - exp(-d * haze_density), haze_cap), haze_floor), 0.45 * night);
	FOG = vec4(haze_color, k);
	}
}
