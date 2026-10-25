extends SceneTree
## Delayed pre-attack snapshots must replay the swing from its input tick.
var checks: Dictionary = {}
func _initialize() -> void: call_deferred("_run")
func _state(player: Node) -> Dictionary:
	return {"p":player.position,"v":player.velocity,"y":player.facing,"hp":100,"ack":-1,"jump":player.jump_state(),"attack":0,"attack_step":0,"attack_yaw":0.0,"attack_left":0.0,"attack_request":0}
func _run() -> void:
	var player = load("res://scenes/actors/player.tscn").instantiate()
	root.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	player.position = Vector3(0.1, 3, 0)
	player._previous_position = Vector3(0, 3, 0)
	player._current_position = player.position
	var before: Vector3 = player._previous_position.lerp(player._current_position, 0.37) + player._prediction_offset
	var state := _state(player)
	state.p += Vector3(0.3, 0, 0)
	player.correct_prediction(state, [])
	var after: Vector3 = player._previous_position.lerp(player._current_position, 0.37) + player._prediction_offset
	checks.correction_preserves_interpolated_render_position = before.distance_to(after) < 0.0001
	state = _state(player)
	player.predict_attack(1, 0, 0.0)
	player.attack_remaining = 0.2 # Arbitrary current prediction; replay must reconstruct it.
	var pending: Array = []
	for tick in range(12):
		var command := {"seq":tick,"motion":Vector2.ZERO,"yaw":0.0,"jump":false}
		if tick == 3: command.attack = {"request":1,"step":0,"yaw":0.0,"predicted_yaw":0.0}
		pending.append(command)
	player.correct_prediction(state, pending)
	var expected: float = player.Combat.DURATION - 9.0 / 60.0
	checks.pre_attack_snapshot_replays_exact_swing_phase = absf(player.attack_remaining - expected) < 0.0001
	var position_once: Vector3 = player.position
	var phase_once: float = player.attack_remaining
	var clip_time: float = player.animation.current_animation_position
	player.correct_prediction(state, pending)
	checks.repeated_snapshot_does_not_double_advance_swing = player.position.is_equal_approx(position_once) and is_equal_approx(player.attack_remaining, phase_once)
	checks.replay_does_not_restart_animation = is_equal_approx(player.animation.current_animation_position, clip_time)
	checks.replay_does_not_create_vertical_jump = player.velocity.y <= 0.0 and not player._jump_held
	var codec = load("res://scripts/arena.gd").new()
	var four_players := {}
	var enemies := {}
	for id in range(1,5):
		four_players[id] = state.duplicate(true)
		four_players[id].p = Vector3(id*3.1,1.3,id*-2.7)
		four_players[id].v = Vector3(id*0.6,-2.0,id*0.2)
	for id in ["SentinelWest","SentinelCenter","SentinelEast"]:
		enemies[id] = {"p":Vector3(1.3,0.1,-4.0),"y":0.3,"hp":150,"deaths":0,"active":true,"waypoint":17}
	var world := {"round":4,"status":"defending","elapsed":14.3,"core_hp":255,"enemies":enemies}
	var payload: PackedByteArray = codec._snapshot_payload(four_players,world)
	var decoded = bytes_to_var(payload.decompress_dynamic(65536,FileAccess.COMPRESSION_DEFLATE))
	checks.four_player_snapshot_below_mtu = payload.size() < 1000
	checks.snapshot_codec_preserves_full_state = decoded.states == four_players and decoded.world == world
	codec.free()
	var passed := true
	for value in checks.values(): passed = passed and bool(value)
	print("PREDICTION_COMBAT_TEST ",JSON.stringify({"passed":passed,"checks":checks,"snapshot_bytes":payload.size(),"render_error":before.distance_to(after),"attack_phase_error":absf(player.attack_remaining-expected)}))
	quit(0 if passed else 1)
