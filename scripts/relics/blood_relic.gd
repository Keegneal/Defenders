extends Relic
## First relic prototype. Only the host applies and ticks wounds.
const BLEED_DPS := 4
const BLEED_DURATION := 3.0
const TICK_INTERVAL := 0.5
const BALLISTA_BONUS := 0.25
var wounds: Dictionary = {}
func id() -> String:
	return "blood"

func display_name() -> String:
	return "Blood"

func hud_status(peer: int) -> String:
	return "%s  ·  Bleed %d/s  ·  Ballistas +%d%%" % [display_name().to_upper(), bleed_damage(peer), roundi(defense_damage_bonus(peer) * 100)]

func bleed_damage(peer: int) -> int:
	return BLEED_DPS + 2 * arena.progression.stacks(peer, "deep_wounds")

func defense_damage_bonus(peer: int) -> float:
	return BALLISTA_BONUS + 0.15 * arena.progression.stacks(peer, "crimson_bolts")

func defense_damage_multiplier(defense: Node, enemy: Node) -> float:
	return 1.0 + defense.relic_damage_bonus if enemy.bleed_remaining > 0.0 else 1.0

func on_melee_hit(enemy: Node, peer: int) -> void:
	apply_bleed(enemy, peer)

func apply_bleed(enemy: Node, peer: int, extra_duration: float = 0.0) -> void:
	if not Session.is_host() or arena.round_state != RoundState.DEFENDING: return
	if not arena.actors.has(peer) or not enemy.active or enemy.health <= 0: return
	var id := str(enemy.name)
	if not wounds.has(id): wounds[id] = {}
	var sources: Dictionary = wounds[id]
	var previous: Dictionary = sources.get(peer, {})
	sources[peer] = {
		"left": BLEED_DURATION + extra_duration,
		"tick": float(previous.get("tick", TICK_INTERVAL)),
		"dps": bleed_damage(peer),
	}
	_update_marker(enemy, sources)

func on_shockwave_hit(enemy: Node, peer: int) -> void:
	var count: int = arena.progression.stacks(peer, "blood_tide")
	if count > 0: apply_bleed(enemy, peer, (count - 1) * 1.5)

func simulate(delta: float) -> void:
	if not Session.is_host() or arena.round_state != RoundState.DEFENDING: return
	for id in wounds.keys():
		var enemy = arena.enemies.get(id)
		if not is_instance_valid(enemy) or not enemy.active or enemy.health <= 0:
			if is_instance_valid(enemy): enemy.bleed_remaining = 0.0
			wounds.erase(id)
			continue
		var sources: Dictionary = wounds[id]
		var damage := 0
		for peer in sources.keys():
			var wound: Dictionary = sources[peer]
			var active_delta := minf(delta, float(wound.left))
			wound.left = maxf(0.0, float(wound.left) - delta)
			wound.tick = float(wound.tick) - active_delta
			while float(wound.tick) <= 0.00001:
				damage += roundi(float(wound.dps) * TICK_INTERVAL)
				wound.tick = float(wound.tick) + TICK_INTERVAL
			if float(wound.left) <= 0.0: sources.erase(peer)
		if damage > 0: enemy.damage(damage)
		_update_marker(enemy, sources)
		if sources.is_empty() or enemy.health <= 0: wounds.erase(id)

func _update_marker(enemy: Node, sources: Dictionary) -> void:
	enemy.bleed_remaining = 0.0
	if enemy.health <= 0: return
	for wound in sources.values():
		enemy.bleed_remaining = maxf(enemy.bleed_remaining, float(wound.left))

func clear() -> void:
	wounds.clear()
	for enemy in arena.enemies.values(): enemy.bleed_remaining = 0.0
