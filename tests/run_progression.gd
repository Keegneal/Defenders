extends SceneTree
## Five real wave transitions, personal cards, effects, preservation and run reset.
func _initialize() -> void: call_deferred("run")

func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_size = 12
	main.get_node("Arena").build_duration = 0
	root.add_child(main)
	current_scene = main
	var arena = main.get_node("Arena")
	var session = root.get_node("Session")
	session.host_local(17897, true)
	session.start_match()
	arena.set_physics_process(false)
	var progression = arena.progression
	var checks := {}
	checks.five_waves = arena.wave_count == 5 and progression.wave == 1 and progression.enemy_count == 8
	var defense = arena.builder._spawn("KeptDefense", "barricade", Vector3(-7.5, 2, -29), 0, 1)
	defense.receive_damage(100)
	arena.objective.damage(50)
	var chosen_cards := ["masonry", "edge", "cleave", "bolts"]
	var seen_counts: Array = []
	for wave in range(1, 6):
		seen_counts.append(progression.enemy_count)
		checks["wave_%d_health" % wave] = arena.enemies.values()[0].max_health == 120 + (wave - 1) * 10
		for enemy in arena.enemies.values():
			enemy.health = 0
			enemy.update_collision()
		# Exercise the actual victory gate, not a separate test-only transition.
		arena._physics_process(1.0 / 60.0)
		if wave == 5:
			checks.final_victory = arena.round_state == "cleared" and progression.offers.is_empty()
			break
		var unique := {}
		for offered in progression.offers[1]: unique[offered] = true
		checks["draft_%d" % wave] = arena.round_state == "drafting" and unique.size() == 3 and progression.offers[1].all(func(id): return CardCatalog.has(id))
		var card: String = chosen_cards[wave - 1]
		if card not in progression.offers[1]: progression.offers[1][0] = card
		var epoch: int = arena.round_serial
		checks["reject_forged_%d" % wave] = not progression.choose(55, card, epoch) and not progression.choose(1, "invalid", epoch) and not progression.choose(1, card, epoch - 1)
		checks["pick_%d" % wave] = progression.choose(1, card, epoch) and not progression.choose(1, card, epoch)
		for i in range(3): await process_frame
		checks["advance_%d" % wave] = progression.wave == wave + 1 and arena.round_state == "defending" and arena.round_serial == epoch + 1
		checks["preserve_%d" % wave] = arena.builder.placed.has("KeptDefense") and defense.max_health == 750 and defense.health == 650 and arena.objective.health == 850
		checks["stack_count_%d" % wave] = progression.picks[1].size() == wave
	checks.increasing_wave_sizes = seen_counts == [8, 9, 10, 11, 12]
	checks.applied_personal_stats = arena.actors[1].stats.melee_damage == 36 and arena.actors[1].stats.cleave_targets == 2 and is_equal_approx(progression.stats_for(1).ballista_damage_mult, 1.2)
	# Use the actual sword resolver against two bodies in its front arc.
	arena.round_state = "defending"
	var actor = arena.actors[1]
	actor.position = Vector3(8, 2.05, -32)
	actor.attack_yaw = 0
	actor.attack_serial += 1
	var targets: Array = arena.enemies.values().slice(0, 2)
	for i in range(2):
		targets[i].position = Vector3(7.4 + i * 1.2, 2.05, -30.4)
		targets[i].health = 160
		targets[i].active = true
		targets[i].update_collision()
	for i in range(3): await physics_frame
	arena.melee._hits = [{"id": 1, "start": arena._now - 0.01, "end": arena._now + 0.1, "serial": actor.attack_serial}]
	arena.melee.resolve_hits()
	checks.cleave_and_damage_affect_combat = targets.all(func(e): return e.health == 124) and arena.melee._hits.is_empty()
	# Future defenses inherit only their owner's upgrades.
	progression.picks[1].append("bolts")
	progression.apply_upgrades()
	var ballista = arena.builder._spawn("UpgradedBallista", "ballista", Vector3(8, 2, -35), 0, 1)
	var other = arena.builder._spawn("OtherOwner", "ballista", Vector3(12, 2, -35), 0, 55)
	checks.owner_scoped_defenses = ballista.shot_damage == 56 and ballista.max_health == 500 and other.shot_damage == 40 and other.max_health == 400
	arena._finish_round("lost")
	arena.restart_round()
	checks.restart_resets_run = progression.wave == 1 and progression.picks[1].is_empty() and arena.builder.placed.is_empty() and arena.objective.health == 900 and actor.stats.melee_damage == 30 and actor.stats.cleave_targets == 1
	var passed: bool = checks.values().all(func(v): return bool(v))
	print("RUN_PROGRESSION_TEST ", JSON.stringify({"passed": passed, "checks": checks}))
	session.leave("Run check complete")
	quit(0 if passed else 1)
