extends Node3D
var wheel:Node3D
var mirror_camera:Camera3D
var charm:Node3D
var glass=ShaderMaterial.new()
const Windscreen=preload("res://story/windscreen.gd")
var water:Windscreen
var materials={}
const Instruments=preload("res://story/instruments.gd")
var instruments:Instruments
var warm:OmniLight3D

func paint(code,lit=false):
	var key=code+str(lit)
	if not materials.has(key):
		var m=StandardMaterial3D.new()
		m.albedo_color=Color(code)
		m.roughness=.69
		if lit: m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		materials[key]=m
	return materials[key]

func piece(parent,mesh,p,color,lit=false):
	var n=MeshInstance3D.new()
	n.mesh=mesh
	n.material_override=paint(color,lit)
	parent.add_child(n)
	n.position=p
	return n

func box(parent,p,dimensions,code,lit=false):
	var mesh=BoxMesh.new()
	mesh.size=dimensions
	return piece(parent,mesh,p,code,lit)

func oval(parent,p,dimensions,code):
	var mesh=SphereMesh.new()
	mesh.radial_segments=24
	mesh.rings=10
	var n=piece(parent,mesh,p,code)
	n.scale=dimensions
	return n

func dashboard(grain):
	var state=GLTFState.new()
	var gltf=GLTFDocument.new()
	if gltf.append_from_file("res://story/assets/classic.glb",state)!=OK:
		push_error("Missing cockpit")
		return
	var model=gltf.generate_scene(state)
	add_child(model)
	for part in model.find_children("*","MeshInstance3D",true,false):
		if part.name=="Rim":
			part.reparent(wheel,false)
		fit_trim(part.mesh,grain)

func fit_trim(mesh,grain):
	for i in mesh.get_surface_count():
		var src=mesh.surface_get_material(i)
		var mat=ShaderMaterial.new()
		if src.resource_name=="windscreen":
			mat=glass
		elif src.resource_name=="dials":
			mat.shader=preload("res://story/cluster.gdshader")
			instruments.setup(self,mat)
		elif src.resource_name=="mirror":
			mat.shader=preload("res://story/rear.gdshader")
			add_rear_view(mat)
		else:
			mat.shader=preload("res://story/trim.gdshader")
			mat.set_shader_parameter("tint",Vector3(src.albedo_color.r,src.albedo_color.g,src.albedo_color.b))
			mat.set_shader_parameter("finish",src.roughness)
			if src.resource_name=="alloy":
				instruments.needles=mat
				mat.set_shader_parameter("alloy",true)
			if src.albedo_texture:
				mat.set_shader_parameter("atlas",src.albedo_texture)
				mat.set_shader_parameter("stereo",src.resource_name=="stereo")
			mat.set_shader_parameter("grain",grain)
		mesh.surface_set_material(i,mat)

func add_rear_view(mat):
	var view=SubViewport.new()
	view.size=Vector2i(320,96)
	view.world_3d=get_viewport().world_3d
	view.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	add_child(view)
	var rear=Camera3D.new()
	rear.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	rear.fov=27.
	rear.near=2.9
	rear.far=57.
	rear.environment=get_viewport().get_camera_3d().environment
	view.add_child(rear)
	rear.make_current()
	mat.set_shader_parameter("rear",view.get_texture())
	# Viewport cameras live outside the car's transform hierarchy.
	mirror_camera=rear

func driver():
	wheel.position=Vector3(-.372,.984,-.552)
	for side in [-1,1]:
		var hand=Node3D.new()
		wheel.add_child(hand)
		hand.position=Vector3(.163*side,.089,0)
		hand.rotation.z=-side*1.03
		oval(hand,Vector3(0,.014,0),Vector3(.11,.072,.088),"322922")
		for i in 4:
			oval(hand,Vector3(i*.021-.032,.008,-.023),Vector3(.024,.068,.046),"493932")
		oval(hand,Vector3(-side*.039,-.012,.013),Vector3(.034,.08,.037),"41352e")
		var sleeve=oval(wheel,hand.position+Vector3(.026*side,-.091,.173),Vector3(.119,.132,.404),"24232a")
		sleeve.rotation.x=.45
		for j in 3:
			oval(wheel,hand.position+Vector3(.014*side,-.031-.009*j,.047+.016*j),Vector3(.105,.103,.057),"16161d")

func build(grain):
	wheel=Node3D.new()
	charm=Node3D.new()
	warm=OmniLight3D.new()
	glass.shader=preload("res://story/glass.gdshader")
	glass.set_shader_parameter("grain",grain)
	glass.render_priority=3
	instruments=Instruments.new()
	water=Windscreen.new()
	water.setup(self,glass)
	add_child(wheel)
	dashboard(grain)
	driver()
	# The original model leaves the engine bay and firewall open.
	box(self,Vector3(0,.945,-1.094),Vector3(1.59,.182,.414),"13151b")
	box(self,Vector3(0,.594,-.989),Vector3(1.59,.654,.122),"08090e")
	box(self,Vector3(0,.296,-.395),Vector3(1.59,.089,1.3),"0b0b0e")
	add_child(charm)
	charm.position=Vector3(.017,1.38,-.625)
	box(charm,Vector3(0,-.06,0),Vector3(.0016,.125,.0016),"554932")
	for i in 4:
		var cone=CylinderMesh.new()
		cone.top_radius=.001
		cone.bottom_radius=.015+i*.004
		cone.height=.032
		cone.radial_segments=6
		piece(charm,cone,Vector3(0,-.116-i*.014,0),"194736")
	box(charm,Vector3(0,-.177,0),Vector3(.012,.017,.007),"312e21")
	# Low dashboard illumination and occasional pools of sodium light.
	var dash=OmniLight3D.new()
	add_child(dash)
	dash.position=Vector3(-.134,.877,-.502)
	dash.light_color=Color("f79f42")
	dash.omni_range=.74
	dash.light_energy=.076
	add_child(warm)
	warm.position=Vector3(.44,1.53,-.42)
	warm.light_color=Color("ff9939")
	warm.omni_range=2.

func update(t,road,sway,light,speed,distance):
	water.advance(t,road)
	var braking=road.speed_at(t-.5)-road.speed_at(t+.5)
	var grade=-basis.z.y
	var vacuum=clampf(.55+.26*braking-5.*grade,.16,.92)
	instruments.update_readings(t,speed,distance,vacuum)
	wheel.rotation=Vector3(-.51,0,sway*.18+sin(t*1.17)*.004)
	charm.rotation=Vector3(.012*sin(2.8*t),.21*sin(t*.86),sway*.16+.016*sin(2.3*t))
	glass.set_shader_parameter("angle",Windscreen.angle_at(t))
	glass.set_shader_parameter("phase",Windscreen.phase_at(t))
	glass.set_shader_parameter("warmth",light)
	warm.light_energy=light*.37
	if mirror_camera:
		mirror_camera.global_transform=global_transform*Transform3D(Basis(Vector3.UP,PI)*Basis(Vector3.RIGHT,-.074),Vector3(.07,1.32,-.4))
