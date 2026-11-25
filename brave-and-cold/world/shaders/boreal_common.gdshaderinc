// PF1 (W19l): shared by boreal_detail (uber, overrides) and the per-kind forest materials
// boreal_bark (opaque: early-z), boreal_crown (A2C cards), boreal_snow (A2C clumps).
// PF1 look-dev: BOREAL_CARD_TRILINEAR (perf_gpu crown_tri) - after the A2C fix it measured within noise of
// anisotropic (+-0.5 ms), so the cards keep anisotropic filtering.
#ifdef BOREAL_CARD_TRILINEAR
#define CARD_FILTER filter_linear_mipmap
#else
#define CARD_FILTER filter_linear_mipmap_anisotropic
#endif
uniform sampler2D bough_albedo : source_color, CARD_FILTER;
uniform bool crown_spray_atlas=false;
uniform sampler2D diversity_albedo : source_color, CARD_FILTER;
uniform sampler2D diversity_far_albedo : source_color, CARD_FILTER;
uniform sampler2D diversity_bark : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D diversity_bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 wind_direction=vec2(0.8,0.6);
uniform float wind_speed=4.0;
uniform float wind_phase=0.0;
uniform float far_mass=0.75;
// W25: TLD conifers are blue-teal mid-value masses (refs 03/04/06 foliage h207-221 s.44-.54 v.34-.38); ours rendered
// near-black green (h183-188 s.3, 50-59 % of the upper frame under v.25). Needle pixels are gradient-mapped onto this
// ramp (texture value detail kept); snow on the boughs is left alone.
uniform vec3 crown_dark : source_color = vec3(0.17, 0.25, 0.30);
uniform vec3 crown_light : source_color = vec3(0.41, 0.53, 0.57);
uniform float crown_map_k = 0.85;
// TLD trunks are mid grey-brown with a cool cast, never the near-black poles ours read as under the crowns
uniform float bark_lift = 1.9;
uniform vec3 bark_cool : source_color = vec3(0.10, 0.12, 0.16);
uniform float bark_flatten = 0.40;                                         // W25 S4: bark luminance contrast squeeze
uniform vec3 bark_tint = vec3(0.86, 0.97, 1.07);                           // W25 S4: lit bark cool blue-grey
uniform vec3 bark_skirt : source_color = vec3(0.56, 0.61, 0.67);            // W25 S4: frosted trunk base
varying float surface_kind;
varying vec3 lpos;      // G1: model-space position (root-normalised 1 m tree) for stable snow-clump noise
varying float tree_h;
float h21b(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn2(vec2 p){vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.0-2.0*f);
    return mix(mix(h21b(i),h21b(i+vec2(1,0)),f.x),mix(h21b(i+vec2(0,1)),h21b(i+vec2(1,1)),f.x),f.y);}
void vertex(){
    surface_kind=COLOR.a;
    lpos=VERTEX;
    float height=length(MODEL_MATRIX[1].xyz);
    tree_h=height;
    vec3 root=MODEL_MATRIX[3].xyz;
    float seed=dot(root.xz,vec2(0.033,0.047));
    float mask=pow(smoothstep(0.14,1.0,VERTEX.y),2.0);
    float sway=sin(wind_phase*0.72+seed)*0.65+sin(wind_phase*1.37+seed*1.7)*0.25;
    vec3 local_wind=inverse(mat3(MODEL_MATRIX))*vec3(wind_direction.x,0.0,wind_direction.y);
    VERTEX+=local_wind*height*0.013*min(wind_speed/20.0,1.4)*mask*sway;
}
