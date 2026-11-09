class_name Relic
extends Node
## Hooks for the equipped relic. Arena advances effects in the host simulation.

@onready var arena: Node = get_parent()

func id() -> String:
	return ""

func display_name() -> String:
	return ""

func card_ids() -> Array:
	var relic_id := id()
	return [] if relic_id.is_empty() else CardCatalog.relic_cards(relic_id)

func on_melee_hit(_enemy: Node, _peer: int) -> void:
	pass

func on_shockwave_hit(_enemy: Node, _peer: int) -> void:
	pass

func defense_damage_bonus(_peer: int) -> float:
	return 0.0

func defense_damage_multiplier(_defense: Node, _enemy: Node) -> float:
	return 1.0

## Called on the host after a defense owned by this relic's player hits an enemy.
func on_defense_hit(_defense: Node, _enemy: Node) -> void:
	pass

## Host: return true to replace an enemy's hit on a defense with the relic's own effect.
func absorb_defense_hit(_defense: Node, _attacker: Node, _amount: int) -> bool:
	return false

func hud_status(_peer: int) -> String:
	return ""

func simulate(_delta: float) -> void:
	pass

## Clears per-wave state (effects in flight). reset_run() also clears what lasts a whole run.
func clear() -> void:
	pass

func reset_run() -> void:
	clear()

func snapshot() -> Dictionary:
	return {}

func apply_snapshot(_state: Dictionary) -> void:
	pass
