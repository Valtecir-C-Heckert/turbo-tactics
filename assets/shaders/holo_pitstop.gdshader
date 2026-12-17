shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform sampler2D tex : source_color;
uniform vec4 tint : source_color = vec4(0.45, 1.35, 0.82, 0.92);

void fragment() {
	vec4 base = texture(tex, UV);
	float dist = length(UV - vec2(0.5)) * 2.0;

	// Scanlines horizontais + anel de pulso radial saindo do centro
	float scan = 0.78 + 0.22 * sin(UV.y * 96.0 - TIME * 5.0);
	float ring_wave = fract(dist * 1.4 - TIME * 0.65);
	float pulse_ring = smoothstep(0.08, 0.0, abs(ring_wave - 0.5)) * smoothstep(1.0, 0.2, dist);

	vec3 col = base.rgb * tint.rgb * scan + vec3(0.25, 1.0, 0.55) * pulse_ring * 0.85;
	float alpha = clamp((base.a + pulse_ring * 0.55) * tint.a, 0.0, 1.0);

	ALBEDO = col;
	ALPHA = alpha;
}
