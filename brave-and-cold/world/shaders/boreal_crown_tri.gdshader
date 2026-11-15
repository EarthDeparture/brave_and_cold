shader_type spatial;
render_mode cull_disabled;
// PF1 look-dev only (perf_gpu crown_tri): crown cards with trilinear instead of anisotropic filtering, no A2C.
#define BOREAL_NO_A2C
#define BOREAL_CARD_TRILINEAR
#include "res://world/shaders/boreal_crown_body.gdshaderinc"
