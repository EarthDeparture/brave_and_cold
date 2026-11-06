shader_type spatial;
render_mode cull_disabled;
// P1: forged hatchet head, procedural in the head's object space (gen_vm_axe.py Blender +Y bit / +Z up -> glTF -Z / +Y).
// Dark hammer-scaled body, a bright ground bevel along the curved bit, rust bloom at the poll and eye.
// It replaced a uniform glossy steel that mirrored the sky and read as a blue block in every frame.
uniform vec3 body_col = vec3(0.115, 0.11, 0.105);
uniform vec3 bevel_col = vec3(0.60, 0.60, 0.585);
uniform vec3 rust_col = vec3(0.30, 0.17, 0.09);
uniform float bevel_start = 0.066;   // object-space y where the ground bevel begins (bit tip ~0.108)
varying vec3 op;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { op = vec3(VERTEX.x, -VERTEX.z, VERTEX.y); }   // back to the generator's axes: y = toward the bit, z = up the handle
void fragment() {
	vec2 sp = op.yz;
	float scale = vnoise(sp * 140.0) * 0.6 + vnoise(sp * 420.0) * 0.4;          // hammer scale
	float bevel = smoothstep(bevel_start, bevel_start + 0.012, op.y + (vnoise(sp * 90.0) - 0.5) * 0.006);
	float rust = smoothstep(0.55, 0.85, vnoise(sp * 55.0 + 3.1)) * (1.0 - bevel) * (0.35 + 0.65 * smoothstep(0.0, -0.05, op.y));
	vec3 c = body_col * (0.75 + 0.5 * scale);
	c = mix(c, rust_col * (0.7 + 0.6 * scale), rust * 0.7);
	// grinding streaks run along the edge
	float streak = vnoise(vec2(op.y * 900.0, op.z * 40.0));
	c = mix(c, bevel_col * (0.85 + 0.3 * streak), bevel);
	ALBEDO = c;
	METALLIC = mix(0.15, 0.9, bevel) * (1.0 - rust * 0.8);
	ROUGHNESS = mix(0.86 - 0.12 * scale, 0.32 + 0.12 * streak, bevel) + rust * 0.2;
}
