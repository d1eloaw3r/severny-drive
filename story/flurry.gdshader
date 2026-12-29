shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
uniform float t;
uniform vec3 origin;
uniform float wind;
uniform vec3 velocity;
void vertex(){
	vec3 p=INSTANCE_CUSTOM.xyz;
	// Integrate an oscillating crosswind. No wind multiplier on elapsed time.
	// Velocity must be independent of spawn coordinates on every axis.
	vec3 dice=fract(vec3(INSTANCE_CUSTOM.w)*vec3(73.23,317.15,1219.71));
	float seed=INSTANCE_CUSTOM.w*6.283;
	float gust=1.36*sin(t*1.29+seed*.37)+.33*sin(t*3.1+seed);
	float dx=1.754*cos(t*1.29+seed*.37)+1.023*cos(t*3.1+seed);
	vec3 fall=vec3(-1.6-5.8*dice.y,-1.05-3.4*dice.x,.86+1.6*dice.z);
	vec3 cell=vec3(28.,8.,27.);
	vec3 pos=p*cell+fall*t+vec3(gust,.23*sin(t*2.7+seed),0.);
	vec3 a=mod(pos-origin+vec3(14.,2.,25.),cell)-vec3(14.,2.,25.);
	vec3 dir=normalize(velocity);
	float d=dot(a,dir);
	float r=abs(dot(a.xz,vec2(dir.z,-dir.x)));
	float length_fade=smoothstep(.97,2.1,d)*exp(-.081*max(0.,d-3.))*(1.-smoothstep(12.,22.,d));
	float cone=(1.-smoothstep(.15,.83,r/max(1.,d)))*(1.-smoothstep(-.38,.48+.186*d,a.y));
	length_fade*=(1.-smoothstep(11.,14.,abs(a.x)))*smoothstep(-2.,-1.25,a.y)*(1.-smoothstep(4.,6.,a.y));
	float rare=smoothstep(.948,.999,dice.x);
	float k=length_fade*(.006+.68*cone)*wind*(.19+.59*dice.z+rare*1.57);
	vec3 v=fall+vec3(dx,.62*cos(t*2.7+seed),0.)-velocity;
	vec3 side=normalize(cross(v,a));
	vec3 w=origin+a+v*VERTEX.y*(.005+.012*dice.y+rare*.009)+side*VERTEX.x*(.006+.009*dice.x+.014*rare);
	COLOR=vec4(mix(vec3(.54,.5,.46),vec3(1.,.959,.86),cone),k);
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(w,1.);
}
void fragment(){
	vec2 q=UV*2.-1.;
	float glint=exp(-5.3*q.x*q.x)*(1.-smoothstep(.07,1.,abs(q.y)));
	ALBEDO=COLOR.rgb;
	ALPHA=glint*COLOR.a;
}
