shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform sampler2D tex : source_color;
uniform vec4 tint : source_color = vec4(1.2, 0.95, 0.78, 0.92);
uniform float scroll_speed = 1.6;
uniform float distortion = 0.055;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	// Dupla rolagem de UV com ruído orgânico para fogo vivo
	vec2 uv_a = UV * 4.5 + vec2(TIME * 0.25, -TIME * scroll_speed);
	vec2 uv_b = UV * 7.5 + vec2(-TIME * 0.4, -TIME * (scroll_speed * 1.45));
	float n1 = noise2d(uv_a);
	float n2 = noise2d(uv_b);
	float turb = (n1 * 0.65 + n2 * 0.35);

	vec2 warped_uv = UV + vec2((turb - 0.5) * distortion, (n2 - 0.5) * distortion * 0.8);
	vec4 base = texture(tex, clamp(warped_uv, vec2(0.0), vec2(1.0)));

	float mask = base.a * smoothstep(0.18, 0.86, base.a * (0.62 + turb * 0.72));
	vec3 outer_col = vec3(0.95, 0.22, 0.03);
	vec3 mid_col = vec3(1.0, 0.56, 0.10);
	vec3 core_col = vec3(1.0, 0.94, 0.58);

	vec3 fire_col = mix(outer_col, mid_col, smoothstep(0.15, 0.55, mask));
	fire_col = mix(fire_col, core_col, smoothstep(0.55, 0.92, mask * (0.75 + n1 * 0.45)));

	ALBEDO = fire_col * tint.rgb;
	ALPHA = clamp(mask * tint.a * 1.18, 0.0, 1.0);
}
