extends SceneTree

const Combat = preload("res://scripts/combat.gd")

class CorrectionProbe extends Node:
	var callback: Callable
	func _physics_process(_delta: float) -> void: callback.call()
var role := "host"
var port := 17879
var report := ""
var session: Node
var arena: Node
var elapsed := 0.0
var running := 0.0
var last_attack := 0.0
var attacks := 0
var maximum_correction := 0.0
var maximum_render_error := 0.0
var maximum_height := 0.0
var samples := 0
var last_clip := ""
var last_clip_time := 0.0
var last_request := 0
var animation_restarts := 0
var checks: Dictionary = {}
func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="): role = arg.trim_prefix("--role=")
		if arg.begins_with("--port="): port = int(arg.trim_prefix("--port="))
		if arg.begins_with("--report="): report = arg.trim_prefix("--report=")
	call_deferred("_run")
func _run() -> void:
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
	arena = main.get_node("Arena")
	session = root.get_node("Session")
	arena.command_buffer.input_source = func():
		var motion := Vector2.ZERO
		if role == "client" and running > 1.2 and running < 10.0:
			motion.x = 1.0 if posmod(int((running-1.2)/0.75),2) == 0 else -1.0
		return {"motion":motion,"yaw":PI,"jump":false}
	var probe := CorrectionProbe.new()
	probe.process_physics_priority = -2
	probe.callback = _probe_correction
	root.add_child(probe)
	if role == "host": session.host_local(port)
	else: session.join_local("127.0.0.1",port)
func _probe_correction() -> void:
	if role != "client" or not session.started or arena._latest_snapshot.is_empty(): return
	var own = arena.actors.get(session.multiplayer.get_unique_id())
	if not own: return
	var old: Vector3 = own.position
	var fraction := Engine.get_physics_interpolation_fraction()
	var before: Vector3 = own._previous_position.lerp(own._current_position,fraction) + own._prediction_offset
	arena._apply_snapshot(arena._latest_snapshot.states, arena._latest_snapshot.world)
	arena._latest_snapshot.clear()
	if running > 1.2:
		var after: Vector3 = own._previous_position.lerp(own._current_position,fraction) + own._prediction_offset
		maximum_correction = maxf(maximum_correction,old.distance_to(own.position))
		maximum_render_error = maxf(maximum_render_error,before.distance_to(after))
		samples += 1
func _process(delta: float) -> bool:
	if not session: return false
	elapsed += delta
	if elapsed > 30.0:
		_finish(false,"Timeout")
		return false
	if role == "host" and not session.started and session.players.size() == 2: session.start_match()
	if not session.started: return false
	running += delta
	for sentinel in arena.enemies.values(): sentinel.start_delay = 1000.0
	if role == "client":
		var own = arena.actors.get(session.multiplayer.get_unique_id())
		if own:
			if running>1.2: maximum_height = maxf(maximum_height, _floor_clearance(own))
			if running > 1.2 and running < 9.5 and running-last_attack > Combat.DURATION + 0.04:
				arena.melee.attack_local()
				last_attack = running
				attacks += 1
			var clip: String = own.animation.current_animation
			var clip_time: float = own.animation.current_animation_position
			if clip == last_clip and clip.begins_with("One_Hand_") and arena.melee._local_attack_request == last_request and clip_time < last_clip_time - 0.08:
				animation_restarts += 1
			last_clip = clip
			last_clip_time = clip_time
			last_request = arena.melee._local_attack_request
			if running > 10.5:
				checks.repeated_swings = attacks >= 18 and own.attack_serial >= 18
				checks.bounded_prediction_corrections = maximum_correction < 0.12 and samples > 60
				checks.no_render_hop_on_correction = maximum_render_error < 0.0001
				checks.no_animation_restarts = animation_restarts == 0
				checks.swings_do_not_trigger_jump = maximum_height < 0.11 and not own.jump_held()
				_finish(true)
	elif running > 10.0:
		for id in arena.actors:
			if id != 1:
				checks.client_attacks_authoritative = arena.actors[id].attack_serial >= 18
				checks.host_sees_no_vertical_hops = _floor_clearance(arena.actors[id]) < 0.11
		if running > 12.0: _finish(true)
	return false
func _finish(ok: bool, error: String = "") -> void:
	var passed := ok
	for value in checks.values(): passed = passed and bool(value)
	var result := {"role":role,"passed":passed,"checks":checks,"error":error,"maximum_correction":maximum_correction,"maximum_render_error":maximum_render_error,"samples":samples,"animation_restarts":animation_restarts}
	FileAccess.open(report,FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
	print("SWING_NETWORK_TEST ",JSON.stringify(result))
	if session.active: session.leave("Swing network test complete")
	quit(0 if passed else 1)

func _floor_clearance(actor: Node3D) -> float:
	# The current courtyard is elevated; measure hops above terrain, not world 0.
	var terrain=arena.get_node("Courtyard/Terrain")
	return actor.position.y-terrain.data.get_height(actor.position)
