shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D grain :repeat_enable, filter_linear_mipmap;
uniform sampler2D outside :hint_screen_texture, filter_linear, repeat_disable;
uniform float angle;
uniform float phase;
uniform sampler2D moisture :filter_linear, repeat_disable;
uniform vec2 map_scale;
uniform vec2 map_origin;
uniform float warmth;
varying vec2 p;
void vertex(){
	p=vec2(VERTEX.x*1.19,(VERTEX.y-1.055)*2.09);
}
// Read the relief of meltwater and the thinner film left by the rubber.
float height_at(vec2 uv){
	return dot(texture(moisture,uv).rgb,vec3(1.,.51,.27));
}
void fragment(){
	float frost=texture(grain,p*.87).r*.52+texture(grain,p*4.).r*.27+texture(grain,p*16.).r*.21;
	float grit=texture(grain,p*57.).r;
	float rubber=0.;
	float edge=0.;
	float streak=0.;
	float swept=0.;
	float ridge=0.;
	for(int i=0;i<2;i++){
		vec2 q=p-vec2(float(i)*.685-.63,-.031);
		float rad=length(q);
		float a=atan(q.y,q.x);
		float arm=abs(sin(a-angle))*rad;
		rubber=max(rubber,(1.-smoothstep(.004,.006,arm))*step(rad,.48)*step(abs(a-angle),1.));
		vec2 blade=q-vec2(cos(angle),sin(angle))*.465;
		vec2 axis=vec2(cos(angle*.83+.08),sin(angle*.83+.08));
		float width=abs(dot(blade,axis.yx*vec2(-1.,1.)));
		rubber=max(rubber,(1.-smoothstep(.005,.007,width))*step(abs(dot(blade,axis)),.216));
		edge=max(edge,(1.-smoothstep(.001,.002,abs(width-.004)))*step(abs(dot(blade,axis)),.21));

		// Invert the tilted blade sweep, then recover the last crossing in either direction.
		float theta=a+(.17*a-.08)*(rad-.465)/max(rad,.24);
		float arc=min(min(rad-.249,.676-rad),min(theta-.115,1.869-theta)*rad);
		float wipe=smoothstep(-.012,.013,arc+.04*(frost-.5));
		float u=clamp((theta-.115)/1.754,0.,1.);
		float pass=.5*(.03+.87*(.5-sin(asin(1.-2.*u)/3.)));
		float age=min(fract(phase-pass),fract(phase+pass))*1.76;
		swept=max(swept,wipe);
		// Keep a fine, broken film between strokes and a meniscus at the parked edge.
		float wear=texture(grain,vec2(rad*1.6,.24+float(i)*.45)).r;
		float line=texture(grain,vec2(rad*.37,.7)).r;
		float film=smoothstep(.31,.74,wear)*(.24+.76*line);
		streak=max(streak,wipe*film*(.044+.34*exp(-age*4.6))*(.42+frost));
		ridge=max(ridge,(1.-smoothstep(.0,.009,abs(arc+.014*(grit-.5))))*smoothstep(.32,.68,frost));
	}
	// Keep frost near the cold seals. The heater clears the broad centre.
	float seal=min(min(p.y-.05+.053*p.x*p.x,.895-p.y-.122*p.x*p.x),
	               .858-abs(p.x)-.115*p.y);
	float rim=1.-smoothstep(.004,.126,seal+.051*(frost-.5));
	float crystals=smoothstep(.22,.85,.66*frost+.34*grit);
	float ice=(1.-swept)*rim*(.26+.54*crystals);
	vec2 uv=map_origin+p*map_scale;
	vec2 texel=1./vec2(textureSize(moisture,0));
	vec3 water=texture(moisture,uv).rgb*(1.-.85*ice);
	vec2 slope=vec2(height_at(uv-vec2(texel.x,0.))-height_at(uv+vec2(texel.x,0.)),
	                height_at(uv-vec2(0.,texel.y))-height_at(uv+vec2(0.,texel.y)));
	float residue=water.b*(.36+grit*1.14)+water.g*.64;
	float glaze=min(.95,ice*(.24+.12*grit)+.012*rim+.009+.086*ridge+streak+.22*residue);
	vec3 tint=mix(vec3(.20,.223,.247),vec3(.61,.43,.27),warmth);
	float glint=exp(-abs(p.y-.089-.09*p.x)*49.-abs(p.x+.32)*7.);
	tint+=vec3(.54,.24,.046)*glint;
	// Keep the road and snow visible through the film. The small lenses catch
	// more light near the bonnet and in pools of sodium light in the village.
	vec3 image=texture(outside,SCREEN_UV+slope*vec2(.004,-.007)).rgb;
	// Headlights illuminate the film from below. A fresh wipe scatters that
	// light briefly, and streaks pick up the colour of the passing lamps.
	float light=.34+.47*(1.-smoothstep(.22,.65,p.y))+.65*warmth;
	float reflection=texture(outside,vec2(SCREEN_UV.x,mix(SCREEN_UV.y,.54,.74))).r;
	float sheen=.12+.58*reflection+.23*warmth;
	vec3 highlight=mix(vec3(.92,.97,1.),vec3(1.,.68,.37),warmth);
	float glimmer=max(0.,dot(slope,vec2(.42,.82)));
	float lens=clamp(water.r*.8+water.g*.37+residue*.21,0.,.9);
	float alpha=glaze+lens*(1.-glaze);
	float shine=light*(1.27*glimmer*lens+.1*water.r)+sheen*(.52*residue+.58*streak);
	vec3 color=(tint*glaze+image*.68*lens*(1.-glaze)+highlight*shine)/alpha;
	ALBEDO=mix(color,vec3(.011,.013,.018)+edge*.086,rubber);
	ALPHA=mix(alpha,1.,rubber);
}
