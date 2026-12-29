shader_type spatial;
render_mode cull_disabled;
uniform bool glass=false;
uniform bool chrome=false;
uniform vec3 base : source_color=vec3(.009,.01,.012);
varying vec3 pos;
void vertex(){pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 vec3 n=normalize(NORMAL);
 if(dot(VIEW,n)<0.)n=-n;
 NORMAL=n;
 float rim=pow(1.-clamp(dot(n,VIEW),0.,1.),3.);
 vec3 r=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,n);
 float sky=smoothstep(-.08,.72,r.y);
 float line=exp(-abs(r.y-.15)*8.);
 vec3 refl=vec3(.071,.091,.119)*(sky*.69+.61*line+.26);
 float building=smoothstep(.12,.33,r.y)*(1.-smoothstep(.49,.6,r.y));
 float panes=smoothstep(.12,.51,sin(r.x*41.+r.z*15.))*.37;
 refl+=vec3(.165,.102,.049)*panes*building;
 vec3 dir=normalize(vec3(-1.83,4.65,-4.25)-pos);
 float d=length(r-dir);
 refl+=vec3(1.,.58,.22)*(.93*exp(-d*19.)+.37*exp(-d*4.));
 refl+=vec3(.53,.68,1.)*exp(-length(r-normalize(vec3(4.,4.,.7)-pos))*7.);
 // Sky and a strip of sodium-lit flats on the opposite side of the courtyard.
 if(r.z>.15){
  vec2 facade=pos.xy+(15.-pos.z)*r.xy/r.z;
  vec2 pane=fract(facade/vec2(3.1,2.7));
  float window=(1.-smoothstep(.16,.29,abs(pane.x-.53)))*(1.-smoothstep(.19,.28,abs(pane.y-.47)));
  float floor_light=step(.63,fract(sin(dot(floor(facade/vec2(3.1,2.7)),vec2(87.21,132.14)))*758.));
  refl+=mix(vec3(.29,.39,.56),vec3(.69,.46,.24),floor_light)*(.29+.46*floor_light)*window*smoothstep(.04,.31,r.y)*(1.-smoothstep(.51,.81,r.y));
 }
 float fade=smoothstep(.04,.58,pos.y);
 // Reflections of the snow-covered lane in the grille and window surrounds.
 float ground=1.-smoothstep(-.46,.01,r.y);
 vec3 snow=vec3(.265,.316,.391)*ground;
 EMISSION=(refl+snow*.19)*((glass?.29:.145)+rim*1.81)*fade;
 ROUGHNESS=glass?.2:.176;
 SPECULAR=.072;
 METALLIC=.18;
 ALBEDO=glass?vec3(.016,.022,.03):base;
 if(chrome){
  EMISSION=(refl*1.54+snow*.85)*fade;
  ROUGHNESS=.23;
  ALBEDO=vec3(.27,.29,.32);
  METALLIC=.82;
 }
}
