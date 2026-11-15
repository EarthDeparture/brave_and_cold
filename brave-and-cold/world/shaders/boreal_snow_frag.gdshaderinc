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
        if(near_k>.001){   // PF1: the fake bump only where it shows (it fades out by 55 m); one shared base tap
            float e=.06;
            float n0=vn2(q.xz+q.y*.7);
            float nx=vn2((q.xz+vec2(e*3.0,0.0))+q.y*.7)-n0;
            float nz=vn2((q.xz+vec2(0.0,e*3.0))+q.y*.7)-n0;
            vec3 bump=(VIEW_MATRIX*vec4(-nx*5.0,0.0,-nz*5.0,0.0)).xyz;
            NORMAL=normalize(NORMAL+bump*near_k);
        }
        vec3 wn=(INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz;
        float up_k=smoothstep(-.15,.75,wn.y);
        vec3 shade=vec3(.40,.47,.58);                             // snow turned from the sky: cold blue, not grey
        ALBEDO=COLOR.rgb*mix(shade,vec3(1.0),up_k)*(.90+.10*n1);
