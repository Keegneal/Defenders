extends SceneTree
## Exact batch activation and actual non-overlapping spawn positions.
func _initialize() -> void:call_deferred("_run")
func _run() -> void:
	var main=load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	root.add_child(main)
	current_scene=main
	var arena=main.get_node("Arena")
	var session=root.get_node("Session")
	session.host_local(7777,true)
	session.start_match()
	arena.set_physics_process(false)
	var checks:={}
	checks.same_wave_and_build=arena.enemies.size()==50 and arena.build_duration==60 and arena.build_remaining==60 and arena.enemy_health==120
	checks.enemy_health_applied=arena.enemies.values().all(func(e):return e.max_health==[120,60,270][e.species] and e.health==e.max_health)
	checks.four_per_batch=arena.spawn_batch_size==4
	checks.same_average_rate=is_equal_approx(arena.spawn_batch_interval/arena.spawn_batch_size,1.4)
	var counts:={}
	for lane in ["MillLane","VillageLane","OrchardLane"]:
		var members:Array=arena.enemies.values().filter(func(e):return str(e.route_path).ends_with(lane))
		counts[lane]=members.size()
		var separate:=true
		for i in range(4):
			for j in range(i):
				if members[i].position.distance_to(members[j].position)<1.2:separate=false
		checks["separated_"+lane]=separate
		checks["simultaneous_"+lane]=members.slice(0,4).all(func(e):return is_zero_approx(e.start_delay))
	checks.correct_lane_totals=counts.MillLane==17 and counts.VillageLane==17 and counts.OrchardLane==16
	var observed:=[]
	arena._begin_wave()
	for sample in [[0.0,12],[5.59,12],[5.6,24],[11.2,36],[16.8,48],[22.4,50]]:
		for enemy in arena.enemies.values():enemy.reset_for_round()
		for i in range(2):await physics_frame
		for enemy in arena.enemies.values():enemy.simulate({},1.0/60,arena.objective,sample[0])
		var active:int=arena.enemy_wave.spawned_enemies()
		observed.append({"seconds":sample[0],"active":active})
		checks["count_at_%s"%str(sample[0])]=active==sample[1]
	var ballista=load("res://scenes/defenses/ballista.tscn").instantiate()
	root.add_child(ballista)
	checks.ballista_range=ballista.attack_range==18
	checks.rebalanced_ballista=ballista.shot_damage==40 and ballista.shot_interval==1.6 and ballista.half_arc_degrees==45 and ballista.max_health==400
	var passed:bool=checks.values().all(func(v):return bool(v))
	print("BEAN_BATCHES_TEST ",JSON.stringify({"passed":passed,"checks":checks,"activation":observed}))
	session.leave("Batch check complete")
	quit(0 if passed else 1)
