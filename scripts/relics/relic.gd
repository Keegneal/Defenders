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

func hud_status(_peer: int) -> String:
	return ""

func simulate(_delta: float) -> void:
	pass

func clear() -> void:
	pass
