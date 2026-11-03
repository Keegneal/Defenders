extends SceneTree
## Small layout smoke check: floor, trap clearance, and authored approach tracks.
var checks: Dictionary = {}
func _initialize() -> void: call_deferred("_run")
func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	# This retained map check always exercises the original bridge scene.
	var arena_fixture = main.get_node("Arena")
	var old_level = arena_fixture.get_node("Courtyard")
	arena_fixture.remove_child(old_level)
	old_level.free()
	var bridge_fixture = load("res://scenes/maps/relic_hall.tscn").instantiate()
	bridge_fixture.name = "Courtyard"
	arena_fixture.add_child(bridge_fixture)
	var route_names := ["BridgeLeft","BridgeCenter","BridgeRight"]
	for i in range(3): arena_fixture.get_node("Enemies").get_child(i).route_path = NodePath("../../Courtyard/Routes/"+route_names[i])
	root.add_child(main)
	current_scene = main
	var session = root.get_node("Session")
	var arena = main.get_node("Arena")
	var level = arena.get_node("Courtyard")
	session.host_local(7777,true)
	session.start_match()
	arena.set_physics_process(false)
	var own = arena.actors[1]
	var bridge: GridMap = level.get_node("Floors/BridgeFloor")
	checks.editable_gridmap_and_tile_palette = bridge.mesh_library.get_item_list().size() == 6 and bridge.owner == level
	var minimum := INF
	var maximum := -INF
	for cell in bridge.get_used_cells():
		minimum = minf(minimum,bridge.map_to_local(cell).x-1.0)
		maximum = maxf(maximum,bridge.map_to_local(cell).x+1.0)
	checks.bridge_eight_meters_clear = is_equal_approx(maximum-minimum,8.0)
	checks.trap_is_a_marker_only = level.get_node("LayoutMarkers/TrapFootprint") is MeshInstance3D
	var clear := true
	for x in [-3.0,0.0,3.0]:
		own.position = Vector3(x,0.1,-33)
		own.velocity = Vector3.ZERO
		own.reset_jump()
		for tick in range(100):
			own.simulate(Vector2(0,1),0.0,1.0/60.0)
			await physics_frame
		clear = clear and own.position.z > -26.0 and absf(own.position.x-x)<0.05 and absf(own.position.y)<0.05
	checks.both_walkways_and_trap_center_are_traversable = clear
	var supported := true
	for point in [Vector3(-10,0,10),Vector3(10,0,-10),Vector3(0,0,-13),Vector3(0,0,-45),Vector3(0,0,-53)]:
		var ray := PhysicsRayQueryParameters3D.create(point+Vector3.UP*2,point+Vector3.DOWN*2,1)
		supported = supported and not level.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	checks.hall_bridge_and_landing_have_floor_collision = supported
	own.position = Vector3(9,0.1,8)
	for sentinel in arena.enemies.values(): sentinel.move_speed = 18.0
	for tick in range(240):
		for sentinel in arena.enemies.values(): sentinel.simulate({},1.0/60.0,arena.objective,100.0)
		await physics_frame
	checks.sentinels_cross_bridge_and_enter_hall = arena.enemies.values().all(func(s): return s.waypoint >= s.route_points.size() and s.position.y > -0.1)
	checks.sentinels_can_damage_core = arena.objective.health < arena.objective.max_health
	var passed := true
	for value in checks.values(): passed = passed and bool(value)
	print("BRIDGE_GREYBOX_TEST ",JSON.stringify({"passed":passed,"checks":checks}))
	session.leave("Bridge greybox check complete")
	quit(0 if passed else 1)
