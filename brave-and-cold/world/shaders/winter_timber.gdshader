shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grime = 0.0;     // W8e: 1 in abandoned interiors (store)
uniform float floor_y = 0.0;   // object-space floor height
varying vec3 object_point;
varying vec3 object_normal;
void vertex(){object_point=VERTEX;object_normal=NORMAL;}
void fragment(){
 vec3 n=pow(abs(object_normal),vec3(6.0));n/=max(dot(n,vec3(1.0)),.001);
 vec3 a=texture(grain,object_point.zy*vec2(1.4,.22)).rgb;
 vec3 b=texture(grain,object_point.xz*vec2(1.4,.22)).rgb;
 vec3 c=texture(grain,object_point.xy*vec2(1.4,.22)).rgb;
 vec3 texture_colour=a*n.x+b*n.y+c*n.z;
 // The interior batch also contains blue cloth, painted metal, and paper.
 // Restrict timber grain to warm wood colours in that vertex palette.
 float wood_mask=smoothstep(.005,.035,COLOR.r-COLOR.g)*smoothstep(.005,.02,COLOR.g-COLOR.b);
 ALBEDO=COLOR.rgb*mix(vec3(1.0),texture_colour/vec3(.54,.45,.34),.65*wood_mask);
 // W8e: an abandoned interior is not evenly clean - board-to-board tone, grime settling low on the walls,
 // water / soot streaks running down, and the dead strip light grey with dust (it read as a lit white bar)
 if(grime>0.0){
  float vert=1.0-n.y;
  float board=texture(grain,vec2(floor(object_point.y*4.2)*.37,.5)).r;
  ALBEDO*=mix(1.0,.86+.28*board,.6*wood_mask*vert);
  float low=smoothstep(floor_y+1.1,floor_y,object_point.y)*vert;
  float streak=texture(grain,vec2(dot(object_point.xz,vec2(.9,.9))*.6,object_point.y*.04)).r;
  ALBEDO*=1.0-grime*(.32*low+.22*smoothstep(.45,.75,streak)*vert);
  float lum=dot(COLOR.rgb,vec3(.3,.59,.11));
  ALBEDO*=mix(1.0,.62,grime*smoothstep(.80,.92,lum)*(1.0-wood_mask)*step(floor_y+2.4,object_point.y));
 }
 ROUGHNESS=.88;SPECULAR=.17;
 if(!FRONT_FACING)NORMAL=-NORMAL;
}
