shader_type spatial;
// W25: the understory's vertex-colour material (boulders, deadfall, stumps, brush, outcrops). TLD rock is a deep navy
// (refs 04 / 06 measured: sRGB ~(18, 27, 45), hue 217-222, sat .6, value .17 on shaded faces); ours was neutral
// grey-brown. Neutral-grey rock colours are mapped onto a navy ramp by their value; warm wood (r > b) and the white
// snow caps are left alone. Outcrops (normal_snow = 1) get their cap per pixel from the world normal + noise instead
// of the vertex colours (a 1280-tri rock painted per vertex gave a saw-toothed cap edge).
render_mode cull_back;
uniform vec3 rock_dark : source_color = vec3(0.30, 0.34, 0.41);
uniform vec3 rock_light : source_color = vec3(0.45, 0.50, 0.57);
uniform float rock_k = 0.0;   // 1 on the rock materials only (deadfall / stumps / brush keep their vertex colours)
uniform float normal_snow = 0.0;
uniform vec3 snow_lit : source_color = vec3(0.80, 0.84, 0.90);
uniform vec3 snow_shade : source_color = vec3(0.64, 0.70, 0.80);
// S3c: TLD rock is painted broken facets with dark cracks, not blotches - triplanar fracture texture + normal
uniform sampler2D rock_alb : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D rock_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float rock_tex_scale = 0.38;   // tiles per metre (one tile ~2.6 m)
uniform float rock_nrm_k = 0.85;
varying vec3 vc;
varying vec3 wpos;
varying vec3 wnrm;
float h3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vnoise(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void vertex() {
	vc = COLOR.rgb;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 c = vc;                                     // linear (vertex_color_is_srgb was false)
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	float snow = smoothstep(0.30, 0.55, l);
	float grey = 1.0 - smoothstep(0.012, 0.045, c.r - c.b);
	vec3 ramp = mix(rock_dark, rock_light, smoothstep(0.03, 0.30, l));
	// S3b: per-pixel weathering on the rock (flat 1k-tri faces read as plastic): horizontal strata + blotches
	float rk = grey * (1.0 - snow) * rock_k;
	vec3 wn = normalize(wnrm);
	vec3 bw = pow(abs(wn), vec3(4.0)); bw /= (bw.x + bw.y + bw.z);
	if (rock_k > 0.0) {
		vec3 p = wpos * rock_tex_scale;
		float t1 = texture(rock_alb, p.zy).r * bw.x + texture(rock_alb, p.xz).r * bw.y + texture(rock_alb, p.xy).r * bw.z;
		vec3 q = wpos * rock_tex_scale * 0.31 + vec3(0.37, 0.11, 0.73);   // a macro octave breaks the tiling
		float t2 = texture(rock_alb, q.zy).r * bw.x + texture(rock_alb, q.xz).r * bw.y + texture(rock_alb, q.xy).r * bw.z;
		ramp *= 0.64 + 0.72 * t1 + 0.40 * (t2 - 0.5);   // mean ~1.0: the texture adds detail, not darkness
		// S4: refs tld_12/14/17/18/23 put TLD rock at s .12-.43 (ref04's sunny navy was the outlier); faint rust
		// / lichen-brown stains where the macro octave is low (tld_18 cliffs)
		ramp = mix(ramp, ramp * vec3(1.22, 0.98, 0.82), (1.0 - smoothstep(0.30, 0.46, t2)) * 0.55);
		vec2 nx = texture(rock_nrm, p.zy).xy * 2.0 - 1.0;
		vec2 ny = texture(rock_nrm, p.xz).xy * 2.0 - 1.0;
		vec2 nz2 = texture(rock_nrm, p.xy).xy * 2.0 - 1.0;
		vec3 dn = vec3(0.0, nx.y, nx.x) * bw.x + vec3(ny.x, 0.0, ny.y) * bw.y + vec3(nz2.x, nz2.y, 0.0) * bw.z;
		vec3 wn2 = normalize(wn + dn * rock_nrm_k * rk);
		NORMAL = normalize((VIEW_MATRIX * vec4(wn2, 0.0)).xyz);
	}
	vec3 col = mix(c, ramp, rk);
	if (normal_snow > 0.0) {
		vec3 n = wn;
		float nz = vnoise(wpos * 1.3) * 0.6 + vnoise(wpos * 4.1) * 0.4;
		float cap = smoothstep(0.46, 0.56, n.y + (nz - 0.5) * 0.30);
		vec3 sn = mix(snow_shade, snow_lit, clamp(n.y, 0.0, 1.0));
		col = mix(col, sn, cap * normal_snow);
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.2;
}
