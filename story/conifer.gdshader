shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D needles : filter_linear_mipmap,repeat_enable;
uniform bool foliage;
uniform mat4 car_inverse;
uniform float wind;
varying vec3 illumination;
varying vec3 haze;
void vertex(){
	vec4 pos=MODEL_MATRIX*vec4(VERTEX,1.);
	vec3 p=(car_inverse*pos).xyz;
	float d=length(p);
	float h=max(0.,p.y);
	float ahead=-p.z;
	float r=abs(p.x-.04*ahead)/max(1.,ahead);
	float spill=(1.-smoothstep(.22,1.26,r))*smoothstep(0.,4.,ahead);
	float beam=spill*(1.-smoothstep(.69,2.1+.184*max(0.,ahead),p.y))*(1.-smoothstep(9.,32.,d));
	vec3 n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	float snow=smoothstep(.50,.89,COLOR.r);
	float ao=mix(.59,1.,COLOR.g)*mix(.53,1.,smoothstep(.1,2.4,h));
	float sky=.37+.72*max(n.y,0.)+.06*sin(pos.x*.8+pos.z*.34);
	vec3 ambient=vec3(.016,.021,.029)*sky;
	if(!foliage && COLOR.r>.44 && COLOR.r<.5) snow=.34;
	vec3 tint=mix(vec3(.17,.21,.23),vec3(.94,.955,1.),snow);
	// Snow on the shoulder reflects a little light onto the lower branches.
	float bounce=smoothstep(0.,6.,ahead)*(1.-smoothstep(10.,29.,d));
	bounce*=1.-smoothstep(1.2,6.8,h);
	vec3 reflected=vec3(.157,.153,.143)*bounce*(.48+.52*abs(n.y));
	float fade=exp(-pow((.014+.009*wind)*d,2.))*(1.-smoothstep(102.,133.,d));
	illumination=(ambient+reflected+vec3(.67,.63,.55)*beam)*ao*fade*tint;
	haze=vec3(.004,.008,.014)*(1.-fade);
}
void fragment(){
	if(foliage && texture(needles,UV).a<.45) discard;
	ALBEDO=illumination+haze;
}
