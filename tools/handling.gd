extends SceneTree

# Use physical key events and the production scene, including the 120 Hz tyre solver.
var game
var failed = false

func _initialize():
	run.call_deferred()

func key(code, pressed):
	var event = InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func check(ok, reason):
	if not ok:
		failed = true
		push_error(reason)

func wait_ticks(count):
	for tick in count:
		await physics_frame

func start(surface = 1):
	for code in [KEY_A, KEY_D, KEY_W, KEY_SHIFT, KEY_SPACE, KEY_CTRL, KEY_X]:
		key(code, false)
	game.reset()
	game.set_surface(surface)
	game.toggle_ignition()
	await wait_ticks(95)
	check(game.running, "Engine failed to start")

func kmh():
	return game.car.linear_velocity.slide(Vector3.UP).length() * 3.6

func crawl(surface):
	await start(surface)
	key(KEY_CTRL, true)
	await wait_ticks(60)
	check(kmh() < .2, "Ctrl alone applied power")
	key(KEY_W, true)
	await wait_ticks(600)
	print("crawl surface=", surface, " km/h=", snappedf(kmh(), .1))
	check(kmh() > 9.3 and kmh() < 10.6, "Ctrl + W speed outside walking shot range")
	key(KEY_CTRL, false)
	if surface == 1:
		key(KEY_X, true)
		await wait_ticks(180)
		check(kmh() > 14., "Ctrl release did not restore normal W with X held")
		key(KEY_X, false)
		key(KEY_CTRL, true)
		await wait_ticks(360)
		check(kmh() > 9.3 and kmh() < 10.6, "Crawl failed to slow a moving car")

func donut(direction):
	await start()
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	key(KEY_A if direction > 0 else KEY_D, true)
	var rotation = 0.
	var slide = 0.
	var spin = 0.
	for tick in 840:
		await physics_frame
		rotation += game.car.angular_velocity.y * direction / Engine.physics_ticks_per_second
		var forward = -game.car.linear_velocity.dot(game.car.basis.z)
		var rear = (game.rear_spin[0] + game.rear_spin[1]) * .5 * game.TYRE
		spin = maxf(spin, rear - forward)
		if kmh() > 8.:
			slide = maxf(slide, game.lateral_degrees * direction)
	print("donut direction=", direction, " rotation=", roundi(rad_to_deg(rotation)),
		" slip=", roundi(slide), " wheelspin=", snappedf(spin, .1))
	check(game.running and rotation > TAU and slide > 35. and spin > 3., "No powered donut")

func change_input(counter):
	await start()
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	key(KEY_A, true)
	await wait_ticks(216)
	check(game.car.angular_velocity.y > .7, "Car did not start rotating left")
	key(KEY_A, false)
	if counter: key(KEY_D, true)
	await wait_ticks(144)
	if counter:
		check(game.steer < -.25 and game.car.angular_velocity.y < -.35, "Countersteer had no effect")
	else:
		check(is_zero_approx(game.steer), "Uncommanded steering while sliding")
		check(game.car.angular_velocity.y > .7, "Releasing steering cancelled rotation")
		check(game.throttle > .98, "Uncommanded throttle cut during slide")
		key(KEY_W, false)
		await wait_ticks(36)
		check(is_zero_approx(game.throttle), "Throttle remained open after releasing W")
		await wait_ticks(300)
		check(absf(game.car.angular_velocity.y) < .3, "Car kept spinning after lifting off")

func handbrake_turn():
	await start()
	key(KEY_W, true)
	key(KEY_A, true)
	await wait_ticks(480)
	var before = game.lateral_speed[2]
	check(kmh() > 12. and game.slip < 1.5, "Ordinary turn lost traction too early")
	key(KEY_SPACE, true)
	await wait_ticks(48)
	check(kmh() > 6. and absf(game.rear_spin[0]) + absf(game.rear_spin[1]) < .1,
		"Handbrake failed to lock the moving rear axle")
	print("rear lateral speed before and during handbrake: ", snappedf(before, .01),
		" / ", snappedf(game.lateral_speed[2], .01), " m/s")
	check(game.lateral_speed[2] > before + .5, "Handbrake failed to rotate the rear")
	key(KEY_SPACE, false)
	key(KEY_A, false)
	await wait_ticks(42)
	check(is_zero_approx(game.steer) and absf(game.throttle - .36) < .01,
		"Handbrake release changed the requested steering or power")
	check(game.rear_spin[0] + game.rear_spin[1] > 1., "Rear axle remained locked")

func run():
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	for surface in [0, 1, 2, 3, 4]:
		await crawl(surface)
	await start()
	key(KEY_X, true)
	await wait_ticks(100)
	check(kmh() < .2, "X moved the car")
	key(KEY_X, false)
	key(KEY_SPACE, true)
	key(KEY_W, true)
	await wait_ticks(75)
	check(kmh() < .4 and game.rpm > 3000, "Stationary rev failed")
	key(KEY_SPACE, false)
	await wait_ticks(80)
	check(kmh() > 2. and game.running, "Handbrake release failed")
	for direction in [1, -1]:
		await donut(direction)
	await handbrake_turn()
	await change_input(false)
	await change_input(true)
	if not failed:
		print("PASS: crawl, free rev, powered donuts, steering release, throttle lift and countersteer")
	quit(1 if failed else 0)
