// PF1: body of boreal_crown / boreal_crown_noaa (A2C with MSAA, plain alpha scissor without)
#include "res://world/shaders/boreal_common.gdshaderinc"
void fragment(){
    ALPHA=1.0;
#include "res://world/shaders/boreal_crown_frag.gdshaderinc"
#include "res://world/shaders/boreal_tail.gdshaderinc"
}
