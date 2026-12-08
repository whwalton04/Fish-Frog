shader_type spatial;
render_mode cull_disabled;
uniform float recovery=0.0;
varying vec3 local;
#include "res://assets/materials/two_tone_light.gdshaderinc"
void vertex(){local=VERTEX;}
void fragment(){
 float grain=sin(local.x*2.4+sin(local.z*1.7))*sin(local.z*2.1);
 vec3 grass=mix(vec3(.35,.48,.09),vec3(.36,.50,.10),recovery);
 // A localized damp patch by the leak, never a continuous soil or bright-green rim.
 float soil=(1.-smoothstep(.15,.6,length(local.xz-vec2(3.2,8.9))))*(1.-recovery*.65);
 ALBEDO=mix(grass,vec3(.25,.27,.115),soil*.35)+grain*.005;
 ROUGHNESS=1.;SPECULAR=0.;
}
