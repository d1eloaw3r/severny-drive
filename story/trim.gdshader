shader_type spatial;
render_mode fog_disabled, cull_disabled;
uniform vec3 tint;
uniform float finish;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
uniform sampler2D atlas : source_color,hint_default_white,filter_linear_mipmap_anisotropic;
uniform bool alloy;
uniform bool stereo;
uniform vec2 angles;
varying float pointer;
varying vec3 pos;
varying vec3 n;
void vertex(){
	// The original GLB contains two broad wedges in the alloy surface.
	// Reshape their triangular sections into narrow illuminated pointers.
	pointer=0.;
	if(alloy && VERTEX.z<-.83 && VERTEX.y>.95 && VERTEX.x>-.58 && VERTEX.x<-.15){
		bool speedometer=VERTEX.x>-.36;
		vec3 pivot=vec3(speedometer?-.28149:-.44218,1.00838,-.8692);
		float a=speedometer?angles.y:angles.x;
		vec2 dir=vec2(cos(a),-sin(a));
		bool tip=VERTEX.x<pivot.x;
		float y=VERTEX.y;
		float bottom=tip?(speedometer?1.02324:1.01649):(speedometer?1.00062:1.00179);
		float height=y-bottom;
		float across=tip?(height<.0002?-1.:(height>.001?1.:0.)):(height<.001?-1.:(height<.005?1.:0.));
		vec2 offset=dir*(tip?.034:-.009)+vec2(-dir.y,dir.x)*across*(tip?.00060:.00145);
		VERTEX=pivot+vec3(offset.x,offset.y*.966,-offset.y*.259)+vec3(0.,.259,.966)*(1.-abs(across))*.00065;
		pointer=1.;
	}
	pos=VERTEX;
	n=NORMAL;
}
void fragment(){
	vec2 p=vec2(pos.x+pos.z*.36,pos.y-pos.z*.92);
	float fleck=texture(grain,p*12.).r;
	vec2 pores=texture(grain,p*21.).rr+vec2(-.5,-.5);
	pores.y=texture(grain,p.yx*19.).r-.5;
	float dust=texture(grain,p*1.6).r;
	vec3 albedo=tint*(.81+.22*fleck+.13*dust);
	vec3 ink=texture(atlas,UV).rgb;
	ALBEDO=albedo*ink;
	ROUGHNESS=clamp(finish+.099*(fleck-.5),.2,.9);
	SPECULAR=.36;
	float rim=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	float lip=smoothstep(.15,.83,n.y);
	float bounce=.19+lip*(.51+.26*dust);
	bounce*=.45+.55*smoothstep(-1.,-.66,pos.z);
	EMISSION=vec3(.034,.052,.084)*(bounce+rim*.58)*(.79+.39*fleck);
	if(pointer>.5) {
		ALBEDO=vec3(.11,.042,.008);
		EMISSION=vec3(1.,.50,.145);
	}
	if(stereo) EMISSION+=ink*vec3(.46,.22,.059);
	NORMAL=normalize(NORMAL+vec3(pores*.13,0.));
}
