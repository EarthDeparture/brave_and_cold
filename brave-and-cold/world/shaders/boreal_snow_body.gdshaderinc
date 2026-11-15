// PF1: body of boreal_snow / boreal_snow_noaa (A2C with MSAA, plain alpha scissor without)
#include "res://world/shaders/boreal_common.gdshaderinc"
void fragment(){
    ALPHA=1.0;
#include "res://world/shaders/boreal_snow_frag.gdshaderinc"
#include "res://world/shaders/boreal_tail.gdshaderinc"
}
