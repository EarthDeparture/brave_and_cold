shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
// W19r impostor tier: one camera-facing quad per tree past IMP_BEGIN (tests/visual/bake_impostors.gd atlases: rows =
// variants, columns = 8 azimuths). The two nearest azimuth frames cross-fade as you circle a stand; the baked world
// normal (rotated by the tree's yaw) is lit like the cards, so sun / shadow sides match the hand-over at 180 m.
uniform sampler2D imp_albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D imp_normal : filter_linear_mipmap;
uniform float frame_h[8];     // frame height in tree units (the mesh is a 1 m tree scaled by its height)
uniform float frame_bot[8];   // frame bottom in tree units (<= 0: roots below the ground line)
uniform float aspect = 0.5;   // frame width / height
uniform float far_mass = 0.75;
varying flat float row;
varying flat vec3 fr;         // frame a, frame b, blend
varying flat float yaw;
void vertex(){
    vec3 root = MODEL_MATRIX[3].xyz;
    float h = length(MODEL_MATRIX[1].xyz);
    row = INSTANCE_CUSTOM.r;
    int r = int(row + .5);
    float fh = frame_h[r] * h;
    float fw = fh * aspect;
    vec3 tc = CAMERA_POSITION_WORLD - root; tc.y = 0.0;
    vec3 to_cam = length(tc) > .001 ? normalize(tc) : vec3(0,0,1);
    vec3 right = normalize(cross(vec3(0,1,0), to_cam));
    vec3 c = root + vec3(0, frame_bot[r] * h + fh * .5, 0);
    // VERTEX arrives in world space (world_vertex_coords) already scaled by the instance: use the quad's own corners
    vec2 q = UV * vec2(1,-1) + vec2(-.5, .5);   // QuadMesh UV: (0,0) top-left
    VERTEX = c + right * q.x * fw + vec3(0,1,0) * q.y * fh;
    NORMAL = to_cam;
    // azimuth of the camera in the tree's own frame (bake: frame d seen from (sin, cos) of d * TAU / 8)
    vec3 zx = MODEL_MATRIX[2].xyz;
    yaw = atan(zx.x, zx.z);
    float az = atan(to_cam.x, to_cam.z) - yaw;
    float f = fract(az / 6.2831853) * 8.0;
    fr = vec3(floor(f), mod(floor(f) + 1.0, 8.0), fract(f));
}
void fragment(){
    vec2 cell = vec2(1.0 / 8.0, 1.0 / 8.0);
    vec2 uva = (vec2(fr.x, row) + UV) * cell;
    vec2 uvb = (vec2(fr.y, row) + UV) * cell;
    vec4 ca = texture(imp_albedo, uva);
    vec4 cb = texture(imp_albedo, uvb);
    vec4 col = mix(ca, cb, fr.z);
    float lod = textureQueryLod(imp_albedo, uva).x;
    ALBEDO = col.rgb;
    ALPHA = col.a * (1.0 + max(lod, 0.0) * .28);   // mip-aware like the cards (thin sprays keep their mass)
    vec3 n = mix(texture(imp_normal, uva).xyz, texture(imp_normal, uvb).xyz, fr.z) * 2.0 - 1.0;
    float cy = cos(yaw), sy = sin(yaw);
    vec3 nw = normalize(vec3(cy * n.x + sy * n.z, n.y, -sy * n.x + cy * n.z));
    NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
    float far_k = smoothstep(220.0, 900.0, -VERTEX.z) * far_mass;
    ALBEDO = mix(ALBEDO, ALBEDO * vec3(.40,.46,.45) + vec3(.025,.035,.04), far_k);
    ALPHA_SCISSOR_THRESHOLD = .35;
    ROUGHNESS = .93;
    SPECULAR = .13;
}
