extends Node3D
# All distances are metres down the road. Move the car, not the forest.
const SIGN_AT=685.
const LANE_OFFSET=1.79
const CRUISE=20.0
const APPROACH=10.0
const BRAKE_START=54.0
const BRAKE_END=66.0
# Keep the village and its dialogue cues at the original distance markers.
const START=-(CRUISE-APPROACH)*(BRAKE_START+BRAKE_END)*.5
const FIRST_METRE=int(START)-60
var surface=ShaderMaterial.new()
var spindrift=ShaderMaterial.new()
var flakes=ShaderMaterial.new()
var rng=RandomNumberGenerator.new()
var sign:Label3D
var lights=[]
var canopy=[]
var branch_index=0

func speed_at(t):
	return lerpf(CRUISE,APPROACH,smoothstep(BRAKE_START,BRAKE_END,t))

func distance_at(t):
	# Integral of the smooth deceleration. Supports seeking without frame drift.
	var duration=BRAKE_END-BRAKE_START
	var u=clampf((BRAKE_END-t)/duration,0.,1.)
	var extra=maxf(BRAKE_START-t,0.)+duration*u*u*u*(1.-.5*u)
	return APPROACH*t-(CRUISE-APPROACH)*extra

func bend(s):
	return 7.*sin(s*.0065-1.6)*(1.-smoothstep(508.,683.,s))

func lane(s):
	return Vector3(bend(s),1.16*sin(s*.011-.7)*(1.-smoothstep(550.,680.,s)),-s)

func path(s):
	var direction=(lane(s+5.)-lane(s-5.)).normalized()
	var basis=Basis.looking_at(direction,Vector3.UP)
	return Transform3D(basis,lane(s)+basis.x*LANE_OFFSET)

func batch(mesh,poses):
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.instance_count=poses.size()
	mm.mesh=mesh
	for i in poses.size(): mm.set_instance_transform(i,poses[i])
	var cluster=MultiMeshInstance3D.new()
	cluster.multimesh=mm
	cluster.visibility_range_end=138.
	add_child(cluster)

func geometry(mesh,pos):
	var obj=MeshInstance3D.new()
	obj.mesh=mesh
	obj.position=pos
	obj.material_override=surface
	add_child(obj)
	return obj

func prop(pos,size,color,glow=false,building=false):
	var b=BoxMesh.new()
	b.size=size
	var data=b.surface_get_arrays(0)
	var colors=PackedColorArray()
	var uvs=PackedVector2Array()
	for i in data[Mesh.ARRAY_VERTEX].size():
		colors.append(Color(color))
		uvs.append(Vector2(0,2. if building else (-.25 if glow else 0.)))
	data[Mesh.ARRAY_COLOR]=colors
	data[Mesh.ARRAY_TEX_UV]=uvs
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	geometry(mesh,pos)

func road():
	var strips=SurfaceTool.new()
	strips.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xs=[-51.,-21.,-12.,-9.,-7.3,-6.45,-6.,-5.5,-4.65,-3.65,0.,3.65,4.65,5.5,6.,6.45,7.3,9.,12.,21.,51.]
	var heights=[2.,1.3,.68,-.14,-.38,.13,.26,.17,.047,0.,0.,0.,.047,.17,.26,.13,-.38,-.14,.68,1.3,2.]
	var count=xs.size()
	for i in range(FIRST_METRE,848):
		var mid=lane(float(i))
		for j in count:
			var x=xs[j]
			var edge=heights[j]
			var verge=smoothstep(3.65,8.,absf(x))*(1.-smoothstep(650.,704.,float(i)))
			var y=edge*(.24+.76*(1.-smoothstep(648.,716.,float(i))))
			y+=verge*(.22*sin(i*.098+x)+.091*sin(i*.4+x*.64)+.052*rng.randf_range(-1.,1.))
			var shift=verge*(.73*sin(i*.054+x*.36)+.18*sin(i*.29+x))
			strips.set_uv(Vector2(x,1.))
			strips.set_normal(Vector3.UP)
			strips.add_vertex(mid+Vector3(x+shift,y,0.))
			if i>FIRST_METRE and j>0:
				var k=(i-FIRST_METRE)*count+j
				for n in [k-count-1,k-count,k,k,k-1,k-count-1]: strips.add_index(n)
	geometry(strips.commit(),Vector3.ZERO)

# Raw GLBs and textures also work when launched without Godot's editor cache.
func conifer(id):
	var gltf=GLTFDocument.new()
	var state=GLTFState.new()
	var err=gltf.append_from_file("res://story/assets/"+id+".glb",state)
	if err!=OK:
		push_error("Missing forest mesh: "+id)
		return null
	var root=gltf.generate_scene(state)
	var tree=root.find_children("*","MeshInstance3D",true,false)[0].mesh
	for i in tree.get_surface_count():
		var bark=tree.surface_get_material(i)
		var mat=ShaderMaterial.new()
		mat.shader=preload("res://story/conifer.gdshader")
		mat.set_shader_parameter("foliage",bark.albedo_texture!=null)
		if bark.albedo_texture: mat.set_shader_parameter("needles",bark.albedo_texture)
		tree.surface_set_material(i,mat)
		canopy.append(mat)
	root.free()
	return tree

# Tapered bare branches. Only the upper side carries a ridge of snow.
func branch(st,start,end,radius,tip):
	var axis=(end-start).normalized()
	var along=axis.cross(Vector3.FORWARD).normalized()
	var upper=along.cross(axis).normalized()
	if upper.y<0.: upper=-upper
	var first=branch_index
	branch_index+=8
	for j in 4:
		var angle=PI*.5*(j+.5)
		var normal=upper*sin(angle)+along*cos(angle)
		var snow=normal.y>.14 or (axis.y>.94 and j==0)
		st.set_normal(normal)
		st.set_color(Color(.98,.95,.94) if snow else Color(.45,.5,.5))
		st.add_vertex(start+normal*radius)
		st.add_vertex(end+normal*tip)
	for j in 4:
		var a=first+j*2
		var b=first+(j+1)%4*2
		for k in [a,a+1,b,b,a+1,b+1]: st.add_index(k)

func birch():
	branch_index=0
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk=Vector3.ZERO
	var lean=Vector3(rng.randf_range(-.12,.12),1.,rng.randf_range(-.1,.1))
	for i in 14:
		var node=trunk+lean+Vector3(rng.randf_range(-.13,.13),0,rng.randf_range(-.13,.13))
		branch(st,trunk,node,.15-.01*i,.14-.01*i)
		trunk=node
		if i<2: continue
		for j in 2:
			var dir=Vector3.RIGHT.rotated(Vector3.UP,i*2.39+j*2.67+rng.randf_range(-.42,.42))
			var arm=node
			for n in 4:
				var point=arm+dir*(.94-i*.038)+Vector3.UP*rng.randf_range(.07,.67)
				branch(st,arm,point,.059-.013*n,.046-.013*n)
				for side in [-1,1]:
					var tip=point+dir.rotated(Vector3.UP,side*rng.randf_range(.45,1.33))*.53+Vector3.UP*rng.randf_range(.11,.61)
					branch(st,point,tip,.027,.008)
					branch(st,tip,tip+dir*.34+Vector3.UP*.43,.01,.003)
				arm=point
	var mesh=st.commit()
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://story/conifer.gdshader")
	mesh.surface_set_material(0,mat)
	canopy.append(mat)
	return mesh

func forest():
	var trees=[conifer("spruce"),conifer("pine"),conifer("spruce2"),conifer("pine2"),birch(),birch()]
	# Batch short stretches separately so the far end of the road stays culled.
	for section in range(floori(FIRST_METRE/24.),30):
		var rows=[[],[],[],[],[],[]]
		for side in [-1,1]:
			for i in 19:
				var s=section*24.+rng.randf()*24.
				if s>675.: continue
				var bush=i>5
				var x=rng.randf_range(6.6,10.3) if bush else rng.randf_range(9.4,15.)
				var size=rng.randf_range(.151,.37) if bush else rng.randf_range(.53,1.29)
				var pose=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(1.34,.73 if bush else 1.,1.34)*size)
				rows[4+i%2].append(Transform3D(pose,lane(s)+Vector3(side*x,-.26,0)))
			for row in 6:
				for i in 6:
					var s=section*24.+(i+rng.randf())*4.
					var boundary=11.6+2.3*sin(s*.032+side*2.)+1.4*cos(s*.089+side)
					var x=boundary+row*4.9+rng.randf_range(-.9,1.5)
					if s>675. and (x<13. or s>708.): continue
					var k=1 if rng.randf()<.71 else 0
					if row>0: k+=2
					var r=rng.randf_range(.88,1.47)
					var height=r*rng.randf_range(1.14,1.86)
					var basis=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(r,height,r)).rotated(Vector3.FORWARD,rng.randf_range(-.095,.095))
					rows[k].append(Transform3D(basis,lane(s)+Vector3(side*x,-.39,0)))
					if row==0 and rng.randf()<.78 and s<672.:
						var scale_y=rng.randf_range(.12,.58)
						var sapling=Basis(Vector3.UP,s).scaled(Vector3(.75,1.,.75)*scale_y)
						rows[2].append(Transform3D(sapling,lane(s)+Vector3(side*maxf(7.7,x-2.6),-.38,0)))
		for k in rows.size():
			if rows[k] and trees[k]: batch(trees[k],rows[k])
	# Lower trees between the verge and the first apartment blocks.
	var yards=[[],[]]
	for side in [-1,1]:
		for i in 14:
			var s=701.+i*5.7+sin(i*1.7+side)*2.
			var size=.21+.22*(1.+cos(i*17.+side))
			var basis=Basis(Vector3.UP,i*2.7).scaled(Vector3.ONE*size)
			yards[i%2].append(Transform3D(basis,Vector3(side*(7.5+sin(i*5.)),.24,-s)))
	for i in 2:
		if trees[i+2]: batch(trees[i+2],yards[i])

func settlement():
	for side in [-1,1]:
		prop(Vector3(5.95+side*1.03,1.15,-SIGN_AT),Vector3(.085,2.3,.085),"777e87")
	prop(Vector3(5.95,2.42,-SIGN_AT),Vector3(3.64,.85,.08),"e4e6df",true)
	prop(Vector3(5.95,2.42,-SIGN_AT+.05),Vector3(3.56,.77,.024),"1d2027",true)
	prop(Vector3(5.95,2.42,-SIGN_AT+.07),Vector3(3.48,.69,.018),"ebe9dc",true)
	sign=Label3D.new()
	sign.text="СЕВЕРНЫЙ"
	sign.font_size=92
	sign.pixel_size=.0057
	sign.outline_size=0
	sign.modulate=Color("11141a")
	sign.position=Vector3(5.95,2.42,-SIGN_AT+.09)
	add_child(sign)
	for z in range(720,840,30):
		prop(Vector3(5.,3.6,-z),Vector3(.16,7.2,.15),"28262b")
		prop(Vector3(4.15,7.,-z),Vector3(1.7,.12,.12),"28262b")
		prop(Vector3(3.3,6.91,-z),Vector3(.45,.17,.6),"ffc374",true)
		lights.append(Vector3(3.3,6.91,-z))
		for side in [-1,1]:
			var place=Vector3(side*(16.5+3*(rng.randi()%2)),6.,-z-1.5-3*(rng.randi()%2))
			prop(place,Vector3(9.,12.,21.),"1e2433",false,true)
			prop(place+Vector3.UP*6.,Vector3(9.4,.33,21.4),"25262b")
			prop(place+Vector3.UP*6.4,Vector3(3.,1.4,2.),"151521")
			var face=place.x-side*4.5
			for edge in [-1,1]:
				prop(Vector3(face-side*.07,6.,place.z+edge*10.15),Vector3(.14,12.,.14),"716b66")
				for floor_id in range(1,4):
					var balcony=Vector3(face-side*.63,floor_id*3.+.24,place.z+edge*6.)
					prop(balcony,Vector3(1.3,.19,2.88),"8a8680")
					prop(balcony+Vector3(-side*.54,.5,0),Vector3(.11,.93,2.8),"525c69")
					prop(balcony+Vector3(-side*.54,1.,0),Vector3(.15,.06,2.87),"ced7df")

func build(grain):
	rng.seed=42
	surface.shader=preload("res://story/north.gdshader")
	surface.set_shader_parameter("grain",grain)
	for map in ["Diffuse","nor_gl","Rough"]:
		var img=Image.load_from_file("res://story/assets/asphalt_"+map+".jpg")
		img.generate_mipmaps()
		surface.set_shader_parameter("scan_"+map,ImageTexture.create_from_image(img))
	road()
	forest()
	settlement()
	flakes.shader=preload("res://story/flurry.gdshader")
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=QuadMesh.new()
	mm.instance_count=62000
	for i in mm.instance_count:
		mm.set_instance_transform(i,Transform3D.IDENTITY)
		mm.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	var snow=MultiMeshInstance3D.new()
	snow.multimesh=mm
	snow.material_override=flakes
	snow.custom_aabb=AABB(Vector3(-60,-10,-850),Vector3(120,50,850.-FIRST_METRE))
	add_child(snow)
	spindrift.shader=preload("res://story/spindrift.gdshader")
	spindrift.render_priority=-4
	spindrift.set_shader_parameter("grain",grain)
	spindrift.set_shader_parameter("lane_offset",LANE_OFFSET)
	var veil=MeshInstance3D.new()
	veil.mesh=QuadMesh.new()
	veil.mesh.size=Vector2(2.,2.)
	veil.material_override=spindrift
	veil.custom_aabb=snow.custom_aabb
	veil.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(veil)

func update(t,car,wind,speed):
	var eye=car.global_transform.affine_inverse()
	for material in canopy:
		material.set_shader_parameter("car_inverse",eye)
		material.set_shader_parameter("wind",wind)
	spindrift.set_shader_parameter("car_inverse",eye)
	spindrift.set_shader_parameter("t",t)
	spindrift.set_shader_parameter("wind",wind)
	surface.set_shader_parameter("car_inverse",eye)
	surface.set_shader_parameter("t",t)
	surface.set_shader_parameter("wind",wind)
	flakes.set_shader_parameter("t",t)
	flakes.set_shader_parameter("wind",wind)
	flakes.set_shader_parameter("origin",car.global_position+Vector3.UP*1.25)
	flakes.set_shader_parameter("velocity",-car.basis.z*speed)
	sign.visible=abs(car.position.z+SIGN_AT)<55.
	sign.modulate.a=1.-smoothstep(21.,52.,abs(car.position.z+SIGN_AT))
