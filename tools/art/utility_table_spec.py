"""Metre-scale construction shared by Blender meshes and bullet volumes (Y up)."""
VARIANTS = {'barracks': (1.8, .76, .9), 'compact': (1.0, .72, 1.0), 'mess': (2.4, .76, .8)}
def parts(size):
    width, height, depth = size
    lx, lz = width / 2 - .075, depth / 2 - .075
    result = []
    def box(name, center, dims, material='steel', kind='box'):
        result.append({'name':name, 'center':list(center), 'size':list(dims), 'material':material, 'shape':kind})
    box('tabletop', (0, height - .0175, 0), (width, .035, depth), 'wood', 'beveled_box')
    for x in (-lx, lx):
        for z in (-lz, lz):
            box('leg', (x, (height - .035) / 2, z), (.04, height - .035, .04))
            box('foot', (x, .004, z), (.055, .008, .055))
            side = -1 if z < 0 else 1
            box('corner_plate', (x, height - .082, z + side * .024), (.068, .065, .006))
            for dy in (-.018, .018):
                box('bolt', (x, height - .082 + dy, z + side * .030), (.012, .012, .006), kind='bolt')
    for z in (-lz,lz):
        box('long_apron', (0,height - .0625,z), (width - .15,.055,.035))
    for x in (-lx,lx):
        box('end_apron', (x,height - .0625,0), (.035,.055,depth - .15))
        box('low_end_brace', (x,.18,0), (.03,.03,depth - .15))
    return result
