shader_type canvas_item;

uniform vec4 glow_color : source_color = vec4(1.0, 0.92, 0.72, 1.0);
uniform float gloss_strength : hint_range(0.0, 0.5) = 0.22;
uniform float glow_strength : hint_range(0.0, 0.5) = 0.16;
uniform float hover_boost : hint_range(0.0, 1.0) = 0.0;
uniform float corner_soft = 0.12;

void fragment() {
	vec2 d = min(UV, vec2(1.0) - UV);
	float edge_dist = min(d.x, d.y);

	// Subtle curved glossy top dome shine
	float x_pill = smoothstep(0.04, 0.18, UV.x) * smoothstep(0.96, 0.82, UV.x);
	float top_dome = smoothstep(0.42, 0.04, UV.y) * x_pill;
	float spec_dot = exp(-pow((UV.x - 0.18) * 10.0, 2.0) - pow((UV.y - 0.22) * 14.0, 2.0));

	// Subtle breathing rim illumination around the inner edge
	float rim_mask = 1.0 - smoothstep(0.0, max(corner_soft * 0.55, 0.015), edge_dist);
	float pulse = 0.85 + 0.15 * sin(TIME * 2.2) + hover_boost * 0.45;

	float gloss_a = (top_dome * gloss_strength + spec_dot * gloss_strength * 0.65) * (1.0 + hover_boost * 0.35);
	float rim_a = rim_mask * glow_strength * pulse;
	float out_a = clamp(gloss_a + rim_a, 0.0, 0.55);

	vec3 gloss_rgb = vec3(1.0, 0.98, 0.95);
	vec3 out_rgb = mix(gloss_rgb, glow_color.rgb, clamp(rim_a / max(out_a, 0.001), 0.0, 1.0));
	COLOR = vec4(out_rgb, out_a);
}
