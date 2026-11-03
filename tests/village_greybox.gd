extends SceneTree
## Small map check: editable floor/house kit, trap clearance, and gate-to-relic travel.
var checks: Dictionary = {}
func _initialize() -> void: call_deferred("_run")
func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	var arena_node = main.get_node("Arena")
	var original_level = arena_node.get_node("Courtyard")
	arena_node.remove_child(original_level)
	original_level.free()
	var village = load("res://scenes/maps/conwy_village.tscn").instantiate()
	village.name = "Courtyard"
	arena_node.add_child(village)
	main.get_node("Arena/Enemies/SentinelWest").route_path = NodePath("../../Courtyard/Routes/MarketLeft")
	main.get_node("Arena/Enemies/SentinelCenter").route_path = NodePath("../../Courtyard/Routes/UpperLane")
	main.get_node("Arena/Enemies/SentinelEast").route_path = NodePath("../../Courtyard/Routes/MarketRight")
	root.add_child(main)
	current_scene = main
	var session = root.get_node("Session")
	var arena = main.get_node("Arena")
	var level = arena.get_node("Courtyard")
	session.host_local(7777,true)
	session.start_match()
	arena.set_physics_process(false)
	var own = arena.actors[1]
	await physics_frame
	checks.editable_floor_palette = level.get_node("Floors/StreetFloor").mesh_library.get_item_list().size() == 6
	var house = level.get_node("Buildings/Forge")
	var old_size: Vector3 = house.size
	house.size += Vector3(0.5,0,0)
	checks.resizing_house_updates_mesh_roof_and_collision = house.get_node("Mesh").mesh.size == house.size and house.get_node("Collision").shape.size == house.size and is_equal_approx(house.get_node("Roof").mesh.size.x,house.size.x+0.5)
	house.size = old_size
	checks.spike_trap_is_walkable = level.get_node("Traps/MarketSpikes").find_children("*","CollisionObject3D",true,false).is_empty()
	var clear := true
	for z in [-0.4,3.0,6.4]:
		own.position = Vector3(-22,0.1,z)
		own.velocity = Vector3.ZERO
		own.reset_jump()
		for tick in range(100):
			own.simulate(Vector2(1,0),PI*0.5,1.0/60.0)
			await physics_frame
		clear = clear and own.position.x > -15 and absf(own.position.z-z)<0.05 and absf(own.position.y)<0.05
	checks.trap_and_both_three_meter_side_strips_are_walkable = clear
	var supported := true
	for marker in level.get_node("LayoutChecks").get_children():
		var ray := PhysicsRayQueryParameters3D.create(marker.global_position+Vector3.UP*2,marker.global_position+Vector3.DOWN*2,1)
		supported = supported and not level.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	checks.gate_market_alleys_and_ward_have_floor_collision = supported
	checks.upper_open_and_quay_closed = not level.has_node("FutureApproaches/UpperGate") and level.get_node("FutureApproaches/QuayGate").collision_layer == 1
	var gate_clear := true
	for x in [-37.5,-35.0,-32.5]:
		own.position = Vector3(x,0.1,-39)
		own.velocity = Vector3.ZERO
		own.reset_jump()
		for tick in range(100):
			own.simulate(Vector2(0,1),0.0,1.0/60.0)
			await physics_frame
		gate_clear = gate_clear and own.position.z > -32 and absf(own.position.x-x)<0.05 and absf(own.position.y)<0.05
	checks.players_cross_upper_gate_in_three_positions = gate_clear
	own.position = Vector3(8,0.1,8)
	for sentinel in arena.enemies.values(): sentinel.move_speed = 18.0
	for tick in range(420):
		for sentinel in arena.enemies.values(): sentinel.simulate({},1.0/60.0,arena.objective,100.0)
		await physics_frame
	checks.sentinels_pass_both_approaches_and_reach_ward = arena.enemies.values().all(func(s): return s.waypoint >= s.route_points.size() and s.position.y > -0.1)
	checks.sentinels_damage_relic = arena.objective.health < arena.objective.max_health
	var passed := true
	for value in checks.values(): passed = passed and bool(value)
	print("VILLAGE_GREYBOX_TEST ",JSON.stringify({"passed":passed,"checks":checks}))
	if not passed:
		for sentinel in arena.enemies.values(): print(sentinel.name," position=",sentinel.position," waypoint=",sentinel.waypoint,"/",sentinel.route_points.size())
	session.leave("Village map check complete")
	quit(0 if passed else 1)
