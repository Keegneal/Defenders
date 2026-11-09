extends Control
## Presentation only. All values come from the existing host-owned game state.
var arena: Node
var _slot_normal: StyleBoxFlat
var _slot_selected: StyleBoxFlat
@onready var content = $Margin/Content

func _ready() -> void:
	var ancestor := get_parent()
	while ancestor:
		if ancestor.has_node("Arena"):
			arena = ancestor.get_node("Arena")
			break
		ancestor = ancestor.get_parent()
	_slot_normal = content.get_node("Slot1").get_theme_stylebox("panel") as StyleBoxFlat
	_slot_selected = _slot_normal.duplicate() as StyleBoxFlat
	_slot_selected.border_color = Color("d8b46f")
	_slot_selected.bg_color = Color("353025")

func _process(_delta: float) -> void:
	if not arena or not is_visible_in_tree(): return
	var peer := multiplayer.get_unique_id()
	var actor = arena.actors.get(peer)
	var building: bool = arena.round_state == RoundState.BUILDING
	var alive: bool = actor != null and actor.health > 0
	content.get_node("Context").text = arena.level_name().split("/")[0].strip_edges().to_upper()
	content.get_node("Party").text = "%s  ·  %d defender%s" % [Session.transport, Session.players.size(), "" if Session.players.size() == 1 else "s"]
	content.get_node("RelicStatus").text = arena.relic_for(peer).hud_status(peer)
	content.get_node("ObjectiveHealth").text = "RELIC   %d / %d" % [arena.objective.health, arena.objective.max_health]
	content.get_node("RelicBar").max_value = arena.objective.max_health
	content.get_node("RelicBar").value = arena.objective.health
	content.get_node("ObjectiveHealth").modulate = Color("f08e81") if arena.objective.health < arena.objective.max_health * 0.25 else Color("a9dcf3")
	content.get_node("RoundStatus").text = ("BUILD  ·  " if building else "") + "WAVE %d / %d" % [arena.progression.wave, arena.wave_count]
	if building:
		var seconds := ceili(arena.build_remaining)
		content.get_node("WaveValue").text = "%02d:%02d" % [seconds / 60, seconds % 60]
		content.get_node("WaveDetails").text = "%d incoming  ·  %d-player wave" % [arena.progression.enemy_count, arena.progression.party_size]
	else:
		content.get_node("WaveValue").text = "%d remaining" % arena.enemy_wave.living_enemies()
		content.get_node("WaveDetails").text = "%d / %d deployed  ·  %d-player wave" % [arena.enemy_wave.spawned_enemies(), arena.progression.enemy_count, arena.progression.party_size]
	content.get_node("PlayerStatus").text = "HEALTH   %d / %d" % [actor.health, actor.stats.max_health] if alive else "DEFEATED"
	content.get_node("PlayerStatus").modulate = Color.WHITE if alive and actor.health >= 25 else Color("f08e81")
	content.get_node("PlayerBar").value = actor.health if actor else 0
	var count: int = arena.progression.picks.get(peer, []).size()
	content.get_node("UpgradeCount").text = ("%d Awakening%s  ·  Esc to review" % [count, "" if count == 1 else "s"]) if alive else "Rejoining the fight shortly…"
	for name in ["BuildPanel", "Slot1", "Slot2", "BuildStatus"]: content.get_node(name).visible = building
	content.get_node("Slot1").add_theme_stylebox_override("panel", _slot_selected if arena.builder.selected == "barricade" else _slot_normal)
	content.get_node("Slot2").add_theme_stylebox_override("panel", _slot_selected if arena.builder.selected == "ballista" else _slot_normal)
	var build_text := "%d / %d defenses  ·  X reclaim yours" % [arena.builder.placed.size(), arena.builder.LIMIT]
	var invalid := false
	if arena.builder.is_building():
		invalid = not arena.builder.placement_reason.is_empty()
		build_text = arena.builder.placement_reason if invalid else ("Placing…" if arena.builder._waiting else "Click to place")
		build_text += "\nR rotate  ·  Right click cancel"
	elif arena.builder._message_left > 0:
		build_text = arena.builder.message
	content.get_node("BuildStatus").text = build_text
	content.get_node("BuildStatus").modulate = Color("f08e81") if invalid else Color("b3becb")
	var target = arena.enemy_wave.nearest_enemy(actor.global_position, 6.0) if alive and not building else null
	for name in ["TargetPanel", "TargetStatus", "TargetBar"]: content.get_node(name).visible = target != null
	if target:
		content.get_node("TargetStatus").text = "%s   %d / %d" % [target.display_name.to_upper(), target.health, target.max_health]
		if target.bleed_remaining > 0.0: content.get_node("TargetStatus").text += " · BLEED"
		content.get_node("TargetBar").max_value = target.max_health
		content.get_node("TargetBar").value = target.health
	var remaining: float = maxf(0.0, float(arena.abilities.ready_at.get(peer, 0)) - arena.now()) if Session.is_host() else arena.abilities.client_cooldown
	var total: float = arena.progression.stats_for(peer).shockwave_cooldown
	content.get_node("AbilityStatus").text = "Unavailable" if not alive else ("Combat only" if building else ("Ready" if remaining <= 0 else "%.1f s" % remaining))
	content.get_node("AbilityStatus").modulate = Color("8ed7bb") if not building and remaining <= 0 else Color("b5a8cf")
	content.get_node("AbilityBar").value = 0.0 if building or not alive else clampf(1.0 - remaining / total, 0.0, 1.0)
	_update_blood_kit(peer, alive, building)
	content.get_node("ControlsHint").text = "WASD move  ·  Space jump  ·  1 / 2 build  ·  Esc menu" if building else "WASD move  ·  Space jump  ·  LMB attack  ·  Esc menu"
	$Reticle.visible = alive and (not building or arena.builder.is_building())
	$Reticle.text = "×" if arena.melee.hit_marker > 0 else "·"
	$Reticle.modulate = Color("ffdc96") if arena.melee.hit_marker > 0 else Color("d5dde7")

func _update_blood_kit(peer: int, alive: bool, building: bool) -> void:
	var relic = arena.relic_for(peer)
	var kit: bool = relic.id() == "blood"
	for name in ["BloodPanel", "BloodTitle", "BloodBar", "HarvestStatus", "OathStatus"]: content.get_node(name).visible = kit
	if not kit: return
	var amount: float = relic.blood_for(peer)
	content.get_node("BloodTitle").text = "BLOOD   %d / %d" % [roundi(amount), roundi(relic.MAX_BLOOD)]
	content.get_node("BloodBar").value = amount
	var cooldown: float = relic.harvest_cooldown(peer)
	var harvest_ready: bool = alive and not building and cooldown <= 0.0
	content.get_node("HarvestStatus").text = "RMB   Red Harvest  ·  " + ("Combat only" if building else ("Ready" if harvest_ready else ("%.1f s" % cooldown if alive else "Unavailable")))
	content.get_node("HarvestStatus").modulate = Color("8ed7bb") if harvest_ready else Color("b5a8cf")
	var oath_ready: bool = alive and not building and amount >= relic.OATH_COST
	content.get_node("OathStatus").text = relic.feedback if not relic.feedback.is_empty() else "E   Blood Oath  ·  %d Blood" % roundi(relic.OATH_COST)
	content.get_node("OathStatus").modulate = Color("f08e81") if not relic.feedback.is_empty() else (Color("8ed7bb") if oath_ready else Color("b5a8cf"))
