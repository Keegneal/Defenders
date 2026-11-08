extends Node3D
## Fixed-rate host simulation with sequenced input, client replay, and snapshots.
const PLAYER_SCENE = preload("res://scenes/actors/player.tscn")
const DamageNumber = preload("res://scripts/damage_number.gd")
const Combat = preload("res://scripts/combat.gd")
const ATTACK_COOLDOWN := Combat.DURATION
const ATTACK_DAMAGE := Combat.DAMAGE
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

@onready var builder = $DefenseBuilder
var abilities: Node3D
var progression: Node
var blood: Node
var actors: Dictionary = {}
var enemies: Dictionary = {}
var traps: Dictionary = {}
var objective: StaticBody3D
var round_state := RoundState.READY
var round_serial := 0
var round_elapsed := 0.0
var build_remaining := 0.0
var _round_started_at := 0.0
var overview: Camera3D
var camera: Camera3D
var camera_pivot: Node3D
var camera_yaw := 0.0
var camera_pitch := -0.4
var input_source: Callable # Optional input provider for automated/network tests.
var _sequence := -1
var _pending: Array = []
var _queues: Dictionary = {}
var _last_input: Dictionary = {}
var _cooldowns: Dictionary = {}
var _hurt_until: Dictionary = {}
var _respawns: Dictionary = {}
var _hits: Array = []
var _attack_buffers: Dictionary = {}
var _last_attack_requests: Dictionary = {}
var _combo_steps: Dictionary = {}
var _last_attacks: Dictionary = {}
var _local_attack_request := 0
var _local_attack_ready := 0.0
var _local_buffer_until := 0.0
var _local_combo_step := -1
var _local_last_attack := -10.0
var _outgoing_attack: Dictionary = {}
var hit_marker := 0.0
var _snapshot_tick := 0
var _received_tick := -1
var _latest_snapshot: Dictionary = {}
var _ticks := 0
var _now := 0.0

func _ready() -> void:
	abilities=preload("res://scripts/shockwave_ability.gd").new()
	abilities.name="Abilities"
	add_child(abilities)
	progression = preload("res://scripts/run_progression.gd").new()
	progression.name = "RunProgression"
	add_child(progression)
	blood = preload("res://scripts/blood_relic.gd").new()
	blood.name = "BloodRelic"
	add_child(blood)
	overview = get_node("Courtyard/Overview")
	objective = $Courtyard/DefenseCore
	_prepare_wave()
	_collect_traps()
	Session.changed.connect(_sync_roster)
	Session.match_started.connect(_begin)
	Session.ended.connect(_reset)

func _prepare_wave() -> void:
	# All peers create the same stable nodes; only the host simulates them.
	var lanes: Array[Node] = $Courtyard/Routes.get_children()
	var batch_size: int = clampi(spawn_batch_size,1,8)
	var reserve_multiplier := 1.0 + extra_player_enemies * (Session.MAX_PLAYERS - 1) if scale_with_players else 1.0
	var pool_size := maxi(1, roundi(clampi(wave_size,1,100) * reserve_multiplier))
	for i in range(pool_size):
		var lane: int = i % lanes.size()
		var row: int = i / lanes.size()
		var batch: int = row / batch_size
		var slot: int = row % batch_size
		var enemy = enemy_scene.instantiate()
		enemy.name = ["SentinelWest","SentinelCenter","SentinelEast"][i] if i<3 else "Bean%03d"%(i+1)
		enemy.route_path = NodePath("../../Courtyard/Routes/"+str(lanes[lane].name))
		enemy.start_delay = batch*spawn_batch_interval
		enemy.move_speed = enemy_speed
		enemy.max_health = enemy_health
		enemy.struck_player.connect(_on_enemy_struck)
		enemy.lane_offset = ([-0.7,0.7][slot%2] if batch_size>1 else 0.0)
		enemy.spawn_back_offset = (slot/2)*1.35
		enemy.body_color = [Color("779d97"),Color("b09070"),Color("9681b1")][lane]
		$Enemies.add_child(enemy)
		enemies[str(enemy.name)] = enemy

func can_move() -> bool:
	return round_state == RoundState.BUILDING or round_state == RoundState.DEFENDING

func spawned_enemies() -> int:
	return enemies.values().filter(func(enemy): return enemy.active).size()

func _begin_wave() -> void:
	if not Session.is_host() or round_state != RoundState.BUILDING: return
	round_state = RoundState.DEFENDING
	build_remaining = 0.0
	round_elapsed = 0.0
	_round_started_at = _now
	builder.cancel()
	_reset_local_combat()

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

func now() -> float:
	return _now

func report_hit(attacker: int, enemy: Node3D, contact: Vector3, damage: int) -> void:
	var enemy_id := str(enemy.name)
	if Session.transport == "Solo":
		_confirm_hit(attacker, enemy_id, contact, damage, round_serial)
	else:
		_confirm_hit.rpc(attacker, enemy_id, contact, damage, round_serial)

func report_trap_hit(enemy: Node3D, amount: int) -> void:
	report_hit(0, enemy, enemy.global_position + Vector3.UP * 1.3, amount)

func cancel_buffered_attack(peer: int) -> void:
	_attack_buffers.erase(peer)

func _sync_roster() -> void:
	for id in actors.keys():
		if not Session.players.has(id):
			actors[id].queue_free()
			actors.erase(id)
			_queues.erase(id)
			_last_input.erase(id)
			_cooldowns.erase(id)
			_respawns.erase(id)
			_attack_buffers.erase(id)
			_last_attack_requests.erase(id)
			_combo_steps.erase(id)
			_last_attacks.erase(id)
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
		_queues[id] = []
		_last_input[id] = -1
		_cooldowns[id] = 0.0
		_respawns[id] = 0.0
		_last_attack_requests[id] = 0
		_combo_steps[id] = -1
		_last_attacks[id] = -10.0
	if progression: progression.sync_roster()

func _spawn_position(index: int) -> Vector3:
	var marker := get_node("Courtyard/Spawns/Player%d" % (posmod(index, 4) + 1)) as Marker3D
	return to_local(marker.global_position)

func _begin() -> void:
	camera_yaw = float(objective.get_parent().get_meta("spawn_camera_yaw", 0.0))
	if Session.is_host():
		_start_round()
	else:
		round_state = RoundState.BUILDING
		build_remaining = build_duration
	var own = actors.get(multiplayer.get_unique_id())
	if own:
		camera_pivot = own.get_node("PlayerCamera")
		camera = camera_pivot.get_node("SpringArm/Camera")
		camera_pivot.global_position = own.visual.global_position + Vector3(0, 1.45, 0)
		camera.current = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _reset() -> void:
	blood.clear()
	progression.clear()
	abilities.reset()
	builder.clear()
	camera = null
	camera_pivot = null
	for actor in actors.values():
		actor.queue_free()
	actors.clear()
	_queues.clear()
	_last_input.clear()
	_cooldowns.clear()
	_respawns.clear()
	_pending.clear()
	_hits.clear()
	_attack_buffers.clear()
	_last_attack_requests.clear()
	_combo_steps.clear()
	_last_attacks.clear()
	_hurt_until.clear()
	_local_attack_request = 0
	_local_attack_ready = 0.0
	_local_buffer_until = 0.0
	_local_combo_step = -1
	_local_last_attack = -10.0
	_outgoing_attack.clear()
	hit_marker = 0.0
	_sequence = -1
	_snapshot_tick = 0
	_received_tick = -1
	_latest_snapshot.clear()
	_ticks = 0
	_now = 0.0
	objective.reset()
	for sentinel in enemies.values(): sentinel.reset_for_round()
	for trap in traps.values(): trap.reset_for_round()
	round_state = RoundState.READY
	round_serial = 0
	round_elapsed = 0.0
	build_remaining = 0.0
	_round_started_at = 0.0
	overview.current = true

func is_round_over() -> bool:
	return round_state == RoundState.LOST or round_state == RoundState.CLEARED

func living_enemies() -> int:
	var count := 0
	for sentinel in enemies.values():
		if sentinel.health > 0: count += 1
	return count

func level_name() -> String:
	return str(objective.get_parent().get_meta("display_name", "Courtyard"))

func first_deployment_time() -> float:
	var earliest := INF
	for sentinel in enemies.values(): earliest = minf(earliest, sentinel.start_delay)
	return earliest if is_finite(earliest) else 0.0

func nearest_enemy(origin: Vector3, maximum: float = INF) -> CharacterBody3D:
	var target: CharacterBody3D
	for sentinel in enemies.values():
		var distance := origin.distance_to(sentinel.global_position)
		if sentinel.active and sentinel.health > 0 and distance < maximum:
			target = sentinel
			maximum = distance
	return target

func _aim_yaw(origin: Vector3, desired: float) -> float:
	var target: CharacterBody3D
	var nearest := Combat.ASSIST_REACH
	for sentinel in enemies.values():
		if not sentinel.active or sentinel.health <= 0: continue
		var offset: Vector3 = sentinel.global_position - origin
		offset.y = 0
		if offset.length() < nearest and offset.length_squared() > 0.001 and Combat.forward(desired).dot(offset.normalized()) >= cos(deg_to_rad(Combat.ASSIST_HALF_ARC)):
			target = sentinel
			nearest = offset.length()
	return Combat.aim_yaw(origin, desired, target.global_position if target else origin, target != null)

func _reset_local_combat() -> void:
	_local_attack_ready = _now
	_local_buffer_until = 0.0
	_local_combo_step = -1
	_local_last_attack = -10.0
	_outgoing_attack.clear()
	hit_marker = 0.0

func restart_round() -> void:
	if Session.is_host() and Session.started and is_round_over():
		_start_round()
		if DisplayServer.get_name() != "headless": Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _start_round() -> void:
	progression.reset_run()
	_prepare_wave_phase(true)

func advance_to_next_wave() -> void:
	_prepare_wave_phase(false)

func _prepare_wave_phase(new_run: bool) -> void:
	blood.clear()
	abilities.reset()
	_hurt_until.clear()
	if new_run: builder.clear()
	_collect_traps()
	round_serial += 1
	round_state = RoundState.BUILDING
	build_remaining = build_duration
	round_elapsed = 0.0
	_round_started_at = _now
	if new_run: objective.reset()
	progression.configure_wave()
	for trap in traps.values(): trap.reset_for_round()
	_hits.clear()
	_attack_buffers.clear()
	_outgoing_attack.clear()
	_reset_local_combat()
	for id in actors:
		actors[id].reset_for_round(_spawn_position(actors[id].spawn_slot))
		_queues[id] = []
		_cooldowns[id] = 0.0
		_respawns[id] = 0.0
		_combo_steps[id] = -1
		_last_attacks[id] = -10.0
	progression.apply_upgrades()
	_snap_camera()
	if DisplayServer.get_name() != "headless" and not Session.overlay_active: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if build_duration <= 0.0: _begin_wave()

func _snap_camera() -> void:
	var own = actors.get(multiplayer.get_unique_id())
	if own and camera_pivot:
		camera_pivot.global_position = own.visual.global_position + Vector3(0, 1.45, 0)

func _finish_round(result: String) -> void:
	if result == RoundState.CLEARED and progression.wave < wave_count: result = RoundState.DRAFTING
	blood.clear()
	abilities.cancel_active()
	for enemy in enemies.values(): enemy.stop_combat()
	for defense in builder.placed.values(): defense.stop_attack()
	builder.cancel()
	round_state = result
	for trap in traps.values(): trap.stop()
	_hits.clear()
	_attack_buffers.clear()
	_outgoing_attack.clear()
	for actor in actors.values(): actor.stop_actions()
	if DisplayServer.get_name() != "headless": Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if result == RoundState.DRAFTING: progression.begin_draft()

func world_snapshot() -> Dictionary:
	var states := {}
	for id in enemies: states[id] = enemies[id].snapshot()
	var trap_states := {}
	for id in traps: trap_states[id] = traps[id].snapshot()
	return {"round": round_serial, "status": round_state, "elapsed": round_elapsed, "build_left": build_remaining, "wave_total": progression.enemy_count, "core_hp": objective.health, "enemies": states, "traps": trap_states, "defenses": builder.snapshot(), "abilities": abilities.snapshot(), "run": progression.snapshot()}

func _unhandled_input(event: InputEvent) -> void:
	if not Session.started or Session.overlay_active:
		return
	if round_state == RoundState.DRAFTING: return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		camera_yaw -= event.relative.x * 0.003
		camera_pitch = clampf(camera_pitch - event.relative.y * 0.0025, -0.95, -0.12)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		attack_local()

func _process(delta: float) -> void:
	hit_marker = maxf(0.0, hit_marker - delta)
	if Session.started and camera_pivot:
		var own = actors.get(multiplayer.get_unique_id())
		if own:
			camera_pivot.global_position = camera_pivot.global_position.lerp(own.visual.global_position + Vector3(0, 1.45, 0), 1.0 - exp(-16.0 * delta))
		camera_pivot.rotation = Vector3(camera_pitch, camera_yaw, 0)

func _sample_input() -> Dictionary:
	if not can_move(): return _movement_command(Vector2.ZERO)
	if input_source.is_valid():
		return input_source.call()
	var axis := Vector2.ZERO
	var jump := false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not Session.overlay_active:
		axis = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		jump = Input.is_action_pressed("jump")
	return _movement_command(axis, jump)

func _movement_command(axis: Vector2, jump: bool = false) -> Dictionary:
	var world := Basis(Vector3.UP, camera_yaw) * Vector3(axis.x, 0, axis.y)
	# Armed locomotion faces the camera aim. S backpedals; A/D strafe.
	return {"motion": Vector2(world.x, world.z), "yaw": wrapf(camera_yaw + PI, -PI, PI), "jump": jump}

func _physics_process(delta: float) -> void:
	if not Session.active or not Session.started:
		return
	_now += delta
	if not Session.is_host() and not _latest_snapshot.is_empty():
		_apply_snapshot(_latest_snapshot.states, _latest_snapshot.world)
		_latest_snapshot.clear()
	if round_state == RoundState.DEFENDING and _local_buffer_until >= _now and _local_buffer_until > 0.0 and _now >= _local_attack_ready:
		_local_buffer_until = 0.0
		_begin_local_attack()
	if not builder.is_building() and not Session.overlay_active and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		attack_local()
	var local_id := multiplayer.get_unique_id()
	var own = actors.get(local_id)
	if own:
		var command := _sample_input()
		_sequence += 1
		command.seq = _sequence
		command.round = round_serial
		if not _outgoing_attack.is_empty():
			command.attack = _outgoing_attack.duplicate()
			_outgoing_attack.clear()
		if Session.is_host():
			own.simulate(command.motion, command.yaw, delta, command.get("jump", false))
			_last_input[local_id] = _sequence
		else:
			own.simulate_command(command, delta)
			_pending.append(command)
			if _pending.size() > 120:
				Session.leave("The host stopped responding.")
				return
			_submit_commands.rpc_id(1, _pending.slice(maxi(0, _pending.size() - 8)))
	if not Session.is_host():
		return
	for id in actors:
		var actor = actors[id]
		if id != local_id:
			var queue: Array = _queues[id]
			if not queue.is_empty():
				var command: Dictionary = queue.pop_front()
				if not is_round_over() and command.has("attack"):
					_accept_attack(id, command.attack.yaw, command.attack.request)
				actor.simulate(command.motion if can_move() else Vector2.ZERO, command.yaw, delta, can_move() and command.get("jump", false))
				_last_input[id] = command.seq
			else:
				actor.simulate(Vector2.ZERO, actor.facing, delta, actor.jump_held())
		_cooldowns[id] = maxf(0.0, float(_cooldowns[id]) - delta)
		if float(_cooldowns[id]) <= 0.0 and _attack_buffers.has(id):
			var buffered: Dictionary = _attack_buffers[id]
			_attack_buffers.erase(id)
			if float(buffered.expires) >= _now:
				_start_attack(id, buffered.yaw, buffered.request)
		if actor.health <= 0 and not is_round_over():
			if float(_respawns[id]) <= 0.0:
				_respawns[id] = _now + 4.0
			elif _now >= float(_respawns[id]):
				actor.position = _spawn_position(actor.spawn_slot)
				actor.set_health(100)
				actor.reset_jump()
				_respawns[id] = 0.0
	if round_state == RoundState.BUILDING:
		build_remaining = maxf(0.0,build_duration-(_now-_round_started_at))
		if build_remaining <= 0.0: _begin_wave()
	if round_state == RoundState.DEFENDING:
		round_elapsed = _now - _round_started_at
		blood.simulate(delta)
		abilities.simulate(delta)
		for sentinel in enemies.values(): sentinel.simulate(actors, delta, objective, round_elapsed)
		for trap in traps.values(): trap.simulate(enemies,delta)
		builder.simulate(delta)
		_resolve_hits()
		if objective.health <= 0:
			_finish_round(RoundState.LOST)
		elif living_enemies() == 0:
			_finish_round(RoundState.CLEARED)
	_ticks += 1
	if _ticks % 3 == 0:
		_snapshot_tick += 1
		var states := {}
		for id in actors:
			var actor = actors[id]
			states[id] = {"p": actor.position, "v": actor.velocity, "y": actor.facing, "hp": actor.health, "ack": _last_input[id], "jump": actor.jump_state(), "attack": actor.attack_serial, "attack_step": actor.attack_step, "attack_yaw": actor.attack_yaw, "attack_left": actor.attack_remaining, "attack_request": actor.attack_request}
		if Session.transport != "Solo":
			_receive_snapshot.rpc(_snapshot_tick, _snapshot_payload(states, world_snapshot()))

func _snapshot_payload(states: Dictionary, world: Dictionary) -> PackedByteArray:
	# Compress player, enemy, and placed-defense state for transport.
	return var_to_bytes({"states":states,"world":world}).compress(FileAccess.COMPRESSION_DEFLATE)

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _submit_commands(commands: Array) -> void:
	if not Session.is_host() or not Session.started or commands.size() > 8:
		return
	var id := multiplayer.get_remote_sender_id()
	if not actors.has(id):
		return
	var queue: Array = _queues[id]
	for value in commands:
		if not value is Dictionary:
			continue
		var command: Dictionary = value
		if command.get("round", -1) != round_serial:
			continue
		if not command.get("seq") is int or not command.get("motion") is Vector2:
			continue
		if not command.get("yaw") is float and not command.get("yaw") is int:
			continue
		var seq: int = command.seq
		var motion: Vector2 = command.motion
		var yaw: float = command.yaw
		if not command.get("jump", false) is bool:
			continue
		if seq <= int(_last_input[id]) or seq > int(_last_input[id]) + 120 or not motion.is_finite() or not is_finite(yaw):
			continue
		if queue.size() >= 30 or queue.any(func(c): return int(c.seq) == seq):
			continue
		var accepted := {"seq": seq, "motion": motion.limit_length(1.0), "yaw": wrapf(yaw, -PI, PI), "jump": command.get("jump", false)}
		var attack = command.get("attack", {})
		if attack is Dictionary and attack.get("request") is int and attack.get("yaw") is float and is_finite(attack.yaw):
			accepted.attack = {"request":attack.request,"yaw":wrapf(attack.yaw,-PI,PI)}
		queue.append(accepted)
	queue.sort_custom(func(a, b): return int(a.seq) < int(b.seq))

func attack_local() -> void:
	if builder.is_building(): return
	if not Session.started or round_state != RoundState.DEFENDING:
		return
	var own = actors.get(multiplayer.get_unique_id())
	if own == null or own.health <= 0 or own.cast_remaining>0:
		return
	if _now < _local_attack_ready:
		if _local_attack_ready - _now <= Combat.INPUT_BUFFER:
			_local_buffer_until = _local_attack_ready + 0.12
		return
	_begin_local_attack()

func _begin_local_attack() -> void:
	var own = actors.get(multiplayer.get_unique_id())
	if own == null or own.health <= 0 or own.cast_remaining>0:
		return
	var command := _sample_input()
	var desired_yaw: float = command.yaw
	var yaw := _aim_yaw(own.global_position, desired_yaw)
	_local_attack_request += 1
	_local_combo_step = (_local_combo_step + 1) % 2 if _now - _local_last_attack <= Combat.COMBO_RESET else 0
	_local_last_attack = _now
	_local_attack_ready = _now + Combat.DURATION
	_local_buffer_until = 0.0
	if Session.is_host():
		_accept_attack(1, desired_yaw, _local_attack_request)
	else:
		own.predict_attack(_local_attack_request, _local_combo_step, yaw)
		# The swing travels with its movement tick, so host simulation and replay
		# apply its slowdown and step at the same point in the input sequence.
		_outgoing_attack = {"request":_local_attack_request,"step":_local_combo_step,"yaw":desired_yaw,"predicted_yaw":yaw}

func _accept_attack(id: int, yaw: float, request: int) -> void:
	if not Session.started or round_state != RoundState.DEFENDING or not actors.has(id) or not is_finite(yaw):
		return
	if request <= int(_last_attack_requests[id]) or request > int(_last_attack_requests[id]) + 1024:
		return
	_last_attack_requests[id] = request
	if float(_cooldowns[id]) > 0.0:
		if float(_cooldowns[id]) <= Combat.INPUT_BUFFER:
			_attack_buffers[id] = {"yaw": yaw, "request": request, "expires": _now + Combat.INPUT_BUFFER + 0.1}
		return
	_start_attack(id, yaw, request)

func _start_attack(id: int, yaw: float, request: int) -> void:
	var actor = actors[id]
	if actor.health <= 0 or actor.cast_remaining>0:
		return
	var step: int = (int(_combo_steps[id]) + 1) % 2 if _now - float(_last_attacks[id]) <= Combat.COMBO_RESET else 0
	_combo_steps[id] = step
	_last_attacks[id] = _now
	_cooldowns[id] = ATTACK_COOLDOWN
	actor.attack_yaw = _aim_yaw(actor.global_position, yaw)
	actor.facing = actor.attack_yaw
	actor.attack_remaining = Combat.DURATION
	actor.show_attack(actor.attack_serial + 1, step, request)
	_hits.append({"id": id, "start": _now + Combat.ACTIVE_START[step], "end": _now + Combat.ACTIVE_END[step], "serial": actor.attack_serial})

func _resolve_hits() -> void:
	for index in range(_hits.size() - 1, -1, -1):
		var hit: Dictionary = _hits[index]
		if _now < float(hit.start): continue
		if _now > float(hit.end) or not actors.has(hit.id):
			_hits.remove_at(index)
			continue
		var actor = actors[hit.id]
		if actor.health <= 0 or actor.attack_serial != int(hit.serial):
			_hits.remove_at(index)
			continue
		var candidates: Array = enemies.values()
		var hit_count := 0
		candidates.sort_custom(func(a, b): return actor.global_position.distance_squared_to(a.global_position) < actor.global_position.distance_squared_to(b.global_position))
		for sentinel in candidates:
			if not sentinel.active or sentinel.health <= 0: continue
			var direction: Vector3 = sentinel.global_position - actor.global_position
			direction.y = 0
			if direction.length() > Combat.REACH or Combat.forward(actor.attack_yaw).dot(direction.normalized()) < cos(deg_to_rad(Combat.HALF_ARC)): continue
			var ray := PhysicsRayQueryParameters3D.create(actor.global_position + Vector3.UP, sentinel.global_position + Vector3.UP, 1)
			if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): continue
			var damage: int = actor.melee_damage
			sentinel.damage(damage)
			blood.apply_bleed(sentinel, hit.id)
			sentinel.stagger(direction.normalized())
			hit_count += 1
			var contact: Vector3 = sentinel.global_position + Vector3.UP * 1.3 - direction.normalized() * 0.45
			report_hit(hit.id, sentinel, contact, damage)
			if hit_count >= actor.cleave_targets: break
		if hit_count > 0: _hits.remove_at(index)

@rpc("authority", "call_local", "reliable")
func _confirm_hit(attacker: int, enemy_id: String, contact: Vector3, damage: int, epoch: int) -> void:
	if not Session.started or epoch != round_serial or not enemies.has(enemy_id): return
	enemies[enemy_id].flash_hit()
	if actors.has(attacker) and actors[attacker].cast_remaining<=0: actors[attacker].show_hit_stop()
	if attacker == multiplayer.get_unique_id(): hit_marker = 0.14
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
		_pending.clear()
		if new_run: builder.clear()
		for trap in traps.values(): trap.reset_for_round()
		_reset_local_combat()
		for id in states:
			if actors.has(id): actors[id].reset_for_round(states[id].p)
		_snap_camera()
		if DisplayServer.get_name() != "headless": Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	round_state = world.status
	build_remaining = float(world.get("build_left",0.0))
	if previous_state == RoundState.BUILDING and round_state != RoundState.BUILDING: builder.cancel()
	round_elapsed = world.elapsed
	builder.apply_snapshot(world.get("defenses",{}))
	objective.apply_health(world.core_hp)
	for id in world.enemies:
		if enemies.has(id): enemies[id].apply_snapshot(world.enemies[id])
	for id in world.get("traps",{}):
		if traps.has(id): traps[id].apply_snapshot(world.traps[id])
	if round_state != previous_state and is_round_over() and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var local_id := multiplayer.get_unique_id()
	abilities.apply_snapshot(world.get("abilities",{}))
	for id in states:
		if not actors.has(id):
			continue
		var actor = actors[id]
		var state: Dictionary = states[id]
		if id == local_id:
			_pending = _pending.filter(func(command): return int(command.seq) > int(state.ack))
			actor.correct_prediction(state, _pending, can_move(), _outgoing_attack)
		else:
			actor.remote_state(state)
