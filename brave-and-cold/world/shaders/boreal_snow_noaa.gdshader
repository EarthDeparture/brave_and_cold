shader_type spatial;
render_mode cull_disabled;
#define BOREAL_NO_A2C
// PF1: snow clumps on the boughs (eroded outline, near-only fake bump).
#include "res://world/shaders/boreal_snow_body.gdshaderinc"
