shader_type spatial;
render_mode cull_disabled;
#define BOREAL_NO_A2C
// PF1: needle / bough cards (alpha tested; A2C only in the MSAA variant). Birch twigs are boreal_twig (their
// noise branch out of the crown pixels - no measurable gain, but each kind now picks its own AA / filter).
// No normal map: the cards wrote a flat one.
#include "res://world/shaders/boreal_crown_body.gdshaderinc"
