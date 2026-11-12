shader_type spatial;
render_mode ambient_light_disabled;
// W18 O7: inside face of the corrugated shells (hangar). The outer trim response (albedo stripes + strong normal +
// 0.35 specular) inside a dark hall read as high-contrast moire bands and glossy streaks across the vault.
// Here the stripes are pulled toward their local mean, the normal is soft and the sheet matte; a grime gradient
// darkens the lower sheets (condensation / dust), as an unheated hangar's walls do.
// The sun never reaches an inside face: the outer shell is only 6 cm away, inside the shadow bias, so the sun leaked
// through as bright X-shaped swaths over the vault. Local lights (window / door spots, fills, fire) light it;
// Ambient: its own (amb, set from OutpostHQ.update_light like the interior probe). A box probe cannot fit a vault:
// the crown and eaves stuck out of it and took the bright sky ambient - converging bright strips, an X down the hall.
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic;
uniform float stripe_keep = 0.38;
uniform float tone = 0.72;
uniform vec3 amb = vec3(0.11, 0.12, 0.13);
uniform vec3 trans = vec3(0.0);   // W19c tent canvas: daylight diffusing through the fabric (warm glow, no sun shadows)
varying float wy;
void vertex() { wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - MODEL_MATRIX[3].y; }
void fragment() {
	vec3 a = texture(alb, UV, 1.2).rgb;   // biased a mip: the 16 cm pitch aliased into rings on the far vault
	vec3 m = textureLod(alb, UV, 4.0).rgb;
	float grime = mix(0.72, 1.0, smoothstep(0.3, 4.5, wy));
	ALBEDO = mix(m, a, stripe_keep) * tone * grime;
	NORMAL_MAP = texture(nrm, UV, 1.2).rgb;
	NORMAL_MAP_DEPTH = 0.22;
	EMISSION = ALBEDO * amb + ALBEDO * trans;
	ROUGHNESS = 0.96;
	SPECULAR = 0.18;
}
void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
