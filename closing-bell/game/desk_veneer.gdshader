shader_type spatial;
render_mode cull_disabled;
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
 vec2 p=local.xz;
 float grain=sin(399.*p.y+sin(p.y*76.+sin(p.x*2.3)*1.2)*4.4+.8*sin(p.x*3.7));
 float streak=smoothstep(.63,.97,sin(31.*p.y+sin(p.x*1.9)*1.1+sin(78.*p.y)*.5));
 float l=1.+.07*grain+.09*streak;
 ALBEDO=vec3(.235,.125,.092)*l;
 ROUGHNESS=.34+grain*.04;
 SPECULAR=.47;
}
