extends Node3D
signal finished
const DURATION=76.
const LINES=[
	[9.,13.8,"Я тогда на карте даже не нашёл, куда мы едем."],
	[15.,19.2,"Батя сказал, там на комбинате людей набирают."],
	[20.,23.4,"В пятницу он об этом за ужином сказал."],
	[24.,27.6,"А в воскресенье мы уже ехали."],
	[29.4,33.2,"Ну что, выспался? Почти доехали.", "ОТЕЦ"],
	[34.,37.5,"Я думал, ты меня на заправке разбудишь.", "СЫН"],
	[38.5,42.4,"Будил. Ты мне ещё сказал, что чай будешь.", "ОТЕЦ"],
	[43.3,45.4,"Я? Да ладно.", "СЫН"],
	[46.4,49.6,"В термосе оставил. Ещё тёплый, поди.", "ОТЕЦ"],
	[52.,55.2,"Пап, а мы туда надолго?", "СЫН"],
	[57.5,61.1,"Давай хоть доедем сначала, а?", "ОТЕЦ"],
	[65.,67.7,"Во. Северный.", "ОТЕЦ"],
]
var car=preload("res://story/cabin.gd").new()
var road=preload("res://story/route.gd").new()
var camera=Camera3D.new()
var layer=CanvasLayer.new()
var post=ColorRect.new()
var subtitle=Label.new()
var speaker=Label.new()
var hint=Label.new()
var blackout=ColorRect.new()
var optics=true
var grain:Texture2D
var time=0.
var paused=false
var skip=0.
var target=Vector2.ZERO
var gaze=Vector2.ZERO
var sounds={}
var old_cursor
var last_sweep=0

func label(node,y,height,color):
	layer.add_child(node)
	node.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	node.offset_top=y
	node.offset_bottom=y+height*1.6
	node.offset_left=-830
	node.offset_right=830
	node.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	node.add_theme_font_size_override("font_size",height)
	node.add_theme_color_override("font_color",Color(color))
	node.add_theme_color_override("font_shadow_color",Color("000000df"))
	node.add_theme_constant_override("shadow_offset_y",3)
	node.add_theme_constant_override("shadow_outline_size",5)
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE

func _ready():
	process_mode=Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Keep the parking lot and its light probes entirely outside the shot.
	position.y=500.
	old_cursor=Input.mouse_mode
	Input.mouse_mode=Input.MOUSE_MODE_HIDDEN
	add_child(road)
	add_child(car)
	car.add_child(camera)
	camera.near=.024
	camera.far=159.
	# Keep the driver's side out of view even on ultrawide monitors.
	camera.keep_aspect=Camera3D.KEEP_WIDTH
	camera.fov=81.
	camera.environment=Environment.new()
	var env=camera.environment
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("010204")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("7d93bc")
	env.ambient_light_energy=.22
	camera.make_current()
	if DisplayServer.get_name()!="headless":
		road.build(grain)
		car.build(grain)
		start_sound()
	add_child(layer)
	layer.layer=25
	for panel in [post,blackout]:
		layer.add_child(panel)
		panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	post.material=ShaderMaterial.new()
	post.material.shader=preload("res://story/finish.gdshader")
	post.material.set_shader_parameter("optics",1. if optics else 0.)
	blackout.color=Color.BLACK
	label(subtitle,-149,36,"f8f6ef")
	label(speaker,-182,18,"ffcb87")
	label(hint,-66,20,"d7dbe3")
	update_shot()

func start_sound():
	# The outdoor wind recording includes birds. Keep the cabin ambience separate.
	for id in ["fan","road","idle","snow","lever"]:
		var voice=AudioStreamPlayer.new()
		var wav=AudioStreamWAV.load_from_file("res://audio/"+id+".wav")
		if id!="lever":
			wav.loop_mode=AudioStreamWAV.LOOP_FORWARD
			wav.loop_end=roundi(wav.get_length()*wav.mix_rate)
		voice.stream=wav
		add_child(voice)
		voice.volume_db=-80.
		sounds[id]=voice
		if id!="lever": voice.play()

	# The local mix includes the short reflections off the glass and doors.
	# Anchor its stereo image to the dash as the passenger turns their head.
	var file="res://audio/story-radio.ogg"
	if FileAccess.file_exists(file):
		var radio=AudioStreamPlayer3D.new()
		radio.stream=AudioStreamOggVorbis.load_from_file(file)
		radio.position=Vector3(.058,.88,-.77)
		radio.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
		radio.panning_strength=.82
		radio.volume_db=-80.
		car.add_child(radio)
		sounds["story-radio"]=radio
		radio.play()

func stop_sound():
	Input.mouse_mode=old_cursor
	for voice in sounds.values(): voice.stop()

func mix_sound(t,fade,phase,cruise):
	var f=fade*smoothstep(0.,1.5,t)
	sounds.fan.volume_linear=(.026+.009*cruise)*f
	sounds.road.volume_linear=(.068+.029*cruise)*f
	sounds.road.pitch_scale=.86+.23*cruise
	sounds.idle.volume_linear=.039*f
	sounds.idle.pitch_scale=1.46+.235*cruise+.012*sin(t*.4)
	var sweep=abs(sin(phase*PI))
	sounds.snow.volume_linear=f*.034*sweep*sweep
	sounds.snow.pitch_scale=.54+.24*sweep
	sounds.lever.volume_linear=.014*f
	if floori(2.*phase)!=last_sweep:
		last_sweep=floori(2.*phase)
		sounds.lever.play()
	if sounds.has("story-radio"):
		var level=.43*fade*smoothstep(0.,.04,t)*(1.-.56*smoothstep(27.5,28.5,t))
		sounds["story-radio"].volume_db=linear_to_db(maxf(level,.0001))

func _input(e):
	if skip>0.: return
	if e is InputEventMouseMotion:
		target=(e.position/get_viewport().get_visible_rect().size*2.-Vector2.ONE).clamp(-Vector2.ONE,Vector2.ONE)
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode if e.physical_keycode else e.keycode:
			KEY_SPACE,KEY_ESCAPE:
				paused=not paused
				for voice in sounds.values(): voice.stream_paused=paused
			KEY_ENTER,KEY_KP_ENTER:
				skip=.001
				paused=false
			_: return
		get_viewport().set_input_as_handled()
		update_hint()

func update_hint():
	if paused:
		hint.text="ПАУЗА      ·      Пробел  —  продолжить      /      Enter  —  пропустить"
		hint.modulate.a=1.
	else:
		hint.text="Мышь  —  осмотреться      /      Пробел  —  пауза      /      Enter  —  пропустить"
		hint.modulate.a=.65*smoothstep(3.,4.,time)*(1.-smoothstep(6.6,8.,time))

func _process(dt):
	if paused: return
	if skip>0.: skip+=dt
	time+=dt
	gaze=gaze.lerp(target,1.-exp(-dt*2.35))
	update_shot()
	if time>=DURATION or skip>=.66:
		set_process(false)
		finished.emit()

# Road coordinates keep the small suspension inputs fixed when seeking or pausing.
# x = heave in metres, y = pitch, z = roll. Axles cross each ridge separately.
const RIDGES=[-494.,-353.,-291.,-72.,93.,352.,468.,602.,725.]
func suspension(s:float,speed:float)->Vector3:
	var h=.0038*sin(s*.29)+.0023*sin(s*.53+1.6)+.0013*sin(s*.83)
	var pitch=.00115*sin(s*.29+1.4)+.00064*sin(s*.51)
	var roll=.0018*sin(s*.19)+.0008*sin(s*.42+1.)
	for ridge in RIDGES:
		var dt=(s-ridge)/speed
		if dt<0. or dt>1.3: continue
		var rear=maxf(0.,dt-2.42/speed)
		var a=sin(dt*10.)*exp(-5.4*dt)
		var b=sin(rear*10.)*exp(-5.4*rear)
		var strength=.75+.25*cos(ridge)
		h+=.013*(a+b)*strength
		pitch+=.005*(a-b)*strength
		roll+=.003*(a+b)*sin(ridge)
	return Vector3(h,pitch,roll)*lerpf(.64,1.,inverse_lerp(road.APPROACH,road.CRUISE,speed))

# Upper eyelids fall faster than they lift. Focus trails each reopening.
func blink(t:float,start:float,low:float,end:float)->float:
	return smoothstep(start,low,t)*(1.-smoothstep(low,end,t))

func wake_up(t:float):
	var first=blink(t,3.2,3.92,5.56)
	var heavy=blink(t,7.36,7.74,8.73)
	var late=blink(t,14.,14.17,14.61)
	var opening=.41*smoothstep(1.12,2.95,t)+.41*smoothstep(4.12,7.35,t)+.18*smoothstep(8.,12.,t)
	var lids=opening*(1.-first)*(1.-heavy)*(1.-late)
	var focus=2.65*(1.-smoothstep(2.4,10.6,t))+.9*blink(t,7.7,8.48,11.8)+.92*blink(t,14.13,14.47,15.92)
	post.material.set_shader_parameter("open_eye",lids)
	post.material.set_shader_parameter("defocus",focus)
	return 1.-smoothstep(1.7,11.5,t)+.19*first+.12*heavy+.034*late

func update_shot():
	var t=time
	var f=1.-maxf(smoothstep(DURATION-3.,DURATION,t),smoothstep(0.,.65,skip))
	blackout.modulate.a=1.-f
	update_hint()
	speaker.text=""
	subtitle.text=""
	for line in LINES:
		if t<line[0] or t>=line[1]: continue
		var opacity=f*smoothstep(line[0],line[0]+.22,t)*(1.-smoothstep(line[1]-.23,line[1],t))
		speaker.modulate.a=opacity
		subtitle.modulate.a=opacity
		subtitle.text=line[2]
		if line.size()>3: speaker.text=line[3]
		break
	if DisplayServer.get_name()=="headless": return
	var s=road.distance_at(t)
	var speed=road.speed_at(t)
	var cruise=inverse_lerp(road.APPROACH,road.CRUISE,speed)
	car.transform=road.path(s)
	var body=suspension(s,speed)
	var seat=suspension(s-speed*.085,speed)
	car.position.y+=body.x
	car.rotate_object_local(Vector3.RIGHT,body.y)
	car.rotate_object_local(Vector3.BACK,body.z)
	var sway=(road.bend(s+8.)-2.*road.bend(s)+road.bend(s-8.))*2.
	# Keep visibility stable. The drifting powder supplies local variation.
	var wind=1.09
	var light=smoothstep(692.,711.,s)*exp(-pow((fposmod(s+16.,30.)-15.)/5.,2.))
	road.update(t,car,wind,speed)
	car.update(t,road,sway,light,speed,s-road.START)
	var turn=smoothstep(26.,29.6,t)*(1.-smoothstep(31.,34.5,t))+.88*smoothstep(50.,53.7,t)*(1.-smoothstep(56.,59.5,t))
	var down=smoothstep(45.2,48.2,t)*(1.-smoothstep(49.,52.,t))+.3*smoothstep(26.,29.,t)*(1.-smoothstep(29.,32.,t))
	var sign_look=smoothstep(65.,68.4,t)*(1.-smoothstep(68.5,70.5,t))
	camera.position=Vector3(.29+.012*gaze.x,1.32+.0012*sin(t*.93)+.72*(seat.x-body.x),-.212)
	var yaw=.107+.205*turn-.26*sign_look+.002*sin(t*.54)
	# Compress the remaining mouse range during scripted glances.
	yaw-=gaze.x*clampf(.365-yaw if gaze.x<0. else yaw+.31,0.,.174)
	var sleepy=wake_up(t)
	var pitch=.54*(seat.y-body.y)-.078-.21*sleepy-.234*down+.0016*sin(t*.77)
	camera.rotation=Vector3(clampf(pitch-.087*gaze.y,-.46,-.024),clampf(yaw,-.31,.365),.65*(seat.z-body.z)-.002*sway+.00065*sin(.72*t)+.023*sleepy)
	post.material.set_shader_parameter("t",t)
	post.material.set_shader_parameter("exposure",.812-.084*light)
	var glow=Vector3.ZERO
	for point in road.lights:
		var dist=-point.z-s
		if dist>3. and dist<44.:
			var uv=camera.unproject_position(road.to_global(point))/get_viewport().get_visible_rect().size
			glow=Vector3(uv.x,uv.y,smoothstep(.12,.22,uv.y)*(1.-smoothstep(14.,42.,dist)))
			break
	post.material.set_shader_parameter("lamp",glow)
	mix_sound(t,f,car.Windscreen.phase_at(t),cruise)
