extends SceneTree
var checks: Dictionary = {}

func _initialize() -> void: call_deferred("_run")
func _wait(seconds: float) -> void: await create_timer(seconds).timeout

func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	# Short flat routes keep this round-state fixture independent of the active map.
	var arena_node: Node = main.get_node("Arena")
	arena_node.get_node("Courtyard").free()
	var courtyard = load("res://scenes/courtyard.tscn").instantiate()
	courtyard.name = "Courtyard"
	arena_node.add_child(courtyard)
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	# Small fixture keeps this focused regression independent of wave pacing.
	main.get_node("Arena").build_duration = 0.0
	main.get_node("Arena").wave_size = 3
	main.get_node("Arena").enemy_health = 180
	main.get_node("Arena/Courtyard/DefenseCore").max_health = 300
	root.add_child(main)
	current_scene = main
	var arena = main.get_node("Arena")
	var session = root.get_node("Session")
	session.host_local(7777, true)
	session.start_match()
	arena.actors[1].position = Vector3(-9, 0.1, 8)
	arena.enemies["SentinelWest"].start_delay = 3.0
	arena.enemies["SentinelCenter"].start_delay = 4.5
	arena.enemies["SentinelEast"].start_delay = 6.0
	arena.command_buffer.input_source = func(): return arena.command_buffer.movement_command(Vector2.ZERO)
	checks.objective_is_editable_level_block = arena.objective.owner == arena.get_node("Courtyard") and arena.objective.color.b > 0.9 and arena.objective.get_node("Collision").shape is BoxShape3D
	checks.three_authored_lanes = arena.get_node("Courtyard/Routes").get_child_count() == 3 and arena.enemies.size() == 3
	checks.initial_deployment_delay = arena.enemies.values().all(func(s): return not s.active)
	await _wait(3.3)
	checks.staggered_deployment = arena.enemies["SentinelWest"].active and not arena.enemies["SentinelCenter"].active and not arena.enemies["SentinelEast"].active
	checks.route_progresses = arena.enemies["SentinelWest"].position.distance_to(arena.enemies["SentinelWest"].spawn_position) > 0.2 and arena.enemies["SentinelWest"].waypoint > 0
	for sentinel in arena.enemies.values():
		sentinel.start_delay = 0.0
		sentinel.move_speed = 18.0
	await _wait(3.7)
	checks.all_lanes_reach_objective = arena.enemies.values().all(func(s): return s.waypoint >= s.route_points.size())
	checks.sentinels_damage_core = arena.objective.health > 0 and arena.objective.health < arena.objective.max_health
	checks.do_not_chase_distant_player = arena.actors[1].health == 100 and arena.enemies.values().all(func(s): return s.global_position.distance_to(arena.objective.global_position) < 3.5)
	arena.objective.apply_health(1)
	await _wait(1.5)
	checks.core_destruction_ends_round = arena.objective.health == 0 and arena.round_state == "lost"
	var saved: Dictionary = arena.world_snapshot()
	var serial: int = arena.actors[1].attack_serial
	arena.melee.attack_local()
	await _wait(0.2)
	checks.loss_freezes_enemies_and_attacks = arena.actors[1].attack_serial == serial and arena.world_snapshot().enemies == saved.enemies
	checks.host_gets_restart_button = main.get_node("Interface").restart_button.visible and not main.get_node("Interface").restart_button.disabled
	var epoch: int = arena.round_serial
	arena.restart_round()
	checks.restart_resets_round = arena.round_serial == epoch + 1 and arena.round_state == "defending" and arena.objective.health == 300 and arena.enemies.values().all(func(s): return s.health == s.MAX_HEALTH and not s.active)
	for sentinel in arena.enemies.values():
		sentinel.active = true
		sentinel.damage(sentinel.MAX_HEALTH)
	await _wait(0.1)
	checks.killing_all_sentinels_clears_round = arena.round_state == "cleared" and arena.objective.health == 300
	await _wait(5.1)
	checks.dead_sentinels_do_not_reform = arena.enemies.values().all(func(s): return s.health == 0 and s.collision_layer == 0)
	var passed := true
	for value in checks.values(): passed = passed and bool(value)
	print("DEFENSE_TEST ", JSON.stringify({"passed":passed,"checks":checks}))
	session.leave("Defense test complete")
	quit(0 if passed else 1)
