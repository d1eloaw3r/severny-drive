shader_type spatial;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 pos;
varying vec3 norm;
void vertex(){
 pos=VERTEX;
 norm=NORMAL;
}
void fragment(){
 vec2 uv=vec2(pos.x+pos.z,pos.y);
 if(abs(norm.y)>.75)uv=pos.xz;
 float fine=texture(grain,uv*1.72).x;
 float rough=texture(grain,uv*.21).x;
 float rain=texture(grain,uv*vec2(.65,.063)).x;
 float grime=.78+.23*rough+.11*fine+.09*rain;
 vec3 tint=COLOR.rgb;
 float kind=UV.x;
 ROUGHNESS=.86;
 SPECULAR=.12;
 if(kind>.5 && kind<1.5){
  // Ceramic facing on precast slabs. Rain tracks and broken glaze settle
  // below sills and along the seams between panels.
  vec2 tile=uv*vec2(10.,12.);
  vec2 joint=abs(fract(tile)-.5);
  vec2 aa=fwidth(tile);
  vec2 grout=smoothstep(.43-aa,.49+aa,joint);
  float tile_tone=texture(grain,(floor(tile)+.5)*.081).r;
  float seam=min(min(UV2.x,1.-UV2.x),min(UV2.y,1.-UV2.y));
  float streaks=texture(grain,uv*vec2(1.43,.036)).x;
  float under=1.-smoothstep(.0,.3,abs(UV2.y-.21));
  grime=(.63+.32*rough+.21*fine+.26*tile_tone-.2*max(grout.x,grout.y));
  grime*=.71+.28*smoothstep(0.,.042,seam);
  grime*=1.-(.20+.45*under)*smoothstep(.42,.78,streaks);
  float paint=1.-smoothstep(1.36,1.39,pos.y+.11*(fine-.5));
  tint=mix(tint,vec3(.225,.285,.302),paint*.83);
 }else if(kind>1.5 && kind<2.5){
  float rib=sin(uv.x*68.);
  float rust=smoothstep(.69,.94,rain+.13*fine+.18*(1.-UV2.y));
  tint=mix(tint,vec3(.29,.146,.069),rust);
  grime*=.81+.16*rib+.14*rain;
  ROUGHNESS=.52;
 }else if(kind>2.5 && kind<3.5){
  float room_id=floor(pos.x/3.35+.5)+floor(pos.y/2.86)*7.;
  float style=fract(sin(room_id*13.8)*915.);
  float curtain=sin((38.+style*29.)*UV2.x+sin(uv.y*3.)*.45);
  float veil=1.-.53*smoothstep(.19,.34,abs(UV2.x-.47+.23*(style-.5)));
  float dark=smoothstep(.27,.75,UV2.y)*.45+.53;
  float slats=1.-.32*smoothstep(-.4,.15,sin(uv.y*69.))*step(.42,style);
  float room=(.78+.14*curtain+.11*rain)*veil*dark*slats;
  EMISSION=tint*room*1.16;
  tint*=.09;
  ROUGHNESS=.24;
 }else if(kind>3.5 && kind<4.5){
  grime=.63+.31*fine+.24*rough;
  grime*=.55+.45*smoothstep(-.05,.24,pos.y);
  SPECULAR=.19;
 }else if(kind>4.5 && kind<5.5){
  EMISSION=tint*1.5;
 }else if(kind>5.5 && kind<6.5){
  grime=(.42+.63*rough+.27*fine)*(.5+.76*texture(grain,uv*vec2(3.8,.46)).x);
 }else if(kind>6.5 && kind<7.5){
  // Rolled enamel: polished lip, chips low on the leaf and grime at the jamb.
  vec2 edge=min(UV2,1.-UV2);
  float rim=1.-smoothstep(.0,.048,min(edge.x,edge.y*1.7));
  float kick=1.-smoothstep(.57,1.19,pos.y);
  float chip=smoothstep(.80,.91,fine+.17*rain+.14*rim+.19*kick);
  tint=mix(tint,vec3(.29,.16,.088),chip);
  grime=.82+.17*rain+.09*fine+.18*rim-.31*kick;
  ROUGHNESS=.41+chip*.35;
  SPECULAR=.36;
 }else if(kind>7.5 && kind<8.5){
  // Cast concrete, with fine aggregate and water stains on the vertical sides.
  float pit=texture(grain,uv*3.3).r;
  float runoff=smoothstep(.54,.77,rain+.08*fine)*(1.-abs(norm.y));
  grime=.70+.21*rough+.19*pit+.086*fine-.23*runoff;
  grime*=.64+.36*smoothstep(.43,.88,pos.y);
 }else if(kind>8.5 && kind<9.5){
  float frost=texture(grain,uv*vec2(1.17,.23)).r;
  float glass=.38+.21*rain+.12*frost+.20*sin(uv.x*114.);
  EMISSION=tint*glass*smoothstep(.0,1.3,UV2.y+.29);
  tint*=.11;
  ROUGHNESS=.29;
  SPECULAR=.34;
 }else if(kind>9.5 && kind<10.5){
  grime=.89+.12*fine;
  ROUGHNESS=.35;
  METALLIC=.37;
  SPECULAR=.44;
 }else if(kind>10.5){
  // Photocopied notices with a heading and irregular rows of print.
  float indent=smoothstep(.06,.1,min(UV2.x,1.-UV2.x));
  float print=step(.16,UV2.y)*step(UV2.y,.73)*step(.54,fract(14.*UV2.y));
  float header=step(.79,UV2.y)*step(UV2.y,.90);
  grime=(.81+.17*fine)*(1.-indent*(.84*header+(.43+.48*rain)*print));
 }
 ALBEDO=tint*grime;
}
