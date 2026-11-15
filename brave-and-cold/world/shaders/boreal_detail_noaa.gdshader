shader_type spatial;
render_mode cull_disabled;
#define BOREAL_NO_A2C
// Uber forest material: every surface kind in one (falling trees, saplings, backdrop ridges use it as an override).
// The forest itself draws per-kind materials (PF1): boreal_bark / boreal_crown / boreal_snow.
#define BOREAL_NORMAL_MAP
#include "res://world/shaders/boreal_detail_body.gdshaderinc"
