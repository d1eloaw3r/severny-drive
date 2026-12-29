shader_type spatial;
render_mode unshaded,cull_disabled;
uniform float lamps=0.;
varying vec3 p;
void vertex(){p=VERTEX;}
void fragment(){
 float x=abs(p.x);
 float outboard=step(.55,x);
 float r=distance(vec2(x,p.y),vec2(mix(.466,.637,outboard),.62));
 float ring=1.-smoothstep(.002,.009,abs(r-.052));
 float bulb=1.-smoothstep(.019,.052,r);
 float rib=.91+.09*sin(p.y*850.);
 vec3 light=vec3(.91,.952,1.)*(.105+ring*.64+bulb*(.55+outboard)+outboard*.26);
 // Dim reflections on the unlit projector glass, with no emissive rings.
 vec3 cold=vec3(.039,.052,.074)*(.73+.83*ring+.55*bulb);
 float indicator=smoothstep(.723,.747,x);
 ALBEDO=mix(mix(cold,light,lamps),vec3(.44,.19,.04)*(.17+.83*lamps),indicator)*rib;
}
