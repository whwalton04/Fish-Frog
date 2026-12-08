shader_type spatial;
render_mode cull_disabled;
uniform sampler2D source_texture : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(.4,.5,.3,1.);
#include "res://assets/materials/two_tone_light.gdshaderinc"
void fragment(){
 vec4 tex=texture(source_texture,UV);
 float value=dot(tex.rgb,vec3(.299,.587,.114));
 ALBEDO=tint.rgb*mix(.65,1.3,value);
 ROUGHNESS=1.;SPECULAR=0.;
 ALPHA=tex.a;ALPHA_SCISSOR_THRESHOLD=.35;
}
