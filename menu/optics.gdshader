shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen : hint_screen_texture,filter_linear_mipmap,repeat_disable;
uniform vec2 left;
uniform vec2 right;
uniform vec2 power;
uniform vec2 sodium;
uniform vec2 porch;
uniform sampler2D mist : filter_linear_mipmap,repeat_enable;
uniform mat3 lens_basis;
uniform vec3 eye;
uniform float tan_half_fov;
uniform float metering;
uniform float lamps=0.;
uniform float rush=0.;
float random(vec2 p){
 vec3 a=fract(vec3(p.xyx)*.1031);
 a+=dot(a,a.yzx+33.33);
 return fract((a.x+a.y)*a.z);
}
// Follow the viewing ray through successive sections of both beams in
// vehicle space. Density moves with the wind, independently of camera motion.
vec3 beams(vec2 d,vec2 a,vec2 b,float jitter){
 if(d.y<min(a.y,b.y)-.16 || d.x<min(a.x,b.x)-.24) return vec3(0.);
 vec3 ray=lens_basis*vec3(d*vec2(1.,-1.)*2.*tan_half_fov,-1.);
 float depth=-2.148-eye.z;
 float haze=0.;
 // Stagger the samples to keep the near-field haze smooth.
 const int steps=24;
 for(int i=0;i<steps;i++){
  float t=(float(i)+jitter)/float(steps);
  float z=depth*t*t;
  vec3 p=eye+ray*((depth-z)/max(.01,ray.z));
  vec2 width=vec2(.072,.048)+z*vec2(.184,.088);
  vec2 x=(p.x-vec2(-.637,.637)-z*.066)/width.x;
  float y=(p.y-.62+.067*z)/width.y;
  vec2 density=exp(-1.9*(x*x+y*y))+.096*exp(-.51*(x*x+y*y));
  vec2 uv=vec2(p.x+.34*p.z+TIME*.43,p.y+.51*p.z);
  float veil=textureLod(mist,uv*.077,1.).r;
  float wisp=textureLod(mist,(uv+vec2(TIME*.13,.0))*.29,1.5).r;
  float fog=.38+veil*veil*1.78+wisp*.25;
  float fade=smoothstep(.0,.24,p.y)*(1.-smoothstep(3.2,5.6,z));
  float phase=dot(density,vec2(.65,.78)+.35*power);
  haze+=phase*fog*fade*(2.*t*depth/float(steps))/(.78+z);
 }
 return vec3(.79,.88,1.)*haze*.61;
}
// The atmospheric halo stays on the lamp. The broader veiling glare grows
// only when the camera moves into the reflector's hot spot.
float scattering(vec2 p){
 float r=length(p);
 return .78*exp(-r*88.)+.38*exp(-r*25.)+.11*exp(-r*8.);
}
vec3 headlamp(vec2 p, float energy){
 float r=length(p*vec2(.91,1.06));
 float direct=energy*energy;
 float core=1.28*exp(-r*r*1220.)+.64*exp(-r*29.);
 float fog=.318*exp(-r*15.)+.048*exp(-r*5.2);
 float smear=exp(-abs(p.y+.017*p.x)*290.-abs(p.x)*6.);
 float ray=exp(-abs(p.x+.29*p.y)*365.-abs(p.y)*19.);
 vec3 white=vec3(.94,.976,1.);
 return white*(core*(.24+.67*energy)+(.135*smear+.085*ray)*energy)
       +vec3(.69,.831,1.)*fog*(.27+.29*energy+.38*direct);
}
vec3 ghost(vec2 p,vec2 light){
 float ring=abs(length(p+light*.57)-.043);
 float glint=length(p+light*.86);
 return vec3(.38,.57,.53)*(.068*exp(-ring*184.)+.106*exp(-glint*62.))+
 vec3(.36,.19,.12)*.17*exp(-length(p-light*.43)*18.);
}
void fragment(){
 vec2 ratio=vec2(SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x,1.);
 vec2 d=(SCREEN_UV-.5)*ratio;
 float field=dot(d,d);
 // Small radial distortion. All projected lamps use the very same coordinates.
 vec2 uv=.5+(SCREEN_UV-.5)*(.984+.016*field);
 // Soften to a lower resolution sensor grid, leaving the pager on its own layer.
 vec2 sensor=vec2(854.,480.);
 vec2 cell=uv*sensor;
 uv+=.30*(smoothstep(.10,.90,fract(cell))-fract(cell))/sensor;
 d=(uv-.5)*ratio;
 float softness=smoothstep(.15,.83,field)+1.-smoothstep(.16,.66,uv.y);
 vec2 shift=(uv-.5)*(.00067+.00148*field);
 float lod=.62+.73*softness+3.3*rush;
 vec3 c=textureLod(screen,uv,lod).rgb;
 c.r=textureLod(screen,uv+shift,lod).r;
 c.b=textureLod(screen,uv-shift,lod).b;
 vec3 diffusion=textureLod(screen,uv,2.38).rgb;
 vec3 halo=textureLod(screen,uv,4.78).rgb;
 c=mix(c,diffusion,.075+.14*softness);
 float peak=max(c.r,max(c.g,c.b));
 float exposure=1.044-.18*smoothstep(.68,3.2,metering);
 // Softer chroma than luma and a slight edge overshoot on high contrast objects.
 vec3 detail=c-diffusion;
 c+=.31*(vec3(dot(detail,vec3(.30,.59,.11)))-detail)+detail*.087;
 c*=mix(vec3(.44,.49,.59),vec3(.83,.79,.74),smoothstep(.25,1.,peak))*exposure;
 c+=diffusion*smoothstep(.29,.83,diffusion.r)*.15;
 c+=max(halo-.16,vec3(0.))*vec3(.25,.16,.12);
 c=max(vec3(0.),c-vec3(.012,.012,.014));
 vec2 l=(left-.5)*ratio;
 vec2 r=(right-.5)*ratio;
 if(lamps>0.){
  vec3 glare=beams(d,l,r,random(floor(FRAGCOORD.xy)));
  glare+=headlamp(d-l,power.x)+headlamp(d-r,power.y);
  glare+=power.x*ghost(d,l)+power.y*ghost(d,r);
  // Bloom spreads out from the near lens as focus falls behind the dolly.
  glare+=vec3(.78,.89,1.)*rush*1.34*exp(-length(d-r)*mix(13.,2.2,rush));
  c+=lamps*glare;
 }
 vec2 q=(uv-sodium)*ratio;
 float star=exp(-abs(q.x+.34*q.y)*348.-abs(q.y)*14.);
 c+=vec3(1.,.51,.117)*(.94*scattering(q)+.24*exp(-length(q)*8.)+.16*star);
 c+=vec3(1.,.6,.27)*.62*scattering((uv-porch)*ratio*1.34);
 c*=1.-.58*smoothstep(.06,1.04,field);
 // Soft shoulder into white, preserving a bright centre in both lamps.
 vec3 top=max(c-.77,vec3(0.));
 c=min(c,vec3(.77))+.23*(1.-exp(-top/.23));
 float tick=floor(TIME*24.);
 float noise=random(floor(FRAGCOORD.xy)+tick)-.5;
 float coarse=random(floor(FRAGCOORD.xy*.52)+tick)-.5;
 float dark=1.-smoothstep(.04,.31,c.g);
 vec2 blocks=floor(uv*sensor*.28);
 vec2 chroma=vec2(random(blocks+tick),random(blocks-tick+37.))-.5;
 c+=vec3(chroma.x,-.32*(chroma.x+chroma.y),chroma.y)*dark*.016;
 c+=(noise*.030+coarse*.047)*(.56+.44*smoothstep(.01,.12,c.g));
 COLOR=vec4(c,1.);
}
