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
        // W11: a card seen edge-on smears its texture into streaks (the close-bough stretch): fade it out as it
        // turns side-on - the crossed partner card covers that view. Near only (far crowns need every card).
        float edge_on=abs(dot(normalize(NORMAL),normalize(VIEW)));
        ALPHA*=mix(smoothstep(.10,.32,edge_on),1.0,smoothstep(12.0,30.0,-VERTEX.z));
        // W12: a bough card under ~1.5 m is a magnified texture (soft dark blobs with round holes looking up
        // through a crown): let the camera pass through it like a real bough brushed aside
        ALPHA*=smoothstep(.45,1.5,-VERTEX.z);
    }else if(surface_kind>=.8){
        // G1 bough snow: the clumps were 4-point lofted tents - opaque, uniformly white, polygon-edged: from every
        // trail they read as paper plates laid on the boughs. Now the outline is eaten by lumpy noise toward the
        // clump's sides and ends (A2C turns the cut into a soft broken rim), the surface carries lumps (fake bump
        // from the same noise) and it shades blue where it turns away from the sky. Far clumps stay whole masses.
        vec3 q=lpos*tree_h*3.2;                                   // ~3 lumps per metre of real snow
        float n1=vn2(q.xz+q.y*.7)*.62+vn2(q.zy*2.3+q.x*.9+7.1)*.38;
        float side=abs(UV.y-.5)*2.0;                              // 0 crest .. 1 lower edges in the needles
        float endk=abs(UV.x-.5)*2.0;                              // 0 middle .. 1 clump ends
        float erode=max(side*side*.95,pow(endk,2.5)*.85);
        float near_k=1.0-smoothstep(22.0,55.0,-VERTEX.z);
        float keep=n1+.32-erode*near_k;
        ALPHA=smoothstep(.30,.46,keep);
        float e=.06;
        float nx=vn2((q.xz+vec2(e*3.0,0.0))+q.y*.7)-vn2(q.xz+q.y*.7);
        float nz=vn2((q.xz+vec2(0.0,e*3.0))+q.y*.7)-vn2(q.xz+q.y*.7);
        vec3 bump=(VIEW_MATRIX*vec4(-nx*5.0,0.0,-nz*5.0,0.0)).xyz;
        NORMAL=normalize(NORMAL+bump*near_k);
        vec3 wn=(INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz;
        float up_k=smoothstep(-.15,.75,wn.y);
        vec3 shade=vec3(.40,.47,.58);                             // snow turned from the sky: cold blue, not grey
        ALBEDO=COLOR.rgb*mix(shade,vec3(1.0),up_k)*(.90+.10*n1);
    }else if(surface_kind<=.05){
        float grain=sin(UV.x*114.0+sin(UV.y*13.0)*1.4)*sin(UV.x*41.0+UV.y*2.0);
        ALBEDO=COLOR.rgb*(.86+.14*grain);
    }else if(surface_kind>.22 && surface_kind<.30){
        // W8 birch twig haze (card: UV.x root->tip, UV.y across). Fine forked twigs near; a soft purple-grey
        // crown mass once a twig is under a pixel (A2C dithers it), so a far birch is not a bare white pole.
        // ridged, domain-warped value noise: meandering forked lines (a sin lattice read as chicken wire)
        vec2 q=UV*vec2(6.0,3.5);
        q+=vec2(vn2(q*1.7+3.1),vn2(q*1.7+8.4))*.9;
        float r1=1.0-abs(vn2(q)*2.0-1.0);
        float r2=1.0-abs(vn2(q*2.3+5.7)*2.0-1.0);
        float rr=max(r1,r2*.92);
        float fw=max(fwidth(rr)*1.2,1e-4);
        // the material cuts alpha below .35 (scissor + A2C): a soft haze vanished, so twigs are solid lines + fine
        // solid specks (twig tips), and at range a ragged crown mass (A2C edge dithering softens it)
        float lines=max(smoothstep(.955,.985,r1)*smoothstep(.0,.02,fwidth(r1)),.8*smoothstep(.962,.99,r2));
        float speck=step(.70,vn2(UV*vec2(64.0,36.0)+q*2.0));
        float env=smoothstep(.5,.15,abs(UV.y-.5))*smoothstep(.0,.12,UV.x)*smoothstep(1.0,.75,UV.x);
        float far_h=smoothstep(.10,.40,fwidth(q.x));
        float mass=smoothstep(.38,.50,vn2(UV*vec2(7.0,4.0)+q*.4))*.9;
        ALPHA=mix(max(lines,speck*.9),mass,far_h)*env;
        ALBEDO=mix(vec3(.15,.12,.11),vec3(.19,.16,.17),far_h);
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
