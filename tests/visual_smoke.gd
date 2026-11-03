extends SceneTree
var main: Node
var session: Node
var elapsed := 0.0
var phase := 0
var output := "user://"

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
	call_deferred("_run")

func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	root.add_child(main)
	current_scene = main
	session = root.get_node("Session")

func _process(delta: float) -> bool:
	if not main:
		return false
	elapsed += delta
	if phase == 0 and elapsed > 1.0:
		phase = 1
		_capture("menu.png")
	if phase == 1 and elapsed > 1.5:
		phase = 2
		session.host_local(7777, true)
		session.start_match()
	if phase == 2 and elapsed > 3.5:
		phase = 3
		_capture("courtyard.png")
	if phase == 3 and elapsed > 4.0:
		session.leave("Visual test complete")
		quit()
	return false

func _capture(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var error := image.save_png(output.path_join(filename))
	print("VISUAL_CAPTURE ", filename, " ", error_string(error))
