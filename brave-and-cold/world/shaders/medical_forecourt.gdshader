shader_type spatial;
render_mode cull_disabled;
uniform sampler2D powder_albedo:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D powder_normal:filter_linear_mipmap_anisotropic,repeat_enable;
varying vec2 ground;
void vertex(){ground=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;}
void fragment(){
 ALBEDO=texture(powder_albedo,ground*.12).rgb*vec3(.76,.81,.88);
 ALPHA=1.0-smoothstep(6.6,8.0,length(UV));
 NORMAL_MAP=texture(powder_normal,ground*.12).rgb;
 NORMAL_MAP_DEPTH=.35;ROUGHNESS=.94;SPECULAR=.14;
 if(!FRONT_FACING)NORMAL=-NORMAL;
}
