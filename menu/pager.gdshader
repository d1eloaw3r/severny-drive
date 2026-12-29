shader_type canvas_item;
render_mode unshaded;
uniform sampler2D lcd : filter_linear,repeat_disable;
uniform int hover=-1;
uniform int held=-1;
uniform float pulse=0.;
uniform float change=0.;
uniform vec2 glance;
float grain(vec2 p){
 vec3 a=fract(vec3(p.xyx)*.1031);
 a+=dot(a,a.yzx+33.33);
 return fract((a.x+a.y)*a.z);
}
float rect(vec2 p,vec2 size,float r){
 vec2 d=abs(p)-size+r;
 return length(max(d,vec2(0.)))+min(max(d.x,d.y),0.)-r;
}
float line(float d,float w){return 1.-smoothstep(w-.67,w+.67,abs(d));}
float inside(float d){return 1.-smoothstep(-.69,.69,d);}
vec3 rubber(vec2 p, vec2 h, float radius, vec3 base, vec3 bg, float grainy){
 float sd=rect(p,h,radius);
 float highlight=-normalize(p/h+vec2(.0001)).y;
 float curve=smoothstep(-14.,-1.,sd);
 vec3 c=base*(1.-curve*.61)+vec3(.11,.12,.14)*(highlight*.81+.29)*curve;
 c+=vec3(.18,.19,.22)*line(sd+4.,1.4)*max(0.,highlight);
 c+=vec3(.16,.095,.044)*line(sd+2.,.84)*max(0.,-p.x/h.x);
 c+=grainy*(.047+.05*curve);
 return mix(bg,c,inside(sd));
}
void fragment(){
 // Body coordinates, independent of resolution and tilt.
 vec2 p=UV*vec2(810.,502.)-vec2(80.,70.);
 vec2 q=p-vec2(324.,177.);
 float bezel=rect(p-vec2(324.,125.),vec2(283.,82.),8.);
 vec3 amber=vec3(1.,.485,.072);
 float casing=rect(q,vec2(321.,169.),33.);
 float bottom=rect(q-vec2(0.,15.),vec2(315.,161.),28.);
 float clip=rect(p-vec2(196.,16.),vec2(162.,21.),13.);
 float lip=rect(p-vec2(192.,346.),vec2(132.,13.),8.);
 float silhouette=min(min(clip,lip),min(casing,bottom));
 float shade=rect(q-vec2(5.,29.),vec2(328.,178.),45.);
 float alpha=.81*exp(-max(0.,shade)*.047);
 float noise=grain(floor(p*1.52))-.5;
 float wear=grain(floor(p*.62))-.5;
 vec3 c=vec3(.009,.011,.016);
 vec3 base=vec3(.102,.112,.129);
 c=rubber(q-vec2(0.,15.),vec2(315.,161.),28.,base*.43,c,noise);
 c=rubber(p-vec2(192.,346.),vec2(132.,13.),8.,base*.95,c,noise);
 c=rubber(q,vec2(321.,169.),33.,base,c,noise);
 if(casing<0.){
  float seam=rect(q,vec2(312.,160.),24.);
  c*=1.-line(seam,1.3)*.65;
  c+=line(seam+2.2,.7)*.049;
  c+=vec3(.067,.038,.011)*exp(-length((p-vec2(155.,30.))*vec2(.004,.013)));
  c+=vec3(.026,.058,.103)*exp(-length((p-vec2(539.,-35.))*vec2(.007,.013)));
  c+=wear*.02;
  float inset=rect(p-vec2(324.,125.),vec2(301.,99.),13.);
  c*=1.-.7*line(inset,1.6);
  c+=line(inset-2.,1.)*.063;
  c+=max(0.,(p.y-192.)*.003)*line(inset+3.,1.)*.24;
  float edge=smoothstep(-5.,3.,bezel);
  c=mix(c,vec3(.022,.021,.022)+.18*smoothstep(182.,227.,p.y)+noise*.05,inside(bezel-6.));
  vec2 uv=(p-vec2(44.,46.))/vec2(560.,158.);
  vec2 texel=vec2(168.,46.);
  vec2 cell=uv*texel;
  // Keep the LCD pixels square. Only filter the single display pixel crossing a cell edge.
  vec2 boundary=floor(cell+.5);
  vec2 footprint=clamp(fwidth(cell),vec2(.03),vec2(1.));
  vec2 sample_cell=boundary+clamp((cell-boundary)/footprint,vec2(-.5),vec2(.5));
  float ink=texture(lcd,sample_cell/texel).r;
  float grid=cos(cell.x*6.283)+cos(cell.y*6.283);
  float light=1.05-.35*edge-.06*uv.y-.19*length(uv-.5)+.012*noise-.013*grid;
  float hot=exp(-uv.y*5.)+.72*exp((uv.y-1.)*7.);
  vec3 panel=amber*light+vec3(.073,.128,.045)*hot+.032*pulse*amber;
  panel=mix(panel,vec3(.075,.035,.01),ink*(1.-change*.18));
  panel+=.022*exp(-abs(uv.x+.14*uv.y-.64-glance.x*.06)*13.)+.006*wear;
  c=mix(c,panel,inside(bezel));
  float lower=rect(p-vec2(324.,282.),vec2(301.,51.),14.);
  c*=1.-.72*line(lower,1.1);
  c+=line(lower+2.,.87)*.045;
  float badge=rect(p-vec2(179.,298.),vec2(135.,26.),6.);
  c*=1.-.45*inside(badge);
  c+=line(badge,1.25)*.13;
  for(int i=0;i<2;i++){
   vec2 r=p-vec2(114.+117.*float(i),251.);
   float socket=rect(r,vec2(43.,13.),10.);
   c*=1.-inside(socket)*.8;
   c+=line(socket-1.,.72)*.09;
   float led=rect(r,vec2(16.,4.3),4.);
   vec3 tint=i==0?vec3(.55,.65,.16)*(.31+.72*pulse):vec3(.92,.104,.038)*(.83+.12*sin(TIME*3.));
   c+=tint*(inside(led)+.42*exp(-abs(led)*.16));
  }
  float pad=rect(p-vec2(469.,282.),vec2(138.,44.),40.);
  c*=1.-.93*inside(pad);
  c+=line(pad-2.,1.)*.092;
  for(int i=0;i<3;i++){
   vec2 key=p-vec2(376.+93.*float(i),282.);
   vec2 h=vec2(i==1?52.:37.,36.);
   bool active=held==i;
   if(active)key.y-=2.;
   float shape=rect(key,h,i==1?18.:30.);
   c=rubber(key,h,i==1?18.:30.,(active?.57:1.)*base*1.27,c,noise);
   if(hover==i)c+=inside(shape)*vec3(.055,.041,.013);
   float icon;
   if(i==1){
    icon=min(rect(key-vec2(11.,-4.),vec2(2.6,8.),1.3),rect(key-vec2(2.,2.),vec2(11.,2.6),1.));
    icon=min(icon,max(abs(key.y-2.)-.74*(key.x+16.),key.x+3.));
   }else{
    if(i==2)key.x=-key.x;
    icon=max(abs(key.y)-.65*(key.x+10.),key.x-8.);
   }
   c=mix(c,vec3(.86,.724,.421)*(hover==i?1.19:.86)+wear*.12,inside(icon));
  }
 }
 c=rubber(p-vec2(196.,16.),vec2(162.,21.),13.,base*1.22,c,noise);
 // Backlight reflected by the rim and scattered into the air outside the case.
 float spill=max(0.,bezel);
 float bounce=.32*exp(-spill*.147)+.19*exp(-spill*.033)+.087*exp(-spill*.016);
 float exposed=smoothstep(-1.,1.,bezel);
 float air=(1.-inside(silhouette))*(1.-smoothstep(8.,62.,silhouette));
 c+=amber*bounce*exposed*(1.+.13*pulse);
 alpha=max(alpha,air*.84*exp(-spill*.01));
 alpha=mix(alpha,1.,inside(silhouette));
 COLOR=vec4(c,alpha);
}
