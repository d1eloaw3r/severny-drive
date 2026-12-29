extends Node2D
# A glass-space map, independent of screen resolution and head movement.
# Red: meltwater. Green: flow trails. Blue: water dragged by a blade.
const SIZE=Vector2i(1728,704)
const SCALE=Vector2(960.,758.)
const ORIGIN=Vector2(864.,8.)
const STEP=1./60.
const HISTORY=300
const PIVOTS=[Vector2(-.63,-.031),Vector2(.055,-.031)]

class Drop:
	var pos:Vector2
	var radius:float
	var born:float
	var delay:float
	var path=PackedVector2Array()
	var smear=PackedVector2Array()
	var hit:float
	var pivot:Vector2
	var along:float
	var turn:float

var drops:Array[Drop]=[]
var rng=RandomNumberGenerator.new()
var tick=-1000000
var now=0.

static func phase_at(t:float)->float:
	return t/1.76+.18

static func angle_at(t:float)->float:
	return .115+1.754*smoothstep(.03,.9,1.-abs(2.*fposmod(phase_at(t),1.)-1.))

func setup(car:Node3D,glass:ShaderMaterial):
	var map=SubViewport.new()
	map.size=SIZE
	map.disable_3d=true
	map.render_target_update_mode=SubViewport.UPDATE_ONCE
	car.add_child(map)
	map.add_child(self)
	glass.set_shader_parameter("moisture",map.get_texture())
	glass.set_shader_parameter("map_scale",SCALE/Vector2(SIZE))
	glass.set_shader_parameter("map_origin",ORIGIN/Vector2(SIZE))

func advance(t:float,road):
	var target=floori(t/STEP)
	if target==tick: return
	# Rebuild only the few seconds still visible after a cut or a seek.
	if target<tick or target-tick>HISTORY:
		drops.clear()
		tick=target-HISTORY
	while tick<target:
		tick+=1
		now=tick*STEP
		step_water(road.speed_at(now))
	queue_redraw()
	get_viewport().render_target_update_mode=SubViewport.UPDATE_ONCE

func spawn_drop():
	rng.seed=hash(tick+1709)
	var d=Drop.new()
	d.born=now
	d.pos=Vector2(rng.randf_range(-.79,.79),rng.randf_range(.086,.79))
	d.radius=.91+1.19*pow(rng.randf(),2.3)
	d.delay=rng.randf_range(.14,.74)
	d.path.append(ORIGIN+SCALE*d.pos)
	drops.append(d)

func step_water(speed:float):
	if tick%3==0: spawn_drop()
	var a=angle_at(now)
	var prev=angle_at(now-STEP)
	var hub=Vector2.from_angle(a)*.465
	var axis=Vector2.from_angle(a*.83+.08)
	var last_hub=Vector2.from_angle(prev)*.465
	var last_axis=Vector2.from_angle(prev*.83+.08)
	var flow:float=pow(speed/20.,2.)
	for i in range(drops.size()-1,-1,-1):
		var d=drops[i]
		var age=now-d.born
		if age>=4.8 or (not d.smear.is_empty() and now-d.hit>=1.65):
			drops.remove_at(i)
			continue
		if not d.smear.is_empty():
			# Carry the original contact point until the blade changes direction.
			if d.turn*(a-prev)<=0. or now-d.hit>.14*d.radius: d.turn=0.
			if d.turn!=0.:
				d.smear.append(ORIGIN+SCALE*(d.pivot+hub+axis*d.along))
			continue

		var before=d.pos
		# Most beads pin to the cold glass. Only larger ones overcome adhesion.
		var slip=smoothstep(1.75,2.1,d.radius)*smoothstep(d.delay,d.delay+.24,age)
		if slip>0.:
			var gust=(.68+.32*sin(9.*age+31.*d.pos.x))*(1.-smoothstep(1.3,3.8,age))
			var lift=flow*(.069+.031*d.pos.y)-.039
			var drift=Vector2(flow*d.pos.x*.084+.013*sin(9.*age+d.born),lift)
			d.pos+=drift*slip*gust*STEP
			var point=ORIGIN+SCALE*d.pos
			if point.distance_squared_to(d.path[-1])>1.: d.path.append(point)

		# Signed distance to the finite, tilted blade before and after the step.
		for pivot in PIVOTS:
			var q=d.pos-pivot-hub
			var along=q.dot(axis)
			if absf(along)>.216: continue
			var side=axis.cross(q)
			if absf(side)>.005 and side*last_axis.cross(before-pivot-last_hub)>0.: continue
			d.pivot=pivot
			d.along=along
			d.hit=now
			d.turn=signf(a-prev)
			d.smear.append(ORIGIN+SCALE*d.pos)
			d.smear.append(ORIGIN+SCALE*(pivot+hub+axis*along))
			break

func _draw():
	draw_rect(Rect2(Vector2.ZERO,SIZE),Color.BLACK)
	for d in drops:
		var age=now-d.born
		var strength=smoothstep(0.,.1,age)*(1.-smoothstep(3.,4.8,age))
		if d.path.size()>1:
			var film=strength
			if not d.smear.is_empty(): film*=1.-smoothstep(0.,1.35,now-d.hit)
			draw_polyline(d.path,Color(0,film*.62,0),1.25,true)
		if d.smear.is_empty():
			draw_circle(ORIGIN+SCALE*d.pos,d.radius,Color(strength,0,0),true,-1.,true)
		else:
			var residue=(1.-smoothstep(.07,1.65,now-d.hit))*strength*d.radius*.47
			var colors=PackedColorArray()
			for point in d.smear:
				var spread=point.distance_to(d.smear[0])/(116.*d.radius)
				colors.append(Color(0,0,residue*exp(-spread)))
			draw_polyline_colors(d.smear,colors,d.radius*2.35,true)
