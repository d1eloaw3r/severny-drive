extends SceneTree

var menu
var failed = false

func _initialize():
	run.call_deferred()

func check(ok,reason):
	if not ok:
		push_error(reason)
		failed = true

func key(code):
	for down in [true,false]:
		var event=InputEventKey.new()
		event.keycode=code
		event.physical_keycode=code
		event.pressed=down
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func click(point,button=MOUSE_BUTTON_LEFT):
	var event=InputEventMouseButton.new()
	event.position=menu.pager.get_global_transform_with_canvas()*point
	event.button_index=button
	event.pressed=true
	root.push_input(event,true)
	event.pressed=false
	root.push_input(event,true)

func check_view():
	var stage=menu.stage
	var camera=stage.camera
	stage.drift_time=0.
	stage.gaze=Vector2.ZERO
	stage.target=Vector2.ZERO
	stage.update_view(Vector2.ZERO)
	var start=camera.position
	for i in 60: stage._process(1./60.)
	var travel=start.distance_to(camera.position)
	check(travel>.01 and travel<.12,"Idle camera movement out of bounds")
	var optics=stage.post.material
	stage.update_view(Vector2.ZERO)
	var direct=optics.get_shader_parameter("power")
	var lights=optics.get_shader_parameter("left")
	stage.update_view(Vector2(-1,1))
	var oblique=optics.get_shader_parameter("power")
	check(direct.x>oblique.x and direct.y>oblique.y,"Headlamp glare ignored the angle")
	check(lights.distance_to(optics.get_shader_parameter("left"))>.005,"Headlamp projection stayed fixed")
	stage.update_view(stage.gaze)

func run():
	menu=load("res://menu/menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	check(root.get_camera_3d()==menu.stage.camera and not menu.started and paused,"Wrong initial camera")
	check(menu.stage.lamps==0.,"Headlights lit before start")
	check_view()
	key(KEY_ENTER)
	await create_timer(1.3).timeout
	var scene=menu.story
	if not scene:
		push_error("Story did not start")
		quit(1)
		return
	check(root.get_camera_3d()==scene.camera and paused and not menu.active,"Story handoff failed")
	key(KEY_SPACE)
	var stopped=scene.time
	await create_timer(.2).timeout
	check(scene.paused and scene.time==stopped and menu.game.ticks==0,"Story pause failed")
	key(KEY_ESCAPE)
	scene.time=31.
	await process_frame
	await process_frame
	check(scene.time>31. and scene.speaker.text=="ОТЕЦ","Dialogue failed")
	key(KEY_ENTER)
	await create_timer(1.35).timeout
	check(not menu.story and menu.active and not menu.started and paused,"Skip failed")
	key(KEY_ENTER)
	await create_timer(1.35).timeout
	check(menu.story!=null and menu.story.time<1.,"Replay failed")
	menu.story.time=75.96
	await create_timer(.8).timeout
	check(not menu.story and root.get_camera_3d()==menu.stage.camera and menu.game.ticks==0,"Ending failed")
	click(Vector2(642,352))
	check(menu.index==1,"Right pager button missed")
	click(Vector2(456,352))
	check(menu.index==0,"Left pager button missed")
	click(Vector2.ZERO,MOUSE_BUTTON_WHEEL_DOWN)
	click(Vector2.ZERO,MOUSE_BUTTON_WHEEL_DOWN)
	click(Vector2(549,352))
	check(menu.screen==menu.Screen.OPTIONS,"Wheel or select failed")
	click(Vector2.ZERO,MOUSE_BUTTON_RIGHT)
	click(Vector2(143,194))
	check(menu.screen==menu.Screen.HOME and menu.index==1,"Mouse back or LCD arrow failed")
	key(KEY_LEFT)
	key(KEY_LEFT)
	check(menu.index==4,"Pager wrap failed")
	key(KEY_ENTER)
	key(KEY_ESCAPE)
	check(menu.screen==menu.Screen.HOME and menu.index==4,"Quit cancellation failed")
	key(KEY_LEFT)
	key(KEY_ENTER)
	key(KEY_RIGHT)
	check(menu.screen==menu.Screen.HELP and menu.index==1,"Guide navigation failed")
	key(KEY_ESCAPE)
	key(KEY_LEFT)
	key(KEY_ENTER)
	key(KEY_ENTER)
	check(AudioServer.is_bus_mute(0),"Mute failed")
	key(KEY_ENTER)
	key(KEY_RIGHT)
	key(KEY_ENTER)
	key(KEY_RIGHT)
	key(KEY_ENTER)
	key(KEY_ESCAPE)
	key(KEY_LEFT)
	key(KEY_ENTER)
	await create_timer(.76).timeout
	key(KEY_ENTER)
	key(KEY_ESCAPE)
	check(menu.starting and menu.screen==menu.Screen.HOME and menu.stage.lamps==0.,"Input interrupted starter")
	check(menu.pager.position.y>root.get_visible_rect().size.y,"Pager did not leave the screen")
	await create_timer(1.).timeout
	check(menu.stage.lamps==1. and not menu.started and menu.game.ticks==0,"Missing headlight cue")
	await create_timer(2.2).timeout
	var game=menu.game
	check(game!=null and not menu.active and not paused,"Launch failed")
	if not game:
		quit(1)
		return
	check(not game.optics and game.precision_steering,"Settings were lost at launch")
	check(game.ignition and game.running and game.light_mode==1 and not menu.shutter.visible,"Bad handoff")
	key(KEY_H)
	key(KEY_ESCAPE)
	var ticks=game.ticks
	for i in 9: await process_frame
	check(paused and menu.active and root.get_camera_3d()==menu.stage.camera,"Pause failed")
	check(game.ticks==ticks and not game.hud.visible,"Simulation ran under pager")
	key(KEY_RIGHT)
	key(KEY_ENTER)
	await create_timer(1.3).timeout
	key(KEY_ENTER)
	await create_timer(1.3).timeout
	check(menu.active and paused and menu.index==0 and game.ticks==ticks,"Story overwrote parked game")
	key(KEY_ENTER)
	for i in 8: await process_frame
	check(not paused and root.get_camera_3d()==game.cam and game.ticks>ticks,"Resume failed")
	check(game.running and game.light_mode==1 and game.hud.visible,"Vehicle or HUD state lost")
	key(KEY_E)
	key(KEY_ESCAPE)
	check(not menu.starting and menu.stage.lamps==0.,"Menu failed to reflect stopped engine")
	key(KEY_ESCAPE)
	check(not paused and not menu.active and not game.running and not game.light_mode,"Resume replayed ignition")
	if not failed: print("PASS: story, pause, subtitles, skip, replay, ending, pager, settings, ignition, resume, cameras and HUD")
	quit(1 if failed else 0)
