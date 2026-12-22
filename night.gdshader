shader_type canvas_item;
render_mode unshaded;
uniform sampler2D frame:hint_screen_texture,filter_linear_mipmap,repeat_disable;
uniform vec2 sweep;
uniform vec2 subject;
uniform vec4 outer_pair;
uniform vec4 inner_pair;
uniform vec3 lens_power;
uniform float gain=1.0;
uniform float clock_s=0.;
uniform bool minidv=true;
uniform float focus_pulse=0.;
float luma(vec3 x){return dot(x,vec3(.24,.68,.08));}
float hash(vec2 p){vec3 a=fract(vec3(p.xyx)*.1031);a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);}
vec3 sample_frame(vec2 uv,float lod){return textureLod(frame,uv,lod).rgb;}
vec3 bright(vec3 rgb){
 float peak=max(rgb.r,max(rgb.g,rgb.b));
 return rgb*smoothstep(.22,.72,peak);
}
float lamp_glare(vec2 pixel, vec2 center, vec2 aspect, float focus){
 vec2 d=(pixel-center)*aspect;
 float core=exp(-length(d)*mix(115.,62.,focus));
 float streak=exp(-abs(d.y)*490.-abs(d.x)*47.);
 vec3 src=sample_frame(center,1.);
 float visible=smoothstep(.04,.31,src.r);
 return visible*(.24*core+.173*streak+.061*exp(-length(d)*38.));
}
// Approximate a PAL camcorder signal. Only the sensor noise ticks at 25 Hz.
vec3 dv_signal(vec3 image, vec2 uv, vec2 px, float lod, vec3 detail, vec3 soft, vec3 veil){
 float y=luma(image);
 vec3 side=sample_frame(uv-px*vec2(2.1,0.),lod+1.3);
 vec3 chroma=mix(soft,side,.52);
 // Colour trails behind luminance. Preserve the high frequency detail of the body.
 float bleed=smoothstep(.02,.24,max(chroma.r,chroma.b));
 vec3 rgb=image+.32*bleed*((chroma-luma(chroma))-(image-y));
 float red_spill=max(0.,soft.r-max(soft.g,soft.b));
 rgb.r+=red_spill*.29;
 rgb+=clamp(.19*luma(detail-soft),-.013,.038)*smoothstep(.012,.13,y);
 // Vertical CCD smear, mostly on point lights. Suppress it on broad surfaces.
 vec2 dy=vec2(0.,px.y);
 vec3 column=bright(sample_frame(uv+dy*5.,lod+1.1))+bright(sample_frame(uv-dy*5.,lod+1.1));
 column+=.55*(bright(sample_frame(uv+dy*11.,lod+1.65))+bright(sample_frame(uv-dy*11.,lod+1.65)));
 rgb+=.14*column*(1.-smoothstep(.12,.58,luma(soft)));
 rgb+=vec3(.18,.087,.033)*max(vec3(0.),veil-.025)*smoothstep(.024,.27,luma(veil));
 // Cold, slightly green tungsten balance, retaining amber streetlights.
 float lit=smoothstep(.045,.6,y);
 rgb*=mix(vec3(.91,1.055,1.12),vec3(1.065,1.015,.91),lit);
 rgb+=vec3(.002,.007,.006)*(1.-lit);
 rgb+=.033*vec3(1.,.72,.47)*smoothstep(.34,.78,y);
 // Independent luma and low-resolution colour noise with a stable sensor pattern.
 vec2 cell=floor(uv/px);
 vec2 tick=vec2(13.,31.)*mod(floor(clock_s*25.),1024.);
 float grain=hash(cell+tick)-hash(cell.yx-tick+7.);
 vec2 block=floor(cell/vec2(3.,2.));
 vec2 noise=vec2(hash(block+tick),hash(block.yx-tick+27.))-.5;
 float shadow=1.-smoothstep(.06,.48,y);
 float fixed_pattern=hash(cell+3.)-.5;
 float signal=.56+.44*smoothstep(.005,.088,y);
 rgb+=signal*((.012+.018*shadow)*grain+.006*fixed_pattern);
 rgb+=vec3(noise.x,-.33*noise.x-.18*noise.y,noise.y)*signal*(.006+.012*shadow);
 return clamp(rgb,vec3(0.),vec3(1.));
}
void fragment(){
 vec2 p=SCREEN_UV-.5;
 float r=dot(p,p);
 vec2 uv=SCREEN_UV;
 vec2 dv_px=vec2(SCREEN_PIXEL_SIZE.x/SCREEN_PIXEL_SIZE.y,1.)/576.;
 float dv_lod=max(0.,log2(dv_px.y/SCREEN_PIXEL_SIZE.y));
 float focus=0.;
 if(minidv){
  if(focus_pulse>0.){
   vec3 bulbs=max(sample_frame(outer_pair.xy,1.),sample_frame(outer_pair.zw,1.));
   focus=focus_pulse*smoothstep(.04,.27,min(bulbs.r,bulbs.g));
   // A slight change in magnification as the lens refocuses.
   uv-=p*.0038*focus;
  }
  // Mild barrel distortion. All samples, including projected lens flares, use this UV.
  uv+=p*(r-.5)*.043;
 }
 float scale=max(0.,log2(1./(SCREEN_PIXEL_SIZE.y*870.)));
 vec2 ca=p*r*SCREEN_PIXEL_SIZE*4.25;
 if(minidv) ca+=p*r*dv_px*2.7;
 vec3 c=vec3(sample_frame(uv+ca,0.).r,sample_frame(uv,0.).g,sample_frame(uv-ca,0.).b);
 vec3 detail=sample_frame(uv,1.35);
 vec3 a=sample_frame(uv,2.4+scale);
 vec3 b=sample_frame(uv,4.35+scale);
 vec3 veil=sample_frame(uv,6.+scale);
 vec2 delta=(uv-subject)*vec2(SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x,1.);
 vec2 stepv=sweep*smoothstep(.063,.165,length(delta))*.39;
 c=.32*c+.23*(sample_frame(uv+stepv,0.)+sample_frame(uv-stepv,0.))+.11*(sample_frame(uv+2.*stepv,0.)+sample_frame(uv-2.*stepv,0.));
 c=mix(c,detail,.14+.085*smoothstep(.18,.75,length(delta)));
 vec2 dx=vec2(SCREEN_PIXEL_SIZE.x*exp2(scale),0.);
 vec3 streak=bright(sample_frame(uv+dx*4.,1.7+scale))+bright(sample_frame(uv-dx*4.,1.7+scale));
 streak+=.42*(bright(sample_frame(uv+dx*10.,2.3+scale))+bright(sample_frame(uv-dx*10.,2.3+scale)));
 vec3 core=sample_frame(uv,1.65+scale);
 vec3 halo=.59*core*smoothstep(.095,.45,max(core.r,max(core.g,core.b)))+.45*bright(a)+.27*bright(b)+.14*streak;
 // Keep small lens highlights, reduce bloom on broad lit surfaces.
 float spread=smoothstep(.115,.40,luma(b)*.74+luma(veil)*.26);
 halo*=mix(.94,.24,spread)*(1.-smoothstep(.19,.87,luma(c)));
 vec3 radiance=.166*a*a+.39*b*b+.34*veil*veil;
 vec3 flare=sample_frame(.5-p*.69,5.+scale);
 vec2 lens=p*vec2(48.,27.);
 float dirt=hash(floor(lens));
 float speck=1.-smoothstep(.06,.31,length(fract(lens)-.2-.6*vec2(dirt,hash(floor(lens)+2.))));
 radiance+=.085*flare*flare*vec3(.56,.85,1.)+.16*veil*veil*speck*dirt;
 c=(c+radiance*mix(.63,.24,spread)*smoothstep(.075,.32,luma(b)))*gain;
 c=mix(c,vec3(luma(c)),.21);
 float light=smoothstep(.04,.66,luma(c));
 c=pow(max(c,vec3(0.)),vec3(1.065))*mix(vec3(.967,.993,1.04),vec3(1.04,1.,.944),light);
 float y=luma(c);
 float micro=clamp((luma(detail)-luma(b))*.15,-.032,.04);
 c*=.93+.245*smoothstep(.038,.39,y)+micro;
 c=c/(1.+.32*c*c);
 c+=vec3(.058,.055,.048)*smoothstep(.62,1.42,y);
 c*=1.-.47*smoothstep(.028,.56,r);
 float seed=floor(clock_s*48.);
 float grain=hash(FRAGCOORD.xy+seed)-hash(FRAGCOORD.yx-seed+17.);
 vec3 base=mix(sample_frame(uv,0.),c+.006*grain*smoothstep(.018,.13,y),.51);
 vec2 aspect=vec2(SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x,1.);
 float shine=lamp_glare(uv,outer_pair.xy,aspect,focus)+lamp_glare(uv,outer_pair.zw,aspect,focus);
 if(lens_power.z>.5) shine+=.64*(lamp_glare(uv,inner_pair.xy,aspect,focus)+lamp_glare(uv,inner_pair.zw,aspect,focus));
 vec3 tint=mix(vec3(.92,.948,1.),vec3(1.,.062,.018),lens_power.y);
 vec3 lens_glow=tint*shine*lens_power.x;
 vec3 image=base+(halo*.82+lens_glow)*(1.-base);
 if(minidv){
  image=mix(image,detail,.155);
  if(focus>0.){
   float light_mask=smoothstep(.045,.38,luma(core));
   // Preserve the sharp image under the halo and keep sensor grain in focus.
   image=mix(image,mix(detail,a,.32+.33*light_mask),focus*(.16+.20*light_mask));
   image+=focus*(.28*bright(a)+.47*lens_glow+.15*bright(core))*(1.-image);
  }
  image=dv_signal(image,uv,dv_px,dv_lod,detail,a,b);
 }
 COLOR=vec4(image,1.);
}
