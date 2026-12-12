extends SceneTree
## Knight + Blood kit: Blood Price motes, the Blood meter, Red Harvest and Blood Oath.
var arena: Node
var relic: Node
var session: Node
var checks := {}

func _initialize() -> void: call_deferred("run")

func prime(enemy: Node, at: Vector3) -> void:
	enemy.health = 120
	enemy.active = true
	enemy.position = at
	enemy.bleed_remaining = 0.0
	enemy.update_collision()

func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	arena = main.get_node("Arena")
	arena.get_node("Courtyard").free()
	var courtyard = load("res://scenes/courtyard.tscn").instantiate()
	courtyard.name = "Courtyard"
	arena.add_child(courtyard)
	arena.wave_size = 3
	arena.build_duration = 0
	arena.scale_with_players = false
	root.add_child(main)
	current_scene = main
	session = root.get_node("Session")
	preload("res://tests/legacy_kits.gd").equip(session)
	session.host_local(17899, true)
	session.start_match()
	arena.set_physics_process(false)
	arena.objective.position = Vector3(20, 1.2, 20)
	for bean in arena.enemies.values():
		bean.active = false
		bean.start_delay = 1000.0
		bean.update_collision()
	relic = arena.relic_for(1)
	var actor = arena.actors[1]
	actor.position = Vector3.ZERO
	var enemies: Array = arena.enemies.values()
	var front: Node = enemies[0]
	var side: Node = enemies[1]
	var behind: Node = enemies[2]
	for i in range(3): await physics_frame

	# Blood Price: only bleeding deaths drop a mote, and nearby Knights pull it in.
	prime(front, Vector3(0, 0, 2))
	relic.apply_bleed(front, 1)
	front.damage(999)
	relic.simulate(0.01)
	checks.bleeding_death_drops_mote = relic.motes.size() == 1
	for i in range(12): relic.simulate(0.1)
	checks.mote_fills_blood_meter = relic.motes.is_empty() and is_equal_approx(relic.blood_for(1), relic.MOTE_VALUE)
	prime(front, Vector3(0, 0, 2))
	front.damage(999)
	relic.simulate(0.01)
	checks.clean_death_drops_nothing = relic.motes.is_empty()
	relic._drop_mote(Vector3(30, 0, 30))
	relic.simulate(relic.MOTE_LIFETIME + 0.1)
	checks.uncollected_mote_expires = relic.motes.is_empty() and is_equal_approx(relic.blood_for(1), relic.MOTE_VALUE)
	relic.blood[1] = relic.MAX_BLOOD - 2.0
	relic._drop_mote(Vector3(0, 0.2, 0))
	relic.simulate(0.01)
	checks.blood_meter_caps = is_equal_approx(relic.blood_for(1), relic.MAX_BLOOD)

	# Red Harvest: a wide front sweep, stronger against bleeding enemies, that opens wounds.
	relic.blood[1] = 0.0
	prime(front, Vector3(0, 0, 2))
	prime(side, Vector3(1.6, 0, 1.4))
	prime(behind, Vector3(0, 0, -2.5))
	relic.apply_bleed(front, 1)
	var swing: int = actor.attack_serial
	checks.harvest_accepted = relic.accept_harvest(1, 0.0, arena.round_serial)
	checks.harvest_plays_sword_swing = actor.attack_serial == swing + 1
	checks.harvest_has_cooldown = not relic.accept_harvest(1, 0.0, arena.round_serial) and relic.harvest_cooldown(1) > 5.9
	arena._now += 0.2
	relic.simulate(0.0)
	var bonus := roundi(relic.HARVEST_DAMAGE * relic.HARVEST_BLEED_MULTIPLIER)
	checks.harvest_bonus_against_bleeding = front.health == 120 - bonus
	checks.harvest_hits_wide_arc = side.health == 120 - relic.HARVEST_DAMAGE and side.bleed_remaining > 0.0
	checks.harvest_misses_behind = behind.health == 120
	arena._now += relic.HARVEST_COOLDOWN
	checks.harvest_ready_after_cooldown = relic.harvest_cooldown(1) == 0.0
	checks.harvest_rejects_stale_epoch = not relic.accept_harvest(1, 0.0, arena.round_serial - 1)

	# Blood Oath: costs Blood, needs a nearby defense, and changes what the defense does.
	var barricade = arena.builder._spawn("OathBarricade", "barricade", Vector3(3, 0, 0), 0.0, 1)
	var ballista = arena.builder._spawn("OathBallista", "ballista", Vector3(-3, 0, 0), 0.0, 1)
	var distant = arena.builder._spawn("FarBallista", "ballista", Vector3(25, 0, 0), 0.0, 1)
	relic.blood[1] = relic.OATH_COST - 1.0
	checks.oath_requires_blood = not relic.accept_oath(1, "OathBarricade", arena.round_serial)
	relic.blood[1] = relic.OATH_COST + 10.0
	checks.oath_requires_nearby_defense = not relic.accept_oath(1, "FarBallista", arena.round_serial) and distant.oath_remaining == 0.0
	checks.oath_binds_defense = relic.accept_oath(1, "OathBarricade", arena.round_serial) and is_equal_approx(relic.blood_for(1), 10.0) and is_equal_approx(barricade.oath_remaining, relic.OATH_DURATION)
	checks.oath_target_is_nearest = relic.oath_target(actor) == barricade or relic.oath_target(actor) == ballista
	prime(front, Vector3(4, 0, 1.5))
	prime(side, Vector3(4, 0, -1.5))
	relic.apply_bleed(front, 1)
	barricade.health = 500
	barricade.receive_damage(10, front)
	checks.oath_barricade_heals_from_bleeding_attackers = barricade.health == 500 + relic.OATH_HEAL
	barricade.receive_damage(10, side)
	checks.oath_barricade_still_takes_clean_hits = barricade.health == 505
	barricade.oath_remaining = 0.0
	barricade.receive_damage(10, front)
	checks.unbound_barricade_takes_bleeding_hits = barricade.health == 495
	relic.on_defense_hit(ballista, side)
	checks.unbound_ballista_does_not_bleed = side.bleed_remaining == 0.0
	relic.blood[1] = relic.OATH_COST
	checks.oath_binds_ballista = relic.accept_oath(1, "OathBallista", arena.round_serial)
	relic.on_defense_hit(ballista, side)
	checks.oath_ballista_bolts_bleed = side.bleed_remaining > 0.0 and relic.wounds[str(side.name)].has(1)
	ballista.simulate(arena.enemies, 1.0)
	checks.oath_counts_down = is_equal_approx(ballista.oath_remaining, relic.OATH_DURATION - 1.0)
	checks.oath_replicates = is_equal_approx(float(ballista.snapshot().oath), relic.OATH_DURATION - 1.0)

	# Replication: a client mirror sees the meter, motes, cooldown and the latest sweep.
	relic.blood[1] = 40.0
	relic._drop_mote(Vector3(10, 0, 10))
	relic.accept_harvest(1, 0.0, arena.round_serial)
	var mirror = load("res://scripts/relics/blood_relic.gd").new()
	arena.add_child(mirror)
	mirror.apply_snapshot(relic.snapshot())
	mirror._process(0.016)
	checks.snapshot_carries_blood = is_equal_approx(mirror.blood_for(1), 40.0) and mirror.motes.size() == relic.motes.size()
	checks.snapshot_carries_cooldown = mirror.client_harvest_cooldown > 5.0
	checks.mirror_draws_motes = mirror._mote_nodes.size() == mirror.motes.size()
	checks.mirror_shows_sweep = int(mirror._shown_harvests.get(1, 0)) == int(relic.harvests[1].serial)
	mirror.clear()
	mirror.queue_free()

	# Lifecycle: motes and oaths end with the wave; Blood carries to the next wave, not the next run.
	ballista.oath_remaining = 5.0
	arena._finish_round("cleared")
	checks.wave_end_clears_motes_and_oaths = relic.motes.is_empty() and ballista.oath_remaining == 0.0 and is_equal_approx(relic.blood_for(1), 40.0)
	arena.advance_to_next_wave()
	checks.blood_carries_to_next_wave = is_equal_approx(relic.blood_for(1), 40.0)
	arena._finish_round("lost")
	arena.restart_round()
	checks.new_run_resets_blood = relic.blood_for(1) == 0.0 and relic.harvest_cooldown(1) == 0.0
	session.leave("Blood kit check complete")
	var passed: bool = checks.values().all(func(value): return bool(value))
	print("BLOOD_KIT_TEST ", JSON.stringify({"passed": passed, "checks": checks}))
	quit(0 if passed else 1)
