extends Node
## Host owns the run, random personal card drafts and accumulated upgrades.
const Bestiary = preload("res://scripts/arena/bestiary.gd")
var roster := PackedByteArray()
var serial := 0
var wave := 1
var enemy_count := 0
var party_size := 1
var scaled_health := 120
var batch_interval := 5.6
var trial := false # Client copy of the host's scenario.
var picks: Dictionary = {}
var offers: Dictionary = {}
var chosen: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _advance_queued := false
@onready var arena = get_parent()

func reset_run() -> void:
	serial += 1
	wave = 1
	picks.clear()
	offers.clear()
	chosen.clear()
	_advance_queued = false
	_rng.randomize()
	for peer in arena.actors: picks[peer] = []
	apply_upgrades()

func clear() -> void:
	roster.clear()
	serial = 0
	wave = 1
	enemy_count = 0
	party_size = 1
	scaled_health = arena.enemy_health
	batch_interval = arena.spawn_batch_interval
	picks.clear()
	offers.clear()
	chosen.clear()
	_advance_queued = false

func configure_wave() -> void:
	# Sample once at build start. Roster changes affect the following wave.
	party_size = clampi(Session.players.size(), 1, Session.MAX_PLAYERS) if arena.scale_with_players else 1
	var extra := party_size - 1
	var fraction := 1.0 if arena.wave_count == 1 else lerpf(0.6, 1.0, float(wave - 1) / maxf(1.0, arena.wave_count - 1))
	var solo_count := ceili(clampi(arena.wave_size, 1, 100) * fraction)
	var trial: bool = arena.is_trial()
	if trial: solo_count = arena.trial_wave_sizes[clampi(wave - 1, 0, arena.trial_wave_sizes.size() - 1)]
	enemy_count = clampi(roundi(solo_count * (1.0 + arena.extra_player_enemies * extra)), 1, arena.enemies.size())
	scaled_health = roundi((arena.enemy_health + (wave - 1) * 10) * (1.0 + arena.extra_player_health * extra))
	batch_interval = maxf(2.8, arena.spawn_batch_interval - 0.4 * (wave - 1)) * (1.0 - arena.extra_player_spawn_reduction * extra)
	var index := 0
	var lanes: Array[Node] = arena.active_lanes()
	arena.enemy_wave.assign_lanes(lanes)
	var lane_count: int = lanes.size()
	# Warrior Trial surges: a burst of enemies across both lanes, then a gap; co-op surges grow with the wave.
	var surge := maxi(1, roundi(arena.trial_surge_sizes[clampi(wave - 1, 0, arena.trial_surge_sizes.size() - 1)] * (1.0 + arena.extra_player_enemies * extra)))
	roster = PackedByteArray()
	for enemy in arena.enemies.values():
		var kind := Bestiary.member(index, lane_count, wave) if index < enemy_count else Bestiary.SKELETON
		if index < enemy_count: roster.append(kind)
		enemy.configure_species(kind, scaled_health, arena.enemy_speed)
		if trial: enemy.start_delay = (index / surge) * arena.trial_surge_gap + ((index % surge) / lane_count) * arena.trial_surge_spacing
		else: enemy.start_delay = (index / lane_count / clampi(arena.spawn_batch_size, 1, 8)) * batch_interval
		enemy.reset_for_round()
		if index >= enemy_count:
			enemy.health = 0
			enemy.update_collision()
		index += 1

func begin_draft() -> void:
	offers.clear()
	chosen.clear()
	sync_roster()

func sync_roster() -> void:
	if not Session.is_host(): return
	for peer in arena.actors:
		if not picks.has(peer): picks[peer] = []
		if arena.round_state == RoundState.DRAFTING and not offers.has(peer) and arena.is_trial():
			# Legacy kit tests only. Choose three different relic upgrades the player doesn't own yet. Reaction upgrades
			# join the pool only when a partner with the relic they need is in the party.
			var party: Array = arena.party_relics()
			var upgrades: Array = CardCatalog.upgrade_cards(arena.relic_for(peer).id()).filter(func(id): return not picks[peer].has(id) and (CardCatalog.requires(id).is_empty() or party.has(CardCatalog.requires(id))))
			var trial_offer: Array = []
			while trial_offer.size() < 3 and not upgrades.is_empty():
				trial_offer.append(upgrades.pop_at(_rng.randi_range(0, upgrades.size() - 1)))
			offers[peer] = trial_offer
		elif arena.round_state == RoundState.DRAFTING and not offers.has(peer):
			# General Awakenings plus the player's own relic's; another relic's cards would do nothing.
			var own: String = arena.relic_for(peer).id()
			var pool: Array = CardCatalog.awakening_cards().filter(func(id): return id not in ["echo", "focus", "blood_tide"] and str(CardCatalog.CARDS[id].relic) in ["", own])
			# Keep each draft relevant to the equipped prototype relic.
			var relic_pool: Array = arena.relic_for(peer).card_ids()
			var offer: Array = []
			if not relic_pool.is_empty():
				var relic_card: String = relic_pool[_rng.randi_range(0, relic_pool.size() - 1)]
				offer.append(relic_card)
				pool.erase(relic_card)
			for i in range(3 - offer.size()):
				var index := _rng.randi_range(0, pool.size() - 1)
				offer.append(pool[index])
				pool.remove_at(index)
			offers[peer] = offer
	apply_upgrades()
	_try_advance()

func choose_local(card: String) -> void:
	if Session.is_host(): choose(multiplayer.get_unique_id(), card, arena.round_serial)
	else: request_card.rpc_id(1, card, arena.round_serial)

@rpc("any_peer", "call_remote", "reliable")
func request_card(card: String, epoch: int) -> void:
	if Session.is_host(): choose(multiplayer.get_remote_sender_id(), card, epoch)

func choose(peer: int, card: String, epoch: int) -> bool:
	if not Session.is_host() or not Session.started or arena.round_state != RoundState.DRAFTING or epoch != arena.round_serial: return false
	if not arena.actors.has(peer) or not Session.players.has(peer) or chosen.has(peer) or card not in offers.get(peer, []): return false
	chosen[peer] = card
	if not picks.has(peer): picks[peer] = []
	picks[peer].append(card)
	apply_upgrades()
	_try_advance()
	return true

func _try_advance() -> void:
	if arena.round_state != RoundState.DRAFTING or _advance_queued or arena.actors.is_empty(): return
	for peer in arena.actors:
		if not chosen.has(peer): return
	_advance_queued = true
	call_deferred("_advance", arena.round_serial)

func _advance(epoch: int) -> void:
	_advance_queued = false
	if arena.round_state != RoundState.DRAFTING or arena.round_serial != epoch: return
	for peer in arena.actors:
		if not chosen.has(peer): return
	wave += 1
	offers.clear()
	chosen.clear()
	arena.advance_to_next_wave()

func stacks(peer: int, card: String) -> int:
	return picks.get(peer, []).count(card)

func stats_for(peer: int) -> PlayerStats:
	var actor = arena.actors.get(peer)
	if actor: return actor.stats
	# Defenses and in-flight abilities can outlast a player's connection.
	var stats := PlayerStats.new()
	stats.apply_awakenings(picks.get(peer, []))
	return stats

func configure_defense(defense: Node) -> void:
	if defense.is_shield: return
	var stats := stats_for(defense.owner_peer)
	defense.set_upgrade_stats(stats.ballista_damage_mult, stats.defense_health_mult)
	defense.relic = arena.relic_for(defense.owner_peer)
	defense.relic_damage_bonus = defense.relic.defense_damage_bonus(defense.owner_peer)
	defense.covenant = defense.relic.covenant(defense.owner_peer)

func apply_upgrades() -> void:
	for peer in arena.actors:
		arena.actors[peer].stats.apply_awakenings(picks.get(peer, []))
	if Session.is_host():
		for defense in arena.builder.placed.values(): configure_defense(defense)

func summary(peer: int) -> String:
	var names: Array[String] = []
	for card in CardCatalog.CARDS:
		var count := stacks(peer, card)
		if count > 0: names.append(CardCatalog.title(card) + (" ×%d" % count if count > 1 else ""))
	return " • ".join(names)

func incoming_text() -> String:
	return "%d skeletons  ·  %d imps  ·  %d puglins" % [roster.count(Bestiary.SKELETON), roster.count(Bestiary.IMP), roster.count(Bestiary.PUGLIN)]

func snapshot() -> Dictionary:
	return {"roster": roster, "speed": arena.enemy_speed, "trial": arena.is_trial(), "serial": serial, "wave": wave, "total": arena.wave_count, "count": enemy_count, "players": party_size, "enemy_hp": scaled_health, "batch_interval": batch_interval, "picks": picks.duplicate(true), "offers": offers.duplicate(true), "chosen": chosen.duplicate(true)}

func apply_snapshot(state: Dictionary) -> void:
	var fresh := wave != int(state.get("wave", 1)) or serial != int(state.get("serial", 0))
	var base_hp := scaled_health
	trial = bool(state.get("trial", false))
	serial = int(state.get("serial", 0))
	wave = int(state.get("wave", 1))
	arena.wave_count = int(state.get("total", arena.wave_count))
	enemy_count = int(state.get("count", arena.enemies.size()))
	party_size = int(state.get("players", 1))
	scaled_health = int(state.get("enemy_hp", arena.enemy_health + (wave - 1) * 10))
	batch_interval = float(state.get("batch_interval", arena.spawn_batch_interval))
	picks = state.get("picks", {}).duplicate(true)
	offers = state.get("offers", {}).duplicate(true)
	chosen = state.get("chosen", {}).duplicate(true)
	var next: PackedByteArray = state.get("roster", PackedByteArray())
	if fresh or roster != next or base_hp != scaled_health:
		roster = next
		var index := 0
		for enemy in arena.enemies.values():
			var kind := int(roster[index]) if index < roster.size() else Bestiary.SKELETON
			enemy.configure_species(kind, scaled_health, float(state.get("speed", arena.enemy_speed)))
			enemy.reset_presentation()
			index += 1
	apply_upgrades()
