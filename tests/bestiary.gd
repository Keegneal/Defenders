extends SceneTree
## Mixed waves, both Bestiary rigs, defense damage and pooled reuse.
func _initialize() -> void: call_deferred("run")

func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	var arena = main.get_node("Arena")
	var session = root.get_node("Session")
	session.scenario = "trial"
	session.host_local(17926, true)
	session.start_match()
	arena.set_physics_process(false)
	var checks := {}
	var roster: PackedByteArray = arena.progression.roster
	checks.first_wave = roster.count(0) == 19 and roster.count(1) == 8 and roster.count(2) == 3
	arena.skip_build()
	var origin := Vector3(-32, 0.05, 14)
	var wall = arena.builder._spawn("TestWall", "barricade", origin, 0.0, 1)
	for kind in [1, 2]:
		var enemy = arena.enemies.values()[roster.find(kind)]
		var id: String = enemy.display_name
		checks[id + "_role"] = (id == "Imp" and enemy.health == 60 and enemy.move_speed > 2.0) if kind == 1 else (id == "Puglin" and enemy.health == 270 and enemy.move_speed < 2.0)
		enemy.position = origin + Vector3(0, 0, 1.25)
		enemy.active = true
		enemy.update_collision()
		enemy.route_points = PackedVector3Array([origin])
		enemy.waypoint = 0
		for i in range(3): await physics_frame
		var before: int = wall.health
		enemy.simulate({}, 1.0/60.0, arena.objective, 10.0)
		enemy._process(0.01)
		checks[id + "_attack"] = enemy._animation.current_animation == "attack"
		for i in range(36): enemy.simulate({}, 1.0/60.0, arena.objective, 10.0)
		checks[id + "_hit"] = before - wall.health == (5 if kind == 1 else 28)
		enemy.damage(1000, "ballista")
		enemy._process(0.01)
		checks[id + "_fall"] = enemy._animation.current_animation == "fall" and enemy.collision_layer == 0
		enemy.active = false
		enemy.update_collision()
	arena._finish_round(RoundState.CLEARED)
	checks.new_wave = arena.progression.wave == 2 and arena.progression.roster != roster
	var reset := true
	for e in arena.enemies.values():
		if e.health <= 0: continue
		reset = reset and e.health == e.max_health and e.defense_damage == [10,5,28][e.species] and e.body.scale == Vector3.ONE and not e._shown_dead
	checks.reuse = reset
	var passed: bool = checks.values().all(func(ok): return ok)
	print("BESTIARY_TEST ", JSON.stringify({"passed": passed, "checks": checks}))
	session.leave("Bestiary test complete")
	quit(0 if passed else 1)
