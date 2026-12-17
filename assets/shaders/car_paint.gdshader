shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color;
uniform vec4 group_color : source_color = vec4(0.98, 0.45, 0.09, 1.0);
uniform vec4 role_color : source_color = vec4(0.22, 0.74, 0.97, 1.0);
uniform float tint_white_body = 0.0;
uniform float star_level = 1.0; // 1.0, 2.0 ou 3.0
uniform float hit_flash = 0.0;
uniform float charred = 0.0;

void fragment() {
	vec3 tex_col = texture(albedo_tex, UV).rgb;
	float cmax = max(tex_col.r, max(tex_col.g, tex_col.b));
	float cmin = min(tex_col.r, min(tex_col.g, tex_col.b));
	float chroma = cmax - cmin;
	float luma = dot(tex_col, vec3(0.299, 0.587, 0.114));

	// Detecta somente a lataria pintada (preserva vidros #606078, pneus #303030 e faróis #f0f0f0)
	float is_sat_paint = smoothstep(0.14, 0.24, chroma);
	float is_white_paint = tint_white_body * smoothstep(0.68, 0.76, luma) * (1.0 - smoothstep(0.92, 0.97, luma)) * (1.0 - smoothstep(0.10, 0.18, chroma));
	float paint_mask = clamp(max(is_sat_paint, is_white_paint), 0.0, 1.0);

	// Preserva o sombreado original da textura ao repintar na cor do Grupo
	float shade = clamp(luma * 1.25 + 0.22, 0.36, 1.15);
	vec3 repainted = group_color.rgb * shade;

	// Leve poeira Mad Max em 1★; mais vivo em 2★; toque dourado lendário em 3★
	vec3 dust_col = vec3(0.45, 0.33, 0.24);
	float star_t = clamp((star_level - 1.0) * 0.5, 0.0, 1.0); // 0.0 (1★), 0.5 (2★), 1.0 (3★)
	repainted = mix(mix(repainted, dust_col, 0.16), repainted * 1.12, star_t);

	vec3 final_albedo = mix(tex_col, repainted, paint_mask);
	float rough = mix(0.76, mix(0.74, 0.22, star_t), paint_mask);
	float metal = mix(0.18, mix(0.22, 0.86, star_t), paint_mask);
	vec3 emit = vec3(0.0);

	// 2★: leve destaque metálico; 3★: reflexo Fresnel dourado + pulso energético da Facção/Classe
	float ndotv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fres = pow(1.0 - ndotv, 2.5);
	if (star_level >= 2.5) {
		vec3 gold = vec3(1.0, 0.83, 0.26);
		final_albedo = mix(final_albedo, mix(final_albedo, gold, 0.30), paint_mask * 0.65);
		float pulse = 0.82 + 0.18 * sin(TIME * 3.5);
		emit += (gold * 0.58 + role_color.rgb * 0.28) * fres * pulse * (0.45 + 0.55 * paint_mask);
	} else if (star_level >= 1.5) {
		emit += role_color.rgb * fres * 0.18 * paint_mask;
	}

	// Flash de impacto e escurecimento ao ser destruído
	if (hit_flash > 0.01) {
		final_albedo = mix(final_albedo, vec3(1.0, 0.96, 0.88), hit_flash * 0.7);
		emit += vec3(0.95, 0.88, 0.72) * hit_flash * 0.85;
	}
	if (charred > 0.01) {
		final_albedo = mix(final_albedo, vec3(0.07, 0.06, 0.06), charred);
		rough = mix(rough, 0.96, charred);
		metal = mix(metal, 0.05, charred);
		emit *= (1.0 - charred);
	}

	ALBEDO = final_albedo;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = emit;
}
