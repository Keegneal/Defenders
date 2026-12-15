extends Relic
## Presets use the existing per-player loadout and defense hooks. Each path has
## one active skill and a passive defense upgrade. Construction is independent.
const PATHS := {
	"knight": {
		"title": "Knight", "accent": "82c9ff", "emblem": "shield", "role": "Hold the line",
		"skill": "Shield Wall", "cooldown": 12.0,
		"action": "Plant a 250 HP shield for 6s on open ground ahead.",
		"passive": "Your ballistas pin enemies in place for 1.2s.",
	},
	"warlord": {
		"title": "Warlord", "accent": "efbd66", "emblem": "banner", "role": "Command the lane",
		"skill": "Focus Fire", "cooldown": 9.0,
		"action": "Aim at a foe within 24m. All ballistas covering it prioritize it for 6s.",
		"passive": "Your bolts pierce two extra enemies.",
	},
	"blood_knight": {
		"title": "Blood Knight", "accent": "f38999", "emblem": "drop", "role": "Sustain the wall",
		"skill": "Blood Pact", "cooldown": 8.0,
		"action": "Spend 15 HP to restore up to 150 HP to the nearest damaged barricade within 6m.",
		"passive": "Sword hits inflict Bleed. Bleeding attackers heal your walls instead of hurting them.",
	}
}

var path_id: String
var funds := {}
var paid_wave := {}

func _init(key: String) -> void:
	path_id = key

func id() -> String:
	return path_id

func display_name() -> String:
	return PATHS[path_id].title

func accent() -> Color:
	return Color(PATHS[path_id].accent)

func hud_status(_peer: int) -> String:
	return "WARRIOR   /   " + display_name().to_upper()

func meter(peer: int) -> Dictionary:
	return {"name": "SUPPLIES", "value": funds.get(peer, 0), "max": maxf(arena.trial_start_blood, funds.get(peer, 0))}

func build_cost(kind: String) -> int:
	if not arena.is_trial(): return 0
	match kind:
		"ballista": return arena.trial_ballista_cost
		"spikes": return arena.trial_spike_cost
		"tar": return arena.trial_tar_cost
	return arena.trial_barricade_cost

func balance(peer: int) -> float:
	return float(funds.get(peer, 0)) if arena.is_trial() else INF

func pay(peer: int, amount: int) -> void:
	if not Session.is_host() or amount <= 0: return
	funds[peer] -= amount
	arena.wave_stats.note_blood("build", amount)

func refund(peer: int, amount: int) -> void:
	if not Session.is_host() or amount <= 0: return
	funds[peer] = funds.get(peer, 0) + amount
	arena.wave_stats.note_blood("refund", amount)

func grant_start(peer: int) -> void:
	if not Session.is_host() or not arena.is_trial() or not serves(peer) or funds.has(peer): return
	funds[peer] = arena.trial_start_blood
	paid_wave[peer] = arena.round_serial
	arena.wave_stats.note_blood("grant", funds[peer])

func begin_build_phase() -> void:
	if not Session.is_host() or not arena.is_trial(): return
	for peer in peers():
		grant_start(peer)
		if paid_wave[peer] == arena.round_serial: continue
		paid_wave[peer] = arena.round_serial
		funds[peer] += arena.trial_wave_supplies
		arena.wave_stats.note_blood("grant", arena.trial_wave_supplies)

func on_melee_hit(enemy: Node, peer: int) -> void:
	if path_id == "blood_knight":
		arena.relic_by_id("blood").apply_bleed(enemy, peer)

func on_defense_hit(defense: Node, enemy: Node) -> void:
	if path_id == "knight" and defense.kind == "ballista" and enemy.health > 0:
		enemy.apply_mark("pinned", 1.2, defense.owner_peer)

func absorb_defense_hit(defense: Node, attacker: Node, _amount: int) -> bool:
	if path_id != "blood_knight" or defense.kind != "barricade": return false
	if not attacker or not attacker.has_mark("bleed"): return false
	defense.heal(15)
	return true

func reset_run() -> void:
	funds.clear()
	paid_wave.clear()

func snapshot() -> Dictionary:
	return funds.duplicate()

func apply_snapshot(state: Dictionary) -> void:
	funds = state.duplicate()
