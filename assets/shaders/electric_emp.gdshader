shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform vec4 tint : source_color = vec4(0.25, 0.88, 1.45, 0.95);
uniform float intensity = 1.0;
uniform float speed = 10.0;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void fragment() {
	float ndotv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.2);

	// Arcos elétricos animados cruzando a superfície do domo / lâmina
	float wave1 = sin(UV.x * 36.0 + TIME * speed + sin(UV.y * 18.0 - TIME * 7.0) * 2.2);
	float wave2 = sin(UV.y * 28.0 - TIME * (speed * 0.8) + cos(UV.x * 22.0 + TIME * 5.0) * 2.0);
	float bolt_a = smoothstep(0.88, 0.995, abs(wave1 * wave2));

	float band = smoothstep(0.90, 1.0, sin((UV.y + UV.x * 0.5) * 42.0 - TIME * (speed * 1.3)));
	float flicker = 0.82 + 0.18 * hash21(vec2(floor(TIME * 24.0), floor(UV.y * 12.0)));

	float energy = (fresnel * 0.85 + bolt_a * 1.45 + band * 0.55) * flicker * intensity;
	vec3 hot_core = mix(tint.rgb, vec3(0.88, 0.98, 1.0), clamp(bolt_a * 0.85, 0.0, 1.0));

	ALBEDO = hot_core * energy;
	ALPHA = clamp((fresnel * 0.72 + bolt_a * 0.95 + band * 0.35) * tint.a * intensity, 0.0, 1.0);
}
