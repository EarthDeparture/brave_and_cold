shader_type spatial;
render_mode cull_disabled;
// PF1: trunks and branches - opaque (no alpha test, no A2C): early-z, cheap shadow pass.
#define BOREAL_OPAQUE
#define BOREAL_NORMAL_MAP
#include "res://world/shaders/boreal_common.gdshaderinc"
void fragment(){
    NORMAL_MAP=vec3(.5,.5,1.0);
    if(surface_kind<=.05){
#include "res://world/shaders/boreal_grain_frag.gdshaderinc"
    }else{
#include "res://world/shaders/boreal_bark_frag.gdshaderinc"
    }
#include "res://world/shaders/boreal_tail.gdshaderinc"
}
