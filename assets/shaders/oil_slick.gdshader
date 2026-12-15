shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D tex : source_color;
void fragment(){
	vec4 c = texture(tex, UV);
	float t = UV.x*3.0 + UV.y*2.0 + TIME*0.15;
	vec3 irid = 0.5 + 0.5*cos(6.2831*(vec3(0.0,0.33,0.67) + t));
	vec3 col = mix(c.rgb*0.55, irid*0.35, 0.35 * c.a);
	ALBEDO = col;
	ALPHA = clamp(c.a*0.96, 0.0, 1.0);
}
