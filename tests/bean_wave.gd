extends SceneTree
## Production pacing/count, accelerated clock; actual physics and all 50 routes.
func _initialize() -> void:call_deferred("_run")
func _run() -> void:
	Engine.physics_ticks_per_second=360
	Engine.time_scale=6
	var main=load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	root.add_child(main)
	current_scene=main
	var arena=main.get_node("Arena")
	var session=root.get_node("Session")
	var checks:={}
	var lanes:={"MillLane":0,"VillageLane":0,"OrchardLane":0}
	for enemy in arena.enemies.values():
		var name:=str(enemy.get_node(enemy.route_path).name)
		lanes[name]+=1
	checks.production_defaults=arena.build_duration==60.0 and arena.wave_size==50
	checks.fifty_beans=arena.enemies.size()==50 and arena.enemies.values().all(func(e):return e.scene_file_path=="res://scenes/actors/bean_enemy.tscn")
	checks.lane_distribution=lanes.MillLane==17 and lanes.VillageLane==17 and lanes.OrchardLane==16
	session.host_local(7777,true)
	session.start_match()
	var actor=arena.actors[1]
	var start:Vector3=actor.position
	arena.command_buffer.input_source=func():return {"motion":Vector2(0,1) if arena.build_remaining>arena.build_duration-0.5 else Vector2.ZERO,"yaw":0.0}
	checks.starts_building=arena.round_state=="building" and arena.build_remaining==60
	for i in range(5):await physics_frame
	arena.builder._accept(1,"barricade",Vector3(-7.5,2,-29),0,arena.round_serial,1)
	checks.building_can_place=arena.builder.placed.size()==1
	arena.builder.select("ballista")
	var early_spawn:=false
	var elapsed_before_wave:=0.0
	for tick in range(3700):
		if arena.round_state!="building":break
		early_spawn=early_spawn or arena.enemies.values().any(func(e):return e.active)
		elapsed_before_wave=arena._now-arena._round_started_at
		await physics_frame
	checks.build_clock_elapsed=elapsed_before_wave>=59.95 and elapsed_before_wave<60.05
	checks.no_enemies_during_build=not early_spawn
	checks.movement_during_build=actor.position.distance_to(start)>1.5
	checks.automatic_wave=arena.round_state=="defending" and arena.build_remaining==0
	checks.build_preview_cancelled=not arena.builder.is_building()
	checks.placed_defense_retained=arena.builder.placed.size()==1
	var rejected:Dictionary=arena.builder.validate(1,"ballista",Vector3(8,2,-32),0)
	checks.combat_placement_locked=not str(rejected.reason).is_empty()
	# Let every scheduled bean enter before speeding travel, without ending on loss.
	arena.objective.max_health=100000
	arena.objective.reset()
	actor.position=Vector3(-20,2.05,-40)
	arena.command_buffer.input_source=func():return {"motion":Vector2.ZERO,"yaw":0.0}
	for tick in range(1500):
		await physics_frame
		if arena.enemy_wave.spawned_enemies()==50:break
	checks.all_fifty_deployed=arena.enemy_wave.spawned_enemies()==50
	for enemy in arena.enemies.values():enemy.move_speed=10
	var traversed := {}
	for tick in range(2400):
		await physics_frame
		for enemy in arena.enemies.values():
			if enemy.waypoint>=enemy.route_points.size():
				traversed[str(enemy.name)]=true
				# Clear attackers after contact so the next bodies can reach the core.
				# A separated crowd cannot fit all fifty into the same arrival point.
				if enemy.health>0 and enemy.cooldown>0 and enemy.flat_distance(arena.objective.global_position)<2.9 and traversed.size()<50:
					enemy.damage(enemy.max_health)
		if traversed.size()==50:break
	checks.all_routes_traversable=traversed.size()==50
	if not checks.all_routes_traversable:
		for defense in arena.builder.placed.values(): print("DEFENSE_REMAINING ", defense.health)
		for enemy in arena.enemies.values():
			if enemy.waypoint<enemy.route_points.size():print("BEAN_BLOCKED ",enemy.name," ",enemy.position," waypoint=",enemy.waypoint," slot=",enemy._melee.slot," target=",enemy._melee.kind)
	checks.core_takes_damage=arena.objective.health<arena.objective.max_health
	for enemy in arena.enemies.values():enemy.damage(enemy.MAX_HEALTH)
	for i in range(4):await physics_frame
	checks.clear_after_all_fifty=arena.round_state=="cleared" and arena.enemy_wave.living_enemies()==0
	arena.restart_round()
	checks.restart_restores_build=arena.round_state=="building" and arena.build_remaining==60 and arena.builder.placed.is_empty()
	checks.restart_resets_fifty=arena.enemies.size()==50 and arena.enemies.values().all(func(e):return e.health==e.max_health and not e.active)
	arena._begin_wave()
	arena.objective.damage(arena.objective.max_health)
	for i in range(3):await physics_frame
	checks.core_loss=arena.round_state=="lost"
	var passed:bool=checks.values().all(func(v):return bool(v))
	print("BEAN_WAVE_TEST ",JSON.stringify({"passed":passed,"checks":checks,"lanes":lanes}))
	session.leave("Wave check complete")
	quit(0 if passed else 1)
