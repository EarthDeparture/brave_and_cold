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
