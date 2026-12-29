extends Node3D
# Dimensions in metres. The kerb is behind the cars, the lane is in front.
const LAMP = Vector3(-1.83, 4.65, -4.25)
const ENTRY = Vector3(-3.35, 3.18, -10.2)
const BMW = Vector3(1.65, 0., 0.)
const YAW = PI + .045
var rng = RandomNumberGenerator.new()
var camera = Camera3D.new()
var post = ColorRect.new()
var shell = SurfaceTool.new()
var car: Node3D
var gaze = Vector2.ZERO
var drift_time := 0.0
var metering := 0.0
var lamps := 0.0
var lamp_materials: Array[ShaderMaterial] = []
var start_time := -1.0
const NEAR_BULB = Vector3(.637,.62,-2.148)
var target = Vector2.ZERO
var grain: Texture2D

func shader_mat(id):
	var mat = ShaderMaterial.new()
	mat.shader = load("res://menu/" + id + ".gdshader")
	return mat

func _ready():
	rng.seed = 234203
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	camera.near = .08
	camera.far = 60.
	camera.fov = 39.
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("10192a")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8099c3")
	env.ambient_light_energy = .29
	env.fog_enabled = true
	env.fog_density = .009
	env.fog_light_color = Color("192b48")
	camera.environment = env
	var noise = FastNoiseLite.new()
	noise.seed = 2002
	noise.frequency = .054
	noise.fractal_octaves = 5
	var img = noise.get_seamless_image(512,512)
	img.generate_mipmaps()
	grain = ImageTexture.create_from_image(img)
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat = shader_mat("concrete")
	mat.set_shader_parameter("grain",grain)
	shell.set_material(mat)
	facade()
	entrance()
	yard()
	var block = MeshInstance3D.new()
	block.mesh = shell.commit()
	shell.clear()
	add_child(block)
	var ground = MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(48,40)
	var asphalt = shader_mat("asphalt")
	asphalt.set_shader_parameter("grain",grain)
	asphalt.set_shader_parameter("pivot", Vector2(BMW.x,BMW.z))
	lamp_materials.append(asphalt)
	ground.material_override = asphalt
	add_child(ground)
	car = vehicle("E38", BMW, YAW)
	vehicle("Lada_park",Vector3(-2.85,0,-.96),.28)
	vehicle("VAZ2107_park",Vector3(-6.02,0,-1.15),PI-.19)
	vehicle("Lada_park",Vector3(5.85,0,-.96),PI+.24)
	snowfall()
	post.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post.material = shader_mat("optics")
	post.material.set_shader_parameter("mist",grain)
	post.material.set_shader_parameter("tan_half_fov",tan(deg_to_rad(camera.fov)*.5))
	lamp_materials.append(post.material)
	add_child(post)
	update_view(Vector2.ZERO)

func set_lamps(level: float):
	if level==lamps: return
	lamps=level
	for mat in lamp_materials:
		mat.set_shader_parameter("lamps",level)

func startup_camera():
	# Arc to the grille, then travel down the near beam into the projector.
	var frame := smoothstep(.08,1.69,start_time)
	var push := smoothstep(1.86,3.17,start_time)
	var lens := car.to_global(NEAR_BULB)
	var end := lens+Vector3(-.25,.075,.78)
	var origin := Vector3(.31,1.02,6.33).lerp(end,push*push)
	var aim := Vector3(1.64,.77,2.12).lerp(lens,push)
	camera.position=camera.position.lerp(origin,frame)
	camera.basis=camera.basis.slerp(Basis.looking_at(aim-camera.position),frame)
	# Brief chassis movement as the motor catches.
	var catch := maxf(0.,start_time-.97)
	car.rotation.x=.007*sin(catch*26.)*exp(-catch*6.)
	post.material.set_shader_parameter("rush",smoothstep(2.18,2.87,start_time))

func reset_view(lights_on: bool):
	start_time=-1.
	car.rotation.x=0.
	set_lamps(float(lights_on))
	post.material.set_shader_parameter("rush",0.)
	update_view(gaze)

func update_view(offset,dt=0.):
	# Slow shifts of weight and a shorter breathing cycle, independent of the mouse.
	var t := drift_time
	var sway := .062*sin(t*.71)+.018*sin(t*1.63)
	var rise := .021*sin(t*1.48)+.011*sin(t*.57)
	camera.position = Vector3(offset.x*.56+sway,1.19-offset.y*.19+rise,7.92+offset.y*.08+.033*sin(t*.86))
	camera.rotation = Vector3(.042+offset.y*.019+.0022*sin(t*1.23),
		offset.x*.054+sway*.097+.0017*sin(t*.94),.0026*sin(t*.73)+.0009*sin(t*1.85))
	if start_time>=0.: startup_camera()
	var size = get_viewport().get_visible_rect().size
	var power = Vector2.ZERO
	var eye = car.to_local(camera.global_position)
	var lens_basis = car.global_basis.inverse()*camera.global_basis
	post.material.set_shader_parameter("eye",eye)
	post.material.set_shader_parameter("lens_basis",lens_basis)
	var points = []
	for i in 2:
		var side = 2*i-1
		var bulb = NEAR_BULB*Vector3(side,1.,1.)
		points.append(camera.unproject_position(car.to_global(bulb))/size)
		# Project the camera into each reflector's slightly elliptical hot spot.
		var ray = eye-bulb
		var slope = Vector2(ray.x,ray.y)/maxf(.01,-ray.z)
		var aim = Vector2(.339-.088*side,.099)
		var delta = (slope-aim)*Vector2(1.,2.24)
		power[i] = .27 + 1.36*exp(-delta.length_squared()*155.)
		if start_time>=0.:
			var flash := exp(-maxf(start_time-1.42,0.)*5.)
			power[i]=maxf(power[i],1.24+.97*flash)+.52*smoothstep(2.,2.8,start_time)
	# Bright lights stop down the lens quickly, shadows recover a little later.
	var strength = lamps*(power.x+power.y)
	metering = lerpf(metering,strength,1.-exp(-dt*(6. if strength>metering else 2.4)))
	post.material.set_shader_parameter("metering",metering)
	post.material.set_shader_parameter("left",points[0])
	post.material.set_shader_parameter("right",points[1])
	post.material.set_shader_parameter("power",power)
	post.material.set_shader_parameter("sodium",camera.unproject_position(LAMP)/size)
	post.material.set_shader_parameter("porch",camera.unproject_position(ENTRY)/size)

func _input(event):
	if event is InputEventMouseMotion:
		var cursor = event.position/get_viewport().get_visible_rect().size
		target = (cursor*2.-Vector2.ONE).clamp(-Vector2.ONE,Vector2.ONE)

func _process(dt):
	drift_time += dt
	if start_time<0.: gaze = gaze.lerp(target,1.-exp(-dt*4.4))
	update_view(gaze,dt)

# Batch the static architecture and branches into a single mesh. UV.x selects
# the finish. UV2 gives individual window panes their own texture coordinates.
func face(p,u,v,n):
	shell.set_normal(n)
	for q in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,1),Vector2(-1,-1),Vector2(1,1),Vector2(1,-1)]:
		shell.set_uv2(q*.5+Vector2(.5,.5))
		shell.add_vertex(p+q.x*u+q.y*v)

func box(p,s,c,kind=0):
	shell.set_color(Color(c))
	shell.set_uv(Vector2(kind,0))
	for i in 3:
		var n = Vector3.ZERO
		n[i] = 1.
		var u = Vector3.ZERO
		u[(i+1)%3] = s[(i+1)%3]*.5
		var v = Vector3.ZERO
		v[(i+2)%3] = s[(i+2)%3]*.5
		face(p+n*s[i]*.5,u,v,n)
		face(p-n*s[i]*.5,-u,v,-n)

func rod(a,b,r,c,kind=0,ratio=1.,sides=6):
	var axis = (b-a).normalized()
	var j = axis.cross(Vector3.RIGHT if abs(axis.x)<.8 else Vector3.UP).normalized()
	var k = axis.cross(j)
	shell.set_color(Color(c))
	shell.set_uv(Vector2(kind,0))
	for i in sides:
		var n = j*cos(TAU*i/sides)+k*sin(TAU*i/sides)
		var m = j*cos(TAU*(i+1)/sides)+k*sin(TAU*(i+1)/sides)
		for index in [0,1,3,0,3,2]:
			var normal = n if index<2 else m
			shell.set_normal(normal)
			shell.add_vertex(a+normal*r if index%2==0 else b+normal*r*ratio)

func lamp(p,color,energy,radius,shadow=false):
	var node = OmniLight3D.new()
	add_child(node)
	node.position = p
	node.light_color = Color(color)
	node.light_energy = energy
	node.omni_range = radius
	node.omni_attenuation = 1.2
	node.light_specular = .17
	node.shadow_enabled = shadow
	node.shadow_bias = .11
	node.shadow_normal_bias = 1.1
	node.shadow_blur = 1.35
	return node

func window(p,width,glow):
	var wood = "8a8b86" if rng.randf()<.5 else "494541"
	box(p,Vector3(width+.19,1.68,.105),"24282e")
	box(p+Vector3(0,0,.057),Vector3(width+.09,1.58,.075),wood)
	box(p+Vector3(0,0,.1),Vector3(width,1.47,.022),glow,3)
	for x in [-.14,.20] if width>1.8 else [.107]:
		box(p+Vector3(x*width,0,.132),Vector3(.06,1.49,.067),wood)
	box(p+Vector3(0,.448,.137),Vector3(width,.042,.044),wood)
	box(p+Vector3(0,-.797,.139),Vector3(width+.24,.08,.28),"777979")
	box(p+Vector3(0,-.746,.186),Vector3(width+.22,.051,.23),"bac9d6",4)

func balcony(p,glazed):
	box(p+Vector3(0,-1.17,.59),Vector3(3.21,.19,1.27),"9b9785",8)
	var tint = ["617575","677f88","865f46","989586"][rng.randi()%4]
	box(p+Vector3(0,-.62,1.17),Vector3(3.09,.92,.07),tint,2)
	for x in [-1.52,1.52]:
		box(p+Vector3(x,-.62,.62),Vector3(.062,.93,1.14),tint,2)
		box(p+Vector3(x,.13,1.17),Vector3(.05,2.52,.05),"333435",10)
	for h in [-1.03,-.17,.045]:
		box(p+Vector3(0,h,1.198),Vector3(3.13,.052,.061),"403f3c",10)
	for i in 13:
		box(p+Vector3(i*.25-1.5,-.05,1.179),Vector3(.023,.22,.022),"383430",10)
	box(p+Vector3(0,.09,1.19),Vector3(3.15,.048,.095),"c2cad0",4)
	if glazed:
		box(p+Vector3(0,.666,1.13),Vector3(3.,1.54,.065),"1a2532",3)
		for i in 7:
			box(p+Vector3(i*.5-1.5,.67,1.187),Vector3(.056,1.6,.062),"797a77")
		box(p+Vector3(0,1.12,1.2),Vector3(3.12,.052,.046),"757577")
	for i in 9:
		var a=p+Vector3(rng.randf_range(-1.55,1.55),-1.25,1.18)
		rod(a,a-Vector3.UP*rng.randf_range(.04,.3),.015,"9faaba",4,.07,4)

func facade():
	var panels = ["9d9a8d","939389","989893","8d908a","93948d"]
	var lit = ["eb873a","f9ae56","ffb076","72accb","bbd1bb"]
	box(Vector3(0,6,-12.43), Vector3(48,14,.63),"47433d")
	for i in range(-5,7):
		var x = i*3.35
		for row in 5:
			var p = Vector3(x,2.28+2.86*row,-12.)
			var stair = i==-1 or i==6
			box(p,Vector3(3.325,2.832,.21),("728180" if stair else panels[rng.randi()%5]),1)
			if stair and row==0: continue
			var glow = lit[rng.randi()%5] if rng.randf()<.33 else "17202f"
			if row==0 and i==1: glow="ffba6b"
			if row==1 and i==0: glow="111c2c"
			if stair: glow="8daeb6" if row%2==1 else "273435"
			window(p+Vector3(0,.075 if not stair else -.71,.113),1.46 if stair else (2.1 if i%2==0 else 1.57),glow)
			if row>0 and i in [-5,-3,0,2,4]:
				balcony(p+Vector3(0,-.055,.112),(i+row)%3!=0)
		box(Vector3(x,.39,-11.94),Vector3(3.33,.87,.28),"535758",8)
		if i!=-1:
			box(Vector3(x,.5,-11.76),Vector3(.81,.36,.065),"191c21")
			for j in 10:
				box(Vector3(x-.36+j*.08,.5,-11.71),Vector3(.02,.35,.035),"3d464a")
	for x in [-8.51,-1.84,5.16,11.88]:
		rod(Vector3(x,.31,-11.65),Vector3(x,12,-11.65),.082,"616976",10,1.,10)
		for j in 9:
			box(Vector3(x,j*1.45,-11.65),Vector3(.205,.068,.207),"303338")
	for h in [3.39,3.54]:
		box(Vector3(0,h,-11.62),Vector3(33,.059,.069),"40372d")
	for i in 4:
		var start = Vector3(-14.,6.+i*.25,-9.+i*.35)
		for j in 22:
			var finish = Vector3(start.x+1.25,5.99+i*.25-1.38*sin((j+1)*PI/22.),start.z)
			rod(start,finish,.012,"0f1521",0,1.,4)
			start=finish

func sign_text(p,s,height,c):
	var label = Label3D.new()
	label.text = s
	label.font_size = 64
	label.pixel_size = height/64.
	label.outline_size=0
	label.modulate = Color(c)
	add_child(label)
	label.position=p

func entrance():
	var o = Vector3(-3.35,0,-11.87)
	box(o+Vector3(0,1.81,.16),Vector3(2.8,3.54,.34),"918a7f",8)
	box(o+Vector3(0,1.73,.34),Vector3(1.95,2.52,.24),"192426",10)
	box(o+Vector3(0,2.91,.46),Vector3(1.96,.07,.07),"373936",10)
	for side in [-1,1]:
		var leaf=o+Vector3(side*.45,0,0)
		box(leaf+Vector3(0,1.68,.46),Vector3(.874,2.29,.1),"163638",7)
		box(leaf+Vector3(0,1.32,.515),Vector3(.78,1.12,.022),"0d2125",10)
		box(leaf+Vector3(0,1.32,.531),Vector3(.731,1.067,.025),"214b4e" if side<0 else "1a454c",7)
		box(leaf+Vector3(0,.67,.528),Vector3(.83,.19,.031),"464644",10)
		for y in [.85,2.57]:
			rod(leaf+Vector3(.44*side,y,.52),leaf+Vector3(.44*side,y+.16,.52),.029,"484643",10)
		# Reeded glass set back behind the steel grille.
		box(leaf+Vector3(0,2.32,.52),Vector3(.77,.74,.05),"0e1518",10)
		box(leaf+Vector3(0,2.32,.553),Vector3(.695,.655,.02),"bb7732" if side>0 else "593f28",9)
		for i in 5:
			var bar=leaf+Vector3(i*.122-.244,2.32,.58)
			rod(bar-Vector3.UP*.34,bar+Vector3.UP*.34,.012,"303534",10)
		box(leaf+Vector3(0,2.47,.592),Vector3(.72,.024,.021),"252c2b",10)
		box(leaf+Vector3(0,1.92,.557),Vector3(.86,.031,.072),"375454",7)
	box(o+Vector3(-.44,1.615,.553),Vector3(.245,.321,.008),"d6ccac",11)
	box(o+Vector3(.121,1.46,.557),Vector3(.099,.51,.027),"192225",10)
	for y in [1.29,1.64]:
		rod(o+Vector3(.12,y,.57),o+Vector3(.12,y,.68),.022,"625a4c",10)
	rod(o+Vector3(.12,1.265,.68),o+Vector3(.12,1.665,.68),.024,"8a857a",10)
	# Intercom, rain hood, status indicator and individual metal keys.
	var pad=o+Vector3(1.14,1.67,.368)
	box(pad,Vector3(.214,.39,.082),"212424",10)
	box(pad+Vector3(0,.21,.036),Vector3(.25,.03,.17),"4b4945",10)
	box(pad+Vector3(0,.122,.043),Vector3(.123,.038,.023),"b72808",5)
	for j in 4:
		for col in 3:
			box(pad+Vector3((col-1)*.047,.048-j*.051,.048),Vector3(.035,.032,.021),"aaa398",10)
	for j in 4:
		box(o+Vector3(0,.075+j*.142,1.34-j*.172),Vector3(3.21,.15,2.74-.34*j),"8b8880",8)
	for x in [-1.47,1.47]:
		box(o+Vector3(x,2.05,.51),Vector3(.19,2.97,1.21),"777669",8)
		for j in 3:
			box(o+Vector3(x,1.,1.5+j*.56),Vector3(.046,1.25-j*.15,.045),"42403b")
		rod(o+Vector3(x,1.64,1.49),o+Vector3(x,1.12,2.8),.04,"4a4947")
	box(o+Vector3(0,3.46,.88),Vector3(3.82,.22,2.09),"929387",8)
	box(o+Vector3(0,3.52,1.94),Vector3(3.84,.076,.061),"5e635d",10)
	box(o+Vector3(0,3.62,.92),Vector3(3.86,.125,2.12),"bbcace",4)
	box(ENTRY+Vector3(0,.115,0),Vector3(.53,.105,.27),"252523")
	box(ENTRY,Vector3(.45,.084,.192),"ffdb9a",5)
	lamp(ENTRY-Vector3.UP*.17,"ffbe79",2.08,4.2,true)
	box(o+Vector3(0,3.115,.42),Vector3(1.,.26,.08),"1b3341",10)
	sign_text(o+Vector3(0,3.115,.47),"ПОДЪЕЗД  2",.133,"ffebb5")
	box(o+Vector3(2.26,2.98,.11),Vector3(1.03,.55,.09),"21436c",10)
	sign_text(o+Vector3(2.26,2.98,.17),"42",.43,"9aaec3")
	box(o+Vector3(-1.99,1.74,.116),Vector3(.88,1.03,.13),"483930")
	for j in 12:
		box(o+Vector3(-2.27+(j%3)*.255,1.39+floori(j/3.)*.218,.19),Vector3(rng.randf_range(.15,.26),rng.randf_range(.14,.25),.01),["cdc4a4","c3d0c7","a38252","b2aaa1"][j%4],11)

func branch(p,d,r,depth):
	var end=p+d
	rod(p,end,r,"353439",6,.61,5)
	if r>.022 and abs(d.normalized().y)<.92:
		rod(p+Vector3.UP*r*.85,end+Vector3.UP*r*.53,r*.59,"9da9b3",4,.62,4)
	if depth==0: return
	var axis=d.normalized()
	var ortho=axis.cross(Vector3.FORWARD).normalized()
	var along=ortho.cross(axis)
	for i in (3 if depth%2==0 else 2):
		var angle=rng.randf_range(-.74,.74)+i*2.35
		var twig=axis+(ortho*cos(angle)+along*sin(angle))*rng.randf_range(.26,1.25)+Vector3.UP*.096
		branch(p.lerp(end,1. if i==0 else rng.randf_range(.54,.91)),twig.normalized()*d.length()*rng.randf_range(.54,.85),r*.57,depth-1)

func snow_heap(p,size):
	shell.set_uv(Vector2(4,0))
	shell.set_color(Color("a5b4c6"))
	for i in 13:
		var points = []
		var normals = []
		for x in [i,i+1]:
			var n = Vector3(cos(TAU*x/13.),0,sin(TAU*x/13.))
			var jitter = 1.+.097*sin(13.*n.x+7.*p.x+n.z*29.)
			for y in range(5):
				var t = y*PI/8.
				var dir = n*cos(t)+Vector3.UP*sin(t)
				points.append(p+dir*size*lerpf(jitter,1.,sin(t)))
				normals.append((dir/size).normalized())
		for j in 4:
			for k in [j,j+5,j+6,j,j+6,j+1]:
				shell.set_normal(normals[k])
				shell.add_vertex(points[k])

func yard():
	var pole=Vector3(-2.93,0,-4.25)
	rod(pole,pole+Vector3.UP*4.18,.124,"484544",0,.083,10)
	rod(pole+Vector3.UP*4.18,LAMP+Vector3(-.14,.16,0),.068,"4a4640")
	rod(LAMP+Vector3(0,.07,0),LAMP+Vector3(0,.22,0),.27,"453e35",0,.4,14)
	rod(LAMP-Vector3.UP*.077,LAMP+Vector3.UP*.064,.14,"fff5c3",5,1.52,16)
	lamp(LAMP-Vector3.UP*.16,"ffab50",7.9,10.6,true)
	lamp(Vector3(4.5,4.,1.),"8fbcff",.71,8.)
	lamp(Vector3(-.4,1.05,-2.36),"ff4422",.43,2.5)
	for x in [-8.7,-5.27,.45,3.92,8.2]:
		var p = Vector3(x,0.,rng.randf_range(-8.,-5.8))
		var top = p + Vector3(rng.randf_range(-.34,.34),3.7,0.)
		branch(top, Vector3(.35,2.52,.04),.112,5)
		rod(p,top,.154,"484345",6,.72,8)
		for j in 8:
			branch(p.lerp(top,rng.randf_range(.38,.99)),Vector3(rng.randf_range(-1.6,1.6),rng.randf_range(.86,2.2),rng.randf_range(-1.4,1.4)),.052,4)
	for i in range(-10,11):
		var x = 1.24*i
		var p=Vector3(x,0.,-5.29)
		if abs(x+3.35)<1.76: continue
		rod(p,p+Vector3.UP*.68,.032,"22403e")
		for y in [.19,.61,.654]:
			box(p+Vector3(.62,y,0),Vector3(1.259,.038,.045),"254842" if y<.64 else "ced1cc",0 if y<.64 else 4)
		rod(p+Vector3(0,.2,0),p+Vector3(1.24,.61,0),.014,"324139")
		for j in 5:
			var start=p+Vector3(rng.randf_range(-.55,.55),.18,-.6)
			branch(start,Vector3(rng.randf_range(-.4,.4),rng.randf_range(.35,.76),.2),.016,2)
	for j in range(-20,21):
		var x=j*.57
		snow_heap(Vector3(x,-.1,-3.39),Vector3(.97,rng.randf_range(.32,.68),rng.randf_range(.49,.93)))
		if abs(x+3.35)>1.3:
			snow_heap(Vector3(x,-.13,-6.79),Vector3(1.,rng.randf_range(.43,.88),2.16))
	for i in range(-9,10):
		box(Vector3(i*1.11,.059,-3.64),Vector3(1.097,.21,.23),"868480",8)
	for i in 48:
		var x = rng.randf_range(-6.,6.)
		if absf(x-BMW.x)<1.07: continue
		snow_heap(Vector3(x,-.047,rng.randf_range(1.7,2.92)),Vector3(.47,rng.randf_range(.057,.119),rng.randf_range(.12,.32)))

func vehicle(id,p,yaw):
	var state=GLTFState.new()
	var gltf=GLTFDocument.new()
	gltf.append_from_file("res://cars/"+id+".glb",state)
	var body=gltf.generate_scene(state)
	add_child(body)
	body.position=p
	body.rotation.y=yaw
	var paint=shader_mat("lacquer")
	var glass=shader_mat("lacquer")
	glass.set_shader_parameter("glass",true)
	var lens=shader_mat("headlight")
	if id=="E38": lamp_materials.append(lens)
	var chrome=shader_mat("lacquer")
	chrome.set_shader_parameter("chrome",true)
	for obj in body.find_children("*","MeshInstance3D",true,false):
		for slot in obj.mesh.get_surface_count():
			var source=obj.mesh.surface_get_material(slot)
			if not source: continue
			var key=source.resource_name
			if key=="Glass":
				obj.set_surface_override_material(slot,glass)
			if key.begins_with("Paint"):
				if id!="E38":
					paint.set_shader_parameter("base",Color("571e14" if p.x<0 else "283842"))
				obj.set_surface_override_material(slot,paint)
			if id=="E38" and key in ["chrome","SatinTrim"]:
				obj.set_surface_override_material(slot,chrome)
			if key=="FrontLens":
				obj.set_surface_override_material(slot,lens)
	return body

func snowfall():
	var node=MultiMeshInstance3D.new()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=QuadMesh.new()
	mm.mesh.size=Vector2.ONE
	mm.instance_count=23700
	mm.custom_aabb=AABB(Vector3(-15,-1,-13),Vector3(30,14,21))
	for i in mm.instance_count:
		mm.set_instance_transform(i,Transform3D.IDENTITY)
		mm.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	node.multimesh=mm
	node.material_override=shader_mat("snow")
	node.material_override.set_shader_parameter("world_to_car",car.global_transform.affine_inverse())
	lamp_materials.append(node.material_override)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
