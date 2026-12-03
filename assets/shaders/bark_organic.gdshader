shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo_a : source_color = vec4(0.42, 0.25, 0.14, 1.0);
uniform vec4 albedo_b : source_color = vec4(0.28, 0.15, 0.08, 1.0);
uniform vec4 rim_color : source_color = vec4(0.75, 0.56, 0.36, 1.0);
uniform float roughness_val : hint_range(0.05, 1.0) = 0.55;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.04;
uniform float grain_scale = 7.5;
uniform float groove_strength = 0.35;

varying vec3 local_pos;

float hash2(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash2(i);
	float b = hash2(i + vec2(1.0, 0.0));
	float c = hash2(i + vec2(0.0, 1.0));
	float d = hash2(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float ang = atan(local_pos.x, local_pos.z);
	float warp = value_noise(vec2(ang * 2.2, local_pos.y * 2.4)) * 0.65;
	float grain = value_noise(vec2(ang * 3.8 + warp, local_pos.y * grain_scale));
	float fine = value_noise(vec2(ang * 9.5 + local_pos.y * 1.5, local_pos.y * grain_scale * 2.2));
	float ridge = clamp(sin((ang * 5.0 + grain * 2.8 + local_pos.y * 2.4) * 3.14159) * 0.5 + 0.5, 0.0, 1.0);
	float bark_h = mix(grain, ridge, 0.52) * 0.78 + fine * 0.22;

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndotv, 2.5);

	vec3 base_col = mix(albedo_b.rgb, albedo_a.rgb, clamp(bark_h * 1.15, 0.0, 1.0));
	ALBEDO = mix(base_col, rim_color.rgb, rim * 0.24);
	METALLIC = metallic_val;
	ROUGHNESS = clamp(roughness_val + (1.0 - ridge) * 0.14, 0.05, 1.0);
	SPECULAR = 0.42;

	vec3 grad = vec3(-dFdx(bark_h), -dFdy(bark_h), 0.0) * (groove_strength * 2.2);
	NORMAL = normalize(NORMAL + grad);
}
