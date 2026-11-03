extends SceneTree
var checks: Dictionary = {}
func _initialize() -> void: call_deferred("_run")
func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	root.add_child(main)
	current_scene = main
	var session = root.get_node("Session")
	var arena = main.get_node("Arena")
	session.host_local(7777,true)
	session.start_match()
	arena.set_physics_process(false)
	var trap = arena.traps.values()[0]
	var enemies: Array = arena.enemies.values()
	for enemy in enemies:
		enemy.active = true
		enemy._update_collision()
	enemies[0].global_position = trap.to_global(Vector3(-1,0,0))
	enemies[1].global_position = trap.to_global(Vector3(1,0,0))
	enemies[2].global_position = trap.to_global(Vector3(20,0,0))
	var player = arena.actors[1]
	player.global_position = trap.global_position
	trap.simulate(arena.enemies,0)
	checks.warning_before_damage = enemies[0].health==180 and trap.phase==trap.Phase.WINDUP
	trap.simulate(arena.enemies,0.21)
	checks.one_hit_per_enemy_in_burst = enemies[0].health==135 and enemies[1].health==135 and trap.hit_count==2
	checks.outside_enemy_and_player_safe = enemies[2].health==180 and player.health==100
	trap.simulate(arena.enemies,0.1)
	checks.recharge_prevents_per_frame_damage = enemies[0].health==135 and trap.trigger_serial==1
	var clone = load("res://scenes/defenses/spike_trap.tscn").instantiate()
	root.add_child(clone)
	clone.apply_snapshot(trap.snapshot())
	checks.snapshot_carries_phase_recharge_and_hits = clone.phase==trap.phase and clone.time_left==trap.time_left and clone.trigger_serial==1 and clone.hit_count==2 and enemies[0].health==135
	clone.queue_free()
	trap.simulate(arena.enemies,3.0)
	trap.simulate(arena.enemies,0)
	trap.simulate(arena.enemies,0.21)
	checks.rearms_after_recharge = trap.trigger_serial==2 and enemies[0].health==90
	trap.reset_for_round()
	trap.rotation.y = PI*0.5
	for enemy in enemies: enemy.global_position=trap.to_global(Vector3(20,0,0))
	enemies[0].global_position = trap.to_global(Vector3(trap.footprint.x*0.5-0.1,0,0))
	trap.simulate(arena.enemies,0)
	checks.rotated_trap_uses_its_local_footprint = trap.phase==trap.Phase.WINDUP
	trap.reset_for_round()
	trap.enabled = false
	trap.simulate(arena.enemies,10)
	checks.disabled_trap_does_not_fire = trap.trigger_serial==0
	trap.enabled = true
	arena._start_round()
	checks.round_restart_resets_trap = trap.phase==trap.Phase.READY and trap.trigger_serial==0 and trap.hit_count==0 and trap.time_left==0
	checks.plate_has_no_movement_blocking_collider = trap.find_children("*","CollisionObject3D",true,false).is_empty()
	var passed := true
	for value in checks.values(): passed = passed and bool(value)
	print("TRAP_BEHAVIOR_TEST ",JSON.stringify({"passed":passed,"checks":checks}))
	session.leave("Trap check complete")
	quit(0 if passed else 1)
