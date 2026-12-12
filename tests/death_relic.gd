extends SceneTree
## Knight + Death and the Blood + Death reaction: per-player relics, shared marks, Souls,
## Raise Dead, Haunt, Thralls, Exsanguinate and reaction-aware drafts.
var arena: Node
var death: Node
var blood: Node
var session: Node
var checks := {}

func _initialize() -> void: call_deferred("run")

func prime(enemy: Node, at: Vector3) -> void:
	enemy.health = 120
	enemy.active = true
	enemy.position = at
	enemy.clear_marks()
	enemy.update_collision()

func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	arena = main.get_node("Arena")
	arena.get_node("Courtyard").free()
	var courtyard = load("res://scenes/courtyard.tscn").instantiate()
	courtyard.name = "Courtyard"
	arena.add_child(courtyard)
	arena.wave_size = 4
	arena.build_duration = 0
	arena.scale_with_players = false
	root.add_child(main)
	current_scene = main
	session = root.get_node("Session")
	preload("res://tests/legacy_kits.gd").equip(session)
	session.relic = "death"
	session.host_local(17901, true)
	session.start_match()
	arena.set_physics_process(false)
	arena.objective.position = Vector3(30, 1.2, 30)
	for bean in arena.enemies.values():
		bean.active = false
		bean.start_delay = 1000.0
		bean.update_collision()
	death = arena.relic_by_id("death")
	blood = arena.relic_by_id("blood")
	var actor = arena.actors[1]
	actor.position = Vector3.ZERO
	var enemies: Array = arena.enemies.values()
	var a: Node = enemies[0]
	var b: Node = enemies[1]
	var c: Node = enemies[2]
	for i in range(3): await physics_frame

	# Per-player relics: the host's lobby entry says Death.
	checks.host_equips_death = arena.relic_for(1) == death and session.players[1].relic == "death"
	checks.blood_does_not_serve_death_player = not blood.serves(1) and death.serves(1)
	checks.blood_ability_refused_for_death_player = not blood.accept_harvest(1, 0.0, arena.round_serial)
	checks.death_cannot_charge = not arena.command_buffer.can_charge(1)

	# Shared marks: sword hits Doom; Doom ticks down on its own and replicates.
	prime(a, Vector3(0, 0, 2))
	arena._on_melee_hit(a, 1)
	checks.sword_applies_doom = a.has_mark("doom") and a.mark_peer("doom") == 1
	checks.doom_replicates = a.snapshot().m.has("doom")
	a.tick_marks(death.DOOM_DURATION + 0.1)
	checks.doom_expires = not a.has_mark("doom")
	checks.bleed_alias_reads_marks = a.bleed_remaining == 0.0
	a.bleed_remaining = 2.0
	checks.bleed_alias_writes_marks = is_equal_approx(a.mark_left("bleed"), 2.0)
	a.bleed_remaining = 0.0

	# Reap: a marked death drops a Soul; an unmarked one only leaves a corpse.
	prime(a, Vector3(0, 0, 2))
	death.apply_doom(a, 1)
	a.damage(999)
	checks.marked_death_drops_soul = death.wisps.size() == 1
	for i in range(12): death.simulate(0.1)
	checks.soul_fills_meter = death.wisps.is_empty() and is_equal_approx(death.souls_for(1), death.SOUL_VALUE)
	prime(b, Vector3(1, 0, 2))
	var corpses_before: int = death.corpses.size()
	b.damage(999)
	checks.unmarked_death_drops_nothing = death.wisps.is_empty()
	checks.deaths_leave_corpses = death.corpses.size() == corpses_before + 1

	# Raise Dead: nearby corpses rise as Thralls, which hunt and strike enemies.
	checks.raise_accepted = death.accept_raise(1, arena.round_serial)
	checks.raise_makes_thralls = arena.thralls.count("death") == 2 and death.corpses.is_empty()
	checks.raise_has_cooldown = not death.accept_raise(1, arena.round_serial) and death.raise_cooldown(1) > 7.9
	prime(c, Vector3(3, 0, 3))
	c.health = 5000 # survives the Thralls, so it leaves no corpse of its own
	for i in range(40): arena.thralls.simulate(0.1)
	checks.thralls_attack = c.health < 5000 and int(c.damage_by.get("thrall", 0)) > 0
	var lifetime: float = arena.thralls.KINDS.death.life
	for i in range(int(lifetime * 10)): arena.thralls.simulate(0.1)
	checks.thralls_fade = arena.thralls.count() == 0
	arena._now += death.RAISE_COOLDOWN
	checks.raise_needs_corpses = not death.accept_raise(1, arena.round_serial)

	# Haunt: costs Souls; deaths near a haunted defense rise without a corpse being left.
	var barricade = arena.builder._spawn("HauntBarricade", "barricade", Vector3(3, 0, 0), 0.0, 1)
	death.souls[1] = death.HAUNT_COST - 1.0
	checks.haunt_requires_souls = not death.accept_haunt(1, "HauntBarricade", arena.round_serial)
	death.souls[1] = death.HAUNT_COST + 5.0
	checks.haunt_binds_defense = death.accept_haunt(1, "HauntBarricade", arena.round_serial) and is_equal_approx(barricade.haunt_remaining, death.HAUNT_DURATION) and is_equal_approx(death.souls_for(1), 5.0)
	checks.haunt_replicates = is_equal_approx(float(barricade.snapshot().haunt), death.HAUNT_DURATION)
	prime(a, Vector3(4, 0, 1))
	a.damage(999)
	checks.haunted_death_rises = arena.thralls.count("death") == 1 and death.corpses.is_empty()
	arena.thralls.clear()
	barricade.haunt_remaining = 0.0

	# A Blood ally joins (peer 2). Both relics now run side by side.
	session.players[2] = {"name": "Ally", "relic": "blood"}
	arena._sync_roster()
	var ally = arena.actors[2]
	ally.position = Vector3(-20, 0, -20)
	checks.party_mixes_relics = arena.relic_for(2) == blood and arena.party_relics().has("blood") and arena.party_relics().has("death")
	checks.blood_serves_ally = blood.serves(2) and blood.peers() == [2]
	checks.ally_can_charge = arena.command_buffer.can_charge(2)
	# A Blood ally's Oath works on the Death player's barricade, through the binder's relic.
	ally.position = Vector3(2, 0, 0)
	blood.blood[2] = blood.OATH_COST
	checks.ally_oath_on_death_defense = blood.accept_oath(2, "HauntBarricade", arena.round_serial) and barricade.oath_relic == blood
	prime(a, Vector3(4, 0, 1))
	blood.apply_bleed(a, 2)
	barricade.health = 500
	barricade.receive_damage(10, a)
	checks.ally_oath_heals_from_bleeding_attackers = barricade.health == 500 + blood.OATH_HEAL
	arena.progression.picks[1] = ["legion", "bone_bolts"] # a knight-side and a defense-side pick, but Death's
	checks.death_owner_never_forms_covenant = not blood.covenant(1)
	arena.progression.picks[1] = []
	barricade.oath_remaining = 0.0
	blood.wounds.clear()
	a.clear_marks()
	ally.position = Vector3(-20, 0, -20)

	# Exsanguinate: the ally's bleeding enemy dies near a Death player's defense.
	prime(a, Vector3(4, 0, 1))
	blood.apply_bleed(a, 2)
	checks.bleed_mark_knows_source = a.has_mark("bleed") and a.mark_peer("bleed") == 2
	# A normal kill can land many simulation ticks after the ally's hit.
	for i in range(10): blood.simulate(1.0 / 60.0)
	checks.bleed_keeps_source_until_death = a.mark_peer("bleed") == 2
	var reactions_before := int(arena.wave_stats._reactions.get("exsanguinate", 0))
	a.damage(999)
	checks.exsanguinate_raises_blood_thrall = arena.thralls.count("blood") == 1
	checks.exsanguinate_counted = int(arena.wave_stats._reactions.get("exsanguinate", 0)) == reactions_before + 1
	checks.exsanguinate_claims_corpse = arena.reactions.is_claimed(a) and death.corpses.is_empty()
	checks.exsanguinate_pays_death_player = death.wisps.size() == 2 # bleeding death (any mark) + the reaction's Soul
	blood.simulate(0.01)
	checks.bleeding_death_still_pays_blood = blood.motes.size() >= 1
	var thrall: Dictionary = arena.thralls.thralls.values()[0]
	checks.blood_thrall_credits_both = int(thrall.peer) == 1 and int(thrall.bleed_peer) == 2
	prime(c, Vector3(5, 0, 2))
	for i in range(30): arena.thralls.simulate(0.1)
	checks.blood_thrall_spreads_ally_bleed = c.has_mark("bleed") and blood.wounds.get(str(c.name), {}).has(2)
	arena.thralls.clear()

	# When the latest wound expires, credit moves to a remaining source.
	blood._update_marker(c, {2: {"left": 2.0}, 3: {"left": 1.0}}, 3)
	blood._update_marker(c, {2: {"left": 1.5}, 3: {"left": 0.5}})
	checks.bleed_keeps_latest_source = c.mark_peer("bleed") == 3 and is_equal_approx(c.bleed_remaining, 1.5)
	blood._update_marker(c, {2: {"left": 0.9}})
	checks.bleed_falls_back_to_active_source = c.mark_peer("bleed") == 2

	# No Death presence nearby: a bleeding death is only a bleeding death.
	barricade.global_position = Vector3(40, 0, 40)
	prime(b, Vector3(-10, 0, -10))
	blood.apply_bleed(b, 2)
	b.damage(999)
	checks.no_reaction_without_death_presence = arena.thralls.count("blood") == 0
	# Gravecall (Blood ally's reaction Awakening): the Death player themself is enough.
	arena.progression.picks[2] = ["gravecall"]
	prime(b, Vector3(1, 0, 1))
	blood.apply_bleed(b, 2)
	b.damage(999)
	checks.gravecall_uses_death_player = arena.thralls.count("blood") == 1
	arena.progression.picks[2] = []
	arena.thralls.clear()

	# Replication: a client mirror sees Souls, wisps, Thralls and reaction bursts.
	death.souls[1] = 42.0
	death.grant_soul_at(Vector3(10, 0, 10))
	arena.thralls.raise(Vector3(2, 0, 2), "death", 1)
	var world: Dictionary = arena.world_snapshot()
	checks.world_snapshot_has_relics = world.relics.has("death") and world.relics.has("blood") and world.thralls.size() == 1 and world.has("reactions")
	var mirror = load("res://scripts/relics/death_relic.gd").new()
	arena.add_child(mirror)
	mirror.apply_snapshot(world.relics.death)
	mirror._process(0.016)
	checks.mirror_sees_souls = is_equal_approx(mirror.souls_for(1), 42.0) and mirror.wisps.size() == death.wisps.size() and mirror._wisp_nodes.size() == mirror.wisps.size()
	mirror.clear()
	mirror.queue_free()
	var thrall_mirror = load("res://scripts/relics/thralls.gd").new()
	thrall_mirror.arena = arena
	arena.add_child(thrall_mirror)
	thrall_mirror.apply_snapshot(world.thralls)
	thrall_mirror._process(0.016)
	checks.mirror_draws_thralls = thrall_mirror._nodes.size() == 1
	thrall_mirror.queue_free()

	# HUD contract: Death has a meter without an ultimate and two ability slots.
	checks.hud_meter = death.meter(1).name == "SOULS" and float(death.meter(1).threshold) < 0.0
	checks.hud_slots = death.ability_slots(1).size() == 2 and blood.ability_slots(2).size() == 3

	# Drafts: reaction Awakenings need their partner relic in the party.
	session.scenario = "trial"
	arena.progression.picks[1] = ["bone_bolts", "gravewarden"]
	arena.round_state = RoundState.DRAFTING
	arena.progression.offers.clear()
	arena.progression.chosen.clear()
	arena.progression.sync_roster()
	var with_blood: Array = arena.progression.offers.get(1, [])
	checks.reaction_card_offered_with_partner = with_blood.has("hemomancy") and with_blood.has("legion")
	checks.blood_ally_offered_blood_cards = arena.progression.offers.get(2, []).all(func(id): return CardCatalog.CARDS[id].relic == "blood")
	session.players.erase(2)
	arena._sync_roster()
	arena.progression.offers.clear()
	arena.progression.sync_roster()
	checks.reaction_card_hidden_without_partner = arena.progression.offers.get(1, []) == ["legion"]
	arena.round_state = RoundState.DEFENDING
	session.scenario = ""

	# Lifecycle: the wave end clears wisps, corpses, Thralls and Haunts; Souls carry; a new run resets.
	barricade.haunt_remaining = 5.0
	arena.thralls.raise(Vector3.ZERO, "death", 1)
	arena._finish_round("lost")
	checks.wave_end_clears_effects = death.wisps.is_empty() and arena.thralls.count() == 0 and barricade.haunt_remaining == 0.0 and is_equal_approx(death.souls_for(1), 42.0)
	arena.restart_round()
	checks.new_run_resets_souls = death.souls_for(1) == 0.0
	session.leave("Death relic check complete")
	var passed: bool = checks.values().all(func(value): return bool(value))
	print("DEATH_RELIC_TEST ", JSON.stringify({"passed": passed, "checks": checks}))
	quit(0 if passed else 1)
