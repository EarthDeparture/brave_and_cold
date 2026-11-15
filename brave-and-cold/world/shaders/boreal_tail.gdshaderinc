    // P4: forest mass at distance. Far crowns were snow-white cards that the haze lifted further, so forested
    // hills read as bare white domes; TLD's distant stands read as dark, slightly blue-green masses.
    float far_k=smoothstep(220.0,900.0,-VERTEX.z)*far_mass;
    ALBEDO=mix(ALBEDO,ALBEDO*vec3(.40,.46,.45)+vec3(.025,.035,.04),far_k);
#ifndef BOREAL_OPAQUE
    ALPHA_SCISSOR_THRESHOLD=.35;
#ifndef BOREAL_NO_A2C
    // A2C edge: only with MSAA. Without it (SMAA / FXAA / TAA / FSR) it did nothing visible and cost ~5 ms on the
    // trail (perf_gpu crown_steps: 12.9 -> 18.4 ms) - the forest picks the *_noaa shaders then (ForestScatter).
    ALPHA_ANTIALIASING_EDGE=.30;
    ALPHA_TEXTURE_COORDINATE=UV;
#endif
#endif
#ifdef BOREAL_NORMAL_MAP
    NORMAL_MAP_DEPTH=.6;
#endif
    ROUGHNESS=.93;
    SPECULAR=.13;
    if(!FRONT_FACING){NORMAL=-NORMAL;}
