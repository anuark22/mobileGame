shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec4 ice_tint : source_color = vec4(0.60, 0.90, 1.0, 1.0);
uniform vec4 rim_tint : source_color = vec4(0.94, 0.99, 1.0, 1.0);
uniform float base_alpha : hint_range(0.1, 0.95) = 0.56;
uniform float crack_level : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world;
varying vec3 v_local;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void vertex() {
	v_local = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.2);

	// Internal crystalline facet shimmer
	vec2 facet_uv = floor((v_local.xy + v_local.zz * 0.5) * 6.5);
	float facet_spark = hash21(facet_uv) * 0.22;

	// Animated diagonal reflection sweep phased across nearby tiles
	float sweep_t = fract(TIME * 0.36 + (v_world.x + v_world.y) * 0.17);
	float sweep_center = mix(-1.4, 1.4, sweep_t);
	float band = exp(-pow((v_local.x + v_local.y - sweep_center) * 5.5, 2.0));

	// Crisp fracture lines when damaged to 1 HP
	float crack_lines = 0.0;
	if (crack_level > 0.5) {
		float d1 = abs(v_local.x * 1.15 - v_local.y * 0.85 + sin(v_local.y * 12.0) * 0.045);
		float d2 = abs(v_local.x * 0.75 + v_local.y * 1.25 - 0.12 + cos(v_local.x * 11.0) * 0.04);
		float d3 = abs(v_local.z - 0.14 + sin((v_local.x + v_local.y) * 9.0) * 0.03);
		float l1 = 1.0 - smoothstep(0.014, 0.042, d1);
		float l2 = 1.0 - smoothstep(0.012, 0.038, d2);
		float l3 = 1.0 - smoothstep(0.012, 0.036, d3);
		crack_lines = clamp(max(l1, max(l2, l3 * 0.7)), 0.0, 1.0);
	}

	float highlight = clamp(fres * 0.82 + band * 0.55 + facet_spark * 0.35 + crack_lines * 0.7, 0.0, 1.0);
	ALBEDO = mix(ice_tint.rgb, rim_tint.rgb, highlight);
	EMISSION = rim_tint.rgb * (fres * 0.24 + band * 0.42 + crack_lines * 0.22);
	ROUGHNESS = 0.06;
	METALLIC = 0.12;
	SPECULAR = 0.95;
	ALPHA = clamp(base_alpha + fres * 0.36 + band * 0.20 + crack_lines * 0.25, 0.22, 0.95);
}
