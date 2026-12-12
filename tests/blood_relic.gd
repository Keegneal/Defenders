extends SceneTree
var arena: Node
var enemy: Node
var session: Node
var checks := {}

func _initialize() -> void: call_deferred("run")

func prime() -> void:
	arena.relic_for(1).clear()
	enemy.health = 120
	enemy.active = true
	enemy.position = Vector3(0, 0, 2)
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
	preload("res://tests/legacy_kits.gd").mount_sword_cast(arena)
	session.host_local(17898, true)
	session.start_match()
	arena.set_physics_process(false)
	arena.objective.position = Vector3(20, 1.2, 20)
	for bean in arena.enemies.values():
		bean.active = false
		bean.start_delay = 1000.0
		bean.update_collision()
	enemy = arena.enemies.values()[0]
	prime()
	var actor = arena.actors[1]
	actor.position = Vector3.ZERO
	actor.attack_yaw = 0.0
	actor.attack_serial += 1
	for i in range(3): await physics_frame
	arena.melee._hits = [{"id": 1, "start": arena._now - 0.01, "end": arena._now + 0.1, "serial": actor.attack_serial}]
	arena.melee.resolve_hits()
	checks.real_sword_applies_bleed = enemy.health == 90 and enemy.bleed_remaining > 2.9
	arena.relic_for(1).simulate(0.49)
	checks.no_early_bleed_tick = enemy.health == 90
	arena.relic_for(1).simulate(0.01)
	checks.bleed_ticks_on_host = enemy.health == 88
	arena.relic_for(1).apply_bleed(enemy, 1)
	checks.repeated_hits_refresh_one_wound = arena.relic_for(1).wounds[str(enemy.name)].size() == 1
	arena.relic_for(1).simulate(0.5)
	checks.refresh_keeps_tick_cadence = enemy.health == 86
	arena.relic_for(1).simulate(2.5)
	var expired_health: int = enemy.health
	arena.relic_for(1).simulate(1.0)
	checks.bleed_expires = enemy.bleed_remaining == 0.0 and arena.relic_for(1).wounds.is_empty() and enemy.health == expired_health

	# A second player contributes a separate wound, while one player cannot stack copies.
	var other = arena.PLAYER_SCENE.instantiate()
	other.configure(2, "Other defender")
	arena.add_child(other)
	arena.actors[2] = other
	session.players[2] = {"name":"Other defender","relic":"blood"}
	other.position = Vector3(10, 0, 0)
	arena.progression.picks[1] = ["deep_wounds"]
	prime()
	arena.relic_for(1).apply_bleed(enemy, 1)
	arena.relic_for(1).apply_bleed(enemy, 1)
	arena.relic_for(1).apply_bleed(enemy, 2)
	arena.relic_for(1).simulate(0.5)
	checks.personal_bleed_upgrades = enemy.health == 115 and arena.relic_for(1).wounds[str(enemy.name)].size() == 2

	# Real collision-tested bolts distinguish wounded targets and owner upgrades.
	arena.progression.picks[1] = ["crimson_bolts"]
	var upgraded = arena.builder._spawn("BloodBallista", "ballista", Vector3(-5, 0, -4), 0, 1)
	var basic = arena.builder._spawn("OtherBallista", "ballista", Vector3(5, 0, -4), 0, 2)
	checks.defense_bonus_is_personal = is_equal_approx(upgraded.relic_damage_bonus, 0.4) and is_equal_approx(basic.relic_damage_bonus, 0.25)
	prime()
	for i in range(3): await physics_frame
	var damage_values: Array = []
	for defense in [upgraded, basic]:
		defense.struck.connect(func(_target: Node3D, amount: int): damage_values.append(amount))
		for bleeding in [false, true]:
			prime()
			if bleeding: arena.relic_for(1).apply_bleed(enemy, 1)
			defense._bolt_active = true
			defense._bolt_p = enemy.global_position + Vector3(0, 1, -2)
			defense._bolt_v = Vector3(0, 0, 32)
			defense._bolt_life = 1.0
			defense._step_bolt(arena.enemies, 0.1)
	checks.ballista_exploits_bleed_at_impact = damage_values == [40, 56, 40, 50]

	prime()
	arena.relic_for(1).on_shockwave_hit(enemy, 1)
	checks.shockwave_requires_awakening = enemy.bleed_remaining == 0.0
	arena.progression.picks[1] = ["blood_tide", "blood_tide"]
	arena.abilities.waves["BloodTest"] = {"origin": Vector3.ZERO, "yaw": 0.0, "age": 0.0, "hits": {}, "peer": 1}
	arena.abilities.simulate(0.2)
	checks.real_shockwave_applies_upgraded_bleed = enemy.health == 90 and is_equal_approx(enemy.bleed_remaining, 4.5)
	var remote = load("res://scenes/actors/bean_enemy.tscn").instantiate()
	arena.add_child(remote)
	remote.apply_snapshot(enemy.snapshot())
	remote._process(0.01)
	checks.snapshot_drives_visible_bleed = remote.bleed_remaining > 4.4 and remote.get_node("BleedMarker").visible and "BLEED" in remote.title.text
	remote.queue_free()
	prime()
	enemy.health = 1
	arena.relic_for(1).apply_bleed(enemy, 1)
	arena.relic_for(1).simulate(0.5)
	checks.bleed_death_uses_normal_cleanup = enemy.health == 0 and enemy.collision_layer == 0 and enemy.bleed_remaining == 0 and arena.relic_for(1).wounds.is_empty()
	prime()
	arena.relic_for(1).apply_bleed(enemy, 1)
	arena._finish_round("cleared")
	checks.draft_clears_wounds = arena.relic_for(1).wounds.is_empty() and enemy.bleed_remaining == 0.0
	for i in range(12):
		arena.progression.begin_draft()
		var offer: Array = arena.progression.offers[1]
		checks["relic_offer_%d" % i] = offer.size() == 3 and offer[0] != offer[1] and offer[1] != offer[2] and offer[0] != offer[2] and offer.any(func(id): return id in CardCatalog.relic_cards("blood"))
	arena._finish_round("lost")
	arena.restart_round()
	checks.restart_resets_blood_upgrades = arena.progression.picks[1].is_empty() and arena.relic_for(1).wounds.is_empty() and arena.builder.placed.is_empty()
	session.leave("Blood check complete")
	var passed: bool = checks.values().all(func(value): return bool(value))
	print("BLOOD_RELIC_TEST ", JSON.stringify({"passed": passed, "checks": checks}))
	quit(0 if passed else 1)
