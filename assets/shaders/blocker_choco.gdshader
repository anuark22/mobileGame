shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec4 choco_dark : source_color = vec4(0.22, 0.10, 0.05, 1.0);
uniform vec4 choco_gloss : source_color = vec4(0.46, 0.23, 0.11, 1.0);
uniform vec4 caramel_tint : source_color = vec4(0.88, 0.60, 0.22, 1.0);
uniform float base_alpha : hint_range(0.3, 1.0) = 0.94;
uniform float crack_level : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_local;
varying vec3 v_world;

void vertex() {
	v_local = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.4);

	// Soft caramel marbling swirl inside glossy liquid chocolate
	float swirl = sin(v_local.x * 8.0 + sin(v_local.y * 6.5) * 1.4 + v_local.z * 5.0) * 0.5 + 0.5;
	float swirl_band = smoothstep(0.68, 0.96, swirl);

	// Wet chocolate sheen sweeping smoothly across the glazed cap
	float sweep_t = fract(TIME * 0.32 + (v_world.x - v_world.y) * 0.16);
	float sweep_pos = mix(-1.2, 1.2, sweep_t);
	float sheen = exp(-pow((v_local.x + v_local.y * 0.8 - sweep_pos) * 4.8, 2.0));

	float thin_vein = 0.0;
	if (crack_level > 0.5) {
		float vwave = abs(sin((v_local.x * 5.2 + v_local.y * 4.4) * 3.14159));
		thin_vein = 1.0 - smoothstep(0.08, 0.28, vwave);
	}

	vec3 cocoa = mix(choco_dark.rgb, choco_gloss.rgb, clamp(swirl * 0.55 + fres * 0.45, 0.0, 1.0));
	vec3 final_col = mix(cocoa, caramel_tint.rgb, clamp(swirl_band * 0.26 + sheen * 0.35 + thin_vein * 0.48, 0.0, 1.0));

	ALBEDO = final_col;
	EMISSION = caramel_tint.rgb * (sheen * 0.16 + thin_vein * 0.14);
	ROUGHNESS = 0.10;
	METALLIC = 0.06;
	SPECULAR = 0.92;
	float target_alpha = crack_level > 0.5 ? base_alpha * 0.82 : base_alpha;
	ALPHA = clamp(target_alpha - thin_vein * 0.18 + sheen * 0.08, 0.35, 0.98);
}
