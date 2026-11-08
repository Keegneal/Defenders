extends Node
## Host owns the run, random personal card drafts and accumulated upgrades.
const CARDS := {
	"edge": {"title": "Tempered Edge", "text": "+20% sword damage."},
	"cleave": {"title": "Sweeping Blows", "text": "Sword swings hit one additional enemy."},
	"echo": {"title": "Resonant Shockwave", "text": "+25% shockwave damage."},
	"focus": {"title": "Quickening", "text": "−15% base shockwave cooldown."},
	"bolts": {"title": "Heavy Bolts", "text": "+20% ballista damage.\nApplies to defenses you own."},
	"masonry": {"title": "Reinforced Frames", "text": "+25% defense maximum health.\nAdds the extra health to your existing defenses."},
	"deep_wounds": {"title": "Deep Wounds", "text": "+2 bleed damage per second.\nApplies to wounds you inflict."},
	"crimson_bolts": {"title": "Crimson Bolts", "text": "+15 percentage points to your ballistas' damage bonus against bleeding enemies."},
	"blood_tide": {"title": "Blood Tide", "text": "Shockwave also inflicts bleed.\nFurther stacks add 1.5 seconds to its bleed duration."},
}
const BLOOD_CARDS := ["deep_wounds", "crimson_bolts", "blood_tide"]
var serial := 0
var wave := 1
var enemy_count := 0
var party_size := 1
var scaled_health := 120
var batch_interval := 5.6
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
	enemy_count = clampi(roundi(solo_count * (1.0 + arena.extra_player_enemies * extra)), 1, arena.enemies.size())
	scaled_health = roundi((arena.enemy_health + (wave - 1) * 10) * (1.0 + arena.extra_player_health * extra))
	batch_interval = maxf(2.8, arena.spawn_batch_interval - 0.4 * (wave - 1)) * (1.0 - arena.extra_player_spawn_reduction * extra)
	var index := 0
	var lane_count: int = arena.get_node("Courtyard/Routes").get_child_count()
	for enemy in arena.enemies.values():
		enemy.max_health = scaled_health
		enemy.move_speed = arena.enemy_speed
		enemy.start_delay = (index / lane_count / clampi(arena.spawn_batch_size, 1, 8)) * batch_interval
		enemy.reset_for_round()
		if index >= enemy_count:
			enemy.health = 0
			enemy._update_collision()
		index += 1

func begin_draft() -> void:
	offers.clear()
	chosen.clear()
	sync_roster()

func sync_roster() -> void:
	if not Session.is_host(): return
	for peer in arena.actors:
		if not picks.has(peer): picks[peer] = []
		if arena.round_state == RoundState.DRAFTING and not offers.has(peer):
			var pool: Array = CARDS.keys()
			# Keep each draft relevant to the equipped prototype relic.
			var blood_card: String = BLOOD_CARDS[_rng.randi_range(0, BLOOD_CARDS.size() - 1)]
			var offer: Array = [blood_card]
			pool.erase(blood_card)
			for i in range(2):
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
	arena._prepare_wave_phase(false)

func stacks(peer: int, card: String) -> int:
	return picks.get(peer, []).count(card)

func shockwave_damage(peer: int) -> int:
	return roundi(arena.abilities.DAMAGE * (1.0 + 0.25 * stacks(peer, "echo")))

func shockwave_cooldown(peer: int) -> float:
	return arena.abilities.COOLDOWN * maxf(0.4, 1.0 - 0.15 * stacks(peer, "focus"))

func configure_defense(defense: Node) -> void:
	defense.set_upgrade_stats(1.0 + 0.2 * stacks(defense.owner_peer, "bolts"), 1.0 + 0.25 * stacks(defense.owner_peer, "masonry"))
	defense.blood_bonus = arena.blood.ballista_bonus(defense.owner_peer)

func apply_upgrades() -> void:
	for peer in arena.actors:
		arena.actors[peer].melee_damage = roundi(arena.ATTACK_DAMAGE * (1.0 + 0.2 * stacks(peer, "edge")))
		arena.actors[peer].cleave_targets = 1 + stacks(peer, "cleave")
	if Session.is_host():
		for defense in arena.builder.placed.values(): configure_defense(defense)

func summary(peer: int) -> String:
	var names: Array[String] = []
	for card in CARDS:
		var count := stacks(peer, card)
		if count > 0: names.append(str(CARDS[card].title) + (" ×%d" % count if count > 1 else ""))
	return " • ".join(names)

func snapshot() -> Dictionary:
	return {"serial": serial, "wave": wave, "total": arena.wave_count, "count": enemy_count, "players": party_size, "enemy_hp": scaled_health, "batch_interval": batch_interval, "picks": picks.duplicate(true), "offers": offers.duplicate(true), "chosen": chosen.duplicate(true)}

func apply_snapshot(state: Dictionary) -> void:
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
	for enemy in arena.enemies.values(): enemy.max_health = scaled_health
	apply_upgrades()
