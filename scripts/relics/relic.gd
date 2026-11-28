class_name Relic
extends Node
## Hooks for one relic. Arena keeps one instance per relic and asks relic_for(peer) which one a
## player has equipped, so a party can mix relics. Arena advances effects in the host simulation.
## Party-wide hooks (on_enemy_death) reach every relic, whoever caused the event: that is how one
## player's relic reacts to another player's marks. See docs/relic-synergy-and-loot.md.

@onready var arena: Node = get_parent()

func id() -> String:
	return ""

func display_name() -> String:
	return ""

## Does this player have this relic equipped?
func serves(peer: int) -> bool:
	return arena.relic_for(peer) == self

## Connected players who have this relic equipped.
func peers() -> Array:
	return arena.actors.keys().filter(func(peer): return serves(peer))

## Host, every relic: an enemy died, from any source. Its marks are still on it.
func on_enemy_death(_enemy: Node, _source: String) -> void:
	pass

# --- HUD: what the drawn ability bar shows for this relic. ---

## Colour for this relic's meter, slots and effects.
func accent() -> Color:
	return Color("86d4e3")

## The relic's resource meter: {"name", "value", "max", "threshold" (0..1, where R becomes ready; -1 for none),
## "active" (seconds an ultimate has left), "active_max", "active_name"}.
func meter(_peer: int) -> Dictionary:
	return {}

## The relic's ability slots beside the orb: [{"kind", "key", "cooldown", "total", "usable", "cost"}].
## Up to two each side; the first two sit left of the orb.
func ability_slots(_peer: int) -> Array:
	return []

## Short message from the last refused local action (e.g. "Needs 30 Essence").
var feedback := ""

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

## Multiplier on a player's own sword and ability damage (Blood Tide).
func damage_multiplier(_peer: int) -> float:
	return 1.0

## Whether the player's run upgrades form this relic's combo (shown on their defenses).
func covenant(_peer: int) -> bool:
	return false

## Called on the host after a defense owned by this relic's player hits an enemy.
func on_defense_hit(_defense: Node, _enemy: Node) -> void:
	pass

## Host: return true to replace an enemy's hit on a defense with the relic's own effect.
func absorb_defense_hit(_defense: Node, _attacker: Node, _amount: int) -> bool:
	return false

# --- Build economy (Blood Trial): defenses are paid from the relic's resource. ---

## What placing a defense of this kind costs; 0 means building is free.
func build_cost(_kind: String) -> int:
	return 0

## The player's spendable balance for building.
func balance(_peer: int) -> float:
	return INF

## Host: charge for a placed defense, or refund one reclaimed during the build phase.
func pay(_peer: int, _amount: int) -> void:
	pass

func refund(_peer: int, _amount: int) -> void:
	pass

## Host: a build phase began (after the round serial advanced).
func begin_build_phase() -> void:
	pass

## Host: a player joined a run that is already going.
func grant_start(_peer: int) -> void:
	pass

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
