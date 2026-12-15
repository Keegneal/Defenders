extends Node3D
## Fixed-rate host simulation with sequenced input, client replay, and snapshots.
const PLAYER_SCENE = preload("res://scenes/actors/player.tscn")
const DamageNumber = preload("res://scripts/damage_number.gd")
## Warrior presets share the loadout hooks with the legacy kits used by tests and Bleed.
const WarriorPath = preload("res://scripts/warrior_path.gd")
const RELIC_SCRIPTS := {
	"blood": preload("res://scripts/relics/blood_relic.gd"),
	"death": preload("res://scripts/relics/death_relic.gd"),
}
@export_group("Wave test")
@export_range(1,8,1) var wave_count := 5
@export_range(0.0,120.0,1.0) var build_duration := 60.0
@export_range(1,100,1) var wave_size := 50
@export_range(1,8,1) var spawn_batch_size := 4
@export_range(0.5,20.0,0.1) var spawn_batch_interval := 5.6
@export var enemy_speed := 2.0
@export_range(1,1000,1) var enemy_health := 120
@export_range(0.0,1.0,0.05) var player_hit_grace := 0.4
@export var enemy_scene: PackedScene = preload("res://scenes/actors/bean_enemy.tscn")
@export_group("Co-op scaling")
@export var scale_with_players := true
@export_range(0.0,1.0,0.05) var extra_player_enemies := 0.4
@export_range(0.0,1.0,0.05) var extra_player_health := 0.1
@export_range(0.0,0.15,0.01) var extra_player_spawn_reduction := 0.08
@export_group("Warrior Trial")
## Applied by the host when a run starts with Session.scenario == "trial".
@export_range(1,8,1) var trial_wave_count := 3
## Solo enemy count per wave; co-op adds the usual extra-player share (capped by the enemy pool).
@export var trial_wave_sizes := PackedInt32Array([30, 50, 80])
## Enemies arrive in surges split across both lanes instead of a steady trickle.
@export var trial_surge_sizes := PackedInt32Array([10, 14, 18])
@export_range(1.0,60.0,0.5) var trial_surge_gap := 15.0 # seconds between surges
@export_range(0.1,5.0,0.1) var trial_surge_spacing := 0.8 # seconds between pairs inside a surge
@export_range(0.0,120.0,1.0) var trial_build_duration := 40.0
@export var trial_lanes := PackedStringArray(["MillLane", "OrchardLane"])
@export_subgroup("Construction supplies")
@export_range(0,100,1) var trial_wave_supplies := 30
## Preserve the original exported starting budget and placement costs.
@export_range(0,100,1) var trial_start_blood := 60 # once per run
@export_range(0,100,1) var trial_prep_floor := 30 # later build phases lift lower balances to this
@export_range(0,100,1) var trial_barricade_cost := 15
@export_range(0,100,1) var trial_ballista_cost := 30
@export_range(0,100,1) var trial_spike_cost := 20
@export_range(0,100,1) var trial_tar_cost := 15
@export_range(1.0,50.0,0.5) var trial_mote_value := 5.0 # Essence per mote (classic mode keeps 10)
var _siege_settings := {}

@onready var builder = $DefenseBuilder
var abilities: Node3D
var progression: Node
var relics: Dictionary = {} # relic id -> Relic
var thralls: Node
var reactions: Node
var melee: MeleeSystem
var actors: Dictionary = {}
var enemy_wave: EnemyWave
var enemies: Dictionary:
	get: return enemy_wave.enemies
var traps: Dictionary = {}
var objective: StaticBody3D
var round_state := RoundState.READY
var round_serial := 0
var round_elapsed := 0.0
var build_remaining := 0.0
var _round_started_at := 0.0
var overview: Camera3D
var player_camera: PlayerCameraController
var command_buffer: CommandBuffer
var wave_stats: WaveStats
var _hurt_until: Dictionary = {}
var _respawns: Dictionary = {}
var _snapshot_tick := 0
var _received_tick := -1
var _latest_snapshot: Dictionary = {}
var _ticks := 0
var _now := 0.0

func _ready() -> void:
	player_camera = PlayerCameraController.new()
	player_camera.name = "PlayerCameraController"
	add_child(player_camera)
	command_buffer = CommandBuffer.new()
	command_buffer.name = "CommandBuffer"
	command_buffer.arena = self
	add_child(command_buffer)
	abilities = preload("res://scripts/warrior_abilities.gd").new()
	abilities.name="Abilities"
	add_child(abilities)
	progression = preload("res://scripts/run_progression.gd").new()
	progression.name = "RunProgression"
	add_child(progression)
	for key in WarriorPath.PATHS:
		var path = WarriorPath.new(key)
		path.name = str(key).to_pascal_case() + "Path"
		add_child(path)
		relics[key] = path
	for relic_id in RELIC_SCRIPTS:
		var relic: Relic = RELIC_SCRIPTS[relic_id].new()
		relic.name = str(relic_id).capitalize() + "Relic"
		add_child(relic)
		relics[relic_id] = relic
	thralls = preload("res://scripts/relics/thralls.gd").new()
	thralls.name = "Thralls"
	thralls.arena = self
	add_child(thralls)
	reactions = preload("res://scripts/relics/reactions.gd").new()
	reactions.name = "Reactions"
	reactions.arena = self
	add_child(reactions)
	melee = MeleeSystem.new()
	melee.name = "MeleeSystem"
	melee.arena = self
	melee.strike.connect(_on_melee_hit)
	add_child(melee)
	overview = get_node("Courtyard/Overview")
	objective = $Courtyard/DefenseCore
	enemy_wave = EnemyWave.new()
	enemy_wave.name = "EnemyWave"
	enemy_wave.arena = self
	add_child(enemy_wave)
	wave_stats = WaveStats.new()
	wave_stats.name = "WaveStats"
	wave_stats.arena = self
	add_child(wave_stats)
	enemy_wave.prepare($Courtyard/Routes.get_children(), $Enemies, _on_enemy_struck)
	for enemy in enemies.values(): enemy.died.connect(_on_enemy_died)
	_siege_settings = {"wave_count": wave_count, "wave_size": wave_size, "build_duration": build_duration}
	_collect_traps()
	Session.changed.connect(_sync_roster)
	Session.match_started.connect(_begin)
	Session.ended.connect(_reset)

func can_move() -> bool:
	return round_state == RoundState.BUILDING or round_state == RoundState.DEFENDING

func _begin_wave() -> void:
	if not Session.is_host() or round_state != RoundState.BUILDING: return
	round_state = RoundState.DEFENDING
	build_remaining = 0.0
	round_elapsed = 0.0
	_round_started_at = _now
	builder.cancel()
	melee.reset_local()
	wave_stats.begin_wave()

func _collect_traps() -> void:
	traps.clear()
	for trap in get_tree().get_nodes_in_group("defense_traps"):
		if $Courtyard.is_ancestor_of(trap):
			traps[str($Courtyard.get_path_to(trap))] = trap
			if not trap.struck.is_connected(report_trap_hit): trap.struck.connect(report_trap_hit)

func _on_enemy_struck(actor: CharacterBody3D, amount: int) -> void:
	# Shared per-victim grace prevents a crowd dealing fifty hits in one tick.
	if not Session.is_host() or round_state != RoundState.DEFENDING or actor.health <= 0: return
	var id: int = actor.peer_id
	if actors.get(id) != actor or _now < float(_hurt_until.get(id,-1.0)): return
	_hurt_until[id] = _now + player_hit_grace
	actor.set_health(actor.health-maxi(0,amount))
	if amount > 0: builder.interrupt(id)

## The relic a player has equipped: their lobby entry, or this machine's own choice.
## Peer 0 (traps, unknown sources) falls back to the local choice.
func relic_id_for(peer: int) -> String:
	var entry: Dictionary = Session.players.get(peer, {})
	var relic_id := str(entry.get("relic", Session.relic if peer == 0 or peer == multiplayer.get_unique_id() else "knight"))
	return relic_id if relics.has(relic_id) else "knight"

func relic_for(peer: int) -> Relic:
	return relics[relic_id_for(peer)]

func relic_by_id(relic_id: String) -> Relic:
	return relics.get(relic_id)

## Relic ids equipped by connected players.
func party_relics() -> Array:
	var out: Array = []
	for peer in actors:
		var relic_id := relic_id_for(peer)
		if not out.has(relic_id): out.append(relic_id)
	return out

## Host: every relic hears every death, whoever caused it. Reactions go first so they can claim a corpse.
func _on_enemy_died(enemy: Node, source: String) -> void:
	if not Session.is_host() or round_state != RoundState.DEFENDING: return
	reactions.on_enemy_death(enemy, source)
	for relic in relics.values(): relic.on_enemy_death(enemy, source)

func _clear_relics(new_run: bool) -> void:
	for relic in relics.values():
		if new_run: relic.reset_run()
		else: relic.clear()
	thralls.clear()
	reactions.clear()

func _on_melee_hit(enemy: Node, peer: int) -> void:
	relic_for(peer).on_melee_hit(enemy, peer)

func now() -> float:
	return _now

func report_hit(attacker: int, enemy: Node3D, contact: Vector3, damage: int) -> void:
	var enemy_id := str(enemy.name)
	if Session.is_solo():
		_confirm_hit(attacker, enemy_id, contact, damage, round_serial)
	else:
		_confirm_hit.rpc(attacker, enemy_id, contact, damage, round_serial)

func report_trap_hit(enemy: Node3D, amount: int) -> void:
	report_hit(0, enemy, enemy.global_position + Vector3.UP * 1.3, amount)

func cancel_buffered_attack(peer: int) -> void:
	melee.cancel_buffer(peer)

func _sync_roster() -> void:
	for id in actors.keys():
		if not Session.players.has(id):
			abilities.remove_peer(id)
			actors[id].queue_free()
			builder.jobs.erase(id)
			actors.erase(id)
			command_buffer.remove_peer(id)
			melee.remove_peer(id)
			_respawns.erase(id)
			_hurt_until.erase(id)
	if not Session.active:
		return
	for id in Session.players:
		if actors.has(id):
			continue
		var actor = PLAYER_SCENE.instantiate()
		actor.configure(id, str(Session.players[id].name))
		actor.name = str(id)
		var used_slots: Array = actors.values().map(func(existing): return existing.spawn_slot)
		for slot in range(Session.MAX_PLAYERS):
			if not used_slots.has(slot):
				actor.spawn_slot = slot
				break
		actor.position = _spawn_position(actor.spawn_slot)
		actor.respawn_position = actor.position
		actor.facing = PI
		add_child(actor)
		actors[id] = actor
		command_buffer.add_peer(id)
		melee.add_peer(id)
		_respawns[id] = 0.0
		# Joining a run in progress: grant the starting supplies once.
		if Session.is_host() and Session.started and round_serial > 0: relic_for(id).grant_start(id)
	if progression: progression.sync_roster()

func _spawn_position(index: int) -> Vector3:
	var marker := get_node("Courtyard/Spawns/Player%d" % (posmod(index, 4) + 1)) as Marker3D
	return to_local(marker.global_position)

func _begin() -> void:
	player_camera.yaw = float(objective.get_parent().get_meta("spawn_camera_yaw", 0.0))
	if Session.is_host():
		_start_round()
	else:
		round_state = RoundState.BUILDING
		build_remaining = build_duration
	player_camera.attach(actors.get(multiplayer.get_unique_id()))
	player_camera.capture()

func _reset() -> void:
	_clear_relics(true)
	progression.clear()
	abilities.reset()
	builder.clear()
	player_camera.detach()
	for actor in actors.values():
		actor.queue_free()
	actors.clear()
	command_buffer.reset()
	melee.reset()
	_respawns.clear()
	_hurt_until.clear()
	_snapshot_tick = 0
	_received_tick = -1
	_latest_snapshot.clear()
	_ticks = 0
	_now = 0.0
	objective.reset()
	enemy_wave.reset()
	for trap in traps.values(): trap.reset_for_round()
	round_state = RoundState.READY
	round_serial = 0
	round_elapsed = 0.0
	build_remaining = 0.0
	_round_started_at = 0.0
	overview.current = true

func is_round_over() -> bool:
	return round_state == RoundState.LOST or round_state == RoundState.CLEARED

func level_name() -> String:
	return str(objective.get_parent().get_meta("display_name", "Courtyard"))

func restart_round() -> void:
	if Session.is_host() and Session.started and is_round_over():
		_start_round()
		player_camera.capture()

func is_trial() -> bool:
	# The host's choice; clients read it from the run snapshot.
	return Session.scenario == "trial" if Session.is_host() else progression.trial

## Enemy routes in use: the trial opens two of the map's entrances.
func active_lanes() -> Array[Node]:
	var lanes: Array[Node] = []
	for route in $Courtyard/Routes.get_children():
		if not is_trial() or trial_lanes.has(str(route.name)): lanes.append(route)
	return lanes if not lanes.is_empty() else $Courtyard/Routes.get_children()

func _apply_scenario() -> void:
	# Host only, once per run. Clients learn the wave total from the run snapshot.
	if is_trial():
		wave_count = trial_wave_count
		wave_size = trial_wave_sizes[trial_wave_sizes.size() - 1]
		build_duration = trial_build_duration
	elif not _siege_settings.is_empty():
		wave_count = _siege_settings.wave_count
		wave_size = _siege_settings.wave_size
		build_duration = _siege_settings.build_duration

## Host: end the build phase early (G).
func skip_build() -> void:
	if Session.is_host() and Session.started and round_state == RoundState.BUILDING:
		_begin_wave()

func _start_round() -> void:
	_apply_scenario()
	progression.reset_run()
	_prepare_wave_phase(true)

func advance_to_next_wave() -> void:
	_prepare_wave_phase(false)

func _prepare_wave_phase(new_run: bool) -> void:
	_clear_relics(new_run)
	abilities.reset()
	_hurt_until.clear()
	if new_run: builder.clear()
	_collect_traps()
	round_serial += 1
	wave_stats.begin_build()
	round_state = RoundState.BUILDING
	build_remaining = build_duration
	round_elapsed = 0.0
	_round_started_at = _now
	if new_run: objective.reset()
	progression.configure_wave()
	# Each preset receives the same supplies once per build phase.
	for relic in relics.values(): relic.begin_build_phase()
	for trap in traps.values(): trap.reset_for_round()
	melee.reset_wave()
	command_buffer.reset_wave()
	for id in actors:
		actors[id].reset_for_round(_spawn_position(actors[id].spawn_slot))
		_respawns[id] = 0.0
	progression.apply_upgrades()
	player_camera.snap(actors.get(multiplayer.get_unique_id()))
	if not Session.overlay_active: player_camera.capture()
	if build_duration <= 0.0: _begin_wave()

func _finish_round(result: String) -> void:
	if Session.is_host(): wave_stats.finish(result)
	if result == RoundState.CLEARED and progression.wave < wave_count: result = RoundState.DRAFTING
	_clear_relics(false)
	abilities.cancel_active()
	enemy_wave.stop_combat()
	for defense in builder.placed.values(): defense.stop_attack()
	builder.jobs.clear()
	builder.cancel()
	round_state = result
	for trap in traps.values(): trap.stop()
	melee.stop_round()
	for actor in actors.values(): actor.stop_actions()
	player_camera.release()
	if result == RoundState.DRAFTING:
		if is_trial():
			# A fixed budget and no card RNG keep the three presets comparable.
			progression.wave += 1
			advance_to_next_wave()
		else:
			progression.begin_draft()

func world_snapshot() -> Dictionary:
	var trap_states := {}
	for id in traps: trap_states[id] = traps[id].snapshot()
	return {"round": round_serial, "status": round_state, "elapsed": round_elapsed, "build_left": build_remaining, "wave_total": progression.enemy_count, "core_hp": objective.health, "enemies": enemy_wave.snapshot(), "traps": trap_states, "defenses": builder.snapshot(), "abilities": abilities.snapshot(), "relics": _relic_snapshots(), "thralls": thralls.snapshot(), "reactions": reactions.snapshot(), "run": progression.snapshot()}

func _relic_snapshots() -> Dictionary:
	var out := {}
	for relic_id in relics: out[relic_id] = relics[relic_id].snapshot()
	return out

func _unhandled_input(event: InputEvent) -> void:
	if not Session.started or Session.overlay_active:
		return
	if round_state == RoundState.DRAFTING: return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_G and round_state == RoundState.BUILDING and not builder.is_building():
		skip_build()
		get_viewport().set_input_as_handled()
		return
	player_camera.handle_input(event)
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		melee.attack_local()

func _process(delta: float) -> void:
	melee.update_hit_marker(delta)
	if Session.started:
		player_camera.follow(actors.get(multiplayer.get_unique_id()), delta)

func _physics_process(delta: float) -> void:
	if not Session.active or not Session.started:
		return
	_now += delta
	if not Session.is_host() and not _latest_snapshot.is_empty():
		_apply_snapshot(_latest_snapshot.states, _latest_snapshot.world)
		_latest_snapshot.clear()
	melee.simulate_local()
	var local_id := multiplayer.get_unique_id()
	var own = actors.get(local_id)
	if own:
		var outgoing := command_buffer.simulate_local(own, delta)
		if not outgoing.is_empty(): _submit_commands.rpc_id(1, outgoing)
		if not Session.active: return
	if not Session.is_host():
		return
	for id in actors:
		var actor = actors[id]
		if id != local_id: command_buffer.simulate_remote(id, actor, delta)
		melee.simulate_peer(id, delta)
		if actor.health <= 0 and not is_round_over():
			if float(_respawns[id]) <= 0.0:
				_respawns[id] = _now + 4.0
			elif _now >= float(_respawns[id]):
				actor.position = _spawn_position(actor.spawn_slot)
				actor.set_health(actor.stats.max_health)
				actor.reset_jump()
				_respawns[id] = 0.0
	if round_state == RoundState.BUILDING:
		build_remaining = maxf(0.0,build_duration-(_now-_round_started_at))
		if build_remaining <= 0.0: _begin_wave()
	if round_state == RoundState.DEFENDING:
		round_elapsed = _now - _round_started_at
		wave_stats.sample_frame()
		# Marks without a relic timing them (Doom) tick down here; Blood times its own wounds.
		for enemy in enemies.values(): enemy.tick_marks(delta, ["bleed"])
		for relic in relics.values(): relic.simulate(delta)
		thralls.simulate(delta)
		reactions.simulate(delta)
		abilities.simulate(delta)
		builder.update_tar(enemies)
		enemy_wave.simulate(actors, delta, objective, round_elapsed)
		for trap in traps.values(): trap.simulate(enemies,delta)
		builder.simulate(delta)
		melee.resolve_hits()
		if objective.health <= 0:
			_finish_round(RoundState.LOST)
		elif enemy_wave.living_enemies() == 0:
			_finish_round(RoundState.CLEARED)
	_ticks += 1
	if _ticks % 3 == 0:
		_snapshot_tick += 1
		var states := {}
		for id in actors:
			var actor = actors[id]
			states[id] = {"p": actor.position, "v": actor.velocity, "y": actor.facing, "hp": actor.health, "ack": command_buffer.last_sequence(id), "jump": actor.jump_state(), "charge": actor.charge_state(), "attack": actor.attack_serial, "attack_step": actor.attack_step, "attack_yaw": actor.attack_yaw, "attack_left": actor.attack_remaining, "attack_request": actor.attack_request}
		if not Session.is_solo():
			var payload := _snapshot_payload(states, world_snapshot())
			wave_stats.note_snapshot(payload.size())
			_receive_snapshot.rpc(_snapshot_tick, payload)
		elif round_state == RoundState.DEFENDING and _snapshot_tick % 20 == 0:
			# Solo sends nothing; sample what a client would receive, once a second.
			wave_stats.note_snapshot(_snapshot_payload(states, world_snapshot()).size())

func _snapshot_payload(states: Dictionary, world: Dictionary) -> PackedByteArray:
	# Compress player, enemy, and placed-defense state for transport.
	return var_to_bytes({"states":states,"world":world}).compress(FileAccess.COMPRESSION_DEFLATE)

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _submit_commands(commands: Array) -> void:
	command_buffer.receive(multiplayer.get_remote_sender_id(), commands)

@rpc("authority", "call_local", "reliable")
func _confirm_hit(attacker: int, enemy_id: String, contact: Vector3, damage: int, epoch: int) -> void:
	if not Session.started or epoch != round_serial or not enemies.has(enemy_id): return
	enemies[enemy_id].flash_hit()
	if actors.has(attacker) and actors[attacker].cast_remaining<=0: actors[attacker].show_hit_stop()
	if attacker == multiplayer.get_unique_id(): melee.hit_marker = 0.14
	var number := DamageNumber.new()
	number.text = str(damage)
	number.position = to_local(contact + Vector3.UP * 0.5)
	add_child(number)

@rpc("authority", "call_remote", "unreliable_ordered")
func _receive_snapshot(tick: int, payload: PackedByteArray) -> void:
	if not Session.started or tick <= _received_tick:
		return
	var decoded = bytes_to_var(payload.decompress_dynamic(262144, FileAccess.COMPRESSION_DEFLATE))
	if not decoded is Dictionary or not decoded.get("states") is Dictionary or not decoded.get("world") is Dictionary:
		return
	_received_tick = tick
	_latest_snapshot = decoded

func _apply_snapshot(states: Dictionary, world: Dictionary) -> void:
	var previous_state := round_state
	var new_run: bool = progression.serial != int(world.get("run", {}).get("serial", 0))
	progression.apply_snapshot(world.get("run", {}))
	if round_serial != int(world.round):
		round_serial = int(world.round)
		command_buffer.clear_pending()
		if new_run: builder.clear()
		for trap in traps.values(): trap.reset_for_round()
		melee.reset_local()
		for id in states:
			if actors.has(id): actors[id].reset_for_round(states[id].p)
		player_camera.snap(actors.get(multiplayer.get_unique_id()))
		player_camera.capture()
	round_state = world.status
	build_remaining = float(world.get("build_left",0.0))
	if previous_state != round_state: builder.cancel()
	round_elapsed = world.elapsed
	builder.apply_snapshot(world.get("defenses",{}))
	objective.apply_health(world.core_hp)
	enemy_wave.apply_snapshot(world.enemies)
	for id in world.get("traps",{}):
		if traps.has(id): traps[id].apply_snapshot(world.traps[id])
	if round_state != previous_state and is_round_over():
		player_camera.release()
	var local_id := multiplayer.get_unique_id()
	abilities.apply_snapshot(world.get("abilities",{}))
	var relic_states: Dictionary = world.get("relics", {})
	for relic_id in relics: relics[relic_id].apply_snapshot(relic_states.get(relic_id, {}))
	thralls.apply_snapshot(world.get("thralls", {}))
	reactions.apply_snapshot(world.get("reactions", {}))
	for id in states:
		if not actors.has(id):
			continue
		var actor = actors[id]
		var state: Dictionary = states[id]
		if id == local_id:
			command_buffer.reconcile(actor, state)
		else:
			actor.remote_state(state)
