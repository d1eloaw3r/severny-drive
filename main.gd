extends Node3D
var car=RigidBody3D.new()
var body:Node3D
var cam=Camera3D.new()
var grade:ColorRect
var optics=true
enum CameraLook { CLEAN, DV, DV_DATE }
var camera_look=CameraLook.DV
var focus_age=1.0
var focus_armed=true
var datacode=preload("res://datacode.gd").new()
var exposure=1.0
var speed:Label
var note:Label
var wheels=[]
var brakes=[]
var steer=0.0
var slip=0.0
var rpm=0.0
var soundscape
var rng=RandomNumberGenerator.new()
var goal=Vector3(24,0,-29)
var done=false
var test=false
var ticks=0
var zoom=1.09
var materials={}
func box(parent,p,s,c,glow=0.0):
	var m=MeshInstance3D.new()
	var b=BoxMesh.new()
	b.size=s
	var key=str(c,glow)
	if not materials.has(key):
		var mat=StandardMaterial3D.new()
		mat.albedo_color=Color(c)
		mat.roughness=0.36
		if glow>0:
			mat.emission_enabled=true
			mat.emission=Color(c)
			mat.emission_energy_multiplier=glow
		materials[key]=mat
	b.material=materials[key]
	m.mesh=b
	parent.add_child(m)
	m.position=p
	return m

func solid(parent,p,s):
	var col=CollisionShape3D.new()
	col.shape=BoxShape3D.new()
	col.shape.size=s
	parent.add_child(col)
	col.position=p

func obstacle(p,s,c):
	var o=StaticBody3D.new()
	add_child(o)
	o.position=p
	solid(o,Vector3.ZERO,s)
	box(o,Vector3.ZERO,s,c)
	return o

func light(parent,p,color,power,r):
	var l=OmniLight3D.new()
	parent.add_child(l)
	l.position=p
	l.light_color=Color(color)
	l.light_energy=power
	l.omni_range=r
	l.omni_attenuation=1.12
	l.light_specular=.043
	return l

func signboard(p,t,size):
	var l=Label3D.new()
	add_child(l)
	l.position=p
	l.text=t
	l.font_size=96
	l.pixel_size=size
	l.modulate=Color("ffd4a1")
	l.outline_size=0
	l.shaded=false

var markers=Node3D.new()
var hud=CanvasLayer.new()
var last_track=[Vector3.ZERO,Vector3.ZERO]
var rear_light
var tail_pair=[]
var throttle=0.0
var wet_noise=FastNoiseLite.new()
var camera_arm=Vector3(28,39,39)
var plume:MultiMesh
var mist_rng=RandomNumberGenerator.new()
var clouds=[]
var exhaust_time=0.
var exhaust_load=0.
var rev_input=0.
var last_pipe=Vector3.ZERO
var emission_time=[0.,0.]
var last_hub=[Vector3.ZERO,Vector3.ZERO]

func setup_plume():
	mist_rng.seed=4791
	var node=MultiMeshInstance3D.new()
	add_child(node)
	node.layers=2
	node.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.cast_shadow=0
	plume=MultiMesh.new()
	plume.transform_format=MultiMesh.TRANSFORM_3D
	plume.use_custom_data=true
	plume.mesh=QuadMesh.new()
	plume.mesh.size=Vector2(2.,2.)
	plume.instance_count=360
	plume.visible_instance_count=0
	plume.custom_aabb=AABB(Vector3(-60,-3,-60),Vector3(120,12,120))
	node.multimesh=plume
	var mat=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code="""
shader_type spatial;
render_mode unshaded,blend_mix,depth_draw_never,cull_disabled,fog_disabled;
uniform sampler2D scene_depth : hint_depth_texture,filter_nearest,repeat_disable;
uniform mat4 vehicle;
uniform float brake;
uniform float tail;
varying flat vec4 state;
varying flat vec3 origin;
float h(vec3 p){
 p=fract(p*vec3(.1031,.103,.0973));
 p+=dot(p,p.yxz+33.33);
 return fract((p.x+p.y)*p.z);
}
float noise3(vec3 p){
 vec3 i=floor(p),f=fract(p);
 f=f*f*(3.-2.*f);
 vec3 x=vec3(1,0,0),y=x.zxy,z=x.yzx;
 return mix(mix(mix(h(i),h(i+x),f.x),mix(h(i+y),h(i+x+y),f.x),f.y),
 mix(mix(h(i+z),h(i+x+z),f.x),mix(h(i+y+z),h(i+x+y+z),f.x),f.y),f.z);
}
""" + LAMP_TINT + """
void vertex(){
 origin=MODEL_MATRIX[3].xyz;
 state=INSTANCE_CUSTOM;
 MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],vec4(origin,1.));
 VERTEX.xy*=state.x*1.08;
}
void fragment(){
 vec3 ray=normalize(VERTEX);
 vec3 center=(VIEW_MATRIX*vec4(origin,1.)).xyz;
 float t=dot(ray,center);
 vec3 offset=ray*t-center;
 float r=state.x;
 float span=sqrt(max(0.,r*r-dot(offset,offset)));
 vec4 hit=INV_PROJECTION_MATRIX*vec4(vec3(SCREEN_UV,texture(scene_depth,SCREEN_UV).r)*2.-1.,1.);
 float end=min(t+span,hit.z/(hit.w*ray.z));
 float step_len=max(0.,end-t+span)/5.;
 if(step_len<.0001){discard;}
 vec3 dir=mat3(INV_VIEW_MATRIX)*ray;
 vec3 q=mat3(INV_VIEW_MATRIX)*offset+dir*(.5*step_len-span);
 float mass=0.;
 float top=0.;
 for(int j=0;j<5;j++){
  vec3 u=q/r;
  u.y*=1.27;
  vec3 p=u*1.52+vec3(state.z*83.,-state.y*1.35,state.z*14.);
  p.xz+=.42*vec2(sin(p.y*2.+state.y),cos(p.x+state.y));
  float n=.66*noise3(p)+.34*noise3(p*2.7+state.y*.32);
  float d=smoothstep(.32,.68,n)*(1.-smoothstep(.06,1.,dot(u,u)+.82*(.5-n)))*smoothstep(.0,.13,origin.y+q.y);
  mass+=d;
  top+=d*u.y;
  q+=dir*step_len;
 }
 vec2 pole=vec2(23.+29.*clamp(round((origin.x-23.)/29.),-2.,0.),origin.z< -7.5?-24.:(origin.z<19.?9.:29.));
 vec2 diff=origin.xz-pole;
 vec3 local=(vehicle*vec4(origin,1.)).xyz;
 float red=exp(-length(local-vec3(sign(local.x)*.65,.68,2.38))*1.16)*smoothstep(1.55,2.48,local.z);
 float lamp=exp(-dot(diff,diff)*.058);
 vec3 light=vec3(.19,.22,.27)+lamp_tint(pole)*.66*lamp+vec3(.91,.065,.016)*red*tail*(.56+brake);
 ALBEDO=light*(.88+.34*top/max(.001,mass));
 ALPHA=1.-exp(-mass*step_len/r*state.w);
}"""
	plume.mesh.material=mat

func update_plume(dt,pose,v):
	var mat=plume.mesh.material
	mat.set_shader_parameter("vehicle",pose.affine_inverse())
	mat.set_shader_parameter("tail",float(rear_light.visible))
	mat.set_shader_parameter("brake",smoothstep(.65,4.,rear_level))
	for i in 2:
		var side=2.*i-1.
		var hub=pose*Vector3(.79*side,0.,1.465)
		hub.y=.125
		var strength=pow(smoothstep(.10,.99,smoke_power[i]),1.45)*(.018+.16*smoothstep(4.,9.,v.length())+.822*smoothstep(9.,15.,v.length()))
		if last_hub[i].distance_to(hub)>4.: last_hub[i]=hub
		if strength>.005:
			var interval=1./(14.+strength*15.)
			emission_time[i]+=min(dt,.1)
			while emission_time[i]>=interval:
				emission_time[i]-=interval
				var pos=hub.lerp(last_hub[i],emission_time[i]/max(dt,.001))
				var seed=mist_rng.randf()
				var drift=pose.basis.x*(side*.49+mist_rng.randf_range(-.75,.75))+pose.basis.z*.68+v*.14
				clouds.append({"start":pos,"drift":drift,"born":air_time-emission_time[i],"seed":seed,"power":strength,"life":3.35+1.35*seed,"inward":-side*pose.basis.x})
		else: emission_time[i]=0.
		last_hub[i]=hub
	# Exhaust retains its emission direction as the vehicle moves away.
	var pipe=pose*Vector3(-.55,.22,2.62)
	if last_pipe.distance_to(pipe)>4.: last_pipe=pipe
	var load_target=clamp(.76*max(throttle,rev_input)+.24*smoothstep(950.,4700.,rpm),0.,1.)
	exhaust_load=lerpf(exhaust_load,load_target,1.-exp(-dt*6.))
	if running:
		var period=1./(14.+15.*exhaust_load)
		exhaust_time+=min(dt,.1)
		while exhaust_time>=period:
			exhaust_time-=period
			var start=pipe.lerp(last_pipe,exhaust_time/max(.001,dt))
			var seed=mist_rng.randf()
			var jet=pose.basis.z*(1.3+3.45*exhaust_load+.36*seed)+v*.42
			var power=(.245+.39*exhaust_load)*lerpf(1.,.28,smoothstep(1.,9.,v.length()))
			clouds.append({"steam":true,"start":start,"drift":jet,"born":air_time-exhaust_time,"seed":seed,"power":power,"life":1.65+.78*seed+.49*exhaust_load})
	else: exhaust_time=0.
	last_pipe=pipe
	for i in range(clouds.size()-1,-1,-1):
		var c=clouds[i]
		var age=air_time-c.born
		if age>=c.life:
			clouds.remove_at(i)
			continue
		if c.has("steam"):
			var wave=c.born*4.+age*2.7
			var spread=age*(.13+.14*c.seed)
			c.pos=c.start+c.drift*(1.-exp(-age*2.25))*.45+Vector3(.47,.23+.24*c.seed,.15)*age+Vector3(sin(wave),.44*cos(wave),cos(wave*.71))*spread
			c.dist=cam.position.distance_squared_to(c.pos)
			continue
		var phase=c.seed*TAU+age*3.1
		var pos=c.start+c.drift*(1.-exp(-age*2.4))*.42
		# Keep wheel spray distinct at contact, then entrain it into the wake.
		var roll=c.born*5.2+age*2.1
		var mix_in=smoothstep(.12,.95,age)
		var spray_pos=Vector3(.55+.36*sin(phase),.19+.59*c.seed,.18+.39*cos(phase))*age
		var curl=Vector3(sin(roll),.62*cos(roll),cos(roll*.79))
		var wake=c.inward*(.72+.24*sin(roll))+curl*(.39+.38*c.seed)
		wake+=Vector3(.51+.26*cos(c.seed*TAU),.26+.21*c.seed,.16+.33*sin(c.seed*TAU))*age
		pos+=spray_pos.lerp(wake,mix_in)
		pos.y=max(.12,pos.y)
		c.pos=pos
		c.dist=cam.position.distance_squared_to(pos)
	clouds.sort_custom(func(a,b): return a.dist>b.dist)
	plume.visible_instance_count=min(clouds.size(),plume.instance_count)
	for i in plume.visible_instance_count:
		var c=clouds[i]
		var age=air_time-c.born
		var blend=smoothstep(.32,1.32,age)
		var radius=lerpf(.23+1.06*pow(age,.79),(.97+.34*age)*(1.+.14*sin(c.born*9.+age)),blend)*(.74+.57*c.seed)
		var density=lerpf(.64,.31,blend)*c.power*smoothstep(.0,.09,age)*(1.-smoothstep(.19,1.,age/c.life))/(1.+age*1.48)
		if c.has("steam"):
			radius=(.096+(.54+.24*max(0.,c.power-.245))*pow(age,.79))*(.79+.41*c.seed)
			density=c.power*smoothstep(.0,.06,age)*(1.-smoothstep(.09,1.,age/c.life))/(1.+age*1.35)
		plume.set_instance_transform(i,Transform3D(Basis.IDENTITY,c.pos))
		plume.set_instance_custom_data(i,Color(radius,age,c.seed,density))

const LAMP_TINT="""
vec3 lamp_tint(vec2 pole){
 bool cold=(pole.x< -20. && pole.y<0.) || (pole.x>10. && pole.y>0. && pole.y<19.);
 return cold?vec3(.72,.855,1.):vec3(1.,.686,.365);
}
"""
func finish_material(c,model):
	var mat=ShaderMaterial.new()
	if not materials.has("enamel"):
		var paint=Shader.new()
		paint.code="""
shader_type spatial;
render_mode cull_disabled;
uniform vec3 tint : source_color;
uniform bool glass;
uniform bool e38;
uniform float lacquer;
varying vec3 local_p;
varying vec3 world_p;
""" + LAMP_TINT + """
void vertex(){
 local_p=VERTEX;
 world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
 vec3 n=normalize(NORMAL);
 if(dot(n,VIEW)<0.)n=-n;
 if(local_p.y>1.8 && abs((mat3(INV_VIEW_MATRIX)*n).y)>.84) n=mat3(VIEW_MATRIX)*vec3(0.,1.,0.);
 // Continuous curvature across the broad flat facets of the E38 roof.
 if(e38 && !glass && local_p.y>1.3){
  mat3 basis=mat3(VIEW_MATRIX)*mat3(MODEL_MATRIX);
  vec3 v=transpose(basis)*n;
  float x=local_p.x;
  float z=local_p.z-.55;
  float fade=smoothstep(.86,.99,v.y)*(1.-smoothstep(.48,.605,abs(x)))*(1.-smoothstep(.62,.85,abs(z)));
  vec3 arc=normalize(vec3(x*(.127+.74*x*x),1.,z*(.074+.225*z*z)));
  n=normalize(mix(n,basis*arc,fade));
 }
 NORMAL=n;
 vec2 uv=vec2(local_p.x+local_p.z,local_p.y);
 float salt=.5+.25*sin(uv.x*71.+sin(uv.y*42.))+.25*sin(uv.y*133.+uv.x*13.);
 float grime=(1.-smoothstep(.23,.72,local_p.y))*(.19+.13*salt);
 ALBEDO=mix((e38 && !glass)?vec3(.011,.012,.014):tint,vec3(.11,.104,.09),grime);
 ROUGHNESS=glass?.17:mix(.31,.235,lacquer)+grime;
 METALLIC=glass?.06:.14;
 SPECULAR=glass?.35:.32;
 CLEARCOAT=glass?0.:.09*lacquer*(1.-grime);
 CLEARCOAT_ROUGHNESS=.29;
 vec3 dir=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,n);
 float sky=smoothstep(-.1,.8,dir.y);
 float rim=pow(1.-clamp(dot(n,VIEW),0.,1.),3.);
 // Thin, cold sky reflection. Leave the face of the black lacquer dark.
 EMISSION=vec3(.052,.068,.091)*(sky*(glass?.66:.20)+rim*1.92);
 if(e38){
  // Deep black front-facing lacquer with grazing reflections on panel edges.
  float nv=clamp(dot(n,VIEW),0.,1.);
  EMISSION=vec3(.069,.086,.11)*(sky*(glass?.39:.085)+1.62*pow(1.-nv,2.4));
 }
 if(e38 && !glass){
  float dust=fract(52.982*fract(dot(floor(uv*205.),vec2(.06711,.005837))));
  float resolve=1.-smoothstep(.002,.011,length(fwidth(uv)));
  ROUGHNESS=.146+.014*salt+.025*resolve*(dust-.5)+grime;
  CLEARCOAT=.49*(1.-grime);
  CLEARCOAT_ROUGHNESS=.175;
 }
 // Intersect the reflected view ray with the two emitting panels under each pole.
 // The footprint expands with distance, surface roughness and pixel size.
 float grazing=pow(1.-clamp(dot(n,VIEW),0.,1.),5.);
 float skyline=smoothstep(-.21,.085,dir.y)*(1.-smoothstep(.085,.67,dir.y));
 EMISSION+=vec3(.07,.091,.119)*skyline*(e38?.22+1.51*grazing:.37+.94*grazing);
 float blur=glass?.013:mix(.049,.019,lacquer)+grime*.19;
 float footprint=min(.05,.4*length(fwidth(dir)));
 if(dir.y>.08){
  float t=(6.91-world_p.y)/dir.y;
  vec2 hit=world_p.xz+t*dir.xz;
  vec2 pole=vec2(-35.+29.*clamp(round((hit.x+35.)/29.),0.,2.),hit.y< -7.5?-24.:(hit.y<19.?9.:29.));
  vec2 q=abs(hit-pole);
  vec2 ds=max(vec2(0.),abs(q-vec2(.72,0.))-vec2(.165,.395));
  vec2 diff=(hit-pole)-clamp(hit-pole,vec2(-.885,-.395),vec2(.885,.395));
  float radius=max(.055,t*(blur+footprint));
  float core=exp(-dot(ds,ds)/(radius*radius))*.20/((radius+.165)*(radius+.395));
  float bounce=exp(-dot(diff,diff)/(1.1+radius*radius*4.));
  EMISSION+=lamp_tint(pole)*(.59*core+.074*bounce)*(1.+1.8*grazing)*(1.-smoothstep(11.,23.,t));
 }
 // Wider reflection of snow haze around the nearest light, beneath the sharp clear coat.
 vec2 nearPole=vec2(-35.+29.*clamp(round((world_p.x+35.)/29.),0.,2.),world_p.z< -7.5?-24.:(world_p.z<19.?9.:29.));
 vec3 path=vec3(nearPole.x,5.9,nearPole.y)-world_p;
 float distance2=dot(path,path);
 float alignment=max(0.,dot(dir,normalize(path)));
 float haze=pow(alignment,11.)*(1.-smoothstep(25.,245.,distance2));
 EMISSION+=lamp_tint(nearPole)*haze*(glass?.084:.046)*(1.+grazing);
 // The snow banks around the lot reflect in side glass and curved panels.
 if(e38 && abs(dir.y)<.32){
  vec2 limits=vec2(43.,39.);
  vec2 dist=(limits-sign(dir.xz)*world_p.xz)/max(abs(dir.xz),vec2(.0001));
  float reach=min(dist.x,dist.y);
  vec2 hit=world_p.xz+reach*dir.xz;
  float crest=1.05+.19*sin(hit.x*1.7+hit.y*.8)+.11*sin(hit.y*2.+hit.x*.47);
  float ray_h=world_p.y+reach*dir.y;
  float width=.11+reach*(blur+footprint);
  float bank=smoothstep(-width,width,ray_h)-smoothstep(crest-width,crest+width,ray_h);
  EMISSION+=vec3(.079,.119,.172)*bank*(.43+.95*grazing)*(1.-smoothstep(.24,.32,abs(dir.y)));
 }
 // Shop glazing and illuminated trim, in lot coordinates.
 if(dir.z<-.1){
  float t=(-39.3-world_p.z)/dir.z;
  vec2 hit=world_p.xy+t*dir.xy;
  float radius=clamp(t*(blur+footprint),.05,3.);
  float aperture=1.-smoothstep(38.-radius,38.+radius,abs(hit.x));
  float panes=1.-smoothstep(1.7-radius,1.7+radius,abs(hit.y-2.));
  float trim=exp(-pow(abs(hit.y-5.)/(.1+radius),2.))*.1/(.1+radius);
  float mullion=abs(mod(hit.x+1.,3.)-1.5);
  panes*=1.-.56*(1.-smoothstep(.055,.105+radius,mullion))*.11/(.11+radius);
  EMISSION+=aperture*(vec3(.11,.175,.237)*panes+vec3(.52,.17,.044)*trim)*(.58+grazing)*(1.-smoothstep(12.,59.,t));
 }
}"""
		materials["enamel"]=paint
	mat.shader=materials["enamel"]
	mat.set_shader_parameter("tint",Color(c))
	mat.set_shader_parameter("e38",model=="E38")
	mat.set_shader_parameter("glass",c=="101623")
	mat.set_shader_parameter("lacquer",.0 if model=="W463" else (1. if model=="E38" else .42))
	return mat

func mound(p,s):
	var m=MeshInstance3D.new()
	m.mesh=SphereMesh.new()
	m.mesh.radial_segments=16
	m.mesh.rings=9
	m.mesh.material=materials["snow"]
	add_child(m)
	m.position=p
	m.scale=s*Vector3(1.46,1.54,1.43)
	m.rotation.y=sin(p.x*3.+p.z*7.)

func snowbank(x,z):
	# A connected ploughed ridge around the base of each lamp.
	var node=MeshInstance3D.new()
	add_child(node)
	node.position=Vector3(x,0,z)
	var surf=SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	surf.set_material(materials["snow"])
	var n=58
	var clutter=FastNoiseLite.new()
	clutter.frequency=.77
	clutter.fractal_octaves=4
	for j in n+1:
		for i in n+1:
			var u=(float(i)/n-.5)*5.8
			var w=(float(j)/n-.5)*7.4
			var grain=clutter.get_noise_2d(x+u,z+w)
			var lump=clutter.get_noise_2d(x+u*3.,z+w*3.)
			var radial=Vector2((u+.24*sin(w*1.6+x))*.55,w*.386).length()
			var y=(1.-smoothstep(.16,1.14,radial+grain*.36))*(.38+grain*.22+.032*lump)-.032
			y+=.085*exp(-(u+.85)*(u+.85)*9.)*exp(-w*w*.3)
			surf.add_vertex(Vector3(u,y,w))
			if i>0 and j>0:
				var p=j*(n+1)+i
				for index in [p-n-2,p-n-1,p,p-n-2,p,p-1]: surf.add_index(index)
	surf.generate_normals()
	node.mesh=surf.commit()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

var optical_exclusions:Array[RID]=[]
var eddies=PackedVector4Array()
var wake_clock=0.
func cart(p):
	var a=RigidBody3D.new()
	add_child(a)
	a.add_to_group("carts")
	a.mass=24
	optical_exclusions.append(a.get_rid())
	contact_patch(a,Vector3(0,.026,0),Vector2(.94,1.22),0.,.59)
	a.axis_lock_linear_y=true
	a.axis_lock_angular_x=true
	a.axis_lock_angular_z=true
	a.linear_damp=1.35
	a.angular_damp=2
	a.position=p
	a.rotation.y=rng.randf_range(-2,2)
	solid(a,Vector3(0,.52,0),Vector3(.66,1,.97))
	for d in [-1,1]:
		for z in [-.4,.4]:
			box(a,Vector3(d*.29,.54,z),Vector3(.038,.94,.038),"92949a")
			box(a,Vector3(d*.29,.1,z),Vector3(.09,.2,.17),"171820")
		for y in [.27,.52,.65,.78,.91]:
			box(a,Vector3(d*.29,y,0),Vector3(.032,.035,.83),"aab4bb")
			box(a,Vector3(0,y,d*.4),Vector3(.59,.032,.032),"aab4bb")
	box(a,Vector3(0,1,.4),Vector3(.68,.065,.065),"9e3524")

var marks=Image.create(1536,1536,false,Image.FORMAT_R8)
var mark_map:ImageTexture
var changed=false
var wet_start=[false,false]
var smoke_power=[0.,0.]
var flakes:ShaderMaterial
var weather:MultiMeshInstance3D
var cloud_sheet:MeshInstance3D
var air_time=0.
var lens_velocity=Vector3.ZERO
var last_velocity=Vector3.ZERO
var shock=Vector3.ZERO
var shock_time=2.
var kick=Vector3.ZERO
var beam_nodes=[]
var head_lamps=[]
var rear_level=0.
var front_lens
var lens_shader=Shader.new()
var light_mode=0
var beam_range=23.
var beam_slope=.79

func set_lights(mode):
	light_mode=mode if running else 0
	var on=light_mode!=0
	var high=light_mode==2
	beam_range=52. if high else 23.
	beam_slope=.49 if high else .79
	front_lens.set_shader_parameter("mode",float(light_mode))
	for i in head_lamps.size():
		var lamp=head_lamps[i]
		lamp.visible=on
		lamp.spot_range=beam_range+1.
		lamp.spot_angle=30. if high else 57.
		lamp.spot_angle_attenuation=4.8 if high else 3.9
		lamp.rotation.x=-.014 if high else -.104
		lamp.rotation.y=-sign(lamp.position.x)*(.014 if high else .112)
		lamp.spot_attenuation=.065 if high else .19
		beam_nodes[i].rotation.y=lamp.rotation.y
		beam_nodes[i].visible=on
		beam_nodes[i].material_override.set_shader_parameter("high",float(high))
		beam_nodes[i].material_override.set_shader_parameter("reach",beam_range)
		beam_nodes[i].material_override.set_shader_parameter("slope",beam_slope)
	if flakes: flakes.set_shader_parameter("mode",float(light_mode))
	set_tail(false)

func set_tail(braking):
	var on=braking or light_mode!=0
	for source in tail_pair:
		source.visible=on
		source.light_energy=2.28 if braking else 1.48
	rear_level=(4. if braking else .65) if on else 0.
	brakes[0].set_shader_parameter("tail",float(light_mode!=0))
	brakes[0].set_shader_parameter("stop",braking)
	brakes[0].set_shader_parameter("reverse_light",running and gear==-1)

func switch_lights(high):
	if not running:
		warn_driver("Сначала запусти двигатель — E")
		return
	if high: set_lights(1 if light_mode==2 else 2)
	else: set_lights(1 if light_mode==0 else 0)
	warn_driver(["Фары выключены","Ближний свет","Дальний свет"][light_mode])


func finish_scene():
	add_child(hud)
	hud.visible=false
	markers.visible=false
	marks.fill(Color.BLACK)
	mark_map=ImageTexture.create_from_image(marks)
	winter_mat.set_shader_parameter("tread",mark_map)
	if DisplayServer.get_name()=="headless": return
	setup_plume()
	weather=MultiMeshInstance3D.new()
	add_child(weather)
	weather.layers=2
	weather.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var field=MultiMesh.new()
	field.transform_format=MultiMesh.TRANSFORM_3D
	field.mesh=QuadMesh.new()
	field.mesh.size=Vector2(.076,.124)
	field.instance_count=41300
	field.custom_aabb=AABB(Vector3(-52,-1,-48),Vector3(104,14,96))
	var snowfall=RandomNumberGenerator.new()
	snowfall.seed=752
	for j in field.instance_count:
		field.set_instance_transform(j,Transform3D(Basis.IDENTITY,Vector3(snowfall.randf_range(-51,51),snowfall.randf_range(0,11),snowfall.randf_range(-47,47))))
	weather.multimesh=field
	var snowflake=ShaderMaterial.new()
	snowflake.shader=Shader.new()
	snowflake.shader.code="""
shader_type spatial;
render_mode blend_mix,depth_draw_never,cull_disabled,unshaded;
uniform mat4 car_local;
uniform float mode;
varying float beam;
varying float pool;
varying vec3 pool_color;
varying float fade;
void vertex(){
 vec3 wp=MODEL_MATRIX[3].xyz;
 float seed=fract(float(INSTANCE_ID)*.73519);
 float drift=fract(float(INSTANCE_ID)*.31783);
 float phase=seed*31.+TIME*(.62+drift*1.25);
 float gust=sin(wp.z*.27+wp.x*.081+TIME*.49);
 wp.x=mod(wp.x+51.+TIME*(.38+drift*.42)+.45*gust+.13*sin(phase),102.)-51.;
 wp.y=mod(wp.y-TIME*(.70+1.12*seed),11.);
 wp.z=mod(wp.z+47.+TIME*(seed-.5)*.65+.31*cos(phase*.79),94.)-47.;
 VERTEX.xy*=.84+.63*seed;
 VERTEX.x+=(.21+.13*gust)*VERTEX.y;
 vec2 pole=vec2(-35.+29.*clamp(round((wp.x+35.)/29.),0.,2.),wp.z< -7.5?-24.:(wp.z<19.?9.:29.));
 pool_color=((pole.x< -30. && pole.y<0.) || (pole.x>20. && pole.y==9.))?vec3(.62,.80,.99):vec3(.91,.70,.44);
 float height=6.7-wp.y;
 pool=smoothstep(-.4,.85,height)*exp(-dot(wp.xz-pole,wp.xz-pole)/(1.6+height*height*.85));
 VERTEX.xy*=.62+.51*fract(float(INSTANCE_ID)*.618);
 vec3 rel=(car_local*vec4(wp,1.)).xyz;
 float depth=-rel.z-2.158;
 float high=step(1.5,mode);
 float side=abs(rel.x)-.637-depth*mix(.112,.014,high);
 float height_over=rel.y-.62+depth*mix(.066,.012,high);
 vec2 cone=vec2(side/mix(.55,.245,high),height_over/mix(.15,.17,high));
 beam=step(.5,mode)*(1.-smoothstep(.27,1.,length(cone)/max(.1,depth)))*smoothstep(.05,.52,depth)*(1.-smoothstep(mix(7.,19.,high),mix(22.,50.,high),depth));
 fade=smoothstep(.04,1.3,wp.y)*(1.-smoothstep(8.,11.,wp.y));
 MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0]*length(MODEL_MATRIX[0].xyz),INV_VIEW_MATRIX[1]*length(MODEL_MATRIX[1].xyz),INV_VIEW_MATRIX[2],vec4(wp,1.));
}
void fragment(){
 vec2 u=UV-.5;
 u.x+=(.14+.09*sin(TIME+fade*8.))*u.y;
 ALBEDO=vec3(.15,.168,.203)+vec3(.89,.865,.80)*beam+pool_color*pool;
 ALPHA=min(.85,.34+.62*beam+.54*pool)*fade*(1.-smoothstep(.02,.48,length(u)));
}"""
	field.mesh.material=snowflake
	flakes=snowflake
	cloud_sheet=MeshInstance3D.new()
	add_child(cloud_sheet)
	cloud_sheet.mesh=PlaneMesh.new()
	cloud_sheet.mesh.size=Vector2(122.,122.)
	cloud_sheet.position.y=2.84
	cloud_sheet.layers=2
	cloud_sheet.cast_shadow=0
	var haze=ShaderMaterial.new()
	haze.shader=Shader.new()
	haze.shader.code="""
shader_type spatial;
render_mode blend_mix,depth_draw_never,cull_disabled,unshaded,fog_disabled;
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
float clearance(vec2 uv, mat4 inv_proj, float z){
 vec4 hit=inv_proj*vec4(vec3(uv,texture(depth_map,uv).r)*2.-1.,1.);
 return max(0.,z-hit.z/hit.w);
}

uniform vec4 history[14];
uniform float seconds;
varying vec2 world;
""" + LAMP_TINT + """
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;}
float hash(vec2 p){vec3 a=fract(vec3(p.xyx)*.1031);a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);}
float noise2(vec2 p){vec2 i=floor(p),u=fract(p);u=u*u*(3.-2.*u);return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+1.),u.x),u.y);}
void fragment(){
 vec2 p=world-vec2(.55,.18)*TIME;
 float fringe=0.;
 float hollow=0.;
 vec2 push=vec2(0.);
 for(int i=0;i<14;i++){
  float age=seconds-history[i].z;
  float life=history[i].w*smoothstep(0.,.21,age)*(1.-smoothstep(.37,1.55,age));
  vec2 q=world-history[i].xy-vec2(.55,.18)*age;
  float radius=length(q);
  float edge=radius-1.05-age*1.65;
  float wave=life*exp(-edge*edge*1.46);
  fringe=max(fringe,wave);
  hollow=max(hollow,life*exp(-radius*radius*.54));
  push+=(q+.61*vec2(q.y,-q.x)*sin(age*5.+world.x))*wave/(radius+.1);
 }
 p-=push*.48;
 p+=vec2(noise2(p*.32+TIME*.11),noise2(p*.21-TIME*.16))*1.4;
 float fog=noise2(p*vec2(.077,.16))*.61+noise2(p*.35+TIME*.043)*.27+noise2(p*.84)*.12;
 vec2 pole=vec2(23.+29.*clamp(round((world.x-23.)/29.),-2.,0.),world.y< -7.5?-24.:(world.y<19.?9.:29.));
 float glow=exp(-dot(world-pole,world-pole)*.048);
 ALBEDO=mix(vec3(.125,.158,.2),lamp_tint(pole)*.85,glow);
 ALPHA=smoothstep(.0,3.8,clearance(SCREEN_UV,INV_PROJECTION_MATRIX,VERTEX.z))*(.022+.24*glow+(.09*fringe)*(.4+.6*glow))*smoothstep(.22,.74,fog)*(1.-.73*hollow);
}"""
	cloud_sheet.mesh.material=haze

# The road samples a single world-space mask. Successive wheel contacts
# share texels, even across a tile border. Overlaps never stack opacity.
func mark(d,point,intensity):
	if not weather: return
	var old=last_track[d]
	last_track[d]=point
	if intensity<.03 or point.y>.015:
		wet_start[d]=false
		return
	var a=(Vector2(old.x,old.z)+Vector2(48,48))*16.
	var b=(Vector2(point.x,point.z)+Vector2(48,48))*16.
	if not wet_start[d] or a.distance_squared_to(b)>64.: a=b
	wet_start[d]=true
	var path=b-a
	var length2=max(.00001,path.length_squared())
	for y in range(maxi(0,floori(min(a.y,b.y))-2),mini(1536,ceili(max(a.y,b.y))+3)):
		for x in range(maxi(0,floori(min(a.x,b.x))-2),mini(1536,ceili(max(a.x,b.x))+3)):
			var q=Vector2(x+.5,y+.5)-a
			var edge=(q-path*clamp(q.dot(path)/length2,0.,1.)).length()
			var k=intensity*(1.-smoothstep(.92,2.13,edge))
			if k>marks.get_pixel(x,y).r:
				marks.set_pixel(x,y,Color(k,0,0))
				changed=true

func contact_patch(parent,center,size,yaw,opacity):
	var patch=MeshInstance3D.new()
	patch.mesh=PlaneMesh.new()
	patch.mesh.size=size
	patch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink=ShaderMaterial.new()
	if not materials.has("occlusion"):
		var fx=Shader.new()
		fx.code="""
shader_type spatial;
render_mode unshaded,blend_mix,depth_draw_never,cull_disabled;
uniform float strength;
void fragment(){
 vec2 d=abs(UV*2.-1.);
 float edge=pow(pow(d.x,3.)+pow(d.y,3.),.333);
 ALBEDO=vec3(.001,.002,.006);
 ALPHA=strength*(1.-smoothstep(.38,1.,edge));
}"""
		materials["occlusion"]=fx
	ink.shader=materials["occlusion"]
	ink.set_shader_parameter("strength",opacity)
	patch.mesh.material=ink
	parent.add_child(patch)
	patch.position=center
	patch.rotation.y=yaw

var parked_meshes={}
func parked_model(id):
	# Collapse the stationary fleet by material. No baking of suspension or wheels on the player.
	if not parked_meshes.has(id):
		var source=get_car_model(id+"_park" if FileAccess.file_exists("res://cars/"+id+"_park.glb") else id)
		var groups={}
		for piece in source.find_children("*","MeshInstance3D",true,false):
			var xf=piece.transform
			var parent=piece.get_parent()
			while parent!=source:
				xf=parent.transform*xf
				parent=parent.get_parent()
			for k in piece.mesh.get_surface_count():
				var mat=piece.mesh.surface_get_material(k)
				if not groups.has(mat):
					groups[mat]=SurfaceTool.new()
					groups[mat].begin(Mesh.PRIMITIVE_TRIANGLES)
					groups[mat].set_material(mat)
				groups[mat].append_from(piece.mesh,k,xf)
		var joined=ArrayMesh.new()
		for group in groups.values(): group.commit(joined)
		parked_meshes[id]=joined
		source.free()
	var instance=MeshInstance3D.new()
	instance.mesh=parked_meshes[id]
	var container=Node3D.new()
	container.add_child(instance)
	return container

var fleet={}
var parked_index=0
func get_car_model(id):
	if not fleet.has(id):
		var loader=GLTFDocument.new()
		var st=GLTFState.new()
		var err=loader.append_from_file("res://cars/"+id+".glb",st)
		if err!=OK:
			push_error("Missing car: "+id)
			return null
		fleet[id]=loader.generate_scene(st)
	return fleet[id].duplicate()

func _exit_tree():
	for template in fleet.values():
		template.free()

func sedan(root,c,active):
	var id="E38"
	if not active:
		var variant=rng.randf()
		id=["Lada","W463","E38","VAZ2107","E38","Lada","W463"][parked_index%7]
		parked_index+=1
		if parked_index<=3: c=["871b2b","25282c","25354b"][parked_index-1]
		elif variant<.3: c="777b80" if id=="VAZ2107" else "181d22"
	if id=="E38": c="060708"
	var n=get_car_model(id) if active else parked_model(id)
	root.add_child(n)
	contact_patch(root,Vector3(0,.042,.08),Vector2(2.94,5.92),0.,.77)
	if active:
		solid(root,Vector3(0,.78,0),Vector3(1.84,1.18,4.52))
	else:
		var bounds={"Lada":Vector3(1.6,1.2,4.07),"E38":Vector3(1.86,1.22,5.05),"VAZ2107":Vector3(1.65,1.2,4.16),"W463":Vector3(1.95,1.6,4.76)}
		solid(root,Vector3(0,.96 if id=="W463" else .78,.10 if id=="E38" else 0.),bounds[id])
	var unique={}
	for obj in n.find_children("*","MeshInstance3D",true,false):
		if active: obj.layers=8
		for slot in obj.mesh.get_surface_count():
			var source=obj.mesh.surface_get_material(slot)
			if not source: continue
			var key=source.resource_name
			if key=="CarBody":
				var aged=source.duplicate()
				aged.roughness=.265
				aged.metallic=.1
				aged.clearcoat_enabled=true
				aged.clearcoat=.32
				aged.clearcoat_roughness=.38
				obj.set_surface_override_material(slot,aged)
			if key.begins_with("Paint") or key=="Glass":
				if not unique.has(key):
					unique[key]=finish_material("101623" if key=="Glass" else c,id)
				obj.set_surface_override_material(slot,unique[key])
			if id=="E38" and (key=="RearLens" or key=="FrontLens"):
				if not unique.has(key):
					var lamp=ShaderMaterial.new()
					lamp.shader=lens_shader
					lamp.set_shader_parameter("rear",key=="RearLens")
					unique[key]=lamp
					if active:
						if key=="RearLens": brakes.append(lamp)
						else: front_lens=lamp
				obj.set_surface_override_material(slot,unique[key])
	if not active: return
	body=n
	for i in 4:
		var hub=n.find_child("Wheel"+str(i),true,false)
		var pivot=Node3D.new()
		n.add_child(pivot)
		pivot.position=Vector3(-.85 if i%2==0 else .85,TYRE,-1.43 if i<2 else 1.43)
		var offset=hub.position-pivot.position
		hub.reparent(pivot,false)
		hub.position=offset
		wheels.append(pivot)
		rims.append(hub)
	if drift_test: print("Garage: ",fleet.keys()," | lamps: ",brakes.size()," | wheels: ",rims.size()," | finishes: ",unique.keys())
	for d in [-1,1]:

		var l=SpotLight3D.new()
		n.add_child(l)
		l.position=Vector3(d*.637,.62,-2.158)
		l.light_cull_mask=7
		l.shadow_caster_mask=7
		l.shadow_enabled=true
		# Use the far faces of closed casters so the lit side doesn't shadow itself.
		l.shadow_reverse_cull_face=true
		l.shadow_bias=.28
		l.shadow_normal_bias=1.48
		l.light_specular=.22
		l.shadow_blur=1.12
		l.shadow_opacity=.78
		l.light_color=Color("fff8ec")
		var beam=MeshInstance3D.new()
		n.add_child(beam)
		beam.position=l.position
		beam.layers=2
		beam.cast_shadow=0
		beam.mesh=ImmediateMesh.new()
		beam_nodes.append(beam)
		head_lamps.append(l)
		var fill=light(l,Vector3(0,0,.26),"ffeac9",.0,1.65)
		fill.light_specular=.04
		fill.light_cull_mask=7
		var mist=ShaderMaterial.new()
		mist.shader=Shader.new()
		mist.shader.code="""
shader_type spatial;
render_mode blend_mix,fog_disabled,unshaded,depth_draw_never,cull_disabled;
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
float clearance(vec2 uv, mat4 inv_proj, float z){
 vec4 hit=inv_proj*vec4(vec3(uv,texture(depth_map,uv).r)*2.-1.,1.);
 return max(0.,z-hit.z/hit.w);
}
uniform float high;
uniform float reach;
uniform float slope;
varying vec3 loc;
varying vec2 world;
varying vec3 eye;
void vertex(){
 loc=VERTEX;
 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
 eye=transpose(mat3(MODEL_MATRIX))*(CAMERA_POSITION_WORLD-MODEL_MATRIX[3].xyz);
}
float hash(vec2 p){vec3 a=fract(vec3(p.xyx)*.1031);a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);}
float noise2(vec2 p){vec2 i=floor(p),u=fract(p);u=u*u*(3.-2.*u);return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+1.),u.x),u.y);}

float profile(vec2 sample_pos){
 float dist=max(0.,-sample_pos.y);
 float lateral=abs(sample_pos.x);
 float core=lateral/(.15+dist*mix(.345,.145,high));
 float skirt=lateral/(.21+dist*mix(.61,.355,high));
 return mix(exp(-skirt*skirt*1.9),exp(-core*core*1.6),mix(.43,.59,high));
}
void fragment(){
 float dist=max(.0,-loc.z);
 // Integrate three heights along the view ray inside the clipped light fan.
 vec3 view_dir=normalize(eye-loc);
 float thickness=min(.09+dist*mix(.073,.092,high),.65);
 vec2 step_xz=view_dir.xz*thickness/max(.42,abs(view_dir.y));
 float lobe=.50*profile(loc.xz)+.25*(profile(loc.xz-step_xz)+profile(loc.xz+step_xz));
 lobe*=1.-smoothstep(.63,1.,abs(loc.x)/max(.001,dist*slope));
 float near_fade=smoothstep(.01,.54,dist)*(.57+.43*smoothstep(.32,1.9,dist));
 vec2 p=world-vec2(.55,.18)*TIME;
 p+=.81*vec2(noise2(p*.39+TIME*.09),noise2(p*.52-TIME*.13));
 float fog=noise2(p*.49)*.6+noise2(p*.96)*.28+noise2(p*2.15)*.12;
 fog=.72*fog+.28*noise2(p*.33+vec2(TIME*.46,-TIME*.38));
 float scatter=.70+.55*smoothstep(.14,.86,fog);
 float falloff=(1.-smoothstep(.31,1.,dist/reach))/(1.+dist*mix(.135,.070,high));
 float facing=-view_dir.z;
 float density=mix(.089,.12,high)*(.78+.61*smoothstep(-.3,.86,facing));
 ALBEDO=vec3(1.,.968,.915);
 ALPHA=smoothstep(.0,.7,clearance(SCREEN_UV,INV_PROJECTION_MATRIX,VERTEX.z))*near_fade*lobe*scatter*falloff*density;
}"""
		beam.material_override=mist

	for side in [-1,1]:
		var source=light(n,Vector3(.651*side,.734,2.54),"ff220b",.65,3.6)
		source.light_specular=.18
		source.light_cull_mask=7
		source.shadow_enabled=false
		tail_pair.append(source)
	rear_light=tail_pair[0]

func beam_depth(space,query,pose,u):
	var dir=Vector3((2.*u-1.)*beam_slope,0.,-1.)
	query.to=pose.origin+pose.basis*dir*beam_range
	var hit=space.intersect_ray(query)
	return beam_range if hit.is_empty() else max(.001,(pose.origin-hit.position).dot(pose.basis.z)-.04)

func beam_vertex(mesh,u,d):
	mesh.surface_add_vertex(Vector3.ZERO)
	mesh.surface_add_vertex(Vector3((2.*u-1.)*beam_slope,0.,-1.)*d)

func scatter_beams():
	# Sample the obstacle silhouette at headlamp height, excluding the car.
	var space=get_world_3d().direct_space_state
	for k in beam_nodes.size():
		var beam=beam_nodes[k]
		var mesh=beam.mesh
		mesh.clear_surfaces()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var pose=beam.get_global_transform_interpolated()
		var query=PhysicsRayQueryParameters3D.create(pose.origin+pose.basis.z*.46,pose.origin,1,optical_exclusions)
		query.hit_from_inside=true
		var gap=beam_range
		var prev=beam_range
		for j in 97:
			var u=j/96.
			var extent=beam_depth(space,query,pose,u)
			if j>0 and abs(extent-prev)>.32:
				var a=u-1./96.
				var b=u
				var left=prev
				var right=extent
				for step in 6:
					var mid=(a+b)*.5
					var d=beam_depth(space,query,pose,mid)
					if abs(d-left)<abs(d-right):
						a=mid
						left=d
					else:
						b=mid
						right=d
				beam_vertex(mesh,a,left)
				beam_vertex(mesh,b,right)
			if abs(2.*u-1.)*beam_slope<.19: gap=min(gap,extent)
			beam_vertex(mesh,u,extent)
			prev=extent
		mesh.surface_end()
		head_lamps[k].light_energy=(8.75 if light_mode==2 else 5.35)*smoothstep(.04,3.8,gap)
		head_lamps[k].get_child(0).light_energy=1.35*(1.-smoothstep(.15,2.1,gap))
		beam.visible=gap>.01

var mirror_cam:Camera3D
func create_mirror():
	if DisplayServer.get_name()=="headless": return
	var target=SubViewport.new()
	target.size=Vector2i(736,414)
	target.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	target.positional_shadow_atlas_size=1024
	target.world_3d=get_viewport().world_3d
	add_child(target)
	mirror_cam=Camera3D.new()
	mirror_cam.cull_mask=13
	mirror_cam.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	target.add_child(mirror_cam)
	winter_mat.set_shader_parameter("reflection",target.get_texture())

# Keep detail on light-coloured surfaces hit by both headlights. The overhead
# fixtures retain their full diffuse response. ATTENUATION includes cast shadows.
const WINTER_DIFFUSE="""
uniform float grazing_gain=1.;
void light(){
 float low_angle=1.-smoothstep(.24,.76,abs((mat3(INV_VIEW_MATRIX)*LIGHT).y));
 vec3 flux=LIGHT_COLOR*ATTENUATION/PI;
 float peak=max(flux.r,max(flux.g,flux.b));
 float diffuse=max(0.,dot(NORMAL,LIGHT));
 DIFFUSE_LIGHT+=flux*diffuse*mix(1.,grazing_gain,low_angle)/(1.+low_angle*max(0.,peak-.25)*1.66);
}
"""

func lot():
	var ground=box(self,Vector3(0,-0.1,0),Vector3(180,0.2,180),"232833")
	var mat=ShaderMaterial.new()
	var mat_fx=Shader.new()
	mat_fx.code="""
shader_type spatial;
uniform sampler2D reflection:filter_linear,repeat_disable;
uniform sampler2D tread : filter_linear,repeat_disable;
uniform sampler2D winter : filter_linear,repeat_disable;
uniform int mode=0;
varying vec3 pos;
void vertex(){pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float hash(vec2 p){vec3 a=fract(vec3(p.xyx)*.1031);a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);}
float noise2(vec2 p){vec2 i=floor(p),u=fract(p);u=u*u*(3.-2.*u);return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+1.),u.x),u.y);}
void fragment(){
vec2 p=pos.xz;
float g=noise2(p*21.);
float skid=texture(tread,(p+48.)/96.).r;

vec3 m=texture(winter,(p+48.)/96.).rgb;
if(mode>0){m=vec3(float(mode==2),float(mode==3),float(mode==4));}
float snow=m.r;
float slush=m.g;
float ice=m.b;
float fine=noise2(p*4.)*.52+noise2(p*9.)*.28+g*.2;
float cloud=noise2(p*.39)*.54+noise2(p*1.31)*.46;
vec2 pole=vec2(23.+29.*clamp(round((p.x-23.)/29.),-2.,0.),p.y< -7.5?-24.:(p.y<19.?9.:29.));
vec2 q=p-pole;
float crust=1.-smoothstep(.85,2.95,length(q*vec2(.84,.72))+(cloud-.5)*2.8+(fine-.5)*2.);
// Aggregate and two sets of wheel paths in the slush.
float coarse=noise2(p*.21);
float bent=p.x+.27*sin(p.y*.35)+.013*(fine-.5);
float path1=abs(abs(bent)-.81);
float path2=abs(abs(p.y-.07*p.x-.65*sin(p.x*.24))-.8);
float rut=1.-smoothstep(.085,.245,min(path1,path2)+.08*(fine-.5));
float lane=abs(mod(p.y+10.,20.)-10.);
float edge=1.-smoothstep(1.9,3.8,lane+1.6*(cloud-.5));
float churn=clamp(snow*.27+slush*.16+edge*.34,0.,1.);
float frostMask=clamp(crust*.94+churn*smoothstep(.29,.78,cloud*.65+fine*.34+coarse*.18),0.,1.)*(1.-.67*rut);
float wet=.27+.55*smoothstep(.23,.84,.50*cloud+.43*coarse+.07*fine+.04*rut);
// Filter subpixel stone grain, reserving high contrast for actual water.
float footprint=length(fwidth(p));
vec2 stone=mat2(vec2(.8,.6),vec2(-.6,.8))*p;
float gravel=mix(noise2(stone*39.),.5,smoothstep(.012,.036,footprint));
float grit=.746+.12*fine+.23*mix(g,.5,smoothstep(.028,.075,footprint))+.15*gravel;
float basin=.51*noise2(p*vec2(.31,.53)+vec2(.43,1.52))+.26*noise2(p*.83)+.14*cloud+.09*fine+.054*rut;
float water=smoothstep(.63,.724,basin)*(1.-frostMask);
float frost=mix(.22*frostMask,frostMask,smoothstep(.0,.42,crust));
wet=clamp(wet+.25*water,0.,1.);
vec3 tar=vec3(.204,.201,.204)*grit*(1.-.28*wet-.08*rut);
float stripe=abs(mod(p.x+1.5,3.)-1.5);
float aa=max(.012,fwidth(p.x));
float paint=(1.-smoothstep(.043-aa*.45,.043+aa*.45,stripe))*(1.-smoothstep(2.76,2.81,lane))*step(5.5,abs(p.x))*step(abs(p.x),36.1);
paint*=1.-step(20.,p.x)*step(p.y,-26.);
paint+=step(abs(abs(p.y)-20.),.063)*step(abs(mod(p.x+1.,4.)-2.),1.)*step(abs(p.x),40.);
tar=mix(tar,vec3(.47,.476,.455),paint*smoothstep(.15,.55,fine));
float powder=smoothstep(.45,.78,cloud*.55+coarse*.23+fine*.22)*(1.-.75*wet);
ALBEDO=mix(tar*(1.-.32*water),vec3(.73,.745,.751)*(.42+.75*fine),max(frost,powder*.072));
ALBEDO*=1.-skid*(.44+.32*frost);
float film=wet*(1.-frost);
ROUGHNESS=mix(mix(.51,.32,film),.19,water)+.32*frost;
SPECULAR=(.135+.06*film)*(1.-.6*water);
vec3 eyeDir=normalize(CAMERA_POSITION_WORLD-pos);
float fresnel=pow(1.-clamp(eyeDir.y,0.,1.),5.);
// Slopes in world coordinates, filtered to keep the grains stable as the camera moves.
float aaG=1.-smoothstep(.018,.056,length(fwidth(p)));
vec2 slope=vec2(fine-.5,noise2(stone*5.2)-.5)*.024+vec2(g-.5,gravel-.5)*.013*aaG;
slope*=1.-.91*water;
NORMAL=normalize(mat3(VIEW_MATRIX)*vec3(slope.x,1.,slope.y));
vec2 uv=vec2(SCREEN_UV.x,1.-SCREEN_UV.y);
vec2 pixel=1./vec2(textureSize(reflection,0));
vec2 spread=pixel*mix(vec2(3.1,10.5),vec2(.48,.85),water)*(.98-.29*film);
uv+=spread*vec2(slope.x,-slope.y)*15.;
vec3 reflected=texture(reflection,uv).rgb*.14;
// A softer, elongated footprint on coarse asphalt, narrow on standing water.
for(int j=0;j<7;j++){
 float angle=1.5708+1.199982*float(j);
 vec2 offset=vec2(cos(angle),sin(angle))*spread*sqrt((float(j)+.5)/7.);
 reflected+=.06142857*(texture(reflection,uv+offset).rgb+texture(reflection,uv-offset).rgb);
}
float visibility=(1.-frost)*(1.-.42*skid);
float factor=mix(.13+.33*film,.61,water);
float peak=max(reflected.r,max(reflected.g,reflected.b));
factor+=smoothstep(.09,.65,peak)*(.23+.07*film);
factor+=fresnel*(1.-factor);
EMISSION=reflected*visibility*factor*mix(.874+.15*fine,1.,water)*vec3(1.,.98,.93);
}"""
	mat.shader=mat_fx
	winter_mat=mat
	prepare_map()
	ground.free()
	for x in range(-48,48,8):
		for z in range(-48,48,8):
			var tile=box(self,Vector3(x+4,-0.1,z+4),Vector3(8,0.2,8),"232833")
			tile.cast_shadow=0
			tile.layers=2
			tile.material_override=mat
	for d in [-1,1]:
		obstacle(Vector3(d*44,0.45,0),Vector3(1,1,80),"575865")
		obstacle(Vector3(0,0.45,d*40),Vector3(89,1,1),"575865")
	for z in [-30,-10,10,30]:
		for x in range(-36,37,3):
			if abs(x)<6 or (z==-30 and x in [24,27]): continue

			if x<33 and abs(x)>7 and not (z==-30 and x>=21) and rng.randf()<0.41:
				var parked=StaticBody3D.new()
				add_child(parked)
				parked.position=Vector3(x+1.5,0,z)
				parked.rotation.y=rng.randf_range(-0.09,0.09)
				sedan(parked,["505762","78282b","26384b","96989a","293537"][rng.randi()%5],false)
	var snow=ShaderMaterial.new()
	snow.shader=Shader.new()
	snow.shader.code="""
shader_type spatial;
varying vec3 wp;
float h(vec2 p){vec3 a=fract(vec3(p.xyx)*.1031);a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);}
float grain(vec2 p){vec2 i=floor(p),u=fract(p);u=u*u*(3.-2.*u);return mix(mix(h(i),h(i+vec2(1,0)),u.x),mix(h(i+vec2(0,1)),h(i+1.),u.x),u.y);}
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 vec2 uv=wp.xz+wp.y*.29;
 float fine=grain(uv*5.)*.58+grain(uv*14.)*.29+grain(uv*36.)*.13;
 float dirt=smoothstep(.045,.31,wp.y+.25*(grain(uv*1.3)-.5)+.22*(fine-.5));
 ALBEDO=mix(vec3(.47,.469,.472),vec3(.84,.875,.91),dirt)*(.67+.53*fine);
 ROUGHNESS=.84+.12*fine;
 NORMAL=normalize(NORMAL+vec3(.14*(fine-.5),.09*(grain(uv*8.)-.5),0.));
}"""+WINTER_DIFFUSE
	snow.set_shader_parameter("grazing_gain",.48)
	materials["snow"]=snow
	var fixture_shader=Shader.new()
	fixture_shader.code="""
shader_type spatial;
uniform vec3 paint : source_color;
void fragment(){
 ALBEDO=paint;
 ROUGHNESS=.85;
}
"""+WINTER_DIFFUSE
	var steel=ShaderMaterial.new()
	steel.shader=fixture_shader
	steel.set_shader_parameter("paint",Color("50505a"))
	var concrete=ShaderMaterial.new()
	concrete.shader=fixture_shader
	concrete.set_shader_parameter("paint",Color("938d80"))
	# Shared haze volume. Every slice is physically below the diffuser,
	# so it cannot wash over the top of its own housing at a grazing angle.
	var layers=SurfaceTool.new()
	layers.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 24:
		var t=(i+.5)/24.
		var drop=6.52*t*t
		var radius=Vector2(.63,.86)+Vector2.ONE*drop*.86
		for j in 16:
			for corner in [Vector2.ZERO,Vector2.from_angle(j*TAU/16.),Vector2.from_angle((j+1)*TAU/16.)]:
				layers.set_uv(corner)
				layers.add_vertex(Vector3(corner.x*radius.x,-drop,corner.y*radius.y))
	var air_mesh=layers.commit()
	var shaft_shader=Shader.new()
	shaft_shader.code="""
shader_type spatial;
render_mode unshaded,blend_mix,depth_draw_never,cull_disabled,fog_disabled;
uniform vec3 tint;
varying vec3 wp;
varying float drop;
void vertex(){
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 drop=-VERTEX.y;
}
void fragment(){
 float r2=dot(UV,UV);
 float skirt=1.-smoothstep(.42,1.,r2);
 float swirl=.94+.085*sin(wp.x*2.7+wp.z*1.6-TIME*.88+sin(wp.z*3.+TIME*.28));
 float weight=.021+.072*exp(-drop*1.42);
 ALBEDO=tint*1.1;
 ALPHA=clamp(weight*exp(-r2*2.7)*skirt*swirl*smoothstep(.15,1.3,wp.y),0.,.099);
}
"""
	for x in [-35,-6,23]:
		for z in [-24,9,29]:
			snowbank(x,z)
			var cold=(x==-35 and z==-24) or (x==23 and z==9)
			var pole_color="b6d6ff" if cold else "ffb870"
			var pole_body=obstacle(Vector3(x,3.5,z),Vector3(0.17,7,0.17),"50505a")
			for part in pole_body.get_children():
				if part is MeshInstance3D:
					part.layers=4
					part.material_override=steel
			var base=obstacle(Vector3(x,0.4,z),Vector3(0.76,0.8,0.76),"a39777")
			for part in base.get_children():
				if part is MeshInstance3D: part.material_override=concrete
			box(self,Vector3(x,6.98,z),Vector3(1.58,.086,.084),"36383a").layers=4
			box(self,Vector3(x,6.45,z),Vector3(.23,.38,.23),"444348").layers=4
			for side in [-1,1]:
				box(self,Vector3(x+.72*side,7,z),Vector3(.36,.14,.87),"414347").layers=4
				box(self,Vector3(x+.72*side,6.93,z),Vector3(.37,.044,.86),"d6eaff" if cold else "ffce97",1.26).layers=4
				# Light leaking through the edge of the diffuser under the housing.
				box(self,Vector3(x+.72*side,6.951,z+.427),Vector3(.34,.026,.034),pole_color,1.2).layers=4
				for rib in range(-3,4):
					box(self,Vector3(x+.72*side,7.079,z+rib*.09),Vector3(.31,.016,.026),"666666").layers=4
				var shaft=MeshInstance3D.new()
				shaft.mesh=air_mesh
				shaft.cast_shadow=0
				shaft.layers=2
				add_child(shaft)
				shaft.position=Vector3(x+.72*side,6.899,z)
				var air=ShaderMaterial.new()
				air.shader=shaft_shader
				air.render_priority=1
				air.set_shader_parameter("tint",Vector3(.59,.74,1.) if cold else Vector3(1.,.61,.305))
				shaft.material_override=air
				var lamp=SpotLight3D.new()
				add_child(lamp)
				lamp.position=Vector3(x+.72*side,6.89,z)
				lamp.light_cull_mask=11
				lamp.shadow_caster_mask=11
				lamp.rotation.x=-PI*.5
				lamp.spot_range=14.5
				lamp.spot_angle=60.
				lamp.spot_angle_attenuation=1.12
				lamp.spot_attenuation=1.03
				lamp.light_color=Color(pole_color)
				lamp.light_energy=2.95
				lamp.shadow_blur=2.1
				lamp.shadow_opacity=.8
				lamp.shadow_enabled=true
				lamp.shadow_bias=.24
				lamp.shadow_reverse_cull_face=true
				lamp.shadow_normal_bias=1.6
				lamp.light_specular=.047
			# Keep the original seed sequence for subsequent scenery.
			for i in 28*5: rng.randf()
	for d in [-1,1]:
		for i in range(-39,40):
			mound(Vector3(i,0,d*39),Vector3(3,rng.randf_range(.36,1.15),2.6))
			mound(Vector3(d*43,0,i),Vector3(2.6,rng.randf_range(.36,1.1),3))
	for p in [Vector3(-4,0,10),Vector3(-3.3,0,11),Vector3(6,0,-8),Vector3(13,0,19),Vector3(12,0,20),Vector3(-8,0,-22)]:
		cart(p)
	add_child(markers)
	var bank=StaticBody3D.new()
	add_child(bank)
	bank.position=Vector3(0,.45,-38.1)
	var ridge=CollisionShape3D.new()
	ridge.shape=BoxShape3D.new()
	ridge.shape.size=Vector3(82,.9,2.4)
	bank.add_child(ridge)
	obstacle(Vector3(0,4,-43),Vector3(82,8,7),"354158")
	box(self,Vector3(0,5,-39.4),Vector3(81,0.18,0.16),"ff461b",2)
	signboard(Vector3(-12,6.6,-39.2),"С Е В Е Р Н Ы Й",0.028)
	for i in range(-37,39,3):
		box(self,Vector3(i,2,-39.35),Vector3(2.84,3.4,0.1),"769db1",0.58)
		if i%4==0: light(self,Vector3(i,3,-37),"90ceff",2.55,14)
	for d in [-1,1]:
		box(markers,goal+Vector3(d*1.8,0.04,0),Vector3(0.12,0.04,6),"67ffcd",1)
		box(markers,goal+Vector3(0,0.04,d*3),Vector3(3.7,0.04,0.12),"67ffcd",1)
	light(markers,goal+Vector3(0,3,0),"53ffd4",2,7)
func label_at(x,y,size):
	var l=Label.new()
	hud.add_child(l)
	l.position=Vector2(x,y)
	l.add_theme_font_size_override("font_size",size)
	l.add_theme_color_override("font_shadow_color",Color.BLACK)
	l.add_theme_constant_override("shadow_offset_y",2)
	return l

# SI units, representative naturally aspirated rear-drive sedan.
const GEARS=[0.,3.83,2.2,1.52,1.0,.81,-3.48]
const FINAL=3.73
const TYRE=.317
const J_ENGINE=.255
const J_WHEEL=1.48
const RPM_FACTOR=60./TAU
var gear=0
var engine=880./RPM_FACTOR
var running=true
var ignition=true
var starter=0.

func disengage():
	gear=0
	clutch=0.
	shifting=0.
	shift_time=0.
	gear_pending=0
	previous_gear=0
	next_gear=0
	cooldown=0.

func toggle_ignition():
	ignition=not ignition
	disengage()
	throttle=0.
	running=false
	set_lights(0)
	starter=.56 if ignition else 0.
	warn_driver("Запуск двигателя…" if ignition else "Двигатель заглушён   E — запустить")

var clutch=1.
var rear_spin=[0.,0.]
var load_acc=0.
var shift_time=0.
var message=""
var timeout=0.
var dash:Label
var tip:Label
var gear_pending=0

func warn_driver(t):
	message=t
	timeout=1.7

func select_gear(g,pedal):
	if shift_time>0 or g==gear: return
	if not pedal:
		warn_driver("Выжми сцепление • Shift")
		return
	var u=-car.linear_velocity.dot(car.basis.z)
	if (g==-1 and abs(u)>.6) or (g>0 and u< -1.):
		warn_driver("Сначала остановись")
		return
	if abs(u*GEARS[g]*FINAL/TYRE)*RPM_FACTOR>6750:
		warn_driver("Слишком высокая скорость для этой передачи")
		return
	gear=0
	gear_pending=g
	shift_time=.12
	timeout=0.

func start_motor(pedal):
	if running: return
	if gear!=0 and not pedal:
		warn_driver("Выжми сцепление или включи нейтраль")
		return
	engine=930./RPM_FACTOR
	running=true
	timeout=0.

func torque_curve(revs):
	var pts=[122.,164.,199.,218.,226.,219.,199.,154.]
	var k=clamp(revs*.001,0.,6.999)
	return lerp(pts[int(k)],pts[int(k)+1],k-int(k))

func drivetrain(dt,gas,pedal,brake,hand,u,limits):
	shift_time=max(0.,shift_time-dt)
	if shift_time==0. and gear_pending!=0:
		gear=gear_pending
		gear_pending=0
	throttle=move_toward(throttle,gas,dt*(10. if gas<throttle else 5.))
	clutch=move_toward(clutch,0. if pedal or shift_time>0 else 1.,dt*(14. if pedal else (2.1 if abs(u)<3 else 4.65)))
	var ratio=GEARS[gear]*FINAL
	var h=dt/10.
	var result=[0.,0.]
	for step in 10:
		var revs=engine*RPM_FACTOR
		var drag=13.+.007*revs
		var idle=clamp((870.-revs)*.32+19.,0.,64.)
		var motor=0.
		if running and revs<6550:
			motor=max(idle,throttle*(torque_curve(revs)+drag))
		engine=max(0.,engine+h*(motor-drag)/J_ENGINE)
		var diff_speed=rear_spin[0]-rear_spin[1]
		var lsd=clamp(diff_speed*11.,-115.,115.)
		for i in 2:
			var road=u+car.angular_velocity.y*(2*i-1)*.81
			var spin=rear_spin[i]
			var mismatch=spin*TYRE-road
			var force=limits[i]*rubber(i+2,mismatch,road)
			result[i]+=force*.1
			spin+=h*((2*i-1)*lsd-force*TYRE)/J_WHEEL
			rear_spin[i]=move_toward(spin,0.,h*(2400. if hand else brake_torque(2+i,spin,road,h,brake))/J_WHEEL)
		# Impulse to match crank and gearbox input, bounded by clutch friction.
		if ratio!=0 and clutch>0:
			var mismatch=engine-ratio*(rear_spin[0]+rear_spin[1])*.5
			var cap=325.*smoothstep(.19,.96,clutch)*h
			var impulse=clamp(mismatch/(1./J_ENGINE+ratio*ratio/(2.*J_WHEEL)),-cap,cap)
			engine=max(0.,engine-impulse/J_ENGINE)
			for i in 2: rear_spin[i]+=impulse*ratio*.5/J_WHEEL
		if running and engine*RPM_FACTOR<430.:
			running=false
			warn_driver("Заглох • выжми Shift и нажми I")
	rpm=engine*RPM_FACTOR
	return result

# Suspension operates in metres, newtons and seconds. Axle order FL, FR, RL, RR.
const CG=Vector3(0,.54,0)
const REST=.125
const DROOP=.125
const BUMP=.102
var travel=[0.,0.,0.,0.]
var loads=[0.,0.,0.,0.]
var hits=[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
var normals=[Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP]
var side_cam=false
const profile=1
var rims=[]
var peak_roll=0.
var peak_dive=0.
var peak_lift=0.
var peak_split=0.
var peak_travel=0.

func add_hump(p,width,height,length,yaw):
	var ramp=StaticBody3D.new()
	ramp.collision_layer=2
	ramp.collision_mask=0
	add_child(ramp)
	ramp.position=p
	ramp.rotation.y=yaw
	var mesh=ImmediateMesh.new()
	var rubber=StandardMaterial3D.new()
	rubber.cull_mode=BaseMaterial3D.CULL_DISABLED
	rubber.vertex_color_use_as_albedo=true
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,rubber)
	var sections=roundi(width/.4)
	for k in 16:
		var a=(k/16.-.5)*length
		var b=((k+1)/16.-.5)*length
		var ya=height*pow(cos(PI*a/length),2)
		var yb=height*pow(cos(PI*b/length),2)
		var n=Vector3(0,b-a,ya-yb).normalized()
		for j in sections:
			var x0=width*(float(j)/sections-.5)
			var x1=width*(float(j+1)/sections-.5)
			var paint=(j%2==0 and k>=3 and k<13)
			for q in [Vector3(x0,ya,a),Vector3(x1,ya,a),Vector3(x0,yb,b),Vector3(x1,ya,a),Vector3(x1,yb,b),Vector3(x0,yb,b)]:
				mesh.surface_set_normal(n)
				mesh.surface_set_color(Color("69635b") if paint else Color("39393b"))
				mesh.surface_add_vertex(q)
	mesh.surface_end()
	var model=MeshInstance3D.new()
	model.mesh=mesh
	ramp.add_child(model)
	var shape=CollisionShape3D.new()
	shape.shape=mesh.create_trimesh_shape()
	shape.shape.backface_collision=true
	ramp.add_child(shape)

func build_road():
	var floor_body=StaticBody3D.new()
	floor_body.collision_layer=2
	floor_body.collision_mask=0
	add_child(floor_body)
	solid(floor_body,Vector3(0,-.25,0),Vector3(100,.5,100))
	if bench: return
	add_hump(Vector3(0,0,9),7.2,.073,1.9,.26)
	add_hump(Vector3(-20,0,0),6.4,.09,2.4,PI*.5)
	add_hump(Vector3(18,0,0),6.4,.065,1.7,-1.34)

func suspension(dt):
	var state=get_world_3d().direct_space_state
	for k in 4:
		var w=wheels[k]
		var mount=car.to_global(Vector3(w.position.x,TYRE,w.position.z))
		var query=PhysicsRayQueryParameters3D.create(mount+Vector3.UP*.26,mount-Vector3.UP*(TYRE+DROOP),2)
		var hit=state.intersect_ray(query)
		loads[k]=0.
		normals[k]=Vector3.UP
		hits[k]=mount-Vector3.UP*(TYRE+DROOP)
		var compression=-DROOP
		if not hit.is_empty() and car.basis.y.y>.3:
			hits[k]=hit.position
			normals[k]=hit.normal
			compression=hit.position.y+TYRE-mount.y
			var rate=clamp((compression-travel[k])/dt,-3.,3.)
			var spring=(REST+compression)*26683.
			var damper=rate*(1850. if rate>0 else 2820.)
			var stop=max(0.,compression-.074)*122000.
			loads[k]=spring+damper+stop
		travel[k]=compression
		w.position.y=TYRE+clamp(compression,-DROOP,BUMP)
	for k in 4:
		if travel[k]<=-DROOP: continue
		var bar=5400. if k<2 else 3550.
		var antiroll=bar*(travel[k]-travel[k^1])
		loads[k]=clamp(loads[k]+antiroll,0.,19000.)
		car.apply_force(normals[k]*loads[k],hits[k]-car.position)

# RGB = packed snow, slush, refrozen water. Remainder = exposed wet pavement.
const SIZE=384
var road_map:Image
var winter_mat:ShaderMaterial
var surface_mode=0
var names=["Ночная парковка","Мокрый асфальт","Укатанный снег","Снежная каша","Лёд"]
var contact=[Color.BLACK,Color.BLACK,Color.BLACK,Color.BLACK]
var front_spin=[0.,0.]
var pressure=[0.,0.,0.,0.]
var bench=false
var initial_speed=0.
var previous_speed=0.
var measured=0.
var abs_timer=0.
var abs_active=false


func prepare_map():
	road_map=Image.create(SIZE,SIZE,false,Image.FORMAT_RGB8)
	wet_noise.frequency=.18
	wet_noise.seed=2008
	for j in SIZE:
		var z=(j+.5)*.25-48.
		var row=1.-smoothstep(2.,6.,abs(fposmod(z,20.)-10.))
		for i in SIZE:
			var x=(i+.5)*.25-48.
			var grit=wet_noise.get_noise_2d(x,z)
			var rut=abs(abs(fposmod(x+.28*sin(z*.45),3.)-1.5)-.78)
			var cover=.37*row+.49*grit+.18*wet_noise.get_noise_2d(x*4.,z*4.)+.11*smoothstep(.04,.31,rut)
			var snow=smoothstep(.33,.63,cover)
			var slush=(1.-snow)*smoothstep(.15,.43,cover)
			var frost=wet_noise.get_noise_2d(64.+x*.6,z*.66)+.45*exp(-.05*(x*x+(z+5.)*(z+5.)))
			var ice=(1.-snow-slush)*smoothstep(.26,.56,frost)
			road_map.set_pixel(i,j,Color(snow,slush,ice))
	winter_mat.set_shader_parameter("winter",ImageTexture.create_from_image(road_map))

func sample_patch(p):
	if surface_mode>0: return [Color.BLACK,Color.BLACK,Color.RED,Color.GREEN,Color.BLUE][surface_mode]
	if p.y>.012: return Color.BLACK
	var a=clampf((p.x+48.)*4.-.5,0.,SIZE-1.001)
	var b=clampf((p.z+48.)*4.-.5,0.,SIZE-1.001)
	var x=int(a)
	var z=int(b)
	return road_map.get_pixel(x,z).lerp(road_map.get_pixel(x+1,z),a-x).lerp(road_map.get_pixel(x,z+1).lerp(road_map.get_pixel(x+1,z+1),a-x),b-z)

func weighted(c,wet,snow,slush,ice):
	return wet+(snow-wet)*c.r+(slush-wet)*c.g+(ice-wet)*c.b

func road_limit(_point,k):
	var mu=weighted(contact[k],.644,.368,.26,.235)
	return loads[k]*mu*clamp(1.08-loads[k]*.000024,.8,1.08)

var slip_angle=[0.,0.,0.,0.]
var lateral_mu=[0.,0.,0.,0.]
var front_angle=[0.,0.]
var assist_on=true
var drift_intent=false
var drift_age=0.
var previous_hand=false
var previous_power=0.
var last_direction=0.
var steering_time=0.
var road_input=0.
var course_rate=0.
var previous_beta=0.
var slide_turn=0.
var tighten=0.
var lift_time=0.
var bite=0.
var drift_blend=0.
var hold=0.
var gauge=false
var slide_recovery=0.
var drift_test=false
var lateral_degrees=0.
var previous_gear=0
var probe=""
func rubber(k,delta,speed):
	var peak=weighted(contact[k],.135,.17,.20,.095)
	var x=delta/max(.64,peak*abs(speed))
	var fall=weighted(contact[k],.19,.12,.17,.33)
	# A single slip vector consumes the friction budget. Ten wheel substeps per tick.
	var y=slip_angle[k]/weighted(contact[k],.133,.15,.082,.095)
	var r=max(.00001,sqrt(x*x+y*y))
	var mu=sin(1.56*atan(1.59*r))*(1.-fall*smoothstep(1.,4.,r))
	lateral_mu[k]-=.1*mu*y/r
	return mu*x/r

func brake_torque(k,spin,road,dt,braking):
	if not braking:
		pressure[k]=0.
		return 0.
	var cap=1720. if k<2 else 1080.
	var target=weighted(contact[k],.135,.17,.20,.095)
	var lock_ratio=(abs(road)-spin*sign(road)*TYRE)/max(abs(road),1.)
	if abs(road)>1.1 and lock_ratio>target:
		pressure[k]=max(0.,pressure[k]-dt*23500.)
		abs_active=true
	elif abs(road)<1.1 or lock_ratio<target*.82:
		pressure[k]=min(cap,pressure[k]+dt*11200.)
	return pressure[k]

func front_tyre(i,road,dt,braking):
	var force=0.
	var h=dt/10.
	for step in 10:
		var fx=road_limit(hits[i],i)*rubber(i,front_spin[i]*TYRE-road,road)
		var torque=brake_torque(i,front_spin[i],road,h,braking)
		front_spin[i]=move_toward(front_spin[i]-h*fx*TYRE/J_WHEEL,0.,h*torque/J_WHEEL)
		force+=fx*.1
	return force

func set_surface(m):
	surface_mode=m
	winter_mat.set_shader_parameter("mode",m)
	warn_driver(names[m])
	timeout=3.

func reset():
	eddies.resize(14)
	eddies.fill(Vector4(0.,0.,-50.,0.))
	wake_clock=0.
	road_input=0.
	course_rate=0.
	previous_beta=0.
	last_direction=0.
	lens_velocity=Vector3.ZERO
	last_velocity=Vector3.ZERO
	shock_time=2.
	kick=Vector3.ZERO
	wet_start.fill(false)
	smoke_power.fill(0.)
	clouds.clear()
	exhaust_load=0.
	exhaust_time=0.
	last_pipe=Vector3.ZERO
	emission_time.fill(0.)
	last_hub.fill(Vector3.ZERO)
	if mark_map: marks.fill(Color.BLACK); changed=true
	slip_angle.fill(0.)
	slide_recovery=0.
	hold=0.
	drift_intent=false
	drift_age=0.
	previous_hand=false
	previous_power=0.
	steering_time=0.
	slide_turn=0.
	tighten=0.
	lift_time=0.
	bite=0.
	drift_blend=0.
	previous_gear=0
	travel.fill(0.)
	front_spin.fill(0.)
	pressure.fill(0.)
	shifting=0.
	cooldown=0.
	reverse_delay=0.
	clutch=0.
	gear=0
	shift_time=0.
	gear_pending=0
	running=test or bench or (drift_test and probe!="lights")
	ignition=running
	starter=0.
	rpm=880. if running else 0.
	engine=rpm/RPM_FACTOR
	if soundscape: soundscape.reset_car(self)
	set_lights(1 if running else 0)
	rear_spin=[0.,0.]
	clutch=0.
	load_acc=0.
	timeout=0.
	car.transform=Transform3D(Basis.IDENTITY,Vector3(-10.5 if 'nearby' in probe else 0.,0,20))
	if probe=='pole': car.position=Vector3(-5.65,0,20)
	if probe=='shop': car.position=Vector3(0,0,-31)
	car.linear_velocity=Vector3.ZERO
	car.angular_velocity=Vector3.ZERO
	steer=0
	throttle=0
	done=false
	car.reset_physics_interpolation()
	cam.position=car.position+camera_arm*zoom

func _ready():
	lens_shader.code=FileAccess.get_file_as_string("res://lens.gdshader")
	var view=get_viewport()
	view.positional_shadow_atlas_size=4096
	for quadrant in 4:
		view.set_positional_shadow_atlas_quadrant_subdiv(quadrant,Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16 if quadrant==3 else Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4)
	rng.seed=37
	test=OS.get_cmdline_user_args().has("test")
	drift_test=OS.get_cmdline_user_args().has("drift")
	if drift_test: probe=OS.get_cmdline_user_args()[-1]
	bench=OS.get_cmdline_user_args().has("brakes")
	var env=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("050910")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("8e99b2")
	env.ambient_light_energy=.023
	var moon=DirectionalLight3D.new()
	add_child(moon)
	moon.rotation_degrees=Vector3(-36,-145,0)
	moon.light_color=Color("d1ddff")
	moon.light_energy=.014
	moon.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	moon.shadow_enabled=true
	moon.shadow_bias=.32
	moon.shadow_reverse_cull_face=true
	moon.shadow_normal_bias=.93
	moon.shadow_opacity=.84
	moon.directional_shadow_max_distance=98.
	moon.light_specular=.006
	for x in [-23.,21.]:
		for z in [-22.,21.]:
			var capture=ReflectionProbe.new()
			capture.size=Vector3(56,19,56)
			capture.position=Vector3(x,2.,z)
			capture.box_projection=true
			capture.cull_mask=1
			capture.intensity=1.18
			capture.enable_shadows=false
			add_child(capture)
	env.fog_enabled=true
	env.fog_density=.0024
	env.fog_light_color=Color("0c1421")
	get_viewport().world_3d.environment=env
	lot()
	add_child(car)
	optical_exclusions.append(car.get_rid())
	build_road()
	car.collision_mask=3
	car.max_contacts_reported=8
	car.center_of_mass_mode=RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	car.center_of_mass=CG
	car.mass=1360
	car.inertia=Vector3(2180,1960,635)
	car.can_sleep=false
	car.continuous_cd=true
	car.linear_damp_mode=RigidBody3D.DAMP_MODE_REPLACE
	car.linear_damp=0
	car.physics_material_override=PhysicsMaterial.new()
	car.physics_material_override.bounce=0.06
	sedan(car,"25354b",true)
	add_child(cam)
	cam.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.fov=19.3
	cam.near=1.25
	cam.basis=Basis.looking_at(-camera_arm)
	finish_scene()
	create_mirror()
	wet_noise.frequency=.14
	reset()
	if bench:
		set_surface(int(OS.get_cmdline_user_args()[-1]))
		car.collision_mask=2
		initial_speed=(30. if OS.get_cmdline_user_args().has("equal") else [30.,80.,35.,30.,25.][surface_mode])/3.6
		previous_speed=initial_speed
		car.position.z=36.
		car.linear_velocity=Vector3(0,0,-initial_speed)
		front_spin.fill(initial_speed/TYRE)
		rear_spin.fill(initial_speed/TYRE)
	speed=label_at(40,610,35)
	note=label_at(40,34,19)
	note.visible=false
	dash=label_at(40,610,23)
	tip=label_at(40,652,16)
	speed.visible=false
	hud.visible=false
	grade=ColorRect.new()
	add_child(grade)
	grade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	grade.material=ShaderMaterial.new()
	grade.material.shader=load("res://night.gdshader")
	grade.add_child(datacode)
	apply_camera_look()
	if DisplayServer.get_name()=="headless": return
	soundscape=preload("res://soundscape.gd").new()
	add_child(soundscape)
	soundscape.reset_car(self)

func apply_camera_look():
	focus_age=1.0
	focus_armed=true
	grade.visible=optics
	grade.material.set_shader_parameter("minidv",camera_look!=CameraLook.CLEAN)
	datacode.visible=camera_look==CameraLook.DV_DATE

func _input(e):
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_P:
				optics=not optics
				apply_camera_look()
			KEY_M:
				# First press gives a direct comparison with Drive 37.
				if not optics or camera_look==CameraLook.DV_DATE:
					camera_look=CameraLook.DV
				elif camera_look==CameraLook.DV:
					camera_look=CameraLook.CLEAN
				else:
					camera_look=CameraLook.DV_DATE
				optics=true
				apply_camera_look()
				warn_driver(["Камера • Drive 37","Камера • MiniDV","Камера • MiniDV с датой"][camera_look])
			KEY_E: toggle_ignition()
			KEY_N:
				if soundscape: warn_driver("Звук выключен" if soundscape.toggle_mute() else "Звук включён")
			KEY_L: switch_lights(false)
			KEY_B: switch_lights(true)
			KEY_T: gauge=not gauge
			KEY_G:
				assist_on=not assist_on
				warn_driver("Контрруление включено" if assist_on else "Ручной руль")
			KEY_TAB:
				note.visible=not note.visible
				markers.visible=note.visible and hud.visible
			KEY_H:
				hud.visible=not hud.visible
				markers.visible=note.visible and hud.visible
			KEY_F:
				set_surface((surface_mode+1)%5)
			KEY_V:
				side_cam=not side_cam
				if not side_cam:
					cam.basis=Basis.looking_at(-camera_arm)
					cam.position=car.position+camera_arm*zoom
			KEY_R: reset()
			KEY_C: zoom=.77 if zoom>.9 else 1.09
			KEY_ESCAPE:
				if soundscape: soundscape.shutdown()
				else: get_tree().quit()

var shifting=0.
var next_gear=0
var reverse_delay=0.
var cooldown=0.

func _physics_process(dt):
	ticks+=1
	var f=(-car.basis.z).slide(Vector3.UP).normalized()
	var v=car.linear_velocity.slide(Vector3.UP)
	var impulse=last_velocity-v
	last_velocity=v
	if impulse.length()>1.1 and car.get_contact_count()>0 and shock_time>.13:
		shock=impulse.limit_length(12.)*.082
		shock_time=0.
		if soundscape: soundscape.impact(impulse.length())
		if drift_test: print("impact ",impulse.length())
	suspension(dt)
	abs_active=false
	for k in 4: contact[k]=sample_patch(hits[k])
	var u=v.dot(f)
	var gas=float(Input.is_physical_key_pressed(KEY_W))
	var turn=float(Input.is_physical_key_pressed(KEY_A))-float(Input.is_physical_key_pressed(KEY_D))
	var hand=Input.is_physical_key_pressed(KEY_SPACE)
	var back=Input.is_physical_key_pressed(KEY_S)
	var fast=Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_SHIFT)
	var feather=Input.is_physical_key_pressed(KEY_X)
	if drift_test:
		var t=ticks/120.
		if ticks==1:
			if "clear" in probe: car.collision_mask=2
			if "wet" in probe: set_surface(1)
			if "ice" in probe: set_surface(4)
			if "snow" in probe: set_surface(2)
		gas=1.
		feather="slow" in probe
		fast="fast" in probe
		turn=-1. if t>2.95 and t<4.65 and not "line" in probe else 0.
		hand="drift" in probe and t>3.18 and t<3.41
		if "snap" in probe: fast=t>3.32
		if "tap" in probe and t>3.1 and t<3.36: gas=0.
		if "tight" in probe: hand=t>3.18 and t<3.69
		if "cut" in probe and t>3.9 and t<4.65: feather=true
		if "swap" in probe and t>3.8 and t<4.65: turn=1.
		if "low" in probe: turn=-1. if t>2. and t<4.4 else 0.
		if "arc" in probe: turn=-1. if t>2.95 and t<5.65 else 0.
		if "long" in probe and t>4.5: turn=-1.
		if "lift" in probe and t>8.: gas=0.
		if "pulse" in probe and t>8. and t<8.23: turn=1.
		if "catch" in probe and t>8.: turn=1.
		if "park" in probe:
			turn=-1. if t>.68 else 0.
			feather=t>.68
			if t>.68: feather=false; gas=float(u<1.68)
		if "free" in probe and t>4.5: turn=0.
		if "trim" in probe and t>4.5: turn=1. if t>6. and t<6.25 else 0.
		if "short" in probe and t>3.16: turn=0.
		if "ease" in probe and t>3.82: turn=0.
		if probe=='lights':
			gas=0.
			turn=0.
			hand=false
			if ticks in [90,840]: toggle_ignition()
			if ticks in [38,222,665,734]: switch_lights(false)
			if ticks==440: switch_lights(true)
			if ticks%60==0: print("lights ",t," running ",running," mode ",light_mode," rear ",rear_light.visible)
		if probe=='ignition':
			if ticks==60 or ticks==288: toggle_ignition()
			turn=0.
			hand=t>=3.65 and t<7.1
			gas=1. if (t>1.3 and t<2.) or (t>3.7 and t<4.4) or (t>5.1 and t<6.35) or t>7.3 else 0.
			if ticks%30==0: print("check ",t," ",running," rpm ",roundi(rpm)," gear ",gear," kmh ",snapped(v.length()*3.6,.01)," exhaust ",snapped(exhaust_load,.01))
		if probe=='winter':
			gas=1. if t>2.65 and t<4.2 else 0.
			turn=-1. if t>4. and t<5.2 else 0.
			hand=t>4.2 and t<4.48
			if ticks%30==0: print("winter ",t," running ",running," load ",exhaust_load," smoke ",smoke_power," speed ",v.length()*3.6)
		if probe=='snapcloud' and t>4.65: gas=0.; turn=0.; fast=false
		if ticks%60==0: print(t, " rear ",roundi(rad_to_deg(atan2(v.dot(car.basis.x)+1.43*car.angular_velocity.y,max(2.,u))))," kmh ",roundi(v.length()*3.6)," yaw ",roundi(car.rotation_degrees.y)," angle ",roundi(lateral_degrees)," drift ",drift_intent," pos ",car.position.snapped(Vector3.ONE*.1))
		if ticks==720 and probe!="lights" and probe!="ignition" and probe!="snapcloud" and probe!="winter" and not "long" in probe: get_tree().quit()
	if feather: gas=.31
	if test:
		if ticks==1 and OS.get_cmdline_user_args().has("surface"): set_surface(int(OS.get_cmdline_user_args()[-1]))
		gas=1. if ticks<535 or ticks>855 else 0.
		back=ticks>535 and ticks<810
		if OS.get_cmdline_user_args().has("turn"): turn=-1. if ticks>220 and ticks<380 else 0.
		if ticks%120==0: print(ticks," kmh ",snapped(v.length()*3.6,.1)," yaw ",roundi(car.rotation_degrees.y)," angle ",roundi(rad_to_deg(atan2(v.dot(car.basis.x),abs(u))))," rpm ",roundi(rpm)," running ",running)
		if ticks==960: get_tree().quit()
	if bench:
		gas=0.
		back=true
		var distance=36.-car.position.z
		if ticks>1 and u<=5./3.6:
			var result=lerp(measured,distance,clamp((previous_speed-5./3.6)/max(.0001,previous_speed-u),0.,1.))
			print("BRAKE ",surface_mode," m=",snapped(result,.01)," elapsed=",ticks/120.)
			get_tree().quit()
		measured=distance
		previous_speed=u
	var beta=atan2(v.dot(car.basis.x),max(2.,abs(u)))
	lateral_degrees=rad_to_deg(beta)
	timeout-=dt
	var yaw=car.angular_velocity.y
	var side_v=v.dot(f.cross(Vector3.UP))
	var front_flow=atan2(side_v-1.43*yaw,max(2.,u))
	var rear_flow=atan2(side_v+1.43*yaw,max(2.,u))
	var limit=.59/(1.+abs(u)*.054)
	# A throttle step only counts once steering has loaded the front axle.
	steering_time=steering_time+dt if abs(turn)>.1 and last_direction*turn>0. else 0.
	last_direction=turn
	var power=0. if gas==0 else (.25 if feather else (1. if fast else .62))
	course_rate=lerp(course_rate,clamp(yaw-(beta-previous_beta)/dt,-2.,2.),1.-exp(-dt*12.))
	previous_beta=beta
	var surge=power-previous_power>.32 and power>.5 and steering_time>.12 and abs(yaw)>.095
	previous_power=power
	var tug=hand and not previous_hand
	if (tug or surge) and abs(turn)>.1 and u>4.7 and not back:
		drift_intent=true
		drift_age=0.
		slide_turn=turn
		bite=.16 if surge else 0.
	previous_hand=hand
	bite=max(0.,bite-dt)
	lift_time=lift_time+dt if gas==0. else 0.
	if drift_intent:
		drift_age+=dt
		if back or u<3.1 or (not hand and (lift_time>.38 or (drift_age>.55 and abs(beta)<.075 and abs(rear_flow)<.09 and turn*slide_turn<.1))):
			drift_intent=false
	drift_blend=move_toward(drift_blend,float(drift_intent),dt*(3.8 if drift_intent else 2.8))
	slide_recovery=move_toward(slide_recovery,float(drift_intent),dt*(5. if drift_intent else 1.25))
	var speed=v.length()


	var available_g=0.
	for k in 4: available_g+=road_limit(hits[k],k)/car.mass
	tighten=move_toward(tighten,1. if drift_intent and feather else 0.,dt*4.)
	# Front tyres follow the local velocity. Steering asks for lateral force.
	var load_factor=smoothstep(3.,6.5,u)
	var blend=smoothstep(.85,3.2,u) if assist_on else 0.
	var grip_factor=smoothstep(.65,4.8,available_g)
	var rate=lerp(speed*.125,min(speed*.36,min(12./max(6.,speed),1.18)),load_factor)
	var attack=smoothstep(.05,.4,steering_time)
	var hairpin=smoothstep(1.18,1.76,steering_time)*smoothstep(4.,5.8,speed)
	road_input=move_toward(road_input,turn,dt*(7. if turn!=0. else 12.))
	var road_turn=lerp(road_input,turn,drift_blend)
	var target_rate=road_turn*rate*(.78+.22*attack+.09*drift_blend+.18*tighten+.79*hairpin*(1.-drift_blend))*lerp(.57,1.,grip_factor)
	var excess=beta-clamp(beta,-.16-.115*drift_blend,.16+.115*drift_blend)
	var correction=lerp(1.05,.45,abs(turn))*beta+2.3*excess
	if abs(turn)<.1: correction*=1.-.94*slide_recovery
	var sustain=drift_blend*smoothstep(.45,1.,drift_age)*smoothstep(.0,.45,power)
	if sustain>0.:
		var steering=turn*slide_turn
		var drive_rate=course_rate+slide_turn*(.21*steering+.28*(power-.55)+.13+.14*clamp((abs(beta)-.55)/.3,-1.,1.))
		if steering<0.: drive_rate-=slide_turn*.48
		var over=beta-clamp(beta,-.65,.65)
		target_rate=lerp(target_rate,drive_rate-3.*over,sustain)
		correction*=1.-sustain
	var response=target_rate-yaw-correction
	var wanted=lerp(road_turn*limit,-front_flow+lerp(.015,.097,load_factor)*turn+.13*response,blend)
	steer=move_toward(steer,clamp(wanted,-.615,.615),dt*4.5)
	if blend>0.:
		car.apply_torque(Vector3.UP*car.inertia.y*clamp(response*9.,-10.,10.)*blend*grip_factor)
	var rack=steer
	for i in 2:
		front_angle[i]=atan(tan(rack)/(1.+(i*2-1)*.85*tan(rack)/2.86))
	if hand or drift_intent:
		hold=.33
	else: hold=max(0.,hold-dt)
	var exit_load=smoothstep(.09,.36,abs(beta))
	var pull=1.
	if gas>0 and not feather and u>=0. and not hand and not back:
		pull+= (.49 if fast else .34)*smoothstep(1.2,5.5,available_g)*(1.-drift_blend)*(1.-.6*abs(turn))*(1.-exit_load)
	var limits=[]
	for i in 2:
		limits.append(road_limit(hits[2+i],2+i)*pull)
	# Virtual driver: lift, disengage, select, synchronize, feed torque back in.
	if starter>0.:
		starter=max(0.,starter-dt)
		engine=(245.+39.*sin(starter*42.))/RPM_FACTOR
		if starter==0.: start_motor(true)
	elif ignition and not running: start_motor(true)
	var free_rev=gas
	var standstill=hand and speed<.5
	if not running or standstill:
		disengage()
		gas=0.
	var requested=1 if gas>0 else (-1 if back else 0)
	if back and gas>0: requested=0
	if not back or u>.35: reverse_delay=0.
	elif back: reverse_delay+=dt
	var stopping=(back and (u>.35 or (gear!=-1 and reverse_delay<.42))) or (gas>0 and u<-.35)
	if stopping or not running or standstill: requested=0
	if hand: clutch=0.
	var pedal=hand or (abs(u)<2.05 and requested==0) or (gear>1 and stopping and abs(u*GEARS[gear]*FINAL/TYRE)*RPM_FACTOR<1050.)
	if not running: pedal=true
	cooldown=max(0.,cooldown-dt)
	var road_rpm=abs(u*GEARS[gear]*FINAL/TYRE)*RPM_FACTOR
	if hold>0. and shifting>0. and previous_gear>0:
		if gear==0: gear=previous_gear
		shifting=0.
		shift_time=0.
		gear_pending=0
	if shifting<=0. and shift_time<=0. and (hold<=0. or gear==0):
		var chosen=gear
		if requested==1 and gear>1 and abs(u)<2.5:
			chosen=1
		elif requested!=0 and (gear==0 or sign(gear)!=requested):
			chosen=requested
		elif gear>0 and not hand and cooldown<=0.:
			if gear<5 and requested==1 and (road_rpm>(4900. if fast else (3990. if gear==1 else 3400.)) or rpm>6080.):
				chosen=gear+1
			elif gear>1 and road_rpm<1450.:
				chosen=gear-1
		if chosen!=gear:
			if abs(u)<.4:
				gear=chosen
				clutch=0.
			else:
				previous_gear=gear
				next_gear=chosen
				shifting=.53
				cooldown=.95
	var foot=gas
	gas=0.
	if requested!=0 and requested==sign(gear):
		var error=max(0.,abs((rear_spin[0]+rear_spin[1])*.5*TYRE-u)-.09*abs(u)-.32)
		var available=limits[0]+limits[1]
		var crank=available*TYRE/max(.1,abs(GEARS[gear]*FINAL))
		var capacity=(crank+18.)/(torque_curve(rpm)+18.)
		var turning=clamp(abs(yaw)*abs(u)/max(1.,available_g),0.,1.)
		var reserve=clamp(1.-.41*turning-.12*abs(turn)-1.6*abs(rear_flow),.12,1.)
		var demand=min(1. if fast else (.35 if feather else .93),capacity*reserve*(1.15 if fast else 1.06))
		var target=4. if gear==-1 else (4.8 if feather else (34. if fast else 18.))
		gas=clamp(demand-.24*error,0.,1.)*clamp((target-abs(u))*1.12,0.,1.)
	if foot>0. and not back and drift_intent:
		var spin=(rear_spin[0]+rear_spin[1])*.5*TYRE-u
		var allowed=.45+abs(u)*lerp(.19,.065,smoothstep(.22,.55,abs(beta)))
		gas=clamp((.72 if fast else .65)-.14*(spin-allowed),.09,.91 if fast else .84)
		gas*=1.-.39*smoothstep(.31,.59,abs(beta))
		allowed=lerp(allowed,abs(u)*(.12+.14*power),sustain)
		gas=lerp(gas,clamp(.65-.11*(spin-allowed),.13,.91),sustain)
		if bite>0.: gas=max(gas,.97)
		if feather: gas=.16
	elif foot>0. and u>2. and not back:
		gas*=1.-.62*exit_load
	if shifting>0.:
		var before=shifting
		shifting=max(0.,shifting-dt*1.35)
		if before>.4 and shifting<=.4: select_gear(next_gear,true)
		pedal=shifting>.17 or pedal
		gas*=smoothstep(.0,.13,.13-shifting)
		if gear>0 and shifting>.17 and shifting<.24 and road_rpm>rpm+300.: gas=.36
	lateral_mu.fill(0.)
	for k in 4:
		if loads[k]<=0.:
			slip_angle[k]=0.
			continue
		var axis=f.rotated(Vector3.UP,front_angle[k] if k<2 else 0.)
		var wheel_velocity=v+car.angular_velocity.cross(hits[k]-car.position-car.basis*CG)
		var along=abs(wheel_velocity.dot(axis))
		var angle=atan2(wheel_velocity.dot(axis.cross(Vector3.UP)),max(1.7,along))
		slip_angle[k]=lerp(slip_angle[k],angle,1.-exp(-dt*max(3.,along)/(.17 if k<2 else .23)))
	rev_input=free_rev if standstill and running else 0.
	if standstill and running:
		gas=free_rev*(1.-smoothstep(5650.,6350.,rpm))
	if not running: gas=0.
	var drive=drivetrain(dt,gas,pedal,stopping,hand,u,limits)
	var drag=-v*.45*v.length()
	car.apply_central_force(drag)
	var acc=drag.dot(f)/car.mass
	slip=0.
	for d in [1,-1]:
		for i in 2:
			var k=i+(0 if d==1 else 2)
			var axle=hits[k]-car.position
			if loads[k]<=0.:
				if d==-1: smoke_power[i]=0.; wet_start[i]=false
				continue
			var forward=f.rotated(Vector3.UP,front_angle[i] if d==1 else 0.)
			var side=forward.cross(Vector3.UP)
			var local_v=v+car.angular_velocity.cross(axle-car.basis*CG)
			var lat=side.dot(local_v)
			var longitudinal=forward.dot(local_v)
			var point=car.position+axle
			var grip=road_limit(point,k)
			var push=drive[i] if d==-1 else front_tyre(i,longitudinal,dt,stopping)
			var lateral_scale=1.+(lerp(.42,.72,drift_blend)+.56*tighten+.9*hairpin*(1.-drift_blend))*smoothstep(2.,6.,u)*smoothstep(1.,5.,available_g)
			if k>=2: lateral_scale*=1.-.22*attack*blend*load_factor
			var corner=grip*lateral_mu[k]*lateral_scale
			var rolling=weighted(contact[k],.013,.022,.035,.012)
			car.apply_force(-forward*loads[k]*(rolling+.215*tighten)*clamp(longitudinal*2.,-1.,1.),axle)
			if d==-1:
				var spin=abs(rear_spin[i]*TYRE-longitudinal)
				var scrub=smoothstep(.72,2.95,max(abs(lat),spin*.69))*smoothstep(2.9,5.6,speed)
				mark(i,point,scrub)
				smoke_power[i]=lerp(smoke_power[i],scrub,1.-exp(-dt*12.))
				slip=max(slip,spin*.45)
			if k>=2 and push>0.: push*=1.+sustain*(.35+.23*power)
			var force=side*corner+forward*push
			car.apply_force(force,axle)
			acc+=force.dot(f)/car.mass
			slip=max(slip,abs(lat))
	load_acc=lerp(load_acc,acc,dt*9.)
	abs_timer=.17 if abs_active else max(0.,abs_timer-dt)
	set_tail(stopping or hand)
	if soundscape: soundscape.mechanics(self,dt,hand,stopping)
	for i in 2: wheels[i].rotation.y=front_angle[i]
	if test:
		peak_roll=max(peak_roll,abs(car.rotation_degrees.z))
		peak_lift=max(peak_lift,car.rotation_degrees.x)
		peak_dive=min(peak_dive,car.rotation_degrees.x)
		peak_split=max(peak_split,abs(travel[0]-travel[1]))
		peak_travel=max(peak_travel,travel.max())
		if ticks==959: print("roll lift dive split compression ",[peak_roll,peak_lift,peak_dive,peak_split,peak_travel])
	if not running and light_mode!=0: set_lights(0)
	var delta=goal-car.position
	if abs(delta.x)<0.98 and abs(delta.z)<0.85 and abs(f.z)>0.96 and v.length()<0.22: done=true

	for k in 4:
		var wheel_spin=rear_spin[k-2] if k>=2 else front_spin[k]
		rims[k].rotation.x=wrapf(rims[k].rotation.x-wheel_spin*dt,-PI,PI)

func update_autofocus(dt,pose):
	# Judge the approach in plan view because the chase camera looks down.
	var to_eye=(cam.position-pose.origin).slide(Vector3.UP).normalized()
	var alignment=-pose.basis.z.slide(Vector3.UP).normalized().dot(to_eye)
	if not optics or camera_look==CameraLook.CLEAN or light_mode==0:
		focus_age=1.0
		focus_armed=true
	else:
		focus_age+=dt
		# Separate entry and exit angles prevent hunting on a held turn.
		if alignment<.82: focus_armed=true
		if focus_armed and alignment>.92:
			focus_armed=false
			focus_age=0.
	var pulse=smoothstep(0.,.125,focus_age)*(1.-smoothstep(.145,.49,focus_age))
	return pulse*smoothstep(.80,.95,alignment)*(.88 if light_mode==1 else 1.)

func _process(dt):
	var v=car.linear_velocity.slide(Vector3.UP)
	var visual=car.get_global_transform_interpolated()
	if weather and light_mode!=0: scatter_beams()
	if drift_test and Engine.get_process_frames()%100==0: print("frame fps ",Engine.get_frames_per_second()," draw ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)," size ",get_viewport().size)
	var center=visual.origin
	air_time+=dt
	var flood=0.
	for x in [-35.,-6.,23.]:
		for z in [-24.,9.,29.]:
			var dist_sq=Vector2(center.x-x,center.z-z).length_squared()
			flood+=exp(-dist_sq*.019)
	var desired=.94-.13*flood
	exposure=lerpf(exposure,desired,1.-exp(-dt*(4.8 if desired<exposure else 1.55)))
	grade.material.set_shader_parameter("gain",exposure)
	grade.material.set_shader_parameter("clock_s",air_time)
	if datacode.visible: datacode.set_time(int(air_time))
	lens_velocity=lens_velocity.lerp(v,1.-exp(-dt*7.))
	var target=center.slide(Vector3.UP)+camera_arm*(zoom+lens_velocity.length()*.002)+lens_velocity*.73
	if side_cam:
		cam.near=.18
		var focus=center.slide(Vector3.UP)+Vector3.UP*.71
		var forward=(-visual.basis.z).slide(Vector3.UP).normalized()
		var arm=forward.cross(Vector3.UP)*7.9-forward*2.7+Vector3.UP*1.65
		var ray=PhysicsRayQueryParameters3D.create(focus,focus+arm,1,[car.get_rid()])
		var wall=get_world_3d().direct_space_state.intersect_ray(ray)
		if not wall.is_empty(): arm.y+=3.5
		kick=Vector3.ZERO
		shock_time=2.
		cam.position=focus+arm
		cam.look_at(focus)
	else:
		cam.near=1.25
		var base_pos=cam.position-kick
		shock_time+=dt
		var wave=exp(-shock_time*8.)*sin(shock_time*31.)
		kick=(shock+Vector3.UP*shock.length()*.54)*wave if optics else Vector3.ZERO
		cam.position=base_pos.lerp(target,1.-exp(-1.68*dt))+kick
		var aim=center.slide(Vector3.UP)+lens_velocity*.52+Vector3(.16*sin(air_time*1.23),.63+.04*sin(air_time*1.72),.17*cos(air_time*.91))
		var optic=Basis.looking_at(aim-cam.position)
		if optics:
			var roll=.005*sin(air_time*1.52)+.0011*sin(air_time*3.43)
			roll+=clamp(car.angular_velocity.y,-1.5,1.5)*.009
			optic=optic*Basis(Vector3.BACK,roll)
		cam.basis=cam.basis.slerp(optic,1.-exp(-3.9*dt))
	if mirror_cam:
		var flip=Basis.from_scale(Vector3(1,-1,1))
		mirror_cam.global_transform=Transform3D(flip*cam.basis*flip,flip*cam.position)
		mirror_cam.fov=cam.fov
		mirror_cam.near=cam.near
	if mirror_cam:
		var ratio=get_viewport().get_visible_rect().size.aspect()
		var size_px=Vector2i(roundi(414.*ratio),414)
		if mirror_cam.get_viewport().size!=size_px: mirror_cam.get_viewport().size=size_px
	var viewport_size=Vector2(get_viewport().get_visible_rect().size)
	var screen_motion=(cam.unproject_position(center+lens_velocity*.017)-cam.unproject_position(center))/viewport_size
	grade.material.set_shader_parameter("sweep",screen_motion.limit_length(.009))
	grade.material.set_shader_parameter("subject",cam.unproject_position(center)/viewport_size)
	var facing=visual.basis.z.dot((cam.position-center).normalized())
	var rear=facing>0.
	var pose=body.get_global_transform_interpolated()
	var power=smoothstep(.19,.62,abs(facing))
	if not rear: power*=float(light_mode!=0)
	elif not rear_light.visible: power=0.
	else: power*=.66+.34*smoothstep(.65,4.,rear_level)
	var lens=Vector3(.727,.732,2.46) if rear else Vector3(.637,.62,-2.148)
	var inner=Vector3(.56,.732,2.486) if rear else Vector3(.466,.62,-2.207)
	for pair in 2:
		var point=lens if pair==0 else inner
		var a=cam.unproject_position(pose*point)/viewport_size
		point.x=-point.x
		var b=cam.unproject_position(pose*point)/viewport_size
		grade.material.set_shader_parameter("outer_pair" if pair==0 else "inner_pair",Vector4(a.x,a.y,b.x,b.y))
	grade.material.set_shader_parameter("lens_power",Vector3(power,float(rear),float(light_mode!=0 if rear else light_mode==2)))
	grade.material.set_shader_parameter("focus_pulse",update_autofocus(dt,pose))
	if drift_test: sample_motion(center)
	if weather:
		flakes.set_shader_parameter("car_local",visual.affine_inverse())
		wake_clock-=dt
		if wake_clock<=0.:
			wake_clock+=.122
			for i in range(13,0,-1): eddies[i]=eddies[i-1]
			eddies[0]=Vector4(center.x,center.z,air_time,smoothstep(.6,5.,lens_velocity.length()))
			cloud_sheet.mesh.material.set_shader_parameter("history",eddies)
		cloud_sheet.mesh.material.set_shader_parameter("seconds",air_time)

		update_plume(dt,visual,v)
		if changed:
			mark_map.update(marks)
			changed=false
	var dist=cam.basis.inverse()*(goal-car.position)
	dist.z=-dist.y
	var arrow=["↑","↗","→","↘","↓","↙","←","↖"][posmod(roundi(atan2(dist.x,-dist.z)*4/PI),8)]
	speed.text="%03d  км/ч" % roundi(v.length()*3.6)
	note.text="23:42    /    СЕВЕРНЫЙ\nПоставь машину в зелёную рамку    %s  %d м" % [arrow,roundi(goal.distance_to(car.position))]
	if done: note.text="МАШИНА ДОСТАВЛЕНА     +3 500 ₽\nR    повторить заезд"
	var g=["N","1","2","3","4","5","R"][gear]
	dash.text="%s     %d км/ч     %d об/мин     %s" % [g,roundi(v.length()*3.6),roundi(rpm/50.)*50,"ПЕРЕКЛЮЧЕНИЕ" if shifting>0. else ""]
	dash.modulate=Color("ff8555") if rpm>5900 or not running else Color("e1e4ed")
	tip.text="L  фары    B  ближний/дальний    E  зажигание    Пробел + W  перегазовка    W  газ    Shift + W  разгон    X  медленно / круче в заносе\nS  тормоз / назад    Пробел  ручник    G  помощь    T  приборы    F  покрытие    M  MiniDV    P  эффекты    N  звук"
	if drift_intent: dash.text+="   ЗАНОС" if not Input.is_physical_key_pressed(KEY_X) else "   КРУТОЙ ПОВОРОТ"
	if timeout>0: tip.text=message
	if (drift_intent or gauge) and abs(lateral_degrees)>5. and v.length()>3.: dash.text+="   %d°" % roundi(abs(lateral_degrees))
	if gauge: dash.text+="   Руль %d°   Газ %d%%" % [roundi(rad_to_deg(steer)),roundi(throttle*100.)]
	if abs_timer>0: dash.text+="   ABS"
	if soundscape: soundscape.mix_frame(self,dt,v.length(),flood)
	if drift_test and probe!='perf' and Engine.get_process_frames() in [69,138,182,214,238,285,313,350,405,480,540,630,780,930,1080,1200] and DisplayServer.get_name()!="headless":
		var screen=get_viewport().get_texture().get_image()
		print('capture ',screen.get_size())
		screen.save_png(ProjectSettings.globalize_path("res://../../work/v42_%s_%d.png" % [probe,Engine.get_process_frames()]))

var prev_view=Vector2.ZERO
var prev_delta=Vector2.ZERO
var jerks=[]
func sample_motion(pos):
	var px=cam.unproject_position(pos)
	var step=px-prev_view
	if ticks>385 and ticks<655:
		jerks.append((step-prev_delta).length())
	elif ticks>=655 and jerks.size()>0:
		jerks.sort()
		print("STEP CHANGE median ",jerks[ jerks.size()/2 ]," p95 ",jerks[int(jerks.size()*.95)]," count ",jerks.size())
		jerks.clear()
	prev_delta=step
	prev_view=px
