shader_type spatial;
render_mode cull_disabled, depth_draw_always;

// From the LevelCrab Pages build, with the Twin Peaks river and cascade.
uniform vec4 shallow_color : source_color = vec4(0.3, 0.65, 0.95, 0.75);
uniform vec4 deep_color : source_color = vec4(0.0, 0.04, 0.18, 1.0);
uniform vec4 offshore_color : source_color = vec4(0.075, 0.32, 0.63, 1.0);
instance uniform bool ocean_surface = false;
// Depth below the surface at which the water is fully deep_color (m).
uniform float deep_depth = 6.0;
uniform vec4 horizon_color : source_color = vec4(0.66, 0.7, 0.6, 1.0);
uniform float horizon_falloff = 6.0;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform float amplitude = 0.3;
uniform float period = 6.0;
uniform float wavelength = 0.0;
uniform vec2 direction = vec2(1.0, 0.0);
uniform float wave_time = 0.0;
// The island's size in the world relative to the size it was modelled at
// (its import root_scale). Every length here, and in the constants below, is
// in modelled metres; positions are converted to them first.
uniform float world_scale = 1.0;
// World to the island's own frame, for an island placed anywhere in a scene
// (moved, turned or lowered). The constants below are measured in that frame.
uniform mat4 island_frame = mat4(1.0);
uniform vec4 foam_color : source_color = vec4(0.95, 0.97, 1.0, 0.9);
// How far out from the waterline the foam reaches (m, across the surface).
uniform float foam_width = 0.8;
// How ragged the foam's edge is, 0 for a clean band.
uniform float foam_breakup = 0.6;
// Size of the foam's blotches (m).
uniform float foam_scale = 1.5;
// Distance across the surface to the waterline (m, negative on land), baked by
// water.gd over shore_rect (xy its -X -Z corner, zw its size, m): r with the
// sea at its lowest, g at its highest. Outside it the sea is open.
uniform sampler2D shore_distance : filter_linear, repeat_disable;
uniform vec4 shore_rect = vec4(0.0);
uniform bool watercourse = false;
uniform float fall_speed : hint_range(1.0, 20.0) = 10.0;
// The island feeds the published canvas effect into the waterfall section.
uniform bool use_published_fall = false;
uniform sampler2D reference_fall : filter_linear, repeat_disable;

varying vec3 wave_normal;
varying vec3 rest_position;
// Both meshes are level here. From this cross-section seawards, only the sea draws.
const float ESTUARY_JOIN = 140.0;
// Measured where the FallProfile strip crosses the receiving strip at rest.
const float IMPACT_Z = 88.435;
const float IMPACT_PROFILE = 0.9734;
const float IMPACT_V = 0.89;
const float FLOW_METRES = 71.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	return 0.5 * value_noise(p) + 0.3 * value_noise(p * 2.03 + 17.0) + 0.2 * value_noise(p * 4.01 + 31.0);
}

vec3 shore_sample(vec2 xz) {
	vec2 uv = (xz - shore_rect.xy) / max(shore_rect.zw, vec2(0.001));
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		return vec3(1., 1., 0.);
	}
	return textureLod(shore_distance, uv, 0.0).rgb;
}

vec2 shore_metres(vec2 encoded) {
	// Inverse of bake_shore's two ranges: -2..2 m for foam, 2..200 m offshore.
	return min(encoded, vec2(0.5))*8.0 - 2.0 + max(encoded-0.5, vec2(0.0))*396.0;
}

// Moving, stretched noise forms broad sheets and occasional white ribbons.
// The cutoffs keep the shapes flat-coloured; only their edges are filtered.
float colour_band(float signal, float cutoff) {
	float edge = max(fwidth(signal), 0.012);
	return smoothstep(cutoff-edge, cutoff+edge, signal);
}

float flowing_noise(vec2 flow, vec2 fine_flow, float lane) {
	flow.x += 0.21*sin(flow.y*1.6+lane*2.1);
	float sheet = value_noise(flow);
	float filaments = value_noise(fine_flow + vec2(0.8*sheet, 0.0));
	return 0.64*sheet + 0.36*filaments;
}

vec3 falling_water(float lane, float metres, float plunge) {
	float travel = fall_speed*wave_time;
	float ribbons = flowing_noise(vec2(lane*8.0, (metres-travel)*0.16),
			vec2(lane*23.0, (metres-1.18*travel)*0.28), lane);
	float threads = value_noise(vec2(lane*39.0 + 2.5*ribbons, (metres-1.31*travel)*0.34));
	float broken = 0.76*ribbons + 0.24*threads;
	vec3 colour = mix(deep_color.rgb, shallow_color.rgb, colour_band(broken, 0.45));
	float white = colour_band(broken + 0.08*plunge, 0.64);
	return mix(colour, foam_color.rgb, white);
}

void vertex() {
	vec3 world = (island_frame * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz / world_scale;
	rest_position = world;
	float along = wavelength > 0.0 ? dot(direction, world.xz) / wavelength : 0.0;
	float phase = TAU * (wave_time / period - along);
	VERTEX.y += amplitude * world_scale * sin(phase);
	vec2 slope = wavelength > 0.0
			? -amplitude * cos(phase) * TAU / wavelength * direction
			: vec2(0.0);
	wave_normal = normalize(vec3(-slope.x, 1.0, -slope.y));
}

void fragment() {
	// How far below the surface the ground seen through this pixel is. With
	// nothing behind the water (open sea) that's the far plane, so it's deep.
	float raw = texture(depth_texture, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, raw) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw);
#endif
	vec4 behind = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float ground_y = (island_frame * INV_VIEW_MATRIX * vec4(behind.xyz / behind.w, 1.0)).y / world_scale;
	vec3 surface = (island_frame * INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz / world_scale;
	float depth = surface.y - ground_y;
	float deep = smoothstep(0.0, deep_depth, depth);
	vec4 water = mix(shallow_color, deep_color, deep);
	// Seen at a low angle (far off) the water reads pale, like the haze toward
	// the horizon; looking down into it it keeps its own colour.
	vec3 normal = normalize((VIEW_MATRIX * vec4(wave_normal, 0.0)).xyz);
	float grazing = pow(1.0 - clamp(dot(normal, VIEW), 0.0, 1.0), horizon_falloff);
	// Foam in a band on the water around the shore, foam_width out from the
	// waterline, with a ragged outer edge that drifts. The distance to the
	// waterline is baked from the terrain, so it sits still whatever angle
	// it's seen from and holds on cliffs and flats alike; it's blended
	// between low and high water by how high the wave stands here.
	float level = amplitude > 0.0 ? clamp((surface.y - rest_position.y) / amplitude * 0.5 + 0.5, 0.0, 1.0) : 0.5;
	vec3 shore_data = shore_sample(surface.xz);
	bool downstream = rest_position.z >= ESTUARY_JOIN;
	if ((watercourse && downstream) || (!watercourse && !downstream && shore_data.b > .5)) { discard; }
	vec2 distances = shore_metres(shore_data.rg);
	float reach = mix(distances.r, distances.g, level);
	float coastal = ocean_surface ? 1.0 : (watercourse ? smoothstep(122.,136.,rest_position.z) : 0.0);
	water = mix(water, offshore_color, coastal * smoothstep(20.0, 200.0, reach));
	vec3 haze = mix(horizon_color.rgb, mix(offshore_color.rgb, vec3(1.0), 0.10), coastal);
	water.rgb = mix(water.rgb, haze, grazing);
	float shore = 1.0 - clamp(reach / foam_width, 0.0, 1.0);
	vec2 drift = direction * wave_time * 0.15;
	float blotch = fbm(surface.xz / foam_scale + drift) - 0.5;
	float foam = smoothstep(0.45, 0.55, shore + blotch * foam_breakup * 0.5);
	foam *= foam_color.a;
	water = mix(water, vec4(foam_color.rgb, 1.0), foam);
	if (watercourse && UV2.x > 0.0) {
		float s = rest_position.z;
		float curtain = smoothstep(79.,83.,s);
		// Turn the shading toward the pool surface over the bottom of the drop.
		normal = normalize(mix(normal, NORMAL, curtain*smoothstep(0.6,4.0,rest_position.y)));
		if (use_published_fall) {
			// The modeled tip is submerged. Draw the pool's flow once it crosses
			// this level so the transparent surfaces cannot sort over each other.
			if (rest_position.y < 0.6) { discard; }
			vec4 pixel = texture(reference_fall, vec2(UV.y, UV2.x*IMPACT_V/IMPACT_PROFILE));
			// Only the lake lip crossfades with base water. Clear pixels on the
			// free-falling sheet reveal the cliff and pool through the moving edges.
			float lake_alpha = water.a*(1.0-curtain);
			float alpha = lake_alpha + pixel.a*curtain;
			if (alpha < 0.002) { discard; }
			water = vec4((water.rgb*lake_alpha + pixel.rgb*curtain)/alpha, alpha);
		} else {
			vec3 falling = falling_water(UV.y*2.0-1.0, UV.x*100.0, smoothstep(86.,89.,s));
			water = mix(water, vec4(falling,1.0), curtain);
		}
	} else if (watercourse && use_published_fall && rest_position.z >= 88.0 && rest_position.z < IMPACT_Z+7.0) {
		// Continue the same animated lanes around the impact and across the pool.
		// The two strips share their cross-channel UV and the same tide displacement.
		float downstream = rest_position.z - IMPACT_Z;
		float along = IMPACT_V + downstream/FLOW_METRES;
		vec4 pixel = texture(reference_fall, vec2(UV.y, along));
		float lane = UV.y*2.0-1.0;
		float runout = 6.8 - 3.3*lane*lane;
		float weight = 1.0-smoothstep(0.0, runout, max(downstream,0.0));
		float overlay_alpha = pixel.a*weight;
		float base_alpha = water.a*(1.0-overlay_alpha);
		float alpha = base_alpha + overlay_alpha;
		water = vec4((water.rgb*base_alpha + pixel.rgb*weight)/max(alpha,0.001), alpha);
	}
	ALBEDO = water.rgb;
	ALPHA = water.a;
	ROUGHNESS = mix(0.3, 0.9, foam);
	SPECULAR = 0.1;
	NORMAL = normal;
}
