shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
uniform mat4 car_inverse;
uniform float wind;
uniform float t;
uniform sampler2D scan_Diffuse : repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D scan_nor_gl : repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D scan_Rough : repeat_enable,filter_linear_mipmap_anisotropic;
varying vec3 world;
varying vec3 local;
varying vec3 norm;
void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	local=(car_inverse*vec4(world,1.)).xyz;
	norm=MODEL_NORMAL_MATRIX*NORMAL;
}
float noise_at(vec2 p){return texture(grain,p).r;}
void fragment(){
	float d=length(local);
	float h=local.y;
	vec3 c=COLOR.rgb;
	float spec=0.;
	float wet=0.;
	vec2 tilt=vec2(0.);
	float x=abs(UV.x);
	vec2 p=world.xz;
	if(UV.y>0.5 && UV.y<1.5){
		vec2 uv=vec2(UV.x,-p.y)*.246;
		vec3 sample_color=texture(scan_Diffuse,uv).rgb;
		float rough=texture(scan_Rough,uv).r;
		tilt=texture(scan_nor_gl,uv).rg-.5;
		float a=noise_at(p*.036);
		float b=noise_at(p*.253);
		float grit=dot(sample_color,vec3(.31,.53,.16));
		float road=1.-smoothstep(3.44,4.3,x+.69*(a-.5)+.19*(b-.5));
		float ruts=noise_at(vec2(UV.x*.37,p.y*.019));
		float crust=noise_at(vec2(UV.x*.14,p.y*.052)+b*.014);
		float groove=noise_at(vec2(UV.x*2.7,p.y*.079)+.034*a);
		float wander=.068*sin(p.y*.174+sign(UV.x))+.035*sin(p.y*.286);
		float track=abs(abs(x-1.79+wander+.085*(a-.5)+.045*(ruts-.5))-.761);
		float packed=1.-smoothstep(.11,.38,track+.085*(b-.5)+.08*(groove-.5));
		float snow=.48+.095*grit+.18*crust+.11*a+.08*b;
		float cross_drift=noise_at(vec2(.021*p.x,.039*p.y+.014*p.x));
		float wheelpath=packed*(.149+.132*ruts+.081*b)*(.58+.58*smoothstep(.24,.62,cross_drift));
		wet=road*(1.-rough)*(.24+.54*packed);
		float bank=.65+.17*a+.11*b+.08*grit;
		bank*=1.-.52*smoothstep(5.4,8.2,x+.5*a)+.24*smoothstep(8.,11.,x);
		float salt=.169*(ruts-.5)+.124*(groove-.5);
		c=mix(vec3(.84,.9,1.)*bank,vec3(snow-wheelpath+salt),road);
		spec=wet*(.02+.11*abs(tilt.y));
	}
	float ahead=-local.z;
	float r=abs(local.x-.034*ahead)/max(1.,ahead);
	float field=(1.-smoothstep(.17,.96,r))*smoothstep(-2.,3.,ahead);
	field*=1.-smoothstep(.52,1.26+.126*max(0.,ahead),h);
	float cones=0.;
	for(int i=0;i<2;i++){
		float u=local.x-mix(-.641,.641,float(i))-.032*ahead;
		float width=.66+.18*max(ahead,0.);
		cones+=exp(-1.3*u*u/(width*width));
	}
	float beam=field*(.45+.322*cones)*smoothstep(0.,3.7,ahead)*(1.-smoothstep(6.,27.,d));
	vec3 light=vec3(.004,.006,.009)+vec3(1.,.947,.836)*beam*.84;
	float lamp=length(vec2(world.x-4.9,mod(world.z+15.,30.)-15.));
	float town=smoothstep(686.,720.,-world.z);
	light+=town*vec3(.84,.392,.136)*exp(-.029*lamp*lamp);
	vec3 rgb=c*light+vec3(spec)*beam;
	// Stretched sodium glints follow the wet tracks, with a noisy normal.
	float offset=mod(-world.z+15.,30.)-15.;
	float stripe=world.x-1.9-tilt.x*1.1;
	rgb+=vec3(1.,.39,.09)*wet*town*exp(-stripe*stripe*1.87-.016*offset*offset)*(.24+.83*abs(tilt.y));
	if(UV.y>1.5){
		float u=abs(norm.x)>.5 ? world.z : world.x;
		vec2 tile=vec2(u,h)/3.;
		vec2 w=abs(fract(tile)-.5);
		vec2 id=floor(tile);
		float pick=fract(sin(dot(id,vec2(134.35,27.75))+floor(world.x*.025))*4375.5);
		float pane=step(w.x,.255)*step(w.y,.237);
		float frame=step(w.x,.29)*step(w.y,.25);
		float trim=step(.013,w.x)*step(.013,abs(w.y-.12));
		vec3 wall=vec3(.093,.10,.126)*(.59+.48*noise_at(vec2(u,h)*.3)+.17*abs(norm.z));
		wall+=vec3(.21,.095,.032)*exp(-h*.33);
		wall*=1.-.24*step(.488,max(w.x,w.y));
		vec3 glass=pick<.72 ? vec3(.021,.032,.048) : mix(vec3(1.,.57,.217),vec3(.49,.74,.92),step(.954,pick));
		float curtain=.82+.17*sin(u*15.+pick*38.)+.12*noise_at(vec2(u,h)*1.5);
		glass*=curtain*(.56+.51*fract(pick*17.));
		float windows=abs(norm.x)>.5 ? 1. : step(w.x,.235)*step(.32,abs(fract(u/9.)-.5));
		rgb=mix(mix(wall,vec3(.061),frame*windows),glass,pane*trim*windows);
	}
	if(UV.y<-.1 && UV.y>-.45){
		// Reflectors return light towards the driver above the dipped beam cutoff.
		float retro=smoothstep(.15,.83,field+.33*step(1.65,h))*(1.-smoothstep(26.,55.,d));
		rgb=c*mix(.16,1.08,max(retro,smoothstep(3.,4.,h)))*smoothstep(0.,2.,ahead);
	}
	vec3 fog=vec3(.004,.008,.014);
	// Wind blows sheets of spindrift across the low beams.
	vec2 drift=vec2(world.x*.035+t*.111,world.z*.125+h*.23);
	float haze=noise_at(drift)*.78+.22*noise_at(drift*2.7+t*.061);
	float plume=smoothstep(.14,.83,haze)*wind;
	float m=1.-exp(-pow(d*(.008+.012*wind+.005*plume),1.85));
	fog+=vec3(.066,.026,.008)*town*exp(-abs(h)*.071);
	if(UV.y>1.5) m*=.84;
	if(UV.y<-.1 && h>4.) m*=.55;
	rgb=mix(rgb,fog,m);
	float veil=exp(-.06*d)*smoothstep(2.,11.,d)*field;
	rgb+=vec3(.024,.022,.019)*veil*wind*(.42+plume);
	ALBEDO=rgb;
}
