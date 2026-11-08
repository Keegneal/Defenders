class_name PlayerStats
extends RefCounted
## Effective Knight stats for one defender in the current run.

const Combat = preload("res://scripts/combat.gd")
const KNIGHT_HEALTH := 100
const SHOCKWAVE_DAMAGE := 30
const SHOCKWAVE_COOLDOWN := 12.0

var max_health := KNIGHT_HEALTH
var melee_damage := Combat.DAMAGE
var cleave_targets := 1
var shockwave_damage := SHOCKWAVE_DAMAGE
var shockwave_cooldown := SHOCKWAVE_COOLDOWN
var ballista_damage_mult := 1.0
var defense_health_mult := 1.0

func apply_awakenings(cards: Array) -> void:
	# Permanent character bonuses belong in the base values before these run modifiers.
	melee_damage = roundi(Combat.DAMAGE * (1.0 + 0.2 * cards.count("edge")))
	cleave_targets = 1 + cards.count("cleave")
	shockwave_damage = roundi(SHOCKWAVE_DAMAGE * (1.0 + 0.25 * cards.count("echo")))
	shockwave_cooldown = SHOCKWAVE_COOLDOWN * maxf(0.4, 1.0 - 0.15 * cards.count("focus"))
	ballista_damage_mult = 1.0 + 0.2 * cards.count("bolts")
	defense_health_mult = 1.0 + 0.25 * cards.count("masonry")
