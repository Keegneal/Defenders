extends SceneTree
## One focused map check: real movement/collision on lanes, connections and water.
var actor: CharacterBody3D
var terrain: Terrain3D
var checks := {}

func _initialize() -> void: call_deferred("_run")

func walk(points: PackedVector3Array) -> bool:
	actor.position = points[0]+Vector3.UP*0.15
	actor.velocity = Vector3.ZERO
	actor.reset_jump()
	for i in range(4):
		actor.simulate(Vector2.ZERO,0,1.0/60.0)
		await physics_frame
	var index := 1
	var stuck := 0
	var previous: Vector3 = actor.position
	for tick in range(2400):
		if index>=points.size(): return true
		var offset := Vector2(points[index].x-actor.position.x,points[index].z-actor.position.z)
		if offset.length()<0.32:
			index+=1
			continue
		var motion := offset.normalized()
		actor.simulate(motion,atan2(motion.x,motion.y),1.0/60.0)
		await physics_frame
		if actor.position.distance_to(previous)<0.005: stuck+=1
		else: stuck=0
		previous=actor.position
		if stuck>90 or actor.position.y < -5:
			print("WALK_BLOCKED ",actor.position," target=",points[index])
			return false
	return false

func _run() -> void:
	Engine.physics_ticks_per_second=240
	Engine.time_scale=4
	var main=load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	# Small fixture keeps this focused regression independent of wave pacing.
	main.get_node("Arena").build_duration = 0.0
	main.get_node("Arena").wave_size = 3
	main.get_node("Arena").enemy_health = 180
	main.get_node("Arena/Courtyard/DefenseCore").max_health = 300
	root.add_child(main)
	current_scene=main
	var arena=main.get_node("Arena")
	var level=arena.get_node("Courtyard")
	terrain=level.get_node("Terrain")
	var session=root.get_node("Session")
	session.host_local(7777,true)
	session.start_match()
	arena.set_physics_process(false)
	actor=arena.actors[1]
	for i in range(4): await physics_frame
	checks.terrain_loaded=terrain.data.get_regions_active().size()==4
	checks.three_routes=level.get_node("Routes").get_child_count()==3
	checks.empty_defense_space=arena.traps.is_empty()
	for marker in level.get_node("Spawns").get_children():
		actor.position=marker.position
		actor.velocity=Vector3.ZERO
		actor.reset_jump()
		for i in range(30):
			actor.simulate(Vector2.ZERO,0,1.0/60.0)
			await physics_frame
		checks["spawn_"+str(marker.name)]=absf(actor.position.y-terrain.data.get_height(marker.position))<0.12 and actor.is_on_floor()
	for path in level.get_node("Routes").get_children():
		checks["walk_"+str(path.name)]=await walk(path.curve.get_baked_points())
		# Check useful room either side of the enemy centerline for combat/traps.
		var points: PackedVector3Array=path.curve.get_baked_points()
		var clear:=true
		for i in range(2,points.size()-2,4):
			var tangent:Vector3=(points[i+1]-points[i-1]).normalized()
			var side:=Vector3(-tangent.z,0,tangent.x).normalized()
			for offset in [-3.2,0.0,3.2]:
				var p:Vector3=points[i]+side*offset
				var h:float=terrain.data.get_height(p)
				var ray:=PhysicsRayQueryParameters3D.create(Vector3(p.x,h+2.8,p.z),Vector3(p.x,h+0.16,p.z),1)
				if not actor.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
					clear=false
					print("CORRIDOR_OBSTRUCTION ",path.name," ",p)
		checks["clear_corridor_"+str(path.name)]=clear
	for path in level.get_node("PlayerConnections").get_children():
		checks["walk_"+str(path.name)]=await walk(path.curve.get_baked_points())
	var river:=PackedVector3Array()
	for x in range(-45,-38):
		var p:=Vector3(x,0,29)
		river.append(Vector3(x,terrain.data.get_height(p),29))
	checks.walk_out_of_stream=await walk(river)
	actor.position=Vector3(0,2.1,-25)
	actor.velocity=Vector3.ZERO
	actor.reset_jump()
	for i in range(30):
		actor.simulate(Vector2.ZERO,0,1.0/60.0)
		await physics_frame
	var initial_y:float=actor.position.y
	var highest:=initial_y
	for i in range(120):
		actor.simulate(Vector2.ZERO,0,1.0/60.0,i==0)
		await physics_frame
		highest=maxf(highest,actor.position.y)
	checks.jump_and_land=highest-initial_y>1.0 and actor.is_on_floor() and absf(actor.position.y-initial_y)<0.1
	actor.position=Vector3(10,2,-37)
	for enemy in arena.enemies.values(): enemy.move_speed=12
	for tick in range(1800):
		for enemy in arena.enemies.values(): enemy.simulate({},1.0/60.0,arena.objective,100)
		await physics_frame
		if arena.enemies.values().all(func(e):return e.waypoint>=e.route_points.size()) and arena.objective.health<300: break
	for enemy in arena.enemies.values():
		checks["arrival_"+str(enemy.name)]=enemy.waypoint>=enemy.route_points.size()
		if not checks["arrival_"+str(enemy.name)]: print("ENEMY_BLOCKED ",enemy.name," ",enemy.position," waypoint=",enemy.waypoint)
	checks.relic_takes_damage=arena.objective.health<300
	var passed:bool=checks.values().all(func(v):return bool(v))
	print("CHAPEL_DEFENSE_TEST ",JSON.stringify({"passed":passed,"checks":checks}))
	session.leave("Map check complete")
	quit(0 if passed else 1)
