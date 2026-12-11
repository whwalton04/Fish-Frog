// Adapted from tentabrobpy's CC0 Squigglevision (godotshaders.com/shader/squigglevision/).
shader_type canvas_item;

uniform sampler2D noise_field : repeat_enable, filter_linear;
uniform float frames_per_second = 6.0;
uniform float displacement_px = 0.65;
uniform vec2 pattern_offset;
// Untextured pen strokes have no atlas UVs. Move their vertices in the same field.
uniform bool stroke_geometry = false;
varying vec2 ink_position;
varying vec4 ink_color;

vec2 ink_shift(vec2 position_px) {
	float pose = floor(TIME * frames_per_second);
	vec2 field_uv = position_px / 128.0 + pattern_offset + pose * vec2(3.14159, 2.71828);
	float angle = textureLod(noise_field, field_uv, 0.0).r * (2.0 * TAU);
	return displacement_px * vec2(cos(angle), sin(angle));
}

void vertex() {
	ink_position = VERTEX;
	ink_color = COLOR;
	if (stroke_geometry) {
		VERTEX -= ink_shift(VERTEX);
	}
}

void fragment() {
	vec2 shift = stroke_geometry ? vec2(0.0) : ink_shift(ink_position);
	// Font atlases can differ in size. Convert a screen-pixel shift into atlas UVs.
	vec2 warped_uv = UV + shift.x * dFdx(UV) + shift.y * dFdy(UV);
	COLOR = ink_color * texture(TEXTURE, warped_uv);
}
