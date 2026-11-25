        vec4 bough;
        float lod;
        if(surface_kind>.70){bough=texture(diversity_far_albedo,UV);lod=textureQueryLod(diversity_far_albedo,UV).x;}
        else if(surface_kind>.55){bough=texture(diversity_albedo,UV);lod=textureQueryLod(diversity_albedo,UV).x;}
        else {vec2 spray_uv=UV;if(crown_spray_atlas){spray_uv.x=UV.x*.5+step(.51,surface_kind)*.5;}bough=texture(bough_albedo,spray_uv);lod=textureQueryLod(bough_albedo,spray_uv).x;}
        ALBEDO=bough.rgb;
        {   // W25 palette (see crown_dark / crown_light)
            float l=dot(ALBEDO,vec3(.2126,.7152,.0722));
            float needle=1.0-smoothstep(.18,.40,l);
            vec3 gm=mix(crown_dark,crown_light,smoothstep(.012,.11,l));
            ALBEDO=mix(ALBEDO,gm,needle*crown_map_k);
        }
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
