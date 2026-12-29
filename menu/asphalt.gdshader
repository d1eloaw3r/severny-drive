shader_type spatial;
render_mode unshaded;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec2 pivot;
uniform float lamps=0.;
varying vec2 world;
void vertex(){world=VERTEX.xz;}
float softbox(vec2 d,vec2 size,float blur){
 return 1.-smoothstep(-.12,blur,length(max(abs(d)-size,vec2(0.))));
}
void fragment(){
 vec2 p=world;
 float a=texture(grain,p*.051).r;
 float b=texture(grain,p*.31).r;
 float c=texture(grain,p*1.24).r;
 float grit=texture(grain,p*4.).r;
 float rough=a*.26+b*.32+c*.29+grit*.13;
 float rut=abs(abs(p.y-4.57+.042*sin(p.x*3.1))-.78);
 float snow=smoothstep(.32,.67,rough+.10*a-.18*exp(-rut*rut*18.)+.31*smoothstep(5.37,6.35,p.y));
 snow=max(snow,smoothstep(2.7,3.8,-p.y+rough*.5));
 float wet=1.-smoothstep(.37,.54,rough);
 vec3 tint=mix(vec3(.045,.054,.072),vec3(.195,.244,.326),snow);
 vec3 orange=vec3(1.,.51,.19);
 vec2 l=p-vec2(-1.83,-4.25);
 tint+=orange*(.22+.34*snow)*exp(-dot(l,l)*.037);
 tint+=vec3(.25,.15,.077)*exp(-distance(p,vec2(-3.35,-10.))*.39);
 float shade=softbox(p-pivot,vec2(.91,2.28),.45);
 for(int i=0;i<3;i++){
  vec2 q=i==0?vec2(-2.85,-.96):(i==1?vec2(-6.02,-1.15):vec2(5.85,-.96));
  shade=max(shade,softbox(p-q,vec2(.86,1.94),.65));
 }
 float salt=clamp(.41+.95*(rough-.08)+.20*(c-.3)+.35*(grit-.5),.09,1.4);
 vec3 lit=tint*salt;
 vec2 view=CAMERA_POSITION_WORLD.xz;
 float height=CAMERA_POSITION_WORLD.y;
 vec3 white=vec3(.9,.95,1.)*lamps;
 for(int i=0;i<2;i++){
  float side=float(i*2-1);
  vec2 bulb=pivot+vec2(.637*side+.096,2.14);
  vec2 beam=p-bulb;
  float d=beam.y;
  float w=.22+.39*max(0.,d);
  float cone=(beam.x+d*(.13-.089*side)+.085*(b-.5))/w;
  float diffuse=exp(-cone*cone)*smoothstep(.11,1.83,d);
  lit+=white*diffuse*(.125+.26*snow)*salt;
  vec2 shine=p-mix(bulb,view,.62/(.62+height));
  shine.x+=(c-.5)*.51+(a-.5)*.73;
  shine.y+=(b-.5)*1.3;
  float hot=exp(-abs(shine.x)*7.3-abs(shine.y)*1.18);
  lit+=white*hot*(.31+wet*.96+grit*.18);
 }
 vec2 ref=p-mix(vec2(-1.83,-4.25),view,4.65/(4.65+height));
 lit+=orange*exp(-abs(ref.x+(b-.5)*1.6)*3.1-abs(ref.y)*.76)*(.13+.64*wet);
 lit*=1.-.91*shade;
 ALBEDO=lit;
}
