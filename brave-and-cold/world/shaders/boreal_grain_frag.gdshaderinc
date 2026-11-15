        float grain=sin(UV.x*114.0+sin(UV.y*13.0)*1.4)*sin(UV.x*41.0+UV.y*2.0);
        ALBEDO=COLOR.rgb*(.86+.14*grain);
