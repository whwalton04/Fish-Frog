shader_type canvas_item;
render_mode unshaded;
uniform float gust : hint_range(0, 1);
uniform float blackout : hint_range(0, 1);
uniform float elapsed;
uniform int wind_stage = 0;

float wind_lines(vec2 p, float lanes, float phase) {
	float row = p.y * lanes + phase;
	float lane = floor(row);
	float seed = fract(sin(lane * 71.43) * 4375.21);
	float strand = 1.0 - smoothstep(0.0, 0.08, abs(fract(row) - 0.5));
	float end = fract(p.x * (1.3 + seed) - elapsed * (2.0 + seed) + seed * 19.0 + phase);
	return strand * smoothstep(0.64, 0.99, end) * seed;
}

void fragment() {
	vec2 p = UV * vec2(1.8, 1.0);
	p.y += 0.16 * p.x + 0.035 * sin(3.0 * p.x + elapsed * 2.5);
	float rain = wind_lines(p, 76.0, 0.0);
	if (wind_stage >= 1) {
		rain = max(rain, wind_lines(p, 21.0, 0.37));
	}
	if (wind_stage >= 2) {
		rain = max(rain, wind_lines(p, 49.0, 0.68));
	}
	vec3 weather = mix(vec3(0.055, 0.10, 0.16), vec3(0.72, 0.81, 0.82), rain);
	float storm_alpha = gust * (0.48 + 0.45 * rain) * (1.0 - blackout);
	float alpha = blackout + storm_alpha;
	COLOR = vec4(weather * (storm_alpha / max(alpha, 0.0001)), alpha);
}
