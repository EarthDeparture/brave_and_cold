shader_type spatial;
// Direct UV sampling of the screen visible in the user's supplied photo.
uniform sampler2D reference_photo : source_color, filter_linear_mipmap, repeat_disable;
void fragment() {
 vec3 frame=texture(reference_photo,UV).rgb;
 float scan=.979+.021*sin(UV.y*668.0*3.14159265);
 ALBEDO=frame*.34;
 EMISSION=frame*scan*.78;
 ROUGHNESS=.28;SPECULAR=.40;
}
