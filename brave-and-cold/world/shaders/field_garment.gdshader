shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D field_textile : source_color, filter_linear_mipmap, repeat_enable;
void fragment() {
 ALBEDO = mix(COLOR.rgb, texture(field_textile, UV).rgb, step(0.5, UV2.x));
 ROUGHNESS = 0.9;
}
