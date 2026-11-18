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
        // W19s: the lower rim was one clean line - a loaf / plate edge against the dark needles. A finer noise frays
        // it where the snow drapes into the spray (only near: the fine taps vanish past 55 m anyway).
        float n2=near_k>.001?vn2(q.xz*3.1+q.y*2.7+3.3):.5;
        keep-=pow(side,3.0)*(.12+.38*n2)*near_k;
        // W19s: the pillow banks (detail / diversity trees) map UV radially, so "side" never finds their walls and the
        // clumps kept a clean polygon lid + skirt. Their walls are the faces that turn sideways: fray those by noise
        // too (any bank), so every near clump ends in a broken rim instead of a cut edge.
        float gy=(INV_VIEW_MATRIX*vec4(NORMAL,0.0)).y;
        keep-=(1.0-smoothstep(.20,.75,abs(gy)))*(.10+.42*n2)*near_k;
        ALPHA=smoothstep(.30,.46,keep);
        // W19s: the section is only rim-shoulder-shoulder-rim, so it lit as a flat white lid with blue walls (a slab).
        // Rebuild a rounded mound normal from the section coordinate: tilt from sky-up toward the face's own
        // horizontal heading by up to ~72 deg at the rims (and at the tapered ends), so the light rolls continuously.
        {
            vec3 gw=(INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz;
            vec2 hz=gw.xz; float hl=length(hz);
            vec2 hd=hl>1e-3?hz/hl:vec2(0.0);
            float th=max(side,endk*endk)*1.25;
            vec3 mw=vec3(hd.x*sin(th),cos(th),hd.y*sin(th));
            NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(mw,0.0)).xyz,.75));
        }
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
        // W19s: thickness - a clump is a mound, not a sheet: it rolls off darker toward its lower rim (the crest
        // stays bright), so the edge melts into the shaded needles instead of drawing a white outline.
        ALBEDO*=mix(1.0,.74,smoothstep(.35,1.0,side)*near_k);
