shader_type spatial;
render_mode cull_disabled;
uniform float radius=1.05;
uniform float recovery=0.0;
uniform vec4 grass : source_color=vec4(.32,.46,.20,1.);
uniform vec4 earth : source_color=vec4(.30,.33,.23,1.);
varying vec3 local;
#include "res://assets/materials/two_tone_light.gdshaderinc"
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise(vec2 p){vec2 a=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash(a),hash(a+vec2(1,0)),f.x),mix(hash(a+vec2(0,1)),hash(a+vec2(1,1)),f.x),f.y);}
void vertex(){local=VERTEX;}
void fragment(){
 float n=noise(local.xz*9.);
 float edge=smoothstep(.88,1.05,length(local.xz)/radius+(n-.5)*.28);
 float mud=max(edge*.3,(1.-smoothstep(-.23,-.04,local.y))*.78);
 ALBEDO=mix(mix(grass.rgb,vec3(.23,.30,.12),recovery*.35),earth.rgb,max(mud,(1.-recovery)*.36))*mix(.96,1.02,n);
 ROUGHNESS=1.;SPECULAR=0.;
}
