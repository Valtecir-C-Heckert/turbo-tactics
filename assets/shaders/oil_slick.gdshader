shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform sampler2D tex : source_color;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 0.96);

void fragment() {
	vec4 base = texture(tex, UV);

	// Reflexo iridescente (roxo/petróleo/verde) variando com o ângulo de visão + ondulação lenta
	float ndotv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fres = pow(1.0 - ndotv, 1.5);
	float phase = fres * 2.4 + UV.x * 2.6 + UV.y * 2.1 + sin(UV.x * 8.0 + TIME * 0.5) * 0.25 + TIME * 0.12;

	// Paleta petróleo: roxo escuro, azul-petróleo e verde-esmeralda
	vec3 irid = 0.5 + 0.5 * cos(6.28318 * (vec3(0.72, 0.45, 0.18) + phase));
	vec3 oil_dark = base.rgb * vec3(0.18, 0.18, 0.22);
	float sheen = (0.28 + fres * 0.58) * smoothstep(0.25, 0.85, base.a);

	ALBEDO = mix(oil_dark, irid * 0.62, sheen) * tint.rgb;
	ALPHA = clamp(base.a * tint.a, 0.0, 1.0);
}
