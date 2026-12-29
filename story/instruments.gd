extends Node2D
# One backlit face projected onto the inclined dial surfaces of classic.glb.
const SIZE=Vector2i(1600,416)
const INK=Color("dfd59a")
const PALE=Color("a49969")
const RED=Color("df4928")
const GREEN=Color("86a85a")
const HUB=Color("171716")
const START=deg_to_rad(135.)
const SWEEP=deg_to_rad(270.)
const TACH=Vector2(471,190)
const SPEED=Vector2(1114,190)
var tenths=-1
var economy=-1
var needles:ShaderMaterial

func setup(car:Node3D,face:ShaderMaterial):
	var view=SubViewport.new()
	view.size=SIZE
	view.disable_3d=true
	view.render_target_update_mode=SubViewport.UPDATE_ONCE
	car.add_child(view)
	view.add_child(self)
	face.set_shader_parameter("cluster",view.get_texture())

func update_readings(t:float,speed:float,distance:float,vacuum_ratio:float):
	# Scripted drive, fourth gear on the highway, matching revs into third at 49 km/h.
	var shift=1.-smoothstep(46.,52.,speed*3.6)
	var rpm=speed*60./1.83*3.9*lerpf(1.,1.36,shift)+14.*sin(t*3.3)+8.*sin(t*6.4)
	var angles=Vector2(START+SWEEP*rpm/8000.,START+SWEEP*speed*3.6/180.)
	needles.set_shader_parameter("angles",angles)
	# The mechanical counters tick at 100 m. Fuel and coolant barely change on this trip.
	var reading=floori(distance/100.)
	var vacuum=roundi(vacuum_ratio*60.)
	if tenths!=reading or economy!=vacuum:
		tenths=reading
		economy=vacuum
		queue_redraw()
		get_viewport().render_target_update_mode=SubViewport.UPDATE_ONCE

func label(at:Vector2,text:String,size:int,color:Color=INK):
	draw_string(ThemeDB.fallback_font,at+Vector2(-78,size*.34),text,HORIZONTAL_ALIGNMENT_CENTER,156,size,color)

func scale_marks(center:Vector2,tach:bool):
	var count=80 if tach else 90
	for i in range(count+1):
		var angle=START+SWEEP*i/count
		var axis=Vector2.from_angle(angle)
		var major=i%10==0
		var color=RED if tach and i>=56 else INK
		var inner=119 if major else (127 if i%5==0 else 134)
		draw_line(center+axis*inner,center+axis*143,color,4.6 if major else 2.2,true)
		if major:
			label(center+axis*100.,str(i if tach else i*2),21,color)
	if tach:
		draw_arc(center,149,START+SWEEP*.7,START+SWEEP,64,RED,6.,true)
		label(center+Vector2(0,104),"×100",16)
		label(center+Vector2(0,124),"мин⁻¹",14,PALE)
	else:
		label(center+Vector2(0,107),"км/ч",19)
		counter(center+Vector2(0,-49),"%05d"%((68247+(tenths+6)/10)%100000),false)
		counter(center+Vector2(0,48),"%04d"%((2146+tenths)%10000),true)

func counter(at:Vector2,digits:String,trip:bool):
	var left=at.x-digits.length()*10.
	for i in digits.length():
		var white=trip and i==digits.length()-1
		var origin=Vector2(left+i*20,at.y)
		draw_rect(Rect2(origin-Vector2(0,13),Vector2(19,26)),PALE if white else Color("26241d"))
		label(origin+Vector2(9,0),digits[i],20,HUB if white else INK)

func small_gauge(at:Vector2,title:String,value:float,upper:bool,colors:Array):
	var side=1. if upper else -1.
	var center=at-Vector2(0,42*side)
	var start=PI*.5*side+.88*side
	for i in range(3):
		var a=start-1.76*side*i/3.
		draw_arc(center,77.,a,a-1.76*side/3.,18,colors[i],9.,true)
	for i in 7:
		var unit=Vector2.from_angle(start-1.76*side*i/6.)
		draw_line(center+unit*65.,center+unit*71.,PALE,2.,true)
	label(at-Vector2(0,21*side),title,15)
	var dir=Vector2.from_angle(start-1.76*value*side)
	draw_line(center+dir*34.,center+dir*80.,Color("ffb456"),4.,true)

func _draw():
	draw_rect(Rect2(Vector2.ZERO,SIZE),Color("0d0e0e"))
	scale_marks(TACH,true)
	scale_marks(SPEED,false)
	small_gauge(Vector2(119,91),"ЭКОН",economy/60.,true,[RED,GREEN,PALE])
	small_gauge(Vector2(117,306),"°C",.52,false,[PALE,INK,RED])
	small_gauge(Vector2(1460,91),"БЕНЗ",.61,true,[RED,PALE,INK])
	small_gauge(Vector2(1458,306),"V",.62,false,[RED,GREEN,RED])
	# Only the exterior lighting telltale is lit. Warning lenses stay dark.
	for i in 6:
		var c=Vector2(802,41+i*65)
		draw_rect(Rect2(c-Vector2(37,17),Vector2(74,34)),Color("12371c") if i==5 else Color("151514"))
		if i<5:
			label(c,["↔","(!)","− +","≡","МАСЛО"][i],13,Color("3b3326"))
		else:
			for side in [-1,1]:
				var lamp=c+Vector2(13*side,0)
				var a=PI*.5*side
				draw_arc(lamp,9.,a,a+PI,12,Color("8ffc75"),3.,true)
				draw_line(lamp-Vector2(0,9),lamp+Vector2(0,9),Color("8ffc75"),2.,true)
				for ray in [-1,0,1]:
					draw_line(lamp+Vector2(5*side,ray*5),lamp+Vector2(17*side,ray*9),Color("8ffc75"),2.,true)
