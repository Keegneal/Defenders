extends SceneTree
## Sample 1–4 defenders at wave setup, freeze combat difficulty, replicate stats.
func _initialize() -> void: call_deferred("run")

func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	var arena = main.get_node("Arena")
	var session = root.get_node("Session")
	session.host_local(17919, true)
	session.start_match()
	arena.set_physics_process(false)
	var progression = arena.progression
	var checks := {}
	checks.reserves_for_four_players = arena.enemies.size() == 110
	var expected_counts := [[30, 42, 54, 66], [50, 70, 90, 110]]
	var expected_health := [[120, 132, 144, 156], [160, 176, 192, 208]]
	for row in range(2):
		progression.wave = 1 if row == 0 else 5
		for size in range(1, 5):
			set_party(session, size)
			progression.configure_wave()
			var alive: Array = arena.enemies.values().filter(func(e): return e.health > 0)
			checks["wave_%d_party_%d" % [progression.wave, size]] = progression.party_size == size and alive.size() == expected_counts[row][size - 1] and alive.all(func(e): return e.health == roundi(expected_health[row][size - 1] * [1.0, 0.5, 2.25][e.species]) and e.health == e.max_health)
			var base_interval := 5.6 if row == 0 else 4.0
			checks["cadence_%d_%d" % [row, size]] = is_equal_approx(progression.batch_interval, base_interval * (1.0 - 0.08 * (size - 1)))
			var lanes := {}
			for enemy in alive:
				var route := str(enemy.route_path)
				lanes[route] = int(lanes.get(route, 0)) + 1
			checks["lane_distribution_%d_%d" % [row, size]] = lanes.size() == 3 and lanes.values().max() - lanes.values().min() <= 1
	# Joining during a build/combat phase does not mutate its established wave.
	progression.wave = 1
	set_party(session, 2)
	progression.configure_wave()
	var snapshot: Dictionary = progression.snapshot()
	set_party(session, 3)
	progression.sync_roster()
	checks.join_freezes_current_wave = progression.party_size == 2 and progression.enemy_count == 42 and progression.scaled_health == 132
	# Applying the host snapshot must ignore the receiving machine's roster size.
	progression.party_size = 1
	progression.scaled_health = 1
	progression.apply_snapshot(snapshot)
	checks.authoritative_snapshot = progression.party_size == 2 and progression.scaled_health == 132 and arena.enemies.values()[0].max_health == 132
	progression.wave = 2
	arena._prepare_wave_phase(false)
	checks.next_wave_counts_joiner = progression.party_size == 3 and progression.enemy_count == 63 and progression.scaled_health == 156
	set_party(session, 2)
	progression.sync_roster()
	checks.leave_freezes_current_wave = progression.party_size == 3 and progression.enemy_count == 63
	progression.wave = 3
	arena._prepare_wave_phase(false)
	checks.next_wave_counts_leaver = progression.party_size == 2 and progression.enemy_count == 56 and progression.scaled_health == 154
	# Scaling can be disabled to preserve the solo pacing in focused fixtures.
	set_party(session, 4)
	arena.scale_with_players = false
	progression.wave = 1
	progression.configure_wave()
	checks.disabled_uses_solo = progression.enemy_count == 30 and progression.scaled_health == 120 and is_equal_approx(progression.batch_interval, 5.6)
	arena.scale_with_players = true
	set_party(session, 1)
	arena._finish_round("lost")
	arena.restart_round()
	checks.restart_resamples = progression.party_size == 1 and progression.enemy_count == 30
	var passed: bool = checks.values().all(func(v): return bool(v))
	print("PARTY_SCALING_TEST ", JSON.stringify({"passed": passed, "checks": checks}))
	session.leave("Party scaling check complete")
	quit(0 if passed else 1)

func set_party(session: Node, size: int) -> void:
	session.players = {1: {"name": "Host"}}
	for peer in range(2, size + 1): session.players[peer] = {"name": "Fixture%d" % peer}
