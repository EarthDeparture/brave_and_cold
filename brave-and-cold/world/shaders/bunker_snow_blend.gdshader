shader_type spatial;
render_mode depth_prepass_alpha, cull_back;
// Local terrain repair only. Fade the outer seam where original terrain is intact.
uniform sampler2D powder : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 world_position;
varying float edge_alpha;
void vertex() {
 world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
 edge_alpha=COLOR.a;
}
void fragment() {
 vec2 p=world_position.xz;
 float grain=texture(powder,p*.48).r;
 float hollow=sin(p.x*.24+p.y*.18)*sin(p.y*.31-p.x*.13)*.5+.5;
 float ripple=sin((p.x*.8+p.y*.6)*24.0+sin(p.y*2.0))*.5+.5;
 ALBEDO=vec3(.69,.74,.81)*(0.91+.10*grain-.055*hollow-.022*ripple);
 ROUGHNESS=.97;SPECULAR=.18;
 ALPHA=edge_alpha;
}
