class_name WaveStats
extends Node
## Host-side playtest numbers for each wave: who kills what, how hard the relic was hit,
## Blood earned and spent, and what the wave costs in snapshot size and frame time.
## Printed as one "[wave-stats]" JSON line per wave and appended to user://wave_stats.jsonl.

const LOG_PATH := "user://wave_stats.jsonl"
var arena: Node
var last: Dictionary = {} # the most recent finished wave
var _active := false
var _objective_start := 0
var _blood: Dictionary = {} # kind -> amount, summed over players
var _built: Dictionary = {} # defense kind -> count placed this build phase
var _reactions: Dictionary = {} # reaction id -> times it triggered this wave
var _thralls: Dictionary = {} # thrall kind -> raised this wave
var _snapshot_max := 0
var _snapshot_total := 0
var _snapshot_count := 0
var _physics_max := 0.0
var _physics_total := 0.0
var _physics_count := 0

## Build phase start: Blood spent on defenses counts toward the wave that follows.
func begin_build() -> void:
	_blood.clear()
	_built.clear()

func begin_wave() -> void:
	_active = true
	_objective_start = int(arena.objective.health)
	_reactions.clear()
	_thralls.clear()
	_snapshot_max = 0
	_snapshot_total = 0
	_snapshot_count = 0
	_physics_max = 0.0
	_physics_total = 0.0
	_physics_count = 0

func note_blood(kind: String, amount: float) -> void:
	if Session.is_host() and amount != 0.0: _blood[kind] = float(_blood.get(kind, 0.0)) + amount

func note_reaction(kind: String) -> void:
	if Session.is_host(): _reactions[kind] = int(_reactions.get(kind, 0)) + 1

func note_thrall(kind: String) -> void:
	if Session.is_host(): _thralls[kind] = int(_thralls.get(kind, 0)) + 1

func note_built(kind: String, change: int) -> void:
	if Session.is_host(): _built[kind] = int(_built.get(kind, 0)) + change

func note_snapshot(bytes: int) -> void:
	if not _active: return
	_snapshot_max = maxi(_snapshot_max, bytes)
	_snapshot_total += bytes
	_snapshot_count += 1

func sample_frame() -> void:
	if not _active: return
	var ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_physics_max = maxf(_physics_max, ms)
	_physics_total += ms
	_physics_count += 1

func finish(result: String) -> Dictionary:
	if not _active or not Session.is_host(): return {}
	_active = false
	var kills := {}
	var damage := {}
	var spawned := 0
	for enemy in arena.enemies.values():
		for source in enemy.damage_by: damage[source] = int(damage.get(source, 0)) + int(enemy.damage_by[source])
		if enemy.deaths <= 0: continue
		spawned += 1
		var source: String = enemy.killed_by if not enemy.killed_by.is_empty() else "other"
		kills[source] = int(kills.get(source, 0)) + 1
	var total_kills := 0
	for source in kills: total_kills += int(kills[source])
	var defense_kills := int(kills.get("ballista", 0)) + int(kills.get("trap", 0))
	var total_damage := 0
	for source in damage: total_damage += int(damage[source])
	var defense_damage := int(damage.get("ballista", 0)) + int(damage.get("trap", 0))
	var standing := 0
	for defense in arena.builder.placed.values():
		if defense.health > 0 and not defense.is_shield: standing += 1
	last = {
		"wave": arena.progression.wave,
		"result": result,
		"players": arena.actors.size(),
		"enemies": arena.progression.enemy_count,
		"composition": arena.progression.incoming_text(),
		"enemy_hp": arena.progression.scaled_health,
		"kills": kills,
		"defense_kill_share": snappedf(float(defense_kills) / maxf(1.0, total_kills), 0.01),
		"damage": damage,
		"defense_damage_share": snappedf(float(defense_damage) / maxf(1.0, total_damage), 0.01),
		"relic_damage": _objective_start - int(arena.objective.health),
		"relic_left": int(arena.objective.health),
		"seconds": snappedf(arena.round_elapsed, 0.1),
		"built": _built.duplicate(),
		"defenses_standing": standing,
		"blood": _rounded(_blood),
		"blood_now": _balances(),
		"relics": _relics_by_peer(), # retained for old logs
		"paths": _relics_by_peer(),
		"supplies": _rounded(_blood),
		"path_casts": arena.abilities.cast_counts.duplicate() if "cast_counts" in arena.abilities else {},
		"reactions": _reactions.duplicate(),
		"thralls_raised": _thralls.duplicate(),
		"snapshot_bytes_max": _snapshot_max,
		"snapshot_bytes_avg": _snapshot_total / maxi(1, _snapshot_count),
		"physics_ms_max": snappedf(_physics_max, 0.01),
		"physics_ms_avg": snappedf(_physics_total / maxf(1.0, _physics_count), 0.01),
	}
	var line := JSON.stringify(last)
	print("[wave-stats] ", line)
	var file := FileAccess.open(LOG_PATH, FileAccess.READ_WRITE if FileAccess.file_exists(LOG_PATH) else FileAccess.WRITE)
	if file:
		file.seek_end()
		file.store_line(line)
	return last

func _rounded(values: Dictionary) -> Dictionary:
	var out := {}
	for key in values: out[key] = roundi(float(values[key]))
	return out

func _balances() -> Dictionary:
	var out := {}
	# Each player's relic resource (Blood Essence or Souls).
	for peer in arena.actors: out[str(peer)] = roundi(float(arena.relic_for(peer).meter(peer).get("value", 0.0)))
	return out

func _relics_by_peer() -> Dictionary:
	var out := {}
	for peer in arena.actors: out[str(peer)] = arena.relic_id_for(peer)
	return out
