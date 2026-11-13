extends SceneTree
var main: Node
var arena: Node
var session: Node
var checks: Dictionary = {}
var enemy: Node

func _initialize() -> void:
	call_deferred("_run")

func _check(key: String, result: bool) -> void:
	checks[key] = result
	print("COMBAT_CHECK ", key, " ", result)

func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func _fresh() -> void:
	if session.active:
		session.leave("Reset combat scenario")
	await process_frame
	session.host_local(7777, true)
	session.start_match()
	for sentinel in arena.enemies.values():
		sentinel.start_delay = 1000.0
		sentinel.active = false
		sentinel.update_collision()
	enemy = arena.enemies["SentinelWest"]
	enemy.route_points.clear()
	enemy.waypoint = 0
	enemy.active = true
	enemy.start_delay = 0.0
	enemy.update_collision()
	arena.player_camera.yaw = 0.0
	arena.command_buffer.input_source = func(): return arena.command_buffer.movement_command(Vector2.ZERO)
	var own = arena.actors[1]
	own.position = Vector3.ZERO
	own.facing = 0.0
	enemy.position = Vector3(0, 0, -2.15)
	enemy.cooldown = 100.0
	await physics_frame

func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	# Combat scenarios below use floor-level coordinates and the original editable walls.
	var arena_node := main.get_node("Arena")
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
	session = root.get_node("Session")
	arena = main.get_node("Arena")
	await _fresh()
	var own = arena.actors[1]
	# Real movement command path: S moves back while facing camera aim, at any orbit angle.
	arena.command_buffer.input_source = func(): return arena.command_buffer.movement_command(Vector2(0, 1))
	await _wait(0.12)
	_check("s_backpedals_without_180", absf(wrapf(own.facing - PI, -PI, PI)) < 0.01 and own.position.z > 0.15)
	arena.player_camera.yaw = 0.65
	var before: Vector3 = own.position
	await _wait(0.12)
	var backward := Basis(Vector3.UP, 0.65) * Vector3.BACK
	_check("backpedal_tracks_camera_aim", (own.position - before).dot(backward) > 0.1 and absf(wrapf(own.facing - (PI + 0.65), -PI, PI)) < 0.01)

	await _fresh()
	own = arena.actors[1]
	arena.melee.attack_local()
	_check("attack_starts_on_click", own.attack_serial == 1 and own._action_time > 0.0)
	_check("attack_uses_camera_not_last_movement", absf(wrapf(own.attack_yaw - PI, -PI, PI)) < 0.01)
	await _wait(0.12)
	_check("no_damage_before_blade_active", enemy.health == 180)
	await _wait(0.17)
	_check("damage_matches_visible_strike", enemy.health == 150)
	await _wait(0.09)
	_check("one_hit_per_swing", enemy.health == 150)
	_check("sword_hit_pushes_enemy_back", enemy.position.z < -2.25) # Shoved back from -2.15, still recovering.
	arena.melee.attack_local() # Pressed during the final 0.2 s; must queue a single follow-up.
	await _wait(0.20)
	_check("early_click_buffered", own.attack_serial == 2 and own.attack_step == 1)
	await _wait(0.27)
	_check("combo_second_swing_hits_once", enemy.health == 120 - arena.relic_for(1).BLEED_DPS / 2) # Two sword hits and one half-second bleed tick.
	await _wait(1.0)
	arena.melee.attack_local()
	_check("combo_resets_after_pause", own.attack_step == 0)

	await _fresh()
	own = arena.actors[1]
	enemy.position = Vector3(0, 0, 2.0) # Behind the camera aim: no 180-degree target snap.
	arena.melee.attack_local()
	await _wait(0.40)
	_check("enemy_behind_is_not_auto_targeted", enemy.health == 180 and absf(wrapf(own.attack_yaw - PI, -PI, PI)) < 0.01)

	await _fresh()
	var wall = load("res://scripts/graybox_block.gd").new()
	wall.name = "TestObstruction"
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	wall.add_child(mesh)
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	wall.add_child(collision)
	wall.size = Vector3(3, 3, 0.3)
	wall.position = Vector3(0, 1.3, -0.9)
	arena.add_child(wall)
	await _wait(0.06)
	arena.melee.attack_local()
	await _wait(0.40)
	_check("walls_block_melee_damage", enemy.health == 180)
	wall.queue_free()

	await _fresh()
	enemy.move_speed = 0.0
	enemy.position = Vector3(-0.6, 0, -1.9)
	var second = arena.enemies["SentinelCenter"]
	second.active = true
	second.start_delay = 0.0
	second.move_speed = 0.0
	second.route_points.clear()
	second.position = Vector3(0.7, 0, -2.2)
	second.cooldown = 100.0
	second.update_collision()
	await physics_frame
	arena.melee.attack_local()
	await _wait(0.4)
	_check("nearest_of_multiple_enemies_hit_once", enemy.health == 150 and second.health == 180)
	enemy.health = 0
	enemy.update_collision()
	second.position = Vector3(0, 0, -2.1)
	await _wait(0.2)
	arena.melee.attack_local()
	await _wait(0.4)
	_check("dead_enemy_does_not_capture_next_attack", second.health == 150)
	second.active = false
	second.start_delay = 1000.0
	second.update_collision()
	await _wait(0.2)
	arena.melee.attack_local()
	await _wait(0.4)
	_check("undeployed_enemy_is_not_targetable", second.health == 150)
	arena.actors[1].position = Vector3(0, 0.1, 5.3)
	await _wait(0.2)
	arena.melee.attack_local()
	await _wait(0.4)
	_check("player_sword_cannot_damage_core", arena.objective.health == arena.objective.max_health)

	# The editable scene is persisted, owns its geometry, and sizes visual + collision together.
	var level = arena.get_node("Courtyard")
	var editable_wall = level.get_node("Walls/NorthWall")
	var original_size: Vector3 = editable_wall.size
	editable_wall.size = Vector3(7, 3, 1)
	_check("editor_size_updates_collision", editable_wall.get_node("Mesh").mesh.size == Vector3(7, 3, 1) and editable_wall.get_node("Collision").shape.size == Vector3(7, 3, 1))
	editable_wall.size = original_size
	var spawn = level.get_node("Spawns/Player1")
	var original_position: Vector3 = spawn.position
	spawn.position = Vector3(5, 0.2, 9)
	_check("player_spawn_uses_editable_marker", arena._spawn_position(0).is_equal_approx(Vector3(5, 0.2, 9)))
	spawn.position = original_position
	_check("courtyard_is_saved_scene", not level.scene_file_path.is_empty() and editable_wall.owner == level)
	var passed := true
	for value in checks.values(): passed = passed and bool(value)
	print("COMBAT_TEST ", JSON.stringify({"passed": passed, "checks": checks}))
	session.leave("Combat test complete")
	quit(0 if passed else 1)
