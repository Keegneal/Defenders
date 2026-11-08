extends SceneTree
var checks: Dictionary = {}
var arena: Node
var own: Node
var session: Node
var command := {"motion": Vector2.ZERO, "yaw": PI, "jump": false}

func _initialize() -> void: call_deferred("_run")
func _wait(seconds: float) -> void: await create_timer(seconds).timeout
func _settle() -> void:
	command.jump = false
	command.motion = Vector2.ZERO
	own.position = Vector3(-6, 0.1, 6)
	own.velocity = Vector3.ZERO
	own.reset_jump()
	own.set_health(100)
	await _wait(0.18)

func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	# Keep the floor-level jump scenarios independent of the active test map.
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
	arena = main.get_node("Arena")
	session = root.get_node("Session")
	session.host_local(7777, true)
	session.start_match()
	own = arena.actors[1]
	for sentinel in arena.enemies.values(): sentinel.start_delay = 1000.0
	arena.command_buffer.input_source = func(): return command.duplicate()
	checks.space_bound_to_jump = InputMap.action_get_events("jump").any(func(event): return event is InputEventKey and event.physical_keycode == KEY_SPACE)
	await _settle()
	var floor_y: float = own.position.y
	command.jump = true
	await _wait(0.08)
	checks.jump_launches = own.velocity.y > 4.0 and own.position.y > floor_y + 0.3 and not own.grounded
	await _wait(0.26)
	checks.jump_height_is_bounded = own.position.y > floor_y + 1.1 and own.position.y < floor_y + 1.6
	checks.air_uses_downloaded_jump = str(own.animation.assigned_animation) == "Jump_Up"
	await _wait(0.65)
	checks.lands_on_floor = own.grounded and absf(own.position.y - floor_y) < 0.03
	checks.landing_restores_idle = str(own.animation.current_animation) == "Idle_Weapon"
	await _wait(0.2)
	checks.holding_space_does_not_repeat = own.grounded and own.velocity.y <= 0.0
	command.jump = false
	await _wait(0.05)
	command.jump = true
	await _wait(0.12)
	command.jump = false
	await _wait(0.05)
	var before: float = own.velocity.y
	command.jump = true
	await _wait(0.05)
	checks.air_press_cannot_double_jump = own.velocity.y < before and own.velocity.y < own.jump_speed - 1.0
	await _wait(0.7)
	await _settle()
	var start: Vector3 = own.position
	command.motion = Vector2(1, 0)
	command.jump = true
	await _wait(0.25)
	checks.air_movement_preserved = own.position.x > start.x + 1.0 and own.position.y > start.y + 0.9
	command.motion = Vector2.ZERO
	command.jump = false
	await _wait(0.6)
	await _settle()
	# Press shortly before landing: the buffered press launches on the next floor tick.
	own.position.y = 0.35
	own.grounded = false
	own._coyote_left = 0.0
	own.velocity.y = -5.0
	command.jump = true
	await _wait(0.12)
	checks.prelanding_press_is_buffered = own.velocity.y > 4.0 and own.position.y > 0.3
	command.jump = false
	await _wait(0.8)
	await _settle()
	# Simulate stepping off an edge after a grounded tick.
	own.position.y = 0.12
	own.grounded = false
	own._coyote_left = own.COYOTE_TIME
	command.jump = true
	await _wait(0.05)
	checks.short_ledge_grace = own.velocity.y > 5.0
	command.jump = false
	await _wait(0.8)
	await _settle()
	var ceiling := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 0.25, 4)
	shape.shape = box
	ceiling.add_child(shape)
	ceiling.position = own.position + Vector3(0, 2.5, 0)
	arena.add_child(ceiling)
	await _wait(0.05)
	command.jump = true
	await _wait(0.25)
	checks.ceiling_blocks_jump = own.position.y < floor_y + 0.6 and own.velocity.y <= 0.0
	command.jump = false
	ceiling.queue_free()
	await _wait(0.7)
	await _settle()
	own.set_health(0)
	command.jump = true
	await _wait(0.15)
	checks.dead_cannot_jump = own.velocity.y <= 0.0 and own.position.y < 0.05
	command.jump = false
	await _settle()
	arena._finish_round("lost")
	command.jump = true
	await _wait(0.15)
	checks.round_over_cannot_jump = own.velocity.y <= 0.0 and own.grounded
	arena.restart_round()
	checks.restart_clears_jump_state = not own.jump_held() and own._jump_buffer_left == 0.0 and own.velocity.y == 0.0
	var passed := true
	for result in checks.values(): passed = passed and bool(result)
	print("JUMP_TEST ", JSON.stringify({"passed": passed, "checks": checks}))
	session.leave("Jump test complete")
	quit(0 if passed else 1)
