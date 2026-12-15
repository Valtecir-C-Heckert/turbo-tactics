shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform sampler2D tex : source_color;
uniform vec4 tint : source_color = vec4(0.5, 1.3, 0.8, 0.9);
void fragment(){
	vec4 c = texture(tex, UV);
	float scan = 0.75 + 0.25*sin(UV.y*90.0 - TIME*4.0);
	float pulse = 0.8 + 0.2*sin(TIME*3.0 - length(UV-0.5)*14.0);
	ALBEDO = c.rgb * tint.rgb * scan * pulse;
	ALPHA = clamp(c.a * tint.a, 0.0, 1.0);
}
