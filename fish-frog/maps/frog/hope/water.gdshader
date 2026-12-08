shader_type spatial;
render_mode cull_disabled, unshaded, blend_mix;
uniform float recovery=0.0;
varying vec3 world;
varying vec2 pond;
const vec2 bank[13]=vec2[13](vec2(0,.8),vec2(1,0),vec2(3.5,.15),vec2(5.8,0),vec2(8.5,.65),vec2(9,2.2),vec2(8.8,5),vec2(8.4,7.4),vec2(7.2,8.1),vec2(4.7,8.1),vec2(2,8.3),vec2(.3,7.3),vec2(-.2,4.5));
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;pond=VERTEX.xz;}
void fragment(){
 float fine=sin(world.x*3.+world.z*18.+sin(world.x*7.)*.6+TIME*.38);
 vec3 c=mix(vec3(.22,.28,.24),vec3(.12,.40,.37),recovery);
 float distance_to_bank=100.;
 for(int i=0;i<13;i++){
  vec2 a=bank[i],edge=bank[(i+1)%13]-a;
  float t=clamp(dot(pond-a,edge)/dot(edge,edge),0.,1.);
  distance_to_bank=min(distance_to_bank,length(pond-a-edge*t));
 }
 float edge_tint=1.-smoothstep(0.,.22,distance_to_bank);
 float fresnel=pow(1.-clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.),3.);
 ALBEDO=mix(c+fine*.008,vec3(.48,.64,.68),fresnel*.45)+vec3(.015,.012,.003)*edge_tint;
 ALPHA=mix(.98,.82,recovery);
}
