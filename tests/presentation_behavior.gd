extends SceneTree
## Regressions for pose carryover and high-FPS camera/character shaking.
class Recorder extends Node:
	var callback: Callable
	func _process(delta: float) -> void: callback.call(delta)

var checks: Dictionary = {}
var arena: Node
var own: Node
var drive := Vector2.ZERO
var recording := false
var sample_time := 0.0
var samples := 0
var last_screen_x := 0.0
var maximum_step := 0.0
var reverse_steps := 0
var direction := 1.0
var measured_steps := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene = load("res://scenes/actors/player.tscn")
	var tested = scene.instantiate()
	var reference = scene.instantiate()
	root.add_child(tested)
	root.add_child(reference)
	for player in [tested, reference]:
		player.set_process(false)
		player.set_physics_process(false)
		player.animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var tested_skeleton: Skeleton3D = tested.find_children("*", "Skeleton3D", true, false)[0]
	var reference_skeleton: Skeleton3D = reference.find_children("*", "Skeleton3D", true, false)[0]
	for destination in ["Idle_Weapon", "Run_Weapon", "Walk", "RecieveHit", "Death"]:
		for step in range(2):
			tested._attack_animation(step)
			tested.animation.advance(0.05)
			tested.animation.seek(0.7, true)
			tested.animation.play(destination, 0.15)
			reference.animation.stop()
			reference.animation.play(destination, 0.0)
			for frame in range(16):
				tested.animation.advance(1.0 / 60.0)
				reference.animation.advance(1.0 / 60.0)
			var same_pose := true
			for bone in range(tested_skeleton.get_bone_count()):
				var actual := tested_skeleton.get_bone_pose(bone)
				var expected := reference_skeleton.get_bone_pose(bone)
				same_pose = same_pose and actual.is_equal_approx(expected)
			checks["attack_%d_to_%s_restores_pose" % [step, destination]] = same_pose
	tested.queue_free()
	reference.queue_free()
	await process_frame
	var main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	# Small fixture keeps this focused regression independent of wave pacing.
	main.get_node("Arena").build_duration = 0.0
	main.get_node("Arena").wave_size = 3
	main.get_node("Arena").enemy_health = 180
	main.get_node("Arena/Courtyard/DefenseCore").max_health = 300
	root.add_child(main)
	current_scene = main
	var session = root.get_node("Session")
	arena = main.get_node("Arena")
	session.host_local(7777, true)
	session.start_match()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	own = arena.actors[1]
	own.position = Vector3(0, 0.1, 6)
	for sentinel in arena.enemies.values():
		sentinel.start_delay = 1000.0
	arena.command_buffer.input_source = func(): return arena.command_buffer.movement_command(drive)
	var recorder := Recorder.new()
	recorder.process_priority = 100 # Sample the final transforms used for rendering.
	recorder.callback = _record
	root.add_child(recorder)
	arena.melee.attack_local()
	await create_timer(1.0).timeout
	var skeleton: Skeleton3D = own.find_children("*", "Skeleton3D", true, false)[0]
	var root_bone := skeleton.find_bone("Root")
	checks.gameplay_attack_restores_root = skeleton.get_bone_pose(root_bone).is_equal_approx(skeleton.get_bone_rest(root_bone))
	for angle in [0.0, 0.65]:
		arena.player_camera.yaw = angle
		for side in [1.0, -1.0, 1.0]:
			direction = side
			drive = Vector2(side, 0)
			sample_time = 0.0
			recording = true
			await create_timer(0.8).timeout
			recording = false
	drive = Vector2.ZERO
	checks.no_frame_to_frame_strafe_shake = maximum_step < 0.35 and reverse_steps == 0 and measured_steps > 30
	checks.strafe_keeps_locomotion_clip = str(own.animation.current_animation) == "Run_Weapon"
	checks.nameplate_and_ring_follow_same_render_pose = own.title.get_parent() == own.visual and own.get_node("VisualRoot/TeamRing").get_parent() == own.visual
	own.position = Vector3(-8, 0.1, 8)
	await process_frame
	await process_frame
	checks.teleport_snaps_presentation = own.visual.global_position.distance_to(own.global_position) < 0.01
	var passed := true
	for value in checks.values(): passed = passed and bool(value)
	print("PRESENTATION_TEST ", JSON.stringify({"passed":passed,"checks":checks,"maximum_frame_step_pixels":maximum_step,"reverse_steps":reverse_steps,"measured_steps":measured_steps,"render_samples":samples}))
	session.leave("Presentation regression complete")
	quit(0 if passed else 1)

func _record(delta: float) -> void:
	if not recording: return
	sample_time += delta
	samples += 1
	var screen: Vector2 = arena.player_camera.camera.unproject_position(own.visual.global_position + Vector3.UP)
	if sample_time > 0.35:
		var step := screen.x - last_screen_x
		maximum_step = maxf(maximum_step, absf(step))
		if step * direction < -0.1: reverse_steps += 1
		measured_steps += 1
	last_screen_x = screen.x
