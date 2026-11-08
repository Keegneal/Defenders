extends SceneTree
## Real host/client defense snapshots, late join, loss, host restart, and clear.
var role := "host"
var port := 17879
var report := ""
var elapsed := 0.0
var phase := 0
var phase_time := 0.0
var session: Node
var arena: Node
var checks: Dictionary = {}

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="): role = arg.trim_prefix("--role=")
		if arg.begins_with("--port="): port = int(arg.trim_prefix("--port="))
		if arg.begins_with("--report="): report = arg.trim_prefix("--report=")
	call_deferred("_setup")

func _setup() -> void:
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
	session = root.get_node("Session")
	arena = main.get_node("Arena")
	arena.command_buffer.input_source = func(): return {"motion":Vector2.ZERO, "yaw":0.0}
	if role == "host":
		session.host_local(port)
		session.start_match()
	else:
		session.join_local("127.0.0.1", port)

func _process(delta: float) -> bool:
	if not session: return false
	elapsed += delta
	phase_time += delta
	if elapsed > 25.0:
		_finish(false, "Timed out in phase %d" % phase)
		return false
	if not session.started: return false
	for actor in arena.actors.values():
		if actor.health > 0: actor.position = Vector3(-9, 0.1, 8)
	if role == "host":
		if phase == 0 and elapsed > 0.3:
			for sentinel in arena.enemies.values():
				sentinel.start_delay = 0.0
				sentinel.move_speed = 8.0
				sentinel.active = true
				sentinel.update_collision()
			arena.enemies["SentinelWest"].damage(30)
			arena.objective.damage(60)
			phase = 1
		elif phase == 1 and session.players.size() == 2:
			checks.late_join_allowed = true
			phase = 2
			phase_time = 0.0
		elif phase == 2 and phase_time > 1.4:
			arena.objective.damage(arena.objective.max_health)
			phase = 3
			phase_time = 0.0
		elif phase == 3 and phase_time > 1.0:
			checks.loss_authoritative = arena.round_state == "lost" and arena.objective.health == 0
			arena.restart_round()
			checks.restart_authoritative = arena.round_serial == 2 and arena.objective.health == 300
			phase = 4
			phase_time = 0.0
		elif phase == 4 and phase_time > 1.0:
			for sentinel in arena.enemies.values():
				sentinel.active = true
				sentinel.damage(sentinel.MAX_HEALTH)
			phase = 5
		elif phase == 5 and session.players.size() == 1:
			checks.clear_authoritative = arena.round_state == "cleared"
			_finish(true)
	else:
		if phase == 0 and arena._received_tick > 0:
			if arena.objective.health < 300 and arena.objective.health > 0 and arena.enemies["SentinelWest"].health == 150:
				checks.core_health_replicated = true
				checks.individual_enemy_health_replicated = true
				checks.lane_progress_replicated = arena.enemies.size() == 3 and arena.enemies.values().all(func(s): return s.active and s.waypoint > 0)
				phase = 1
		elif phase == 1 and arena.round_state == "lost":
			checks.loss_replicated = arena.objective.health == 0
			var epoch: int = arena.round_serial
			arena.restart_round()
			checks.client_cannot_restart = arena.round_serial == epoch and arena.round_state == "lost"
			phase = 2
		elif phase == 2 and arena.round_serial == 2 and arena.round_state == "defending":
			checks.restart_replicated = arena.objective.health == 300 and arena.enemies.values().all(func(s): return s.health == s.MAX_HEALTH)
			phase = 3
		elif phase == 3 and arena.round_state == "cleared":
			checks.clear_replicated = arena.enemies.values().all(func(s): return s.health == 0) and arena.objective.health == 300
			_finish(true)
	return false

func _finish(ok: bool, error: String = "") -> void:
	var passed := ok
	for value in checks.values(): passed = passed and bool(value)
	var result := {"role":role,"passed":passed,"checks":checks,"error":error,"seconds":elapsed}
	FileAccess.open(report, FileAccess.WRITE).store_string(JSON.stringify(result, "  "))
	print("DEFENSE_NETWORK_TEST ", JSON.stringify(result))
	if session.active: session.leave("Defense network test complete")
	quit(0 if passed else 1)
