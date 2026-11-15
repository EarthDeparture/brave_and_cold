        // P5b: two bark tiles round the trunk (one stretched the plates 2.5x wide: cartoon pebbles)
        vec2 bark_uv=vec2(.02+fract(UV.x*2.0)*.46+step(.15,surface_kind)*.5,UV.y*1.6);
        ALBEDO=COLOR.rgb*texture(diversity_bark,bark_uv).rgb;
        NORMAL_MAP=texture(diversity_bark_normal,bark_uv).rgb;
