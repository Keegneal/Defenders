extends SceneTree
## One geometry/traversal check for the authored map; the network smoke is separate.
var arena: Node
var level: Node3D
var own: CharacterBody3D
var checks := {}
func _initialize() -> void: call_deferred("_run")
func surface_is_unfolded(path: Path3D) -> bool:
	var points := path.curve.get_baked_points()
	var sides := PackedVector3Array()
	for i in range(points.size()):
		var tangent := points[mini(i+1,points.size()-1)]-points[maxi(0,i-1)]
		sides.append(Vector3(tangent.z,0,-tangent.x).normalized()*path.width*0.5)
	for i in range(points.size()-1):
		var a := points[i]-sides[i]
		var b := points[i]+sides[i]
		var c := points[i+1]-sides[i+1]
		var d := points[i+1]+sides[i+1]
		if (b-a).cross(c-a).y>0.00001 or (d-b).cross(c-b).y>0.00001:return false
	return true
func walk(path: Path3D, backwards: bool = false) -> bool:
	var points := path.curve.get_baked_points()
	if backwards: points.reverse()
	var first := path.to_global(points[0])
	own.position = first + Vector3.UP*0.15
	own.velocity = Vector3.ZERO
	own.reset_jump()
	var index := 1
	var ticks := 0
	while index < points.size() and ticks < 2600:
		var target := path.to_global(points[index])
		var offset := Vector2(target.x-own.position.x,target.z-own.position.z)
		if offset.length() < 0.25:
			index += 1
			continue
		var motion := offset.normalized()
		own.simulate(motion,atan2(motion.x,motion.y),1.0/60.0)
		await physics_frame
		ticks += 1
	if index < points.size(): print("WALK_STUCK ",path.name," backwards=",backwards," pos=",own.position," target=",path.to_global(points[index]))
	return index >= points.size() and own.position.y > -0.2
func _run() -> void:
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4
	var main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	root.add_child(main)
	current_scene = main
	arena = main.get_node("Arena")
	level = arena.get_node("Courtyard")
	var session = root.get_node("Session")
	session.host_local(7777,true)
	session.start_match()
	arena.set_physics_process(false)
	own = arena.actors[1]
	await physics_frame
	checks.three_authored_routes = level.get_node("Routes").get_child_count() == 3 and level.get_meta("active_approaches") == 3
	checks.road_surfaces_do_not_fold = level.get_node("Routes").get_children().all(func(r): return surface_is_unfolded(r))
	checks.no_preplaced_defenses = arena.traps.is_empty()
	var supported := true
	for marker in level.get_node("LayoutChecks").get_children():
		var ray := PhysicsRayQueryParameters3D.create(marker.global_position+Vector3.UP*1.5,marker.global_position+Vector3.DOWN*0.5,1)
		var hit := level.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty(): print("NO_FLOOR ",marker.name)
		supported = supported and not hit.is_empty()
	checks.named_landmarks_have_collision = supported
	var road = level.get_node("Routes/VillageRoad")
	var old_width: float = road.width
	road.width += 1
	await process_frame
	checks.road_width_updates_mesh_and_collision = road.get_node("Mesh").mesh != null and road.get_node("Body/Collision").shape != null
	road.width = old_width
	await process_frame
	var house = level.get_node("Buildings/VillageStreet/MarketHouse")
	var old_size: Vector3 = house.size
	house.size.x += 1
	checks.house_resize_updates_body_and_roof = house.get_node("Collision").shape.size == house.size and is_equal_approx(house.get_node("Roof").mesh.size.x,house.size.x+0.5)
	house.size = old_size
	for route in level.get_node("Routes").get_children():
		checks["player_traverses_"+str(route.name)] = await walk(route)
	checks.player_climbs_cemetery = await walk(level.get_node("Routes/CemeteryRoad"),true)
	# Exercise the actual reported bend close to both road edges, not just its center.
	var cemetery_points: PackedVector3Array = level.get_node("Routes/CemeteryRoad").curve.get_baked_points()
	for offset in [-3.8,3.8]:
		var edge := Path3D.new()
		edge.name = "CemeteryEdgeLeft" if offset<0 else "CemeteryEdgeRight"
		edge.curve = Curve3D.new()
		for i in range(1,cemetery_points.size()-1):
			var point := cemetery_points[i]
			if point.z < -62 or point.z > -40: continue
			var tangent := cemetery_points[i+1]-cemetery_points[i-1]
			edge.curve.add_point(point+Vector3(tangent.z,0,-tangent.x).normalized()*offset)
		level.add_child(edge)
		checks["player_crosses_bend_"+str(edge.name)] = await walk(edge,offset<0)
		edge.free()
	for connection in level.get_node("Connections").get_children():
		checks["player_traverses_"+str(connection.name)] = await walk(connection)
	own.position = Vector3(-10,0.1,9)
	var reached := false
	for sentinel in arena.enemies.values(): sentinel.move_speed = 16.0
	for tick in range(850):
		for sentinel in arena.enemies.values(): sentinel.simulate({},1.0/60.0,arena.objective,100.0)
		await physics_frame
		reached = arena.enemies.values().all(func(s): return s.waypoint >= s.route_points.size() and s.position.y > -0.1)
		if reached and arena.objective.health < arena.objective.max_health: break
	checks.all_three_sentinels_reach_relic = reached
	checks.sentinels_damage_relic = arena.objective.health < arena.objective.max_health
	if not reached:
		for sentinel in arena.enemies.values(): print("ENEMY ",sentinel.name," ",sentinel.position," waypoint=",sentinel.waypoint,"/",sentinel.route_points.size())
	var passed := checks.values().all(func(v): return bool(v))
	print("RELIC_HOLLOW_TEST ",JSON.stringify({"passed":passed,"checks":checks}))
	session.leave("Map traversal check complete")
	quit(0 if passed else 1)
