uniform float shade_brightness : hint_range(0.0, 1.0) = 0.54;
uniform float light_cutoff : hint_range(-1.0, 1.0) = 0.25;

void light() {
	float facing = dot(NORMAL, LIGHT);
	float edge = max(fwidth(facing), 0.007);
	float sunlit = smoothstep(light_cutoff - edge, light_cutoff + edge, facing);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * mix(shade_brightness, 1.0, sunlit) / PI;
}
