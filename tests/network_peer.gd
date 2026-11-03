extends SceneTree
## Runs real ENet peers through the same Session/Arena used by Steam.
var role := "host"
var report := ""
var port := 17877
var main: Node
var session: Node
var arena: Node
var checks: Dictionary = {}
var elapsed := 0.0
var running_time := 0.0
var attacks := 0
var last_attack := -10.0
var initial_position := Vector3.ZERO
var captured_initial := false
var saw_two := false
var saw_death := false
var saw_movement := false
var saw_attack := false
var saw_health := false
var disconnected := false
var client_left := false
var phase := 0
var phase_time := 0.0
var saw_trap_trigger := false
var saw_trap_damage := false
var checked_trap_authority := false

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="): role = arg.trim_prefix("--role=")
		if arg.begins_with("--report="): report = arg.trim_prefix("--report=")
		if arg.begins_with("--port="): port = int(arg.trim_prefix("--port="))
	call_deferred("_setup")

func _setup() -> void:
	main = load("res://scenes/main.tscn").instantiate()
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
	# Keep the movement/combat smoke check focused on one attacker on this map.
	for sentinel in arena.enemies.values(): sentinel.start_delay = 1000.0
	arena.enemies["SentinelWest"].start_delay = 0.0
	# Bring the single test attacker through the longer village route promptly.
	if int(arena.get_node("Courtyard").get_meta("active_approaches", 1)) > 1:
		arena.enemies["SentinelWest"].move_speed = 12.0
		# Exercise the newly opened side in the real host/client smoke check.
		if arena.get_node("Courtyard").has_node("Routes/UpperLane"):
			arena.enemies["SentinelWest"].route_path = NodePath("../../Courtyard/Routes/UpperLane")
	# Place the shared trap on the test attacker's upper-lane entry into the ward.
	for trap in arena.traps.values():
		trap.position = Vector3(-6,0,-4)
		trap.damage = 30
	session.player_name = "Test " + role
	arena.input_source = _test_input
	if role == "host":
		session.host_local(port)
	else:
		session.join_local("127.0.0.1", port)

func _test_input() -> Dictionary:
	if not session or not session.started:
		return {"motion": Vector2.ZERO, "yaw": 0.0}
	var own = arena.actors.get(session.multiplayer.get_unique_id())
	if not own:
		return {"motion": Vector2.ZERO, "yaw": 0.0}
	if role == "client":
		var target: Vector3 = arena.enemies["SentinelWest"].position
		# Meet the village attacker in the clear western part of the relic ward.
		if int(arena.get_node("Courtyard").get_meta("active_approaches", 1)) > 1 and target.distance_to(arena.objective.position)>10.0:
			target = arena._spawn_position(own.spawn_slot)
		elif int(arena.get_node("Courtyard").get_meta("active_approaches", 1)) <= 1 and own.position.z > -1.0 and target.z < -5.0:
			target = Vector3(-3.5,0,-3)
		var direction: Vector3 = target - own.position
		direction.y = 0
		var motion := Vector2(direction.x, direction.z).normalized() if direction.length() > 1.6 else Vector2.ZERO
		return {"motion": motion, "yaw": atan2(direction.x, direction.z)}
	return {"motion": Vector2.ZERO, "yaw": 0.0}

func _process(delta: float) -> bool:
	if not session:
		return false
	if session.started:
		for trap in arena.traps.values():
			saw_trap_trigger = saw_trap_trigger or trap.trigger_serial>0
			saw_trap_damage = saw_trap_damage or trap.hit_count>0
			if role=="client" and not checked_trap_authority and trap.phase==trap.Phase.WINDUP:
				var previous: Dictionary = trap.snapshot()
				trap.simulate(arena.enemies,10.0)
				checks.client_cannot_author_trap_damage = trap.snapshot()==previous
				checked_trap_authority = true
	elapsed += delta
	phase_time += delta
	if elapsed > 35.0:
		_finish(false, "Timed out in phase %d" % phase)
		return false
	if session.players.size() >= 2:
		saw_two = true
	if role == "host" and phase == 0 and saw_two:
		session.start_match()
		phase = 1
		phase_time = 0
	if session.started:
		running_time += delta
		var own = arena.actors.get(session.multiplayer.get_unique_id())
		if own and not captured_initial:
			initial_position = own.position
			captured_initial = true
		if own and own.position.distance_to(initial_position) > 1.0:
			saw_movement = true
		for actor in arena.actors.values():
			if actor.attack_serial > 0:
				saw_attack = true
			if actor.health < 100:
				saw_health = true
		if arena.enemies["SentinelWest"].health < 180:
			checks.damage_replicated = true
		if arena.enemies["SentinelWest"].health == 0 or arena.enemies["SentinelWest"].deaths > 0:
			saw_death = true
		if role == "client" and own and own.health > 0 and arena.enemies["SentinelWest"].health > 0:
			if own.position.distance_to(arena.enemies["SentinelWest"].position) < 2.5 and running_time - last_attack > 0.95:
				# Burst requests must still resolve to one cooldown-limited attack.
				for i in range(5): arena.attack_local()
				checks.local_swing_predicted_before_host_ack = own._predicted_request > 0 and own._action_time > 0.0
				attacks += 1
				last_attack = running_time
		if role == "client" and saw_death and phase == 0:
			phase = 1
			phase_time = 0
		if role == "client" and phase == 1 and phase_time > 0.5:
			checks.roster_replicated = saw_two
			checks.client_prediction_movement = saw_movement
			checks.attack_replicated = saw_attack
			checks.enemy_death_replicated = saw_death
			checks.player_damage_replicated = saw_health
			checks.cooldown_enforced = own.attack_serial <= attacks
			session.leave("Test client leaving")
			phase = 2
			phase_time = 0
		elif role == "host" and phase == 1 and saw_two and session.players.size() == 1:
			client_left = true
			checks.roster_replicated = saw_two
			checks.client_attack_seen = saw_attack
			checks.enemy_death_authoritative = saw_death
			checks.client_disconnect_cleanup = arena.actors.size() == 1
			session.leave("Test restarting session")
			session.host_local(port)
			session.start_match()
			phase = 2
			phase_time = 0
	if role == "client" and phase == 2 and phase_time > 0.5:
		checks.leave_cleanup = not session.active and arena.actors.is_empty()
		_finish(true)
	if role == "host" and phase == 2 and phase_time > 0.5:
		checks.rehost_after_leave = session.active and session.started and session.players.size() == 1 and arena.actors.size() == 1
		checks.enemy_reset_after_leave = arena.enemies["SentinelWest"].health == 180 and arena.enemies["SentinelWest"].deaths == 0
		_finish(true)
	return false

func _finish(ok: bool, error: String = "") -> void:
	if not arena.traps.is_empty():
		checks.trap_trigger_replicated = saw_trap_trigger
		checks.trap_damage_replicated = saw_trap_damage
		if role=="client": checks.trap_authority_probe_ran = checked_trap_authority
		if role=="host": checks.trap_reset_on_rehost = arena.traps.values().all(func(t): return t.trigger_serial==0 and t.hit_count==0)
	var passed := ok
	for value in checks.values():
		passed = passed and bool(value)
	var result := {"role": role, "passed": passed, "error": error, "checks": checks, "seconds": elapsed}
	if not report.is_empty():
		var file := FileAccess.open(report, FileAccess.WRITE)
		file.store_string(JSON.stringify(result, "  "))
	print("NETWORK_TEST ", JSON.stringify(result))
	if session.active:
		session.leave("Test complete")
	quit(0 if passed else 1)
