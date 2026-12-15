extends Control
## Presentation only. All values come from the existing host-owned game state.
var arena: Node
var _slot_normal: StyleBoxFlat
var _slot_selected: StyleBoxFlat
var _banner_left := 0.0
## The drawn dark-fantasy HUD (scripts/ui/combat_hud.gd). F3 switches back to the boxed panels.
var modern := true
var _combat_hud: Control
const CLASSIC_NODES := ["RelicPanel", "WavePanel", "PlayerPanel", "AbilityPanel", "BloodPanel", "TargetPanel", "Context", "Party", "RelicStatus", "ObjectiveHealth", "RelicBar", "RoundStatus", "WaveValue", "WaveDetails", "PlayerStatus", "PlayerBar", "UpgradeCount", "AbilityTitle", "AbilityStatus", "AbilityBar", "TargetStatus", "TargetBar", "BloodTitle", "BloodBar", "HarvestStatus", "OathStatus", "ChargeStatus", "TideStatus", "TideMarker", "UpgradeList", "CovenantStatus"]
var _last_state := ""
var _last_wave := 0
var _help_forced := false # Esc menu aside, H toggles the controls panel.
var _help_shown := true
const Path = preload("res://scripts/warrior_path.gd")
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
	content.get_node("HelpText").text = ""
	_combat_hud = preload("res://scripts/ui/combat_hud.gd").new()
	_combat_hud.name = "CombatHud"
	_combat_hud.arena = arena
	add_child(_combat_hud)
	move_child(_combat_hud, 0)
	content.get_node("Banner").add_theme_font_override("font", _combat_hud.title_font)
	for path in ["Slot1/Text", "Slot2/Text"]: content.get_node(path).add_theme_font_override("font", _combat_hud.title_font)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3 and Session.started:
		modern = not modern
		if not modern:
			for item in CLASSIC_NODES: content.get_node(item).visible = true
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_H and Session.started:
		_help_forced = true
		_help_shown = not content.get_node("HelpPanel").visible
		get_viewport().set_input_as_handled()

func _update_banner(delta: float) -> void:
	var state: String = arena.round_state
	var wave: int = arena.progression.wave
	if state != _last_state or wave != _last_wave:
		var text := ""
		if state == RoundState.BUILDING: text = "WAVE %d / %d  ·  BUILD YOUR DEFENSES" % [wave, arena.wave_count]
		elif state == RoundState.DEFENDING: text = "WAVE %d  ·  DEFEND THE RELIC" % wave
		elif state == RoundState.DRAFTING: text = "WAVE %d CLEARED" % wave
		elif state == RoundState.CLEARED: text = "RELIC DEFENDED  ·  ALL %d WAVES CLEARED" % arena.wave_count
		elif state == RoundState.LOST: text = "THE RELIC HAS FALLEN"
		if not text.is_empty():
			content.get_node("Banner").text = text
			_banner_left = 3.0
		_last_state = state
		_last_wave = wave
	_banner_left = maxf(0.0, _banner_left - delta)
	var banner = content.get_node("Banner")
	var banner_size := 24 if modern else 38
	if banner.get_theme_font_size("font_size") != banner_size:
		banner.offset_top = 0 if modern else 210
		banner.offset_bottom = 76 if modern else 290
		banner.add_theme_font_size_override("font_size", banner_size)
	banner.visible = _banner_left > 0.0
	banner.modulate.a = clampf(_banner_left / 0.6, 0.0, 1.0)

func _process(delta: float) -> void:
	if not arena or not is_visible_in_tree(): return
	_update_banner(delta)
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
	var noun := "upgrade" if arena.is_trial() else "Awakening"
	content.get_node("UpgradeCount").text = ("%d %s%s  ·  H controls" % [count, noun, "" if count == 1 else "s"]) if alive else "Rejoining the fight shortly…"
	# The controls panel opens during the first build phase until the player hides it.
	var help_visible: bool = _help_shown if _help_forced else (building and arena.progression.wave == 1)
	content.get_node("HelpPanel").visible = help_visible
	content.get_node("HelpText").visible = help_visible
	for name in ["BuildPanel", "Slot1", "Slot2", "BuildStatus"]: content.get_node(name).visible = building and not modern
	content.get_node("Slot1").add_theme_stylebox_override("panel", _slot_selected if arena.builder.selected == "barricade" else _slot_normal)
	content.get_node("Slot2").add_theme_stylebox_override("panel", _slot_selected if arena.builder.selected == "ballista" else _slot_normal)
	# Warrior Trial: each slot shows its supply cost and dims when the player can't afford it.
	var purse: float = arena.relic_for(peer).balance(peer)
	for entry in [["Slot1", "1   BARRICADE", "barricade"], ["Slot2", "2   BALLISTA", "ballista"]]:
		var cost: int = arena.builder.cost_of(entry[2])
		content.get_node(entry[0] + "/Text").text = entry[1] + ("   ◆ %d" % cost if cost > 0 else "")
		content.get_node(entry[0]).modulate = Color(1, 1, 1, 1) if purse >= cost else Color(1, 0.6, 0.6, 0.55)
	var build_text := "%d / %d defenses  ·  X reclaim yours" % [arena.builder.placed.size(), arena.builder.LIMIT]
	var invalid := false
	if arena.builder.is_building():
		invalid = not arena.builder.placement_reason.is_empty()
		build_text = arena.builder.placement_reason if invalid else ("Placing…" if arena.builder._waiting else ("Click to place" if arena.builder.zone_hint.is_empty() else "Click to place  ·  " + arena.builder.zone_hint))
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
	var remaining: float = arena.abilities.cooldown(peer)
	var path: Dictionary = Path.PATHS.get(arena.relic_id_for(peer), Path.PATHS.knight)
	var total: float = path.cooldown
	content.get_node("AbilityTitle").text = "Q   " + path.skill.to_upper()
	content.get_node("AbilityStatus").text = "Unavailable" if not alive else ("Combat only" if building else ("Ready" if remaining <= 0 else "%.1f s" % remaining))
	content.get_node("AbilityStatus").modulate = Color("8ed7bb") if not building and remaining <= 0 else Color("b5a8cf")
	content.get_node("AbilityBar").value = 0.0 if building or not alive else clampf(1.0 - remaining / total, 0.0, 1.0)
	for n in ["BloodPanel","BloodTitle","BloodBar","HarvestStatus","OathStatus","ChargeStatus","TideStatus","TideMarker","UpgradeList","CovenantStatus"]:
		content.get_node(n).visible = false
	var build_keys := "3 Spike Trap    4 Tar Pit" if arena.is_trial() else "BUILD   /   free"
	if arena.is_trial():
		content.get_node("UpgradeCount").text = "%d supplies   ·   H controls" % int(purse)
	content.get_node("HelpText").text = """WARRIOR   /   %s
LMB   Sword combo
SHIFT   Charge through enemies

Q   %s   /   %ds
%s

%s

1 Barricade   2 Ballista   R Rotate
%s
X Reclaim   G Start wave (host)
H Hide controls""" % [path.title.to_upper(), path.skill, int(total), path.action, path.passive, build_keys]
	var hint := "LMB  Attack   ·   Q  %s   ·   Shift  Charge   ·   H  Controls" % path.skill
	if building and arena.is_trial():
		hint = "1 Barricade   2 Ballista   3 Spike Trap   4 Tar Pit   ·   R Rotate   X Reclaim   H Controls"
	if arena.builder.field_enabled():
		content.get_node("HelpText").text = """WARRIOR   /   %s
LMB   Sword combo
SHIFT   Charge     Q   %s

FIELD WORK   /   %d supplies
1 Wall   2 Ballista   3 Spikes   4 Tar
R Repair wall or rotate placement
LMB Start    Right click Cancel
Stay within 8 m for 2 seconds.
Damage interrupts work.

H Hide controls""" % [path.title.to_upper(),path.skill,int(purse)]
		hint = "1 Wall   2 Ballista   3 Spikes   4 Tar   R Repair   ·   %d supplies   ·   H Controls" % int(purse)
		if arena.builder.is_building():
			hint = "Right click to cancel   ·   " + ("Working…" if arena.builder.working else ("LMB Confirm" if arena.builder.placement_reason.is_empty() else arena.builder.placement_reason))
		elif arena.builder._message_left>0: hint = arena.builder.message
	if building and not arena.is_trial(): hint = "WASD move  ·  1 / 2 build  ·  " + ("G start wave  ·  " if Session.is_host() else "") + "H controls  ·  Esc menu"
	elif not arena.abilities.feedback.is_empty(): hint = arena.abilities.feedback
	content.get_node("ControlsHint").text = hint
	_combat_hud.visible = modern
	if modern:
		for name in CLASSIC_NODES: content.get_node(name).visible = false
		content.get_node("ControlsHint").visible = false
		_combat_hud.build_message = build_text
		_combat_hud.invalid_build = invalid
	else:
		content.get_node("ControlsHint").visible = true
	$Reticle.visible = alive and (not building or arena.builder.is_building())
	$Reticle.text = "×" if arena.melee.hit_marker > 0 else "·"
	$Reticle.modulate = Color("ffdc96") if arena.melee.hit_marker > 0 else Color("d5dde7")
