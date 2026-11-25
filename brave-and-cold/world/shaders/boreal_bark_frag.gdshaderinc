        // P5b: two bark tiles round the trunk (one stretched the plates 2.5x wide: cartoon pebbles)
        vec2 bark_uv=vec2(.02+fract(UV.x*2.0)*.46+step(.15,surface_kind)*.5,UV.y*1.6);
        ALBEDO=COLOR.rgb*texture(diversity_bark,bark_uv).rgb;
        ALBEDO=mix(ALBEDO,vec3(dot(ALBEDO,vec3(.3,.59,.11))),.35)*bark_lift+bark_cool*(1.0-ALBEDO);   // W25: greyer, lighter, cool
        NORMAL_MAP=texture(diversity_bark_normal,bark_uv).rgb;
