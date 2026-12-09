shader_type canvas_item;
render_mode unshaded;

uniform sampler2D background : hint_screen_texture, repeat_disable, filter_linear_mipmap;

void fragment() {
	vec3 island = textureLod(background, SCREEN_UV, 2.6).rgb;
	float shade = mix(0.72, 0.10, smoothstep(0.0, 0.82, UV.x));
	COLOR = vec4(mix(island, vec3(0.025, 0.075, 0.085), shade), 1.0);
}
