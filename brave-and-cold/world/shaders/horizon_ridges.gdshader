shader_type spatial;
render_mode cull_disabled;
// P4 far ranges: vertex-coloured lit relief with their own, lighter aerial haze (scene fog x HAZE_SCALE).
uniform vec3 haze_color = vec3(0.7, 0.78, 0.86);
uniform float haze_density = 0.0001;
uniform float haze_floor = 0.0;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	float d = length(VERTEX);
	float k = max(1.0 - exp(-d * haze_density), haze_floor);
	FOG = vec4(haze_color, k);
}
