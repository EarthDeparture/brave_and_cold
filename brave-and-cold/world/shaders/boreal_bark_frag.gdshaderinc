        // P5b: two bark tiles round the trunk (one stretched the plates 2.5x wide: cartoon pebbles)
        vec2 bark_uv=vec2(.02+fract(UV.x*2.0)*.46+step(.15,surface_kind)*.5,UV.y*1.6);
        ALBEDO=COLOR.rgb*texture(diversity_bark,bark_uv).rgb;
        // W25 S4 (refs tld_13/14/20: trunks are cool blue-grey h~202 s~.25 lit, never tan; plates read as soft
        // painted streaks, not speckle): squeeze the bark's luminance contrast, then grey / lift / cool, then tint
        float bl=dot(ALBEDO,vec3(.3,.59,.11));
        ALBEDO*=mix(bl,.16,bark_flatten)/max(bl,.001);
        ALBEDO=mix(ALBEDO,vec3(dot(ALBEDO,vec3(.3,.59,.11))),.35)*bark_lift+bark_cool*(1.0-ALBEDO);   // W25: greyer, lighter, cool
        ALBEDO*=bark_tint;
        // TLD frost skirt: the bottom ~1.5 m of every trunk is paler (snow dust / ground glare, tld_13, tld_20)
        float skirt=1.0-smoothstep(0.0,1.6/max(tree_h,2.0),lpos.y);
        ALBEDO=mix(ALBEDO,bark_skirt,skirt*skirt*.6);
        NORMAL_MAP=texture(diversity_bark_normal,bark_uv).rgb;
