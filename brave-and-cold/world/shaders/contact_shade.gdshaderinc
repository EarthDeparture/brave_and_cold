// W10 contact shade (world/contact_shadow.gd fills these each frame)
global uniform vec4 contact_0;
global uniform vec4 contact_1;
global uniform vec4 contact_2;
global uniform vec4 contact_3;
global uniform vec4 contact_4;
global uniform vec4 contact_5;
global uniform vec4 contact_6;
global uniform vec4 contact_7;
global uniform vec4 contact_8;
global uniform vec4 contact_9;
global uniform vec4 contact_10;
global uniform vec4 contact_11;
float contact_k(vec4 c, vec3 wp){
 float d=length(wp.xz-c.xz)/max(c.w,.01);
 return (1.0-smoothstep(.15,1.0,d))*(1.0-smoothstep(.4,1.4,abs(wp.y-c.y)));
}
float contact_shade(vec3 wp){
 float k=0.0;
 k=max(k,contact_k(contact_0,wp));
 k=max(k,contact_k(contact_1,wp));
 k=max(k,contact_k(contact_2,wp));
 k=max(k,contact_k(contact_3,wp));
 k=max(k,contact_k(contact_4,wp));
 k=max(k,contact_k(contact_5,wp));
 k=max(k,contact_k(contact_6,wp));
 k=max(k,contact_k(contact_7,wp));
 k=max(k,contact_k(contact_8,wp));
 k=max(k,contact_k(contact_9,wp));
 k=max(k,contact_k(contact_10,wp));
 k=max(k,contact_k(contact_11,wp));
 return k;
}
