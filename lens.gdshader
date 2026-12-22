shader_type spatial;
render_mode cull_disabled;
uniform bool rear;
uniform float mode;
uniform float tail;
uniform bool stop;
uniform bool reverse_light;
varying vec3 pos;
void vertex(){pos=VERTEX;}
void fragment(){
 float x=abs(pos.x);
 float h=pos.y;
 float ridges=.85+.15*cos(h*1010.)*(1.-smoothstep(.001,.007,fwidth(h)));
 ROUGHNESS=.21;
 SPECULAR=.52;
 if(rear){
  float lip=smoothstep(.002,.009,abs(h-.779));
  float split=smoothstep(.002,.008,abs(x-.64));
  float lower=1.-smoothstep(.776,.782,h);
  float outer=smoothstep(.636,.644,x);
  float clear=(1.-outer)*(1.-lower);
  float edge=smoothstep(.001,.012,min(h-.682,.89-h));
  float mask=lip*split*edge;
  vec3 lens=mix(vec3(.29,.006,.003),vec3(.39,.44,.49),clear);
  lens=mix(lens,vec3(.46,.081,.006),outer*(1.-lower));
  float hot=exp(-length(vec2((x-mix(.56,.727,outer))*10.,(h-.732)*19.))*1.6);
  ALBEDO=lens*(.18+.82*mask)*ridges;
  float running=tail*lower*(.29+.68*hot);
  float brake=(stop?1.:0.)*lower*outer*(.55+1.6*hot);
  EMISSION=mask*ridges*(vec3(1.,.026,.009)*(running+brake)+vec3(.9,.91,.86)*clear*(reverse_light?.88:0.));
 }else{
  float outer=step(.55,x);
  float r=length(vec2(x-mix(.466,.637,outer),h-.62));
  float ring=1.-smoothstep(.003,.011,abs(r-.052));
  float bulb=1.-smoothstep(.016,.047,r);
  float indicator=smoothstep(.719,.741,x);
  float power=mode>1.5?1.:(mode>.5?outer:0.);
  ALBEDO=mix(vec3(.058,.07,.085)+vec3(.42)*ring+vec3(.16)*bulb,vec3(.41,.1,.013),indicator)*ridges;
  METALLIC=.46;
  EMISSION=vec3(1.,.945,.81)*(.06*ring+power*(1.9*bulb+.46*ring+.088))*(1.-indicator)*ridges;
 }
}