shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley;

uniform vec4 color_top : source_color = vec4(0.95, 0.87, 0.98, 1.0);
uniform vec4 color_bottom : source_color = vec4(0.68, 0.52, 0.80, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.88, 0.96, 1.0);
uniform float core_alpha : hint_range(0.1, 1.0) = 0.72;
uniform float edge_alpha : hint_range(0.0, 0.6) = 0.08;
uniform float wobble_amp = 0.025;
uniform float wobble_speed = 1.3;

varying vec3 v_local;

float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	float wave = sin(TIME * wobble_speed + VERTEX.x * 4.2 + VERTEX.y * 3.5 + VERTEX.z * 3.1);
	float wave2 = cos(TIME * wobble_speed * 0.75 + VERTEX.y * 5.0 - VERTEX.x * 2.8);
	VERTEX += NORMAL * ((wave * 0.65 + wave2 * 0.35) * wobble_amp);
	v_local = VERTEX;
}

void fragment() {
	float puff_var = sin(v_local.x * 6.5 + v_local.z * 5.2) * 0.08 + cos(v_local.y * 7.0) * 0.06;
	float h_mix = clamp(v_local.y * 1.1 + 0.5 + puff_var, 0.0, 1.0);
	vec3 pastel = mix(color_bottom.rgb, color_top.rgb, h_mix);

	float fres = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float alpha = clamp(mix(edge_alpha, core_alpha, pow(fres, 1.35)), 0.0, 0.90);

	ALBEDO = pastel;
	EMISSION = glow_color.rgb * pow(1.0 - fres, 1.8) * 0.24;
	ROUGHNESS = 0.88;
	SPECULAR = 0.12;
	ALPHA = alpha;
}
