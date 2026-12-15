shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color = vec4(0.3, 0.8, 1.6, 1.0);
void fragment(){
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	float arcs = smoothstep(0.92, 1.0, sin(UV.x*40.0 + TIME*12.0)*sin(UV.y*30.0 - TIME*9.0));
	ALBEDO = tint.rgb * (fres + arcs*1.5);
	ALPHA = clamp(fres*0.7 + arcs, 0.0, 1.0) * tint.a;
}
