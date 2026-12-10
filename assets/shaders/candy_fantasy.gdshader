shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

uniform vec4 color_top : source_color = vec4(1.0, 0.30, 0.42, 1.0);
uniform vec4 color_bottom : source_color = vec4(0.74, 0.12, 0.24, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.86, 0.76, 1.0);
uniform vec4 stripe_color : source_color = vec4(0.96, 0.98, 0.97, 1.0);
uniform float roughness_val : hint_range(0.05, 1.0) = 0.22;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.04;
uniform float rim_strength : hint_range(0.0, 1.5) = 0.42;
uniform float sparkle_strength : hint_range(0.0, 1.5) = 0.0;
uniform float stripe_mode : hint_range(0.0, 1.0) = 0.0;
uniform float emission_strength : hint_range(0.0, 2.0) = 0.08;

varying vec3 local_pos;

float hash3(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float v_grad = clamp((local_pos.y + 0.36) / 0.72, 0.0, 1.0);
	float ridge_noise = sin(local_pos.x * 16.0 + local_pos.z * 11.0) * 0.025;
	vec3 base_col = mix(color_bottom.rgb, color_top.rgb, clamp(v_grad + ridge_noise, 0.0, 1.0));

	if (stripe_mode > 0.5) {
		float spiral = sin((local_pos.x * 7.5 + local_pos.y * 9.5 + local_pos.z * 5.0) * 3.14159);
		float stripe_mask = smoothstep(0.18, 0.38, spiral);
		base_col = mix(base_col, stripe_color.rgb, stripe_mask * 0.88);
	}

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float inv_ndotv = 1.0 - ndotv;
	float fresnel = inv_ndotv * inv_ndotv;

	float sparkle = 0.0;
	if (sparkle_strength > 0.01) {
		vec3 cell = floor(local_pos * 24.0);
		float h = hash3(cell);
		sparkle = step(0.90, h) * (0.45 + 0.55 * fresnel) * sparkle_strength;
	}

	vec3 shaded = mix(base_col, rim_color.rgb, clamp(fresnel * rim_strength, 0.0, 0.75));
	ALBEDO = shaded;
	METALLIC = metallic_val;
	ROUGHNESS = clamp(roughness_val - sparkle * 0.12, 0.05, 1.0);
	SPECULAR = 0.72;
	EMISSION = base_col * emission_strength + rim_color.rgb * (fresnel * rim_strength * 0.24) + vec3(sparkle * 0.85);
}
