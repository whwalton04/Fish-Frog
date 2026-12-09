shader_type spatial;
render_mode cull_back, unshaded;

// Keep the hollow in the waterfall passage's visible slate range in deep shade.
uniform vec4 slate_shadow : source_color = vec4(0.157, 0.207, 0.262, 1.0);
uniform vec4 slate_light : source_color = vec4(0.196, 0.251, 0.314, 1.0);
varying vec3 wall_normal;

void vertex() {
    wall_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
    float facing = dot(normalize(wall_normal), normalize(vec3(-0.4, 0.7, 0.5)));
    ALBEDO = mix(slate_shadow.rgb, slate_light.rgb, facing * 0.5 + 0.5);
}
