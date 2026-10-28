extends SceneTree
## Starter tuning: one basic defense pair can handle one lane; crowds cannot burst.
func _initialize() -> void:call_deferred("_run")
func _run() -> void:
	Engine.physics_ticks_per_second=360
	Engine.time_scale=6
	var main=load("res://scenes/main.tscn").instantiate()
	# Fixed low-health mechanics fixture; bean_batches.gd checks production HP.
	main.get_node("Arena").enemy_health=60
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
	checks.gentler_enemy_defaults=arena.enemy_health==60 and arena.enemy_speed==2 and arena.spawn_batch_size==4 and arena.spawn_batch_interval==5.6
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
	checks.defense_defaults=ballista.shot_damage==60 and ballista.shot_interval==1.2 and ballista.max_health==400 and barricade.max_health==900
	arena._begin_wave()
	var elapsed:=0.0
	for tick in range(2700):
		elapsed+=1.0/60.0
		arena._now+=1.0/60.0
		for enemy in lane:enemy.simulate({},1.0/60,arena.objective,elapsed)
		arena.builder.simulate(1.0/60)
		await physics_frame
		if lane.all(func(e):return e.health==0):break
	checks.single_pair_holds_seventeen=lane.size()==17 and lane.all(func(e):return e.health==0) and arena.builder.placed.size()==2
	checks.no_lane_leak=arena.objective.health==900
	var shot_count:int=ballista.shot_serial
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
	target.health=target.max_health
	target._update_collision()
	for i in range(3):await physics_frame
	for hit in range(2):
		actor.attack_serial+=1
		arena._hits=[{"id":1,"start":arena._now-0.01,"end":arena._now+0.1,"serial":actor.attack_serial}]
		arena._resolve_hits()
		checks["sword_hit_%d"%(hit+1)]=target.health==(30 if hit==0 else 0)
	arena._start_round()
	checks.restart_clears_grace=arena._hurt_until.is_empty() and actor.health==100
	checks.restart_keeps_build_phase=arena.round_state=="building" and arena.build_remaining==60 and arena.enemies.size()==50
	var passed:bool=checks.values().all(func(v):return bool(v))
	print("GENTLER_WAVE_TEST ",JSON.stringify({"passed":passed,"checks":checks,"lane_clear_seconds":elapsed,"ballista_shots":shot_count}))
	session.leave("Balance check complete")
	quit(0 if passed else 1)
