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
const HELP := """KNIGHT + BLOOD RELIC
LMB   Sword combo (hits Bleed)
RMB   Crimson Sweep: wide arc, +75% vs bleeding
E   Blood Oath (30 Essence): empower the nearest defense
SHIFT   Sanguine Charge: dash through enemies
R   Blood Tide (50+ Essence, spends all): you hit 50% harder; nearby ballistas fire 2× and barricades heal and take half damage
Q   Shockwave

Bleeding enemies that die drop red Essence motes: walk over them.

BUILD PHASE  (Blood Trial: defenses cost Essence)
1 / 2   Barricade 15 / Ballista 30  ·  R rotate
X   reclaim  ·  G start the wave now
H   hide this panel"""
const DEATH_HELP := """KNIGHT + DEATH RELIC
LMB   Sword combo (hits Doom)
RMB   Raise Dead: fresh corpses near you rise as Thralls
E   Haunt (25 Souls): enemies dying near the nearest defense rise as Thralls
Q   Shockwave

Enemies that die carrying any mark (Doom, or an ally's Bleed) drop green Souls.
With a Blood ally: bleeding enemies dying near your defenses or Thralls rise as Blood Thralls.

BUILD PHASE  (Relic Trial: defenses cost Souls)
1 / 2   Barricade 15 / Ballista 30  ·  R rotate
X   reclaim  ·  G start the wave now
H   hide this panel"""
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
	content.get_node("HelpText").text = HELP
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
	for name in ["BuildPanel", "Slot1", "Slot2", "BuildStatus"]: content.get_node(name).visible = building
	content.get_node("Slot1").add_theme_stylebox_override("panel", _slot_selected if arena.builder.selected == "barricade" else _slot_normal)
	content.get_node("Slot2").add_theme_stylebox_override("panel", _slot_selected if arena.builder.selected == "ballista" else _slot_normal)
	# Blood Trial: each slot shows its Essence cost and dims when the player can't afford it.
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
	var remaining: float = maxf(0.0, float(arena.abilities.ready_at.get(peer, 0)) - arena.now()) if Session.is_host() else arena.abilities.client_cooldown
	var total: float = arena.progression.stats_for(peer).shockwave_cooldown
	content.get_node("AbilityStatus").text = "Unavailable" if not alive else ("Combat only" if building else ("Ready" if remaining <= 0 else "%.1f s" % remaining))
	content.get_node("AbilityStatus").modulate = Color("8ed7bb") if not building and remaining <= 0 else Color("b5a8cf")
	content.get_node("AbilityBar").value = 0.0 if building or not alive else clampf(1.0 - remaining / total, 0.0, 1.0)
	_update_blood_kit(peer, alive, building)
	var death: bool = arena.relic_id_for(multiplayer.get_unique_id()) == "death"
	content.get_node("HelpText").text = DEATH_HELP if death else HELP
	content.get_node("ControlsHint").text = "LMB attack  ·  RMB raise dead  ·  E haunt  ·  Q shockwave  ·  H controls" if death and not building else ("WASD move  ·  1 / 2 build  ·  G start wave  ·  H controls  ·  Esc menu" if Session.is_host() else "WASD move  ·  1 / 2 build  ·  H controls  ·  Esc menu") if building else "LMB attack  ·  RMB sweep  ·  E oath  ·  Shift charge  ·  R tide  ·  Q shockwave  ·  H controls"
	_combat_hud.visible = modern
	if modern:
		for name in CLASSIC_NODES: content.get_node(name).visible = false
		content.get_node("ControlsHint").visible = building
	else:
		content.get_node("ControlsHint").visible = true
	$Reticle.visible = alive and (not building or arena.builder.is_building())
	$Reticle.text = "×" if arena.melee.hit_marker > 0 else "·"
	$Reticle.modulate = Color("ffdc96") if arena.melee.hit_marker > 0 else Color("d5dde7")

func _update_blood_kit(peer: int, alive: bool, building: bool) -> void:
	var relic = arena.relic_for(peer)
	var kit: bool = relic.id() == "blood"
	for name in ["BloodPanel", "BloodTitle", "BloodBar", "HarvestStatus", "OathStatus", "ChargeStatus", "TideStatus", "TideMarker", "UpgradeList", "CovenantStatus"]: content.get_node(name).visible = kit
	if not kit: return
	var ready := Color("8ed7bb")
	var waiting := Color("b5a8cf")
	var amount: float = relic.blood_for(peer)
	var tide: float = relic.tide_for(peer)
	content.get_node("BloodTitle").text = ("BLOOD TIDE   %.1f s" % tide) if tide > 0.0 else "BLOOD ESSENCE   %d / %d" % [roundi(amount), roundi(relic.MAX_BLOOD)]
	content.get_node("BloodBar").value = tide / (relic.TIDE_BASE + relic.TIDE_BONUS) * relic.MAX_BLOOD if tide > 0.0 else amount
	var cooldown: float = relic.harvest_cooldown(peer)
	var harvest_ready: bool = alive and not building and cooldown <= 0.0
	content.get_node("HarvestStatus").text = "RMB   Crimson Sweep  ·  " + ("Combat only" if building else ("Ready" if harvest_ready else ("%.1f s" % cooldown if alive else "Unavailable")))
	content.get_node("HarvestStatus").modulate = ready if harvest_ready else waiting
	var oath_ready: bool = alive and not building and amount >= relic.OATH_COST
	content.get_node("OathStatus").text = relic.feedback if not relic.feedback.is_empty() else "E   Blood Oath  ·  %d Essence" % roundi(relic.OATH_COST)
	content.get_node("OathStatus").modulate = Color("f08e81") if not relic.feedback.is_empty() else (ready if oath_ready else waiting)
	var actor = arena.actors.get(peer)
	var charge: float = actor.charge_cooldown if actor else 0.0
	var charge_ready: bool = alive and not building and charge <= 0.0
	content.get_node("ChargeStatus").text = "SHIFT   Sanguine Charge  ·  " + ("Combat only" if building else ("Ready" if charge_ready else ("%.1f s" % charge if alive else "Unavailable")))
	content.get_node("ChargeStatus").modulate = ready if charge_ready else waiting
	var tide_ready: bool = alive and not building and tide <= 0.0 and amount >= relic.TIDE_MIN
	var tide_text := "R   Blood Tide  ·  "
	if tide > 0.0: tide_text += "ACTIVE  ·  +50% damage"
	elif building: tide_text += "Combat only"
	elif tide_ready: tide_text += "READY  ·  spends %d Essence" % roundi(amount)
	else: tide_text += "needs %d Essence" % roundi(relic.TIDE_MIN)
	content.get_node("TideStatus").text = tide_text
	content.get_node("TideStatus").modulate = Color("ffdc96") if tide > 0.0 or tide_ready else waiting
	var picks: Array = arena.progression.picks.get(peer, [])
	var names: Array[String] = []
	for card in picks: names.append(CardCatalog.title(str(card)))
	content.get_node("UpgradeList").text = "Upgrades: " + (", ".join(names) if not names.is_empty() else "none yet (choose after each wave)")
	var knight := picks.any(func(card): return CardCatalog.side(str(card)) == "knight")
	var defense := picks.any(func(card): return CardCatalog.side(str(card)) == "defense")
	var covenant := knight and defense
	content.get_node("CovenantStatus").text = ("◆ BLOOD COVENANT ACTIVE  ·  defenses +75% vs bleeding, their bleeding kills drop extra Essence") if covenant else "Covenant: Knight upgrade %s  ·  Defense upgrade %s" % ["✓" if knight else "✗", "✓" if defense else "✗"]
	content.get_node("CovenantStatus").modulate = Color("ffb36b") if covenant else Color("9aa3ad")
	if not arena.is_trial() and picks.is_empty():
		content.get_node("UpgradeList").text = ""
		content.get_node("CovenantStatus").text = ""
