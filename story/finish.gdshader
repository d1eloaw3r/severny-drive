shader_type canvas_item;
uniform sampler2D frame : hint_screen_texture,filter_linear_mipmap,repeat_disable;
uniform float t;
uniform float open_eye;
uniform float defocus;
uniform float optics;
uniform vec3 lamp;
uniform float exposure;
float hash(vec2 p){
	vec3 a=fract(vec3(p.xyx)*.1031);
	a+=dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
void fragment(){
	vec2 uv=SCREEN_UV;
	vec2 p=uv-.5;
	float r=dot(p,p);
	float blur=defocus+.86*(1.-open_eye);
	float amount=optics*(.41+.97*r);
	vec2 delta=SCREEN_PIXEL_SIZE*p*(.8+2.4*r)*optics;
	vec3 rgb=textureLod(frame,uv,blur+amount).rgb;
	rgb.r=textureLod(frame,uv+delta,blur+amount).r;
	rgb.b=textureLod(frame,uv-delta,blur+amount).b;
	vec3 small=textureLod(frame,uv,2.4).rgb;
	vec3 bloom=textureLod(frame,uv,4.).rgb;
	vec3 wide=textureLod(frame,uv,5.6).rgb;
	float y=dot(rgb,vec3(.29,.57,.14));
	float luma=dot(bloom,vec3(.29,.57,.14));
	vec3 scatter=.29*small*smoothstep(.15,.55,small.r)+.41*bloom*smoothstep(.105,.4,luma)+.16*wide;
	rgb*=.875+.16*smoothstep(.025,.34,y);
	vec2 d=(uv-lamp.xy)*vec2(1.78,1.);
	float lens=.61*exp(-length(d)*15.)+.27*exp(-abs(d.y)*316.-abs(d.x)*8.);
	scatter+=vec3(1.,.51,.155)*lamp.z*lens;
	// Mild sensor smear around practical lights. Keep the subtitles separate.
	vec2 px=SCREEN_PIXEL_SIZE;
	vec3 streak=textureLod(frame,uv+px*vec2(2.,0.),2.).rgb+textureLod(frame,uv-px*vec2(2.,0.),2.).rgb;
	scatter+=max(streak-.57,vec3(0.))*.19;
	rgb+=optics*scatter*(1.-rgb);
	rgb*=1.-.49*smoothstep(.023,.53,r);
	rgb*=exposure;
	float seed=floor(t*30.);
	float grain=hash(floor(FRAGCOORD.xy*.8)+seed)-hash(FRAGCOORD.yx-seed);
	rgb+=optics*grain*(.012+.023*smoothstep(.017,.21,y));
	// The upper lid sweeps down further than the lower one comes up.
	float crease=p.y-.092+.028*p.x;
	float upper=crease+open_eye*(.795-.49*p.x*p.x);
	float lower=-crease+open_eye*(.616-.32*p.x*p.x);
	rgb*=smoothstep(.0,.134,upper)*smoothstep(.0,.123,lower);
	COLOR=vec4(rgb,1.);
}
