extends SceneTree
## A defender standing on a lane must not dam the wave: six enemies fight them, the rest
## walk around and keep heading for the relic instead of waiting or jamming in the crowd.
var checks := {}

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	var arena = main.get_node("Arena")
	arena.build_duration = 0.0
	arena.wave_count = 1
	arena.scale_with_players = false
	root.add_child(main)
	current_scene = main
	var session = root.get_node("Session")
	session.host_local(17931, true)
	session.start_match()
	for i in range(3): await physics_frame
	var actor = arena.actors[1]
	var route: Path3D = arena.get_node("Courtyard/Routes").get_child(0)
	var points: PackedVector3Array = route.curve.get_baked_points()
	var at := int(points.size() * 0.6)
	var stand: Vector3 = route.to_global(points[at])
	actor.global_position = stand + Vector3.UP * 0.2
	var crowd: Array = []
	for enemy in arena.enemies.values():
		if str(enemy.route_path).ends_with(route.name) and crowd.size() < 12: crowd.append(enemy)
		else: enemy.start_delay = 1000.0
	# Pack twelve enemies onto the lane just before the defender.
	for i in crowd.size():
		var enemy = crowd[i]
		enemy.start_delay = 0.0
		enemy.active = true
		enemy.update_collision()
		enemy.global_position = route.to_global(points[maxi(0, at - 20 - i * 3)]) + Vector3.UP * 0.2
		var nearest := 0
		for k in enemy.route_points.size():
			if enemy.route_points[k].distance_to(enemy.global_position) < enemy.route_points[nearest].distance_to(enemy.global_position): nearest = k
		enemy.waypoint = nearest
	var still := {}
	for frame in range(60 * 20):
		await physics_frame
		actor.set_health(100) # An unkillable defender who never moves: the worst case for the crowd.
		actor.global_position = Vector3(stand.x, actor.global_position.y, stand.z)
		if frame >= 60 * 18:
			for enemy in crowd:
				if enemy._melee.slot < 0 and enemy.global_position.distance_to(stand) < 3.0 and Vector2(enemy.velocity.x, enemy.velocity.z).length() < 0.2:
					still[enemy.name] = true
	var fighting := 0
	var waiting := 0
	var passed := 0
	for enemy in crowd:
		if enemy._melee.kind == "player" and enemy._melee.slot >= 0: fighting += 1
		elif enemy.global_position.distance_to(stand) < 4.5: waiting += 1
		if enemy.waypoint > at + 10: passed += 1
	checks.six_fight_the_defender = fighting == 6
	checks.no_enemy_waits_beside_the_defender = waiting == 0
	checks.no_enemy_pinned_in_the_crowd = still.is_empty()
	checks.extras_walk_past_toward_the_relic = passed >= crowd.size() - 6
	session.leave("Enemy flow check complete")
	var passed_all: bool = checks.values().all(func(value): return bool(value))
	print("ENEMY_FLOW_TEST ", JSON.stringify({"passed": passed_all, "checks": checks, "fighting": fighting, "waiting": waiting, "walked_past": passed}))
	quit(0 if passed_all else 1)
