shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
uniform mat4 car_inverse;
uniform float wind;
uniform float lane_offset;
uniform float t;

void vertex(){
	POSITION=vec4(VERTEX.xy,1.,1.);
}

void fragment(){
	float z=textureLod(depth,SCREEN_UV,0.).x;
	vec3 ndc=vec3(SCREEN_UV*2.-1.,z);
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		ndc.z=2.*z-1.;
	#endif
	vec4 view=INV_PROJECTION_MATRIX*vec4(ndc,1.);
	vec3 ray=mat3(INV_VIEW_MATRIX)*normalize(view.xyz);
	float end=min(29.,length(view.xyz)/max(.00001,view.w));
	// Start outside the bonnet and stop at the first opaque surface.
	if(end<2.1) discard;
	vec3 eye=(car_inverse*vec4(CAMERA_POSITION_WORLD,1.)).xyz;
	vec3 dir=mat3(car_inverse)*ray;
	if(dir.z>-.21) discard;
	float jitter=fract(52.982*fract(dot(FRAGCOORD.xy,vec2(.06711,.00584))));
	float stride=(end-2.1)/12.;
	float transmit=1.;
	float glow=0.;
	// Street lamps scatter in the same snow just beyond the village sign.
	float town=smoothstep(682.,718.,-CAMERA_POSITION_WORLD.z);
	float sodium=0.;
	for(int i=0;i<12;i++){
		float dist=2.1+(float(i)+jitter)*stride;
		vec3 p=eye+dir*dist;
		vec3 v=CAMERA_POSITION_WORLD+ray*dist;
		float forward=max(.01,-p.z-1.6);
		// Animated sheets of lifted powder with a faster, low layer.
		vec2 uv=vec2(v.x*.039+t*.325+v.z*.008,v.z*.074+v.y*.35-t*.072);
		float billow=textureLod(grain,uv,2.).r;
		vec2 low=vec2(v.x*.088+t*.927,v.y*.86+v.z*.192-t*.133);
		float roll=textureLod(grain,low+billow*.08,1.65).r;
		float height=1.-smoothstep(.15,1.05+billow*1.25,p.y);
		float dust=.62+.72*smoothstep(.21,.81,billow)+.5*roll*height;
		// Blown snow builds up farther down the beam. Leave the near tracks readable.
		// The exposed road supplies most of the powder. Trees shelter the verge.
		float open_road=1.-smoothstep(3.35,8.35,abs(p.x+lane_offset));
		float density=wind*(.005+open_road*(.021+.019*height))*dust*smoothstep(.04,4.2,forward);
		density+=wind*open_road*.064*(1.-smoothstep(.08,.72,p.y))*smoothstep(.27,.75,roll);
		// Backscatter peaks under the cutoff. Fine airborne powder catches
		// stray light higher up, with no emission beyond the headlight field.
		float side=abs(p.x-.026*forward)/(1.31+forward*.74);
		float spill=exp(-1.82*side*side);
		float above=max(0.,p.y-.61)/(.47+.194*forward);
		float light=spill*(.78*exp(-1.87*above*above)+.22*exp(-.37*above*above));
		float alpha=1.-exp(-density*stride);
		glow+=.92*transmit*alpha*light*exp(-.056*forward);
		vec3 lamp=vec3(v.x-3.3,p.y-6.91,mod(v.z+15.,30.)-15.);
		sodium+=transmit*alpha*exp(-.046*dot(lamp,lamp))*town;
		transmit*=1.-alpha;
	}
	ALPHA=1.-transmit;
	ALBEDO=vec3(.002,.003,.004)+(vec3(1.,.945,.84)*glow+vec3(.69,.31,.095)*sodium)/max(.001,ALPHA);
}
