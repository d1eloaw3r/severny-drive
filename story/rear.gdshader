shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D rear : filter_linear,repeat_disable;
varying vec2 coord;
void vertex(){coord=vec2(.5-VERTEX.x/.21,.5-(VERTEX.y-1.411)/.062);}
void fragment(){
	vec2 p=coord*2.-1.;
	float fade=(1.-.42*dot(p,p))*smoothstep(-1.,-.77,p.y);
	vec3 rgb=texture(rear,coord).rgb;
	ALBEDO=(rgb*vec3(.89,.99,1.18)+vec3(.004,.006,.009))*fade;
}
