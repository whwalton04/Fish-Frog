uniform vec4 base_color : source_color = vec4(0.56, 0.67, 0.62, 1.0);
uniform bool use_vertex_palette = false;
uniform float fill_light : hint_range(0.0, 1.0) = 0.0;

#include "res://assets/materials/two_tone_light.gdshaderinc"

void fragment() {
    ALBEDO = base_color.rgb * (use_vertex_palette ? COLOR.rgb : vec3(1.0));
    EMISSION = ALBEDO * fill_light;
    ALBEDO *= 1.0 - fill_light;
    ROUGHNESS = 1.0;
    SPECULAR = 0.0;
}

