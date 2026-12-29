shader_type spatial;
render_mode unshaded, fog_disabled;
uniform float strength;
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
	vec3 p=vec3(abs(local.x),local.y,local.z);
	float lamp=step(p.z,-1.993)*step(.47,p.x)*step(p.x,.735)*step(.605,p.y)*step(p.y,.775);
	vec3 steel=vec3(.085,.085,.081)*(.83+.44*NORMAL.y);
	if(p.y>.96 && p.y<1.38 && p.z<-.86) steel*=.36;
	float snow=step(1.38,p.y)+step(.88,p.y)*step(p.z,-1.36);
	vec3 car=steel+vec3(.182,.182,.19)*snow;
	ALBEDO=mix(vec3(.01,.014,.021),car,strength)+vec3(1.,.084,.034)*lamp*strength;
}
