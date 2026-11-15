shader_type spatial;
render_mode cull_disabled, unshaded;
// W19r impostor bake (tests/visual/bake_impostors.gd): the far-card tree exactly as boreal_detail shades its surface,
// written unlit. bake_mode 0 = albedo (sRGB like any colour), 1 = world normal (pre-linearised so the 8-bit sRGB
// output stores n * .5 + .5 as is).
#define BOREAL_NO_A2C
#include "res://world/shaders/boreal_common.gdshaderinc"
uniform int bake_mode = 0;
vec3 srgb_to_lin(vec3 c){ return mix(c / 12.92, pow((c + .055) / 1.055, vec3(2.4)), step(vec3(.04045), c)); }
void fragment(){
    ALPHA=1.0;
    if(surface_kind>=.3 && surface_kind<.8){
#include "res://world/shaders/boreal_crown_frag.gdshaderinc"
    }else if(surface_kind>=.8){
#include "res://world/shaders/boreal_snow_frag.gdshaderinc"
    }else if(surface_kind<=.05){
#include "res://world/shaders/boreal_grain_frag.gdshaderinc"
    }else if(surface_kind>.22 && surface_kind<.30){
#include "res://world/shaders/boreal_twig_frag.gdshaderinc"
    }else{
#include "res://world/shaders/boreal_bark_frag.gdshaderinc"
    }
    vec3 n=NORMAL; if(!FRONT_FACING){n=-n;}
    vec3 wn=normalize((INV_VIEW_MATRIX*vec4(n,0.0)).xyz);
    if(bake_mode==1){ ALBEDO=srgb_to_lin(wn*.5+.5); }
    ALPHA_SCISSOR_THRESHOLD=.35;
}
