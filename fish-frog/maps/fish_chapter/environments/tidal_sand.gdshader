shader_type spatial;
#include "res://assets/materials/two_tone_light.gdshaderinc"
varying vec2 bed;

void vertex() {
	bed = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float shoal = sin(bed.x * 0.21 + sin(bed.y * 0.17)) * 0.5 + 0.5;
	float ridge = sin(bed.y * 3.8 + 1.5 * sin(bed.x * 0.8) + bed.x * 0.9);
	float light = sin(bed.x * 1.1 + sin(bed.y + TIME * 0.38)) + cos(bed.y * 1.24 + sin(bed.x - TIME * 0.31));
	ALBEDO = mix(vec3(0.18, 0.31, 0.30), vec3(0.51, 0.48, 0.30), shoal) + 0.017 * ridge;
	EMISSION = vec3(0.07, 0.14, 0.12) * smoothstep(1.58, 1.88, light);
	ROUGHNESS = 1.0;
}
