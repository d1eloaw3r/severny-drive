extends SceneTree

const Soundscape = preload("res://soundscape.gd")

func _initialize():
	run.call_deferred()

func fail(reason):
	push_error(reason)
	quit(1)

func run():
	for clip in Soundscape.LOOPS + Soundscape.EVENTS:
		var wav = AudioStreamWAV.load_from_file("res://audio/" + clip + ".wav")
		if not wav or wav.get_length() <= 0.0:
			return fail("Invalid WAV: " + clip)
	var scene = load("res://main.tscn")
	if not scene:
		return fail("Cannot load main.tscn")
	var game = scene.instantiate()
	root.add_child(game)
	if game.fleet.size() != 5 or game.wheels.size() != 4:
		return fail("Vehicle scene incomplete")
	if game.running or game.light_mode != 0:
		return fail("Expected engine and lights off")
	game.toggle_ignition()
	for tick in 100:
		await physics_frame
	if not game.running or game.rpm < 500:
		return fail("Engine did not start")
	game.switch_lights(false)
	if game.light_mode != 1:
		return fail("Low beam failed")
	game.switch_lights(true)
	if game.light_mode != 2:
		return fail("High beam failed")
	game.toggle_ignition()
	if game.running or game.light_mode != 0:
		return fail("Ignition shutoff failed")
	print("PASS: vehicle models, audio, ignition and lights")
	quit(0)
