extends SceneTree
## One focused real-scene ability check: timing, authority gates, hits and reset.
func _initialize() -> void: call_deferred("run")
func run() -> void:
	Engine.physics_ticks_per_second=240
	Engine.time_scale=4
	var main=load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	root.add_child(main)
	current_scene=main
	var arena=main.get_node("Arena")
	var session=root.get_node("Session")
	preload("res://tests/legacy_kits.gd").equip(session)
	preload("res://tests/legacy_kits.gd").mount_sword_cast(arena)
	session.host_local(7777,true)
	session.start_match()
	arena.set_physics_process(false)
	var actor=arena.actors[1]
	var ability=arena.abilities
	var checks:Dictionary={}
	checks.block_build_phase=not ability.accept(1,0,arena.round_serial)
	arena._begin_wave()
	actor.position=Vector3(-32,0.05,17)
	actor.respawn_position=actor.position
	for i in range(20):
		actor.simulate(Vector2.ZERO,0,1.0/60)
		await physics_frame
	var targets:Array=arena.enemies.values().slice(0,4)
	var locations:=[Vector3(-32,0.05,21),Vector3(-31,0.05,23),Vector3(-32,0.05,11),Vector3(-23,0.05,18)]
	for i in range(4):
		targets[i].position=locations[i]
		targets[i].active=true
		targets[i].update_collision()
	for i in range(3): await physics_frame
	checks.clip_available=actor.animation.has_animation("Sword_Cast") and actor.animation.get_animation("Sword_Cast").get_track_count()==96
	checks.cast_accepted=ability.accept(1,0,arena.round_serial)
	checks.reject_duplicate=not ability.accept(1,0,arena.round_serial)
	checks.reject_stale_epoch=not ability.accept(1,0,arena.round_serial-1)
	checks.reject_bad_yaw=not ability.accept(1,NAN,arena.round_serial)
	var start:Vector3=actor.position
	actor.simulate(Vector2(1,0),PI/2,1.0/60,true)
	checks.cast_locks_movement=absf(actor.position.x-start.x)<0.01 and actor.facing==0 and actor.velocity.y<=0
	var before:int=actor.attack_serial
	arena.melee._start_attack(1,0,1)
	checks.blocks_sword=actor.attack_serial==before
	arena._now+=0.5
	ability.simulate(1.0/60)
	checks.no_early_damage=targets[0].health==120 and ability.waves.is_empty()
	arena._now+=0.8
	for i in range(45):
		ability.simulate(1.0/60)
		await physics_frame
	checks.front_crowd_hit_once=targets[0].health==90 and targets[1].health==90
	checks.outside_cone_safe=targets[2].health==120 and targets[3].health==120
	checks.crowd_control=targets[0]._stagger>0 and targets[0]._push.length()>0
	# Exercise real movement after a wave hit, with normal enemy walk speed and separation.
	var pushed = targets[0]
	var hit_position: Vector3 = pushed.position
	for i in range(36):
		for enemy in targets.slice(0, 2):
			enemy.simulate({}, 1.0 / 60.0, arena.objective, 1.0)
		await physics_frame
	var push_distance: float = pushed.position.z - hit_position.z
	checks.pushes_enemy_back_at_least_two_metres = push_distance >= 2.0
	for i in range(2):
		targets[i].position = locations[i]
		targets[i].reset_interpolation()
	checks.cooldown=not ability.accept(1,0,arena.round_serial) and ability.snapshot().players[1].cooldown>10
	# World geometry must stop the wave.
	ability.reset()
	actor.cast_remaining=0
	var wall:=StaticBody3D.new()
	var collision:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(5,4,0.4)
	collision.shape=box
	wall.add_child(collision)
	root.add_child(wall)
	wall.position=Vector3(-32,2,19)
	for i in range(3): await physics_frame
	checks.recast_after_reset=ability.accept(1,0,arena.round_serial)
	arena._now+=1.3
	for i in range(40):
		ability.simulate(1.0/60)
		await physics_frame
	checks.walls_block_wave=targets[0].health==90
	wall.queue_free()
	ability.reset()
	actor.cast_remaining=0
	ability.accept(1,0,arena.round_serial)
	actor.set_health(0)
	arena._now+=1.4
	ability.simulate(1.0/60)
	checks.death_cancels_cast=ability.waves.is_empty() and ability.casts.is_empty()
	arena._start_round()
	checks.restart_clears=ability.ready_at.is_empty() and ability.waves.is_empty() and actor.cast_remaining==0
	var passed:bool=checks.values().all(func(v):return bool(v))
	print("SHOCKWAVE_TEST ",JSON.stringify({"passed":passed,"checks":checks,"push_distance":push_distance}))
	session.leave("Ability check complete")
	quit(0 if passed else 1)
