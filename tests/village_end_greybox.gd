extends SceneTree
## Focused integration check: terrain support, lane traversal and enemy arrival.
func _initialize() -> void: call_deferred("_run")
func _run() -> void:
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4
	var main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	root.add_child(main)
	current_scene = main
	var arena = main.get_node("Arena")
	var level = arena.get_node("Courtyard")
	var session = root.get_node("Session")
	session.host_local(7777,true)
	session.start_match()
	arena.set_physics_process(false)
	var actor = arena.actors[1]
	await physics_frame
	await physics_frame
	var checks := {"terrain_loaded":level.get_node("Terrain").data.region_locations.size()==4,"no_fixed_defenses":arena.traps.is_empty()}
	for route in level.get_node("Routes").get_children():
		var points: PackedVector3Array = route.curve.get_baked_points()
		actor.position = points[0]+Vector3.UP*0.15
		actor.velocity = Vector3.ZERO
		actor.reset_jump()
		var index := 1
		for tick in range(2200):
			if index>=points.size(): break
			var target := points[index]
			if Vector2(target.x,target.z).distance_to(Vector2(0,-50))<3.6: break
			var offset := Vector2(target.x-actor.position.x,target.z-actor.position.z)
			if offset.length()<0.3:
				index+=1
				continue
			var motion := offset.normalized()
			actor.simulate(motion,atan2(motion.x,motion.y),1.0/60.0)
			await physics_frame
		checks["walk_"+str(route.name)] = actor.position.distance_to(Vector3(0,3,-50))<5.0
		if not checks["walk_"+str(route.name)]: print("PLAYER_STUCK ",route.name," ",actor.position," target=",points[index])
	actor.position = Vector3(10,3.2,-43)
	for enemy in arena.enemies.values(): enemy.move_speed=12
	for tick in range(1800):
		for enemy in arena.enemies.values(): enemy.simulate({},1.0/60.0,arena.objective,100)
		await physics_frame
		if arena.enemies.values().all(func(e):return e.waypoint>=e.route_points.size()) and arena.objective.health<arena.objective.max_health: break
	for enemy in arena.enemies.values():
		checks["arrival_"+str(enemy.name)] = enemy.waypoint>=enemy.route_points.size()
		if not checks["arrival_"+str(enemy.name)]: print("ENEMY_STUCK ",enemy.name," ",enemy.position," waypoint=",enemy.waypoint)
	checks.relic_takes_damage = arena.objective.health<arena.objective.max_health
	var passed: bool = checks.values().all(func(v):return bool(v))
	print("VILLAGE_END_TEST ",JSON.stringify({"passed":passed,"checks":checks}))
	session.leave("Map check complete")
	quit(0 if passed else 1)
