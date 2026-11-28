extends Node
## Combat sandbox: open scenes/test_scenes/combat_sandbox.tscn and press F6 (Run Current Scene).
## Starts a solo Blood Trial straight into combat that never ends, then spawns whatever you
## want to fight. Dev tool only: it drives the normal game through its host-side state.
##
##   3  skeleton pack (5) that walks at you      4  training dummy (stands still, harmless)
##   5  fill Essence to 100                       6  reset every cooldown
##   7  god mode on/off                           8  clear all enemies
##   9  free kill zone (ballista + barricade)     0  all relic upgrades on/off
##   -  switch relic (Blood / Death)              Backspace  hide this panel

const MAIN := preload("res://scenes/main.tscn")
const PACK_SIZE := 5
const DUMMY_HEALTH := 1000
const WINDOW := 5.0 # seconds of damage shown in the panel

var arena: Node
var god_mode := true
var upgrades := false
var _anchor: Node # one enemy that never deploys, so the wave never counts as cleared
var _defaults := {} # enemy name -> stats to restore when a dummy is reused
var _dummies := {} # enemy name -> true while it is a training dummy
var _seen := {} # enemy name -> {source: damage already counted}
var _hits: Array = [] # [time, source, amount]
var _panel: Label
var _ready_to_play := false
var _last := ""
var _last_until := 0.0

func _say(text: String) -> void:
	_last = text
	_last_until = Time.get_ticks_msec() * 0.001 + 2.5

func _ready() -> void:
	var main := MAIN.instantiate()
	add_child(main)
	arena = main.get_node("Arena")
	_build_panel()
	call_deferred("_start")

func _start() -> void:
	Session.player_name = "Sandbox"
	Session.scenario = "trial"
	Session.host_local(Session.DEFAULT_PORT, true)
	Session.start_match()
	await get_tree().physics_frame
	# Hold every enemy back, keep one in reserve forever, and go straight to combat.
	for enemy in arena.enemies.values():
		_defaults[str(enemy.name)] = {"speed": enemy.move_speed, "player": enemy.player_damage, "defense": enemy.defense_damage, "attack": enemy.attack_damage}
		enemy.start_delay = 1.0e9
		if _anchor == null:
			_anchor = enemy
			continue
		enemy.health = 0
		enemy.active = false
		enemy.update_collision()
	arena.skip_build()
	await get_tree().physics_frame
	_ready_to_play = true
	_say("Combat sandbox: 3 pack · 4 dummy · Backspace hides the key list")

func _physics_process(_delta: float) -> void:
	if not _ready_to_play or not Session.started: return
	# Nothing ends the round: the relic can't fall and the reserve enemy never deploys.
	arena.objective.health = arena.objective.max_health if "max_health" in arena.objective else 900
	if god_mode:
		var own = arena.actors.get(multiplayer.get_unique_id())
		if own and own.health > 0: own.set_health(own.stats.max_health)
	for name in _dummies:
		var dummy = arena.enemies[name]
		if dummy.health > 0: dummy.cooldown = 99.0 # never swings
	_track_damage()

func _unhandled_input(event: InputEvent) -> void:
	if not _ready_to_play or not (event is InputEventKey) or not event.pressed or event.echo: return
	match event.physical_keycode:
		KEY_3: _spawn_pack()
		KEY_4: _spawn_dummy()
		KEY_5: _fill_essence()
		KEY_6: _reset_cooldowns()
		KEY_7:
			god_mode = not god_mode
			_say("God mode " + ("on" if god_mode else "off"))
		KEY_8: _clear_enemies()
		KEY_9: _place_defenses()
		KEY_0: _toggle_upgrades()
		KEY_MINUS: _switch_relic()
		KEY_BACKSPACE: _panel.visible = not _panel.visible
		_: return
	get_viewport().set_input_as_handled()

# --- Spawning -------------------------------------------------------------

func _player() -> Node3D:
	return arena.actors.get(multiplayer.get_unique_id())

func _ahead(distance: float, side: float = 0.0) -> Vector3:
	var own := _player()
	var yaw: float = arena.player_camera.yaw + PI
	var forward := Vector3(sin(yaw), 0, cos(yaw))
	var right := Vector3(forward.z, 0, -forward.x)
	var p: Vector3 = own.global_position + forward * distance + right * side
	var h: float = arena.builder._terrain_height(p)
	if is_finite(h): p.y = h + 0.05
	return p

func _free_enemy() -> Node:
	# Undeployed enemies first, then the corpses that have been down the longest.
	var fallback: Node = null
	for enemy in arena.enemies.values():
		if enemy == _anchor: continue
		if not enemy.active: return enemy
		if enemy.health <= 0 and fallback == null: fallback = enemy
	return fallback

func _deploy(enemy: Node, at: Vector3, dummy: bool) -> void:
	var name := str(enemy.name)
	var stats: Dictionary = _defaults[name]
	enemy.max_health = DUMMY_HEALTH if dummy else arena.progression.scaled_health
	enemy.move_speed = 0.0 if dummy else stats.speed
	enemy.player_damage = 0 if dummy else stats.player
	enemy.defense_damage = 0 if dummy else stats.defense
	enemy.attack_damage = 0 if dummy else stats.attack
	enemy.reset_for_round()
	enemy.global_position = at
	enemy.reset_interpolation()
	# Walkers head straight for where you stand, then on to the relic.
	enemy.route_points = PackedVector3Array([at, _player().global_position, arena.objective.global_position])
	enemy.waypoint = 1
	enemy.start_delay = 0.0
	enemy.active = true
	enemy.update_collision()
	enemy.face(_player().global_position)
	_seen[name] = {}
	if dummy: _dummies[name] = true
	else: _dummies.erase(name)

func _spawn_pack() -> void:
	var spawned := 0
	for i in range(PACK_SIZE):
		var enemy := _free_enemy()
		if enemy == null: break
		_deploy(enemy, _ahead(14.0 + (i / 3) * 1.5, (i % 3 - 1) * 1.6), false)
		spawned += 1
	_say("Spawned %d skeletons" % spawned)

func _spawn_dummy() -> void:
	var enemy := _free_enemy()
	if enemy == null: return
	_deploy(enemy, _ahead(3.5), true)
	_say("Training dummy: %d health, never attacks" % DUMMY_HEALTH)

func _clear_enemies() -> void:
	for enemy in arena.enemies.values():
		if enemy == _anchor: continue
		enemy.health = 0
		enemy.active = false
		enemy.bleed_remaining = 0.0
		enemy.update_collision()
	_dummies.clear()
	arena.relic_by_id("blood").wounds.clear()
	arena.relic_by_id("blood").motes.clear()
	arena.relic_by_id("death").wisps.clear()
	arena.relic_by_id("death").corpses.clear()
	arena.thralls.clear()
	_say("Cleared")

# --- Player tools ---------------------------------------------------------

func _fill_essence() -> void:
	var peer := multiplayer.get_unique_id()
	var relic = arena.relic_for(peer)
	if relic.id() == "death": relic.souls[peer] = relic.MAX_SOULS
	else: relic.blood[peer] = relic.MAX_BLOOD
	_say(str(relic.meter(peer).name).capitalize() + " full")

func _reset_cooldowns() -> void:
	var peer := multiplayer.get_unique_id()
	arena.relic_by_id("blood").harvest_ready.erase(peer)
	arena.relic_by_id("death").raise_ready.erase(peer)
	arena.abilities.ready_at.erase(peer)
	var own := _player()
	own.charge_cooldown = 0.0
	_say("Cooldowns reset")

func _place_defenses() -> void:
	var own := _player()
	var yaw: float = wrapf(arena.player_camera.yaw + PI, -PI, PI) # facing where you look
	var id := "Sandbox%d" % Time.get_ticks_msec()
	# A kill zone: a ballista beside you aimed ahead, a barricade across the path in its arc.
	# Spawned directly: the sandbox skips the build phase and its Essence costs.
	arena.builder._spawn(id + "A", "ballista", _ahead(2.0, -3.0), yaw, own.peer_id)
	arena.builder._spawn(id + "B", "barricade", _ahead(9.0, 0.0), yaw, own.peer_id)
	_say("Kill zone placed")

func _toggle_upgrades() -> void:
	var peer := multiplayer.get_unique_id()
	upgrades = not upgrades
	var relic_id: String = arena.relic_id_for(peer)
	arena.progression.picks[peer] = CardCatalog.upgrade_cards(relic_id) if upgrades else []
	arena.progression.apply_upgrades()
	_say("All %s upgrades " % relic_id.capitalize() + ("on" if upgrades else "off"))

## Solo only: swap the equipped relic mid-session. Upgrades reset; the new meter starts full.
func _switch_relic() -> void:
	var peer := multiplayer.get_unique_id()
	var next := "death" if arena.relic_id_for(peer) == "blood" else "blood"
	Session.relic = next
	if Session.players.has(peer): Session.players[peer].relic = next
	upgrades = false
	arena.progression.picks[peer] = []
	arena.progression.apply_upgrades()
	_fill_essence()
	_say("Relic: " + next.capitalize())

# --- Damage readout -------------------------------------------------------

func _track_damage() -> void:
	var now: float = arena.now()
	for enemy in arena.enemies.values():
		var name := str(enemy.name)
		var seen: Dictionary = _seen.get(name, {})
		for source in enemy.damage_by:
			var total := int(enemy.damage_by[source])
			var change := total - int(seen.get(source, 0))
			if change > 0: _hits.append([now, source, change])
			seen[source] = total
		_seen[name] = seen
	while not _hits.is_empty() and now - float(_hits[0][0]) > WINDOW: _hits.pop_front()

func _process(_delta: float) -> void:
	if not _panel.visible: return
	var by := {}
	var total := 0
	for hit in _hits:
		by[hit[1]] = int(by.get(hit[1], 0)) + int(hit[2])
		total += int(hit[2])
	var parts: Array[String] = []
	for source in by: parts.append("%s %d" % [source, by[source]])
	var alive := 0
	for enemy in arena.enemies.values():
		if enemy != _anchor and enemy.active and enemy.health > 0: alive += 1
	_panel.text = """COMBAT SANDBOX
3  skeleton pack      4  training dummy
5  fill Essence        6  reset cooldowns
7  god mode: %s
8  clear enemies      9  kill zone
0  all upgrades: %s
-  relic: %s
Backspace  hide
%s
Enemies up: %d
Damage, last %ds: %d  (%.0f per second)
%s""" % ["ON" if god_mode else "off", "ON" if upgrades else "off", arena.relic_id_for(multiplayer.get_unique_id()).capitalize(), _last if Time.get_ticks_msec() * 0.001 < _last_until else "", alive, int(WINDOW), total, total / WINDOW, "  ·  ".join(parts) if not parts.is_empty() else "—"]

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_panel = Label.new()
	_panel.position = Vector2(-330, 96)
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.add_theme_font_size_override("font_size", 14)
	_panel.add_theme_color_override("font_color", Color("eadfc8"))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.055, 0.047, 0.86)
	box.border_color = Color("5e4a32")
	box.set_border_width_all(1)
	box.border_width_top = 2
	box.border_color = Color("b48a4f")
	box.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("normal", box)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_panel)
