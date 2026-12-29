shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,cull_disabled,fog_disabled;
uniform mat4 world_to_car;
uniform float lamps=0.;
varying vec3 tint;
varying float strength;
void vertex(){
 vec4 seed=INSTANCE_CUSTOM;
 float fall=.81+.93*seed.w;
 float t=TIME+seed.z*90.;
 vec3 p=vec3(mod(seed.x*24.+TIME*.49+.16*sin(t*1.7),24.)-12.,
	 mod(seed.y*10.-TIME*fall,10.),seed.z*18.6-11.65+.13*cos(t*1.3));
 float near_cam=1.-smoothstep(.15,2.1,distance(CAMERA_POSITION_WORLD,p));
 float scale=(.014+pow(seed.w,4.)*.037)*(1.+near_cam*3.1);
 vec4 eye=VIEW_MATRIX*vec4(p,1.);
 vec2 streak=vec2(VERTEX.x-.42*VERTEX.y,VERTEX.y*1.36);
 eye.xy+=streak*scale;
 POSITION=PROJECTION_MATRIX*eye;
 vec3 warm=vec3(-1.83,4.65,-4.25)-p;
 vec3 lit=vec3(1.,.61,.26)*1.61*exp(-dot(warm,warm)*.082);
 // Snow catches the same dipped beams as the airborne mist, with weaker spill outside.
 vec3 local=(world_to_car*vec4(p,1.)).xyz;
 float reach=max(0.,-local.z-2.148);
 vec2 path=vec2(abs(local.x-.066*reach)-.637,local.y-.62+.067*reach);
 vec2 spread=path/(vec2(.072,.048)+reach*vec2(.184,.088));
 float core=exp(-dot(spread,spread));
 float spill=exp(-dot(path,path)/(.16+.21*reach*reach));
 float cone=(1.34*core+.59*spill)*smoothstep(.0,.28,reach);
 tint=vec3(.50,.58,.73)+lit+lamps*cone*vec3(1.6,1.63,1.65);
 strength=(.37+.59*seed.w)*(1.-near_cam*.78)*smoothstep(.07,.22,p.y);
}
void fragment(){
 vec2 d=UV-.5;
 ALBEDO=tint;
 ALPHA=strength*exp(-dot(d,d)*15.);
}
