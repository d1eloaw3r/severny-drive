extends Node

enum Screen { HOME, OPTIONS, HELP, EXIT }
const GUIDE = [
	["W / S   ГАЗ И ТОРМОЗ","A / D   РУЛЬ"],
	["E   ЗАЖИГАНИЕ","ПРОБЕЛ   РУЧНИК"],
	["SHIFT + W   ПОЛНЫЙ ГАЗ","CTRL + W   10 КМ/Ч"],
	["L   ФАРЫ","B   БЛИЖНИЙ / ДАЛЬНИЙ"],
	["C   ПРИБЛИЖЕНИЕ","V   ВИД СБОКУ"],
	["G   ПЛАВНЫЙ РУЛЬ","F   ПОКРЫТИЕ"],
	["H   ИНТЕРФЕЙС","T   ПРИБОРЫ"],
	["P   ЭФФЕКТЫ","M   РЕЖИМ КАМЕРЫ"],
	["R   ЗАНОВО","ESC   МЕНЮ"]
]
var stage
var pager
var overlay
var game
var screen = Screen.HOME
var index = 0
var count = 5
var story
var story_fade = -1.
var active = true
var optics = true
var gentle = false
var was_visible = false
var ambient = []
var clock = 0.
var version=Label.new()
var shutter=ColorRect.new()
var starting=false
var started=false
var closing=false
var idle
var starter
var relay
var radio
const CRANK = .44
const FIRE = 1.0
const LIGHTS = 1.33
const CUT = 3.06

func _ready():
	process_mode=Node.PROCESS_MODE_ALWAYS
	var args=OS.get_cmdline_user_args()
	if args.has("drift") or args.has("test") or args.has("brakes"):
		get_tree().change_scene_to_file.call_deferred("res://main.tscn")
		return
	get_tree().auto_accept_quit=false
	# Build the lot once, before the pager becomes interactive. Its physics,
	# reflection viewport and game audio stay paused throughout the courtyard shot.
	get_tree().paused=true
	game=preload("res://main.tscn").instantiate()
	game.process_mode=Node.PROCESS_MODE_PAUSABLE
	game.menu_requested.connect(pause_drive)
	add_child(game)
	game.grade.visible=false
	overlay=CanvasLayer.new()
	stage=preload("res://menu/courtyard.gd").new()
	add_child(stage)
	stage.camera.make_current()
	add_child(overlay)
	overlay.layer=20
	pager=preload("res://menu/pager.gd").new()
	overlay.add_child(pager)
	pager.page.connect(next_page)
	pager.select.connect(activate)
	pager.back.connect(go_back)
	var transition=CanvasLayer.new()
	transition.layer=30
	add_child(transition)
	transition.add_child(shutter)
	shutter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shutter.color=Color.BLACK
	shutter.mouse_filter=Control.MOUSE_FILTER_IGNORE
	shutter.visible=false
	version.text="v"+str(ProjectSettings.get_setting("application/config/version"))
	version.add_theme_font_size_override("font_size",18)
	version.modulate=Color("dfded8ba")
	version.add_theme_constant_override("shadow_offset_y",2)
	version.add_theme_color_override("font_shadow_color",Color.BLACK)
	version.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	overlay.add_child(version)
	version.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	version.offset_left=-199
	version.offset_top=-59
	version.offset_right=-44
	version.offset_bottom=-26
	if DisplayServer.get_name()!="headless":
		# Let the renderer populate probes and compile the lit materials at boot.
		# Keep the event loop responsive and the parking lot behind the pager.
		stage.visible=false
		stage.post.hide()
		transition.layer=19
		shutter.show()
		pager.set_process_input(false)
		await game.prepare_courtyard_cut(pager.load_progress)
		if closing: return
		shutter.hide()
		transition.layer=30
		pager.set_process_input(true)
		loop("wind",-20.)
		loop("traffic",-24.)
		idle=loop("idle",-80.)
		starter=under_hood("start",-7.5)
		relay=under_hood("switch",-17.)
		cabin_radio()
	game.visible=false
	display_menu(true)
	stage.camera.make_current()
	update_pager()

# The optional local mix already includes closed windows and courtyard reflections.
# Spatialise it at the front seats and pause it together with the menu ambience.
func cabin_radio():
	const TRACK = "res://audio/cabin-radio.ogg"
	if not FileAccess.file_exists(TRACK): return
	var song = AudioStreamOggVorbis.load_from_file(TRACK)
	if not song: return
	song.loop = true
	radio = AudioStreamPlayer3D.new()
	radio.name = "CabinRadio"
	radio.stream = song
	radio.position = Vector3(0.,.92,-.32)
	radio.unit_size = 8.
	radio.volume_db = 1.5
	radio.max_db = 3.
	radio.panning_strength = 1.4
	stage.car.add_child(radio)
	radio.play()
	ambient.append(radio)

func loop(id,db):
	var voice=AudioStreamPlayer.new()
	voice.stream=AudioStreamWAV.load_from_file("res://audio/"+id+".wav")
	voice.stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
	voice.stream.loop_end=roundi(voice.stream.get_length()*voice.stream.mix_rate)
	voice.volume_db=db
	add_child(voice)
	voice.play()
	ambient.append(voice)
	return voice

func under_hood(id,db):
	var voice=AudioStreamPlayer3D.new()
	voice.stream=AudioStreamWAV.load_from_file("res://audio/"+id+".wav")
	voice.position=Vector3(0.,.54,-1.34)
	voice.volume_db=db
	voice.unit_size=6.
	stage.car.add_child(voice)
	ambient.append(voice)
	return voice

func _process(dt):
	if story: return
	if not active or not pager: return
	clock+=dt
	var offset=stage.gaze
	var area=get_viewport().get_visible_rect().size
	var scale_factor=minf(area.x/1920.,area.y/1080.)
	pager.scale=Vector2.ONE*scale_factor*.925
	pager.position=Vector2(385.*scale_factor,area.y-247.*scale_factor)-pager.pivot_offset
	pager.position+=scale_factor*Vector2(-offset.x*6.,-offset.y*5.+sin(clock*1.35)*1.6)
	pager.rotation=-.085+.006*offset.x+.002*sin(clock)
	pager.material.set_shader_parameter("glance",offset)
	if story_fade>=0.:
		story_fade+=dt
		drop_pager(story_fade,scale_factor)
		shutter.modulate.a=smoothstep(.22,1.,story_fade)
		for voice in ambient:
			voice.volume_db=voice.get_meta("base_db")-50.*shutter.modulate.a
		if story_fade>=1.: enter_story()
	elif starting: advance_start(dt,scale_factor)

func enter_story():
	story_fade=-1.
	display_menu(false)
	if game.mirror_cam:
		game.mirror_cam.get_viewport().render_target_update_mode=SubViewport.UPDATE_DISABLED
	for voice in ambient: voice.volume_db=voice.get_meta("base_db")
	story=preload("res://story/prologue.gd").new()
	story.optics=optics
	story.grain=stage.grain
	story.finished.connect(leave_story)
	add_child(story)
	shutter.hide()

func leave_story():
	story.stop_sound()
	story.queue_free()
	story=null
	starting=false
	display_menu(true)
	stage.camera.make_current()
	pager.set_process_input(true)
	version.modulate.a=.73
	open(Screen.HOME,0)
	shutter.modulate.a=1.
	shutter.show()
	var reveal=create_tween()
	reveal.tween_property(shutter,"modulate:a",0.,.55)
	reveal.tween_callback(shutter.hide)

func begin_start(narrative=false):
	if starting: return
	starting=true
	if narrative:
		story_fade=0.
		for voice in ambient: voice.set_meta("base_db",voice.volume_db)
	else: stage.start_time=0.
	pager.set_process_input(false)
	pager.material.set_shader_parameter("hover",-1)
	pager.material.set_shader_parameter("held",-1)
	pager.material.set_shader_parameter("change",0.)
	pager.material.set_shader_parameter("pulse",0.)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	shutter.modulate.a=0.
	shutter.visible=true

func drop_pager(t,scale_factor):
	# Lift the pager slightly before lowering it out of frame.
	var drop=smoothstep(.085,.61,t)
	pager.position+=Vector2(-94.*drop,610.*drop-19.*sin(PI*smoothstep(0.,.31,t)))*scale_factor
	pager.rotation-=.27*drop
	version.modulate.a=.73*(1.-smoothstep(.0,.32,t))

func advance_start(dt,scale_factor):
	var prev=stage.start_time
	var t=prev+dt
	stage.start_time=t
	drop_pager(t,scale_factor)
	if starter:
		if prev<CRANK and t>=CRANK: starter.play()
		if prev<LIGHTS and t>=LIGHTS: relay.play()
		var duck=smoothstep(.29,.57,t)*(1.-smoothstep(.99,1.32,t))
		var fade=smoothstep(1.48,2.93,t)
		if radio: radio.volume_db=1.5-10.*duck-44.*fade*fade
		idle.volume_linear=.0001+.20*smoothstep(FIRE,1.37,t)
		idle.pitch_scale=1.+.26*exp(-maxf(0.,t-1.11)*3.9)
	stage.set_lamps(smoothstep(LIGHTS,LIGHTS+.118,t))
	shutter.modulate.a=smoothstep(2.72,CUT,t)
	if t<CUT: return
	# Switch cameras under the shutter.
	starting=false
	drive()
	stage.reset_view(false)
	pager.set_process_input(true)
	version.modulate.a=.73
	if radio: radio.volume_db=1.5
	var reveal=create_tween()
	reveal.tween_property(shutter,"modulate:a",0.,.61).set_trans(Tween.TRANS_SINE)
	reveal.tween_callback(shutter.hide)

func update_pager():
	var items=[]
	match screen:
		Screen.HOME:
			items=["ПРОДОЛЖИТЬ","СЮЖЕТ"] if started else ["СЮЖЕТ","СВОБОДНАЯ ЕЗДА"]
			items.append_array(["НАСТРОЙКИ","УПРАВЛЕНИЕ","ВЫХОД"])
		Screen.OPTIONS:
			items=["ЗВУК "+("ВЫКЛ" if AudioServer.is_bus_mute(0) else "ВКЛ"),
				"ЭФФЕКТЫ "+("ВКЛ" if optics else "ВЫКЛ"),
				"РУЛЬ "+("ПЛАВНЫЙ" if gentle else "ОБЫЧНЫЙ"),"НАЗАД"]
		Screen.HELP:
			items=GUIDE
		Screen.EXIT:
			items=[["ВЫЙТИ ИЗ ИГРЫ","НЕТ"],["ВЫЙТИ ИЗ ИГРЫ","ДА"]]
	count=items.size()
	var item=items[index]
	if item is Array:
		pager.show_page(item[0],item[1],index,count)
	else: pager.show_page(item,"",index,count)

func open(where,selected=0):
	screen=where
	index=selected
	update_pager()

func next_page(step):
	index=posmod(index+step,count)
	update_pager()

func go_back():
	if screen!=Screen.HOME: open(Screen.HOME,screen+1)
	elif started: drive()
	else: open(Screen.EXIT)

func activate():
	match screen:
		Screen.HOME:
			if index>=2: open(index-1)
			elif started and index==0: drive()
			else: begin_start(index==0 or started)
		Screen.OPTIONS:
			match index:
				0: AudioServer.set_bus_mute(0,not AudioServer.is_bus_mute(0))
				1: optics=not optics
				2: gentle=not gentle
				3: go_back()
			update_pager()
		Screen.HELP:
			if index==count-1: go_back()
			else: next_page(1)
		Screen.EXIT:
			if index==0: go_back()
			else: shutdown()

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST and pager: shutdown()

func shutdown():
	if closing: return
	closing=true
	if story: story.stop_sound()
	starting=false
	overlay.process_mode=Node.PROCESS_MODE_DISABLED
	if pager.beep: pager.beep.stop()
	for voice in ambient: voice.stop()
	if game and game.soundscape:
		game.soundscape.shutdown()
	else:
		await get_tree().create_timer(.12).timeout
		get_tree().quit()

func display_menu(visible):
	active=visible
	stage.visible=visible
	stage.post.visible=visible
	stage.process_mode=Node.PROCESS_MODE_ALWAYS if visible else Node.PROCESS_MODE_DISABLED
	overlay.visible=visible
	overlay.process_mode=stage.process_mode
	if game and game.mirror_cam:
		# The reflection viewport can keep rendering even while physics is paused.
		var mirror=game.mirror_cam.get_viewport()
		mirror.render_target_update_mode=SubViewport.UPDATE_DISABLED if visible else SubViewport.UPDATE_ALWAYS
	for voice in ambient: voice.stream_paused=not visible
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

func drive():
	display_menu(false)
	if not started:
		started=true
		game.enter_from_courtyard()
	game.visible=true
	game.hud.visible=was_visible
	game.cam.make_current()
	game.optics=optics
	game.precision_steering=gentle
	game.apply_camera_look()
	if game.soundscape: game.soundscape.muted=AudioServer.is_bus_mute(0)
	get_tree().paused=false

func pause_drive():
	get_tree().paused=true
	optics=game.optics
	gentle=game.precision_steering
	was_visible=game.hud.visible
	game.hud.visible=false
	game.grade.visible=false
	game.visible=false
	if idle:
		idle.pitch_scale=1.
		idle.volume_db=-21. if game.running else -80.
	display_menu(true)
	stage.camera.make_current()
	stage.reset_view(game.light_mode!=0)
	open(Screen.HOME)
