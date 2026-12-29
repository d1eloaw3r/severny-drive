shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D cluster : filter_linear, repeat_disable;
varying vec2 face;
void vertex(){
	// The separate faces share a plane tilted 15 degrees towards the driver.
	face=(vec2(VERTEX.x+.56,(1.0535-VERTEX.y)/.966))*vec2(2.5,4000./416.);
}
void fragment(){
	// Prefilter small ticks viewed obliquely from the passenger seat.
	vec2 dx=dFdx(face)*.30;
	vec2 dy=dFdy(face)*.30;
	vec3 ink=vec3(0.);
	for(int x=-1;x<=1;x++){
		for(int y=-1;y<=1;y++){
			ink+=texture(cluster,face+float(x)*dx+float(y)*dy).rgb;
		}
	}
	ALBEDO=ink*vec3(.97,.87,.71)/9.;
}
