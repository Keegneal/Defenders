extends SceneTree
## Production lane pressure, player hit grace and sword mechanics.
func _initialize() -> void:call_deferred("_run")
func _run() -> void:
	Engine.physics_ticks_per_second=360
	Engine.time_scale=6
	var main=load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	# Use production health for the unattended-lane balance check.
	main.get_node("Arena").enemy_health=120
	root.add_child(main)
	current_scene=main
	var arena=main.get_node("Arena")
	var session=root.get_node("Session")
	session.host_local(7777,true)
	session.start_match()
	arena.set_physics_process(false)
	arena.builder.set_process(false)
	var checks:={}
	checks.same_test_structure=arena.enemies.size()==50 and arena.build_duration==60
	checks.gentler_enemy_defaults=arena.enemy_health==120 and arena.enemy_speed==2 and arena.spawn_batch_size==4 and arena.spawn_batch_interval==5.6
	checks.core_buffer=arena.objective.health==900
	var actor=arena.actors[1]
	actor.position=Vector3(-27,0.05,17)
	for i in range(3):await physics_frame
	arena.builder._accept(1,"barricade",Vector3(-32,0,20),0,arena.round_serial,1)
	arena._now+=0.3
	arena.builder._accept(1,"ballista",Vector3(-32,0,14),0,arena.round_serial,2)
	checks.defense_pair_placed=arena.builder.placed.size()==2
	if arena.builder.placed.size()!=2:
		print("BALANCE_PLACEMENT_FAILED ",arena.builder.message)
		quit(1)
		return
	var lane:Array=arena.enemies.values().filter(func(e):return str(e.route_path).ends_with("MillLane"))
	var ballista:Node
	var barricade:Node
	for defense in arena.builder.placed.values():
		if defense.kind=="ballista":ballista=defense
		else:barricade=defense
	checks.defense_defaults=ballista.shot_damage==40 and ballista.shot_interval==1.6 and ballista.max_health==400 and barricade.max_health==600
	arena._begin_wave()
	var elapsed:=0.0
	var shot_count:=0
	for tick in range(7200):
		elapsed+=1.0/60.0
		arena._now+=1.0/60.0
		for enemy in lane:enemy.simulate({},1.0/60,arena.objective,elapsed)
		arena.builder.simulate(1.0/60)
		if is_instance_valid(ballista):shot_count=ballista.shot_serial
		await physics_frame
		if lane.all(func(e):return e.health==0) or arena.objective.health<=0:break
	checks.unattended_pair_needs_help=lane.size()==17 and (not is_instance_valid(barricade) or barricade.health<=0 or arena.objective.health<900)
	checks.enemies_pressure_core=arena.objective.health<900
	var lane_result := {"simulated_seconds":elapsed,"lane_kills":lane.filter(func(e):return e.health<=0).size(),"barricade_hp":barricade.health if is_instance_valid(barricade) else 0,"core_hp":arena.objective.health,"ballista_shots":shot_count}
	# Fifty attempted contacts in one server tick apply one hit to the player.
	actor.set_health(100)
	for enemy in arena.enemies.values():enemy.struck_player.emit(actor,4)
	checks.crowd_hit_grace=actor.health==96
	arena._now+=0.2
	arena.enemies.values()[0].struck_player.emit(actor,4)
	checks.grace_holds=actor.health==96
	arena._now+=0.25
	arena.enemies.values()[0].struck_player.emit(actor,4)
	checks.grace_expires=actor.health==92
	# Exercise the real sword hit resolver against a fresh bean on flat ground.
	actor.position=Vector3(8,2.05,-32)
	actor.attack_yaw=0
	var target=arena.enemies["SentinelCenter"]
	target.position=Vector3(8,2.05,-30.4)
	target.active=true
	target.health=60 # Separate two-hit sword mechanics fixture.
	target.update_collision()
	for i in range(3):await physics_frame
	for hit in range(2):
		actor.attack_serial+=1
		arena.melee._hits=[{"id":1,"start":arena._now-0.01,"end":arena._now+0.1,"serial":actor.attack_serial}]
		arena.melee.resolve_hits()
		checks["sword_hit_%d"%(hit+1)]=target.health==(30 if hit==0 else 0)
	arena._start_round()
	checks.restart_clears_grace=arena._hurt_until.is_empty() and actor.health==100
	checks.restart_keeps_build_phase=arena.round_state=="building" and arena.build_remaining==60 and arena.enemies.size()==50
	var passed:bool=checks.values().all(func(v):return bool(v))
	print("GENTLER_WAVE_TEST ",JSON.stringify({"passed":passed,"checks":checks,"lane_result":lane_result}))
	session.leave("Balance check complete")
	quit(0 if passed else 1)
