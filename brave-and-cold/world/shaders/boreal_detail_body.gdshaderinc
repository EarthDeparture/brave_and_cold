// PF1: body of boreal_detail / boreal_detail_noaa (A2C with MSAA, plain alpha scissor without)
#include "res://world/shaders/boreal_common.gdshaderinc"
void fragment(){
    ALPHA=1.0;
    NORMAL_MAP=vec3(.5,.5,1.0);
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
#include "res://world/shaders/boreal_tail.gdshaderinc"
}
