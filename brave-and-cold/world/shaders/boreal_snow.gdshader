shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;
// PF1: snow clumps on the boughs (eroded outline, near-only fake bump).
#include "res://world/shaders/boreal_snow_body.gdshaderinc"
