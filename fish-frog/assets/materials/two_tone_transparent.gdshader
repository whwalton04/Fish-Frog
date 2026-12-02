shader_type spatial;
render_mode cull_disabled;

uniform vec4 base_color : source_color = vec4(1.0);
#include "res://assets/materials/two_tone_light.gdshaderinc"

void fragment() {
	ALBEDO = base_color.rgb;
	ALPHA = base_color.a;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
