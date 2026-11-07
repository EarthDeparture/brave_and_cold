shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;
uniform sampler2D bough_albedo : source_color, filter_linear_mipmap_anisotropic;
uniform bool crown_spray_atlas=false;
uniform sampler2D diversity_albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D diversity_far_albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D diversity_bark : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D diversity_bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 wind_direction=vec2(0.8,0.6);
uniform float wind_speed=4.0;
uniform float wind_phase=0.0;
uniform float far_mass=0.75;
varying float surface_kind;
void vertex(){
    surface_kind=COLOR.a;
    float height=length(MODEL_MATRIX[1].xyz);
    vec3 root=MODEL_MATRIX[3].xyz;
    float seed=dot(root.xz,vec2(0.033,0.047));
    float mask=pow(smoothstep(0.14,1.0,VERTEX.y),2.0);
    float sway=sin(wind_phase*0.72+seed)*0.65+sin(wind_phase*1.37+seed*1.7)*0.25;
    vec3 local_wind=inverse(mat3(MODEL_MATRIX))*vec3(wind_direction.x,0.0,wind_direction.y);
    VERTEX+=local_wind*height*0.013*min(wind_speed/20.0,1.4)*mask*sway;
}
void fragment(){
    ALPHA=1.0;
    NORMAL_MAP=vec3(.5,.5,1.0);
    if(surface_kind>=.3 && surface_kind<.8){
        vec4 bough;
        float lod;
        if(surface_kind>.70){bough=texture(diversity_far_albedo,UV);lod=textureQueryLod(diversity_far_albedo,UV).x;}
        else if(surface_kind>.55){bough=texture(diversity_albedo,UV);lod=textureQueryLod(diversity_albedo,UV).x;}
        else {vec2 spray_uv=UV;if(crown_spray_atlas){spray_uv.x=UV.x*.5+step(.51,surface_kind)*.5;}bough=texture(bough_albedo,spray_uv);lod=textureQueryLod(bough_albedo,spray_uv).x;}
        ALBEDO=bough.rgb;
        // W6: mip-aware alpha. Averaged mips drop the needle sprays' alpha under the cutoff, so from ~80 m the
        // crowns dissolved and the trees read as bare telephone poles with a tuft on top.
        ALPHA=bough.a*(1.0+max(lod,0.0)*.28);
    }else if(surface_kind>=.8){
        ALBEDO=COLOR.rgb;
    }else if(surface_kind<=.05){
        float grain=sin(UV.x*114.0+sin(UV.y*13.0)*1.4)*sin(UV.x*41.0+UV.y*2.0);
        ALBEDO=COLOR.rgb*(.86+.14*grain);
    }else{
        // P5b: two bark tiles round the trunk (one stretched the plates 2.5x wide: cartoon pebbles)
        vec2 bark_uv=vec2(.02+fract(UV.x*2.0)*.46+step(.15,surface_kind)*.5,UV.y*1.6);
        ALBEDO=COLOR.rgb*texture(diversity_bark,bark_uv).rgb;
        NORMAL_MAP=texture(diversity_bark_normal,bark_uv).rgb;
    }
    // P4: forest mass at distance. Far crowns were snow-white cards that the haze lifted further, so forested
    // hills read as bare white domes; TLD's distant stands read as dark, slightly blue-green masses.
    float far_k=smoothstep(220.0,900.0,-VERTEX.z)*far_mass;
    ALBEDO=mix(ALBEDO,ALBEDO*vec3(.40,.46,.45)+vec3(.025,.035,.04),far_k);
    ALPHA_SCISSOR_THRESHOLD=.35;
    ALPHA_ANTIALIASING_EDGE=.30;
    ALPHA_TEXTURE_COORDINATE=UV;
    NORMAL_MAP_DEPTH=.6;
    ROUGHNESS=.93;
    SPECULAR=.13;
    if(!FRONT_FACING){NORMAL=-NORMAL;}
}
