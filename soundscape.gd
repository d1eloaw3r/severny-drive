extends Node

# The listener follows the car. A world-space listener on the high chase
# camera would put even the engine tens of metres away.
const LOOPS=["idle","pull","mid","high","exhaust","road","water","snow","skid","brake",
	"traffic","wind","fan","hum"]
const EVENTS=["start","stop","shift","switch","lever","bumper","impact","dent","crumple",
	"bump","cart","pass"]
var voices={}
var random=RandomNumberGenerator.new()
var old_gear=0
var old_lights=0
var old_hand=false
var cranking=false
var running=false
var braking=false
var bump_delay=0.
var impact_delay=0.
var last_impact=0.
var cart_delay=0.
var pass_delay=0.
var pass_direction=1.
var revs=880.
var load_mix=0.
var elapsed=0.
var muted=false
var closing=false

func _ready():
	random.randomize()
	get_tree().auto_accept_quit=false
	pass_delay=random.randf_range(5.,14.)
	AudioServer.add_bus_effect(0,AudioEffectHardLimiter.new())
	for id in LOOPS+EVENTS:
		# The portable build runs straight from the folder without editor imports.
		var stream=AudioStreamWAV.load_from_file("res://audio/"+id+".wav")
		var player=AudioStreamPlayer2D.new() if id in ["pass","fan","cart"] else AudioStreamPlayer.new()
		if player is AudioStreamPlayer2D:
			player.max_distance=8000.
			player.position=get_viewport().get_visible_rect().size*.5
		player.stream=stream
		player.volume_db=-80.
		add_child(player)
		voices[id]=player
		if id in LOOPS:
			stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
			stream.loop_end=roundi(stream.get_length()*stream.mix_rate)
			player.play()
	for cart in get_tree().get_nodes_in_group("carts"):
		cart.contact_monitor=true
		cart.max_contacts_reported=3
		cart.body_entered.connect(cart_hit.bind(cart))

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST: shutdown()

func shutdown():
	if closing: return
	closing=true
	for player in voices.values(): player.stop()
	# Let the audio thread finish the last buffer before destroying the tree.
	await get_tree().create_timer(.12).timeout
	get_tree().quit()

func toggle_mute():
	muted=not muted
	AudioServer.set_bus_mute(0,muted)
	return muted

func reset_car(game):
	for id in EVENTS:
		if id!="pass": voices[id].stop()
	running=game.running
	cranking=false
	old_hand=false
	braking=false
	old_lights=0
	old_gear=0
	bump_delay=.5
	impact_delay=0.
	last_impact=0.
	revs=880.
	load_mix=0.

func hit(id,gain,pitch=1.):
	if closing: return
	var p=voices[id]
	p.volume_linear=gain
	p.pitch_scale=pitch
	p.play()

func impact(delta_v):
	# A glancing scrape loses less velocity than a head-on hit at the same speed.
	# Suppress rebound chatter, but keep a stronger second contact audible.
	if delta_v<.42 or (impact_delay>0. and delta_v<last_impact*1.65): return
	impact_delay=.23
	last_impact=delta_v
	bump_delay=.15
	var pitch=random.randf_range(.94,1.06)
	var flex=.15+.19*smoothstep(.42,3.8,delta_v)-.13*smoothstep(3.8,8.,delta_v)
	hit("bumper",flex,pitch)
	if delta_v>1.15:
		hit("impact",.47*smoothstep(1.15,6.8,delta_v),pitch*random.randf_range(.96,1.04))
	if delta_v>2.6:
		var metal="crumple" if delta_v>=7. else "dent"
		hit(metal,.46*smoothstep(2.6,9.,delta_v),random.randf_range(.88,1.07))

func cart_hit(other,cart):
	if cart_delay>0. or other!=get_parent().car: return
	cart_delay=.26
	var camera=get_parent().cam
	voices.cart.position=camera.unproject_position(cart.position)
	hit("cart",.17+.28*smoothstep(0.,9.,other.linear_velocity.length()),random.randf_range(.88,1.18))

func mechanics(game,dt,hand,stopping):
	braking=stopping
	impact_delay-=dt
	bump_delay-=dt
	cart_delay-=dt
	if game.starter>0. and not cranking:
		voices.stop.stop()
		hit("start",.44,1.07)
	if (running or cranking) and not game.running and game.starter<=0.:
		voices.start.stop()
		if running: hit("stop",.24,.97)
		else: hit("switch",.12)
	running=game.running
	cranking=game.starter>0.
	if game.light_mode!=old_lights and game.running:
		hit("switch",.105,1.1 if game.light_mode==2 else .91)
	if game.gear!=old_gear and game.gear!=0 and running:
		hit("shift",.19,random.randf_range(.82,1.04))
	if hand!=old_hand:
		hit("lever" if hand else "shift",.17,1. if hand else 1.15)
	old_hand=hand
	old_gear=game.gear
	old_lights=game.light_mode
	var force=game.loads.max()
	if bump_delay<=0. and force>8500. and game.car.linear_velocity.length()>1.:
		hit("bump",.09+.25*smoothstep(8500.,18000.,force),random.randf_range(.8,1.14))
		bump_delay=.115

func layer(id,dt,gain,pitch=1.,rate=14.):
	var p=voices[id]
	p.volume_linear=lerpf(p.volume_linear,gain,1.-exp(-dt*rate))
	p.pitch_scale=pitch

func motor(game,dt):
	var live=float(running)
	var rpm=clampf(game.rpm,600.,6800.) if running else 880.
	revs=lerpf(revs,rpm,1.-exp(-dt*28.))
	load_mix=lerpf(load_mix,game.throttle*live,1.-exp(-dt*16.))
	# Equal-power fades. The three loaded recordings line up on the same
	# engine order at 1635, 3075 and 4800 rpm. Keep induction on overrun.
	var a=smoothstep(940.,1730.,revs)
	var b=smoothstep(1910.,2830.,revs)
	var c=smoothstep(3240.,4680.,revs)
	var power=live*(.21+.29*load_mix+.09*smoothstep(1500.,5100.,revs))
	layer("idle",dt,live*sqrt(1.-a)*(.275+.06*load_mix),clampf(revs/880.,.72,1.93),19.)
	layer("pull",dt,sqrt(a*(1.-b))*power,clampf(revs/1635.,.53,1.8),26.)
	layer("mid",dt,sqrt(b*(1.-c))*power*.92,clampf(revs/3075.,.58,1.65),26.)
	layer("high",dt,sqrt(c)*power,clampf(revs/4800.,.61,1.48),26.)
	layer("exhaust",dt,live*(.045+.18*load_mix+.044*b),revs/3000.,19.)

func tyres(game,dt,speed):
	var surface=Color(0,0,0,0)
	for i in 4:
		if game.loads[i]>0.: surface+=game.contact[i]*.25
	var wet=maxf(0.,surface.a-surface.r-surface.g-surface.b)
	var skid=smoothstep(1.05,6.8,game.slip)*smoothstep(.7,4.2,speed)
	var roll=clampf(speed/17.,0.,1.)**.68
	var rate=.68+.61*smoothstep(0.,22.,speed)
	layer("road",dt,roll*(.245*wet+.13*surface.g+.065*surface.r+.095*surface.b),rate)
	layer("water",dt,(roll+.43*skid)*(.083*wet+.196*surface.g+.022*surface.b),rate)
	layer("snow",dt,(.37*roll+.24*skid)*(.92*surface.r+.44*surface.g+.11*surface.b),rate*.91)
	layer("skid",dt,skid*(wet*.315+surface.g*.145+surface.r*.078+surface.b*.14),
		.67+.27*smoothstep(1.,12.,game.slip)+.055*roll,10.)
	layer("brake",dt,.06*float(braking)*smoothstep(.08,.75,speed)*(1.-smoothstep(3.,7.,speed)),.81+.12*roll)

func mix_frame(game,dt,speed,flood):
	if closing: return
	motor(game,dt)
	tyres(game,dt,speed)
	elapsed+=dt
	var pos=game.car.position
	var vent=Vector3(clampf(pos.x,-37.,37.),2.,-39.)
	var screen=get_viewport().get_visible_rect().size
	voices.fan.position=game.cam.unproject_position(vent).clamp(Vector2.ZERO,screen)
	layer("fan",dt,.093*exp(-pos.distance_to(vent)*.136))
	layer("hum",dt,.021*flood*flood)
	var gust=1.+.17*sin(elapsed*.67)+.12*sin(elapsed*.33)
	layer("wind",dt,.069*gust+.092*smoothstep(6.,26.,speed),1.+.08*smoothstep(0.,23.,speed),2.)
	layer("traffic",dt,.054+.045*smoothstep(16.,43.,abs(pos.x)),1.,2.)
	pass_delay-=dt
	if pass_delay<=0.:
		pass_delay=random.randf_range(21.,52.)
		pass_direction=1. if random.randf()>.5 else -1.
		hit("pass",random.randf_range(.063,.118),random.randf_range(.84,1.01))
	if voices.pass.playing:
		var pan=smoothstep(.35,4.5,voices.pass.get_playback_position())-.5
		voices.pass.position=screen*Vector2(.5+pass_direction*pan*.85,.5)
