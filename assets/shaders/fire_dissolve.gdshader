shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform sampler2D tex : source_color;
uniform vec4 tint : source_color = vec4(1.2, 0.95, 0.8, 0.9);
float h(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p){ vec2 i=floor(p); vec2 f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(h(i),h(i+vec2(1,0)),f.x), mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x), f.y); }
void fragment(){
	vec2 uv = UV;
	float flick = n(uv*5.0 + vec2(0.0, -TIME*1.8));
	vec4 c = texture(tex, uv + (flick-0.5)*0.04);
	float heat = smoothstep(0.25, 0.85, c.a * (0.6 + flick*0.7));
	vec3 col = mix(vec3(0.9,0.2,0.02), vec3(1.0,0.85,0.35), heat) * tint.rgb;
	ALBEDO = col;
	ALPHA = clamp(c.a * heat * tint.a * 1.2, 0.0, 1.0);
}
