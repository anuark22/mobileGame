shader_type canvas_item;

uniform vec4 color_a : source_color = vec4(0.96, 0.72, 0.24, 1.0);
uniform vec4 color_b : source_color = vec4(0.99, 0.88, 0.48, 1.0);
uniform float stripe_count = 10.0;
uniform float scroll_speed = 0.45;

void fragment() {
	float phase = (UV.x * stripe_count + UV.y * 1.6 - TIME * scroll_speed) * 6.28318;
	float band = smoothstep(-0.18, 0.18, sin(phase));
	vec3 col = mix(color_a.rgb, color_b.rgb, band);

	// Glossy top candy shine bar
	float top_shine = smoothstep(0.45, 0.08, UV.y) * 0.30;
	col = clamp(col + vec3(top_shine), vec3(0.0), vec3(1.0));

	// Subtle bottom depth shade
	float bot_shade = smoothstep(0.65, 1.0, UV.y) * 0.16;
	col *= (1.0 - bot_shade);

	COLOR = vec4(col, 1.0);
}
