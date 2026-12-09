// Terrain3D's look on an ordinary mesh.
//
// Takes one Terrain3D texture pair (the art/terrain/*_albedo.png and *_normal.png
// packing) and samples it in world space at the scale Terrain3D uses: flat ground
// is mapped from above, steep ground from the side with the image's up axis on
// world up, so stone streaks run down cliffs. The outputs (Burley diffuse, GGX
// specular, roughness, specular, normal depth and height AO) mirror Terrain3D's
// default shader, so a mesh with this material shades like the terrain under
// the scene's sun and ambient light.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// RGB colour, A height.
uniform sampler2D albedo_height : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// RGB OpenGL normal, A roughness. No hint_normal: that would reimport the PNG
// as a two-channel normal map and drop the roughness.
uniform sampler2D normal_roughness : filter_linear_mipmap_anisotropic, repeat_enable;

// The same knobs as a Terrain3DTextureAsset, with its defaults.
uniform float uv_scale : hint_range(0.001, 2.0) = 0.25;
uniform float normal_depth : hint_range(0.0, 2.0) = 0.5;
uniform float ao_strength : hint_range(0.0, 2.0) = 0.5;
uniform float roughness_mod : hint_range(-1.0, 1.0) = 0.0;
uniform vec4 albedo_color : source_color = vec4(1.0);
// Optional lining for the inside faces of the hollow mountain.
uniform bool stone_interior = false;
uniform bool vary_stone = false;
uniform sampler2D interior_albedo_height : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D interior_normal_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
// Overall albedo multiplier, above 1 to lift a dark texture on a mesh with no
// vertex colours (vertex_tone does this when the model has them).
uniform float brightness : hint_range(0.0, 3.0) = 1.0;

// Terrain3D swaps to side projection below this up-facing normal.y.
uniform float projection_threshold : hint_range(0.0, 0.99) = 0.8;
// Higher is a crisper seam where projections meet; the texture height picks the winner.
uniform float blend_sharpness : hint_range(1.0, 64.0) = 16.0;

// Light and dark painted into the source model's vertex colours (shaded gullies,
// sunlit faces, a dark crater) carried over onto the texture as a brightness
// multiplier. 0 ignores the vertex colours, as Terrain3D does.
uniform float vertex_tone : hint_range(0.0, 1.0) = 0.0;
// Vertex colour luminance (linear) that leaves the texture unchanged.
uniform float vertex_tone_reference : hint_range(0.01, 1.0) = 0.25;
// Bounds on that multiplier, so near-black vertex colours still show the texture.
uniform vec2 vertex_tone_limits = vec2(0.4, 1.4);

struct Sample {
	vec4 albedo_height;
	vec4 normal_roughness;
};

Sample sample_plane(vec2 uv, bool interior) {
	if (interior || vary_stone) {
		// Shift the grain over several tile lengths. Both maps follow the same
		// continuous warp so the highlights stay registered with the stone.
		uv += 0.46 * sin(mat2(vec2(0.73, -0.41), vec2(0.38, 0.89)) * uv)
			+ 0.23 * sin(mat2(vec2(-1.32, 0.54), vec2(0.63, 1.16)) * uv);
	}
	if (interior) {
		return Sample(texture(interior_albedo_height, uv), texture(interior_normal_roughness, uv));
	}
	return Sample(texture(albedo_height, uv), texture(normal_roughness, uv));
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// NORMAL is already flipped on back faces (cull_disabled).
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);

	// Projection weights: from above (or below, for overhangs) on flat faces,
	// X/Z for the rest.
	float top = smoothstep(projection_threshold - 0.08, projection_threshold + 0.08, abs(n.y));
	vec2 side = pow(abs(n.xz), vec2(4.0));
	side /= max(side.x + side.y, 1e-5);
	vec3 w = vec3(side.x * (1.0 - top), top, side.y * (1.0 - top));

	// Terrain3D maps world metres straight to UV * uv_scale, with v = -height
	// on the side planes. u runs so the image is not mirrored from outside.
	float sx = n.x < 0.0 ? -1.0 : 1.0;
	float sz = n.z < 0.0 ? -1.0 : 1.0;
	bool interior = stone_interior && !FRONT_FACING;
	Sample px = sample_plane(vec2(-world_pos.z * sx, -world_pos.y) * uv_scale, interior);
	Sample py = sample_plane(world_pos.xz * uv_scale, interior);
	Sample pz = sample_plane(vec2(world_pos.x * sz, -world_pos.y) * uv_scale, interior);

	// Height blend, as Terrain3D blends neighbouring textures: the projection
	// whose weight + height is highest wins. Measured against that winner so
	// the weights never underflow to zero.
	vec3 h = vec3(px.albedo_height.a, py.albedo_height.a, pz.albedo_height.a);
	vec3 b = (w + h) * vec3(greaterThan(w, vec3(1e-4)));
	b /= max(b.x, max(b.y, b.z));
	vec3 hw = w * pow(b, vec3(blend_sharpness));
	hw /= hw.x + hw.y + hw.z;

	vec4 alb = px.albedo_height * hw.x + py.albedo_height * hw.y + pz.albedo_height * hw.z;

	// Unpack each normal map and push the world normal along that plane's
	// image axes: red follows +u, green follows image up.
	vec3 tx = px.normal_roughness.rgb * 2.0 - 1.0;
	vec3 ty = py.normal_roughness.rgb * 2.0 - 1.0;
	vec3 tz = pz.normal_roughness.rgb * 2.0 - 1.0;
	vec3 bump = hw.x * (tx.x * vec3(0.0, 0.0, -sx) + tx.y * vec3(0.0, 1.0, 0.0))
		+ hw.y * (ty.x * vec3(1.0, 0.0, 0.0) + ty.y * vec3(0.0, 0.0, -1.0))
		+ hw.z * (tz.x * vec3(sz, 0.0, 0.0) + tz.y * vec3(0.0, 1.0, 0.0));
	vec3 world_n = normalize(n + bump * normal_depth);
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	float flatness = hw.x * tx.z + hw.y * ty.z + hw.z * tz.z;
	float rough = clamp(
		px.normal_roughness.a * hw.x + py.normal_roughness.a * hw.y + pz.normal_roughness.a * hw.z
		+ roughness_mod, 0.0, 1.0);

	float tone = 1.0;
	if (!interior && vertex_tone > 0.0) {
		float lum = dot(COLOR.rgb, vec3(0.2126, 0.7152, 0.0722));
		tone = mix(1.0, clamp(lum / vertex_tone_reference, vertex_tone_limits.x, vertex_tone_limits.y), vertex_tone);
	}

	ALBEDO = alb.rgb * albedo_color.rgb * tone * brightness;
	ROUGHNESS = rough;
	SPECULAR = 1.0 - rough;
	// Higher and/or facing up, less occluded (Terrain3D's height AO).
	float ao = (1.0 - alb.a * log(2.1 - ao_strength)) * (1.0 - flatness);
	AO = clamp(1.0 - ao * ao_strength, alb.a, 1.0);
	AO_LIGHT_AFFECT = (1.0 - alb.a) * clamp(flatness, 0.0, 1.0);
}
