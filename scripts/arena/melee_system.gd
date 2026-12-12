class_name MeleeSystem
extends Node
## Owns sword combat authority, input buffering, and local swing prediction.

signal strike(enemy: Node, peer: int)

const Combat = preload("res://scripts/combat.gd")

var arena: Node
var _cooldowns: Dictionary = {}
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

func add_peer(peer: int) -> void:
	_last_attack_requests[peer] = 0
	_reset_peer_wave(peer)

func remove_peer(peer: int) -> void:
	_cooldowns.erase(peer)
	_attack_buffers.erase(peer)
	_last_attack_requests.erase(peer)
	_combo_steps.erase(peer)
	_last_attacks.erase(peer)

func reset() -> void:
	stop_round()
	_cooldowns.clear()
	_last_attack_requests.clear()
	_combo_steps.clear()
	_last_attacks.clear()
	_local_attack_request = 0
	reset_local()
	_local_attack_ready = 0.0

func reset_wave() -> void:
	stop_round()
	reset_local()
	for peer in _cooldowns: _reset_peer_wave(peer)

func _reset_peer_wave(peer: int) -> void:
	_cooldowns[peer] = 0.0
	_combo_steps[peer] = -1
	_last_attacks[peer] = -10.0

func stop_round() -> void:
	_hits.clear()
	_attack_buffers.clear()
	_outgoing_attack.clear()

func cancel_buffer(peer: int) -> void:
	_attack_buffers.erase(peer)

func simulate_local() -> void:
	var now: float = arena.now()
	if arena.round_state == RoundState.DEFENDING and _local_buffer_until >= now and _local_buffer_until > 0.0 and now >= _local_attack_ready:
		_local_buffer_until = 0.0
		_begin_local_attack()
	if not arena.builder.is_building() and not Session.overlay_active and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		attack_local()

func simulate_peer(peer: int, delta: float) -> void:
	_cooldowns[peer] = maxf(0.0, float(_cooldowns[peer]) - delta)
	if float(_cooldowns[peer]) <= 0.0 and _attack_buffers.has(peer):
		var buffered: Dictionary = _attack_buffers[peer]
		_attack_buffers.erase(peer)
		if float(buffered.expires) >= arena.now():
			_start_attack(peer, buffered.yaw, buffered.request)

func outgoing_attack() -> Dictionary:
	return _outgoing_attack

func take_outgoing_attack() -> Dictionary:
	var attack := _outgoing_attack
	_outgoing_attack = {}
	return attack

func update_hit_marker(delta: float) -> void:
	hit_marker = maxf(0.0, hit_marker - delta)

func _aim_yaw(origin: Vector3, desired: float) -> float:
	var target: CharacterBody3D
	var nearest := Combat.ASSIST_REACH
	for sentinel in arena.enemies.values():
		if not sentinel.active or sentinel.health <= 0: continue
		var offset: Vector3 = sentinel.global_position - origin
		offset.y = 0
		if offset.length() < nearest and offset.length_squared() > 0.001 and Combat.forward(desired).dot(offset.normalized()) >= cos(deg_to_rad(Combat.ASSIST_HALF_ARC)):
			target = sentinel
			nearest = offset.length()
	return Combat.aim_yaw(origin, desired, target.global_position if target else origin, target != null)

func reset_local() -> void:
	_local_attack_ready = arena.now()
	_local_buffer_until = 0.0
	_local_combo_step = -1
	_local_last_attack = -10.0
	_outgoing_attack.clear()
	hit_marker = 0.0

func attack_local() -> void:
	if arena.builder.is_building(): return
	if not Session.started or arena.round_state != RoundState.DEFENDING:
		return
	var own = arena.actors.get(multiplayer.get_unique_id())
	if own == null or own.health <= 0 or own.cast_remaining>0:
		return
	if arena.now() < _local_attack_ready:
		if _local_attack_ready - arena.now() <= Combat.INPUT_BUFFER:
			_local_buffer_until = _local_attack_ready + 0.12
		return
	_begin_local_attack()

func _begin_local_attack() -> void:
	var own = arena.actors.get(multiplayer.get_unique_id())
	if own == null or own.health <= 0 or own.cast_remaining>0:
		return
	var command: Dictionary = arena.command_buffer.sample()
	var desired_yaw: float = command.yaw
	var yaw := _aim_yaw(own.global_position, desired_yaw)
	_local_attack_request += 1
	_local_combo_step = (_local_combo_step + 1) % 2 if arena.now() - _local_last_attack <= Combat.COMBO_RESET else 0
	_local_last_attack = arena.now()
	_local_attack_ready = arena.now() + Combat.DURATION
	_local_buffer_until = 0.0
	if Session.is_host():
		accept_attack(1, desired_yaw, _local_attack_request)
	else:
		own.predict_attack(_local_attack_request, _local_combo_step, yaw)
		# The swing travels with its movement tick, so host simulation and replay
		# apply its slowdown and step at the same point in the input sequence.
		_outgoing_attack = {"request":_local_attack_request,"step":_local_combo_step,"yaw":desired_yaw,"predicted_yaw":yaw}

func accept_attack(id: int, yaw: float, request: int) -> void:
	if not Session.started or arena.round_state != RoundState.DEFENDING or not arena.actors.has(id) or not is_finite(yaw):
		return
	if request <= int(_last_attack_requests[id]) or request > int(_last_attack_requests[id]) + 1024:
		return
	_last_attack_requests[id] = request
	if float(_cooldowns[id]) > 0.0:
		if float(_cooldowns[id]) <= Combat.INPUT_BUFFER:
			_attack_buffers[id] = {"yaw": yaw, "request": request, "expires": arena.now() + Combat.INPUT_BUFFER + 0.1}
		return
	_start_attack(id, yaw, request)

func _start_attack(id: int, yaw: float, request: int) -> void:
	var actor = arena.actors[id]
	if actor.health <= 0 or actor.cast_remaining>0:
		return
	var step: int = (int(_combo_steps[id]) + 1) % 2 if arena.now() - float(_last_attacks[id]) <= Combat.COMBO_RESET else 0
	_combo_steps[id] = step
	_last_attacks[id] = arena.now()
	_cooldowns[id] = Combat.DURATION
	actor.attack_yaw = _aim_yaw(actor.global_position, yaw)
	actor.facing = actor.attack_yaw
	actor.attack_remaining = Combat.DURATION
	actor.show_attack(actor.attack_serial + 1, step, request)
	_hits.append({"id": id, "start": arena.now() + Combat.ACTIVE_START[step], "end": arena.now() + Combat.ACTIVE_END[step], "serial": actor.attack_serial, "step": step})

func resolve_hits() -> void:
	for index in range(_hits.size() - 1, -1, -1):
		var hit: Dictionary = _hits[index]
		if arena.now() < float(hit.start): continue
		if arena.now() > float(hit.end) or not arena.actors.has(hit.id):
			_hits.remove_at(index)
			continue
		var actor = arena.actors[hit.id]
		if actor.health <= 0 or actor.attack_serial != int(hit.serial):
			_hits.remove_at(index)
			continue
		var candidates: Array = arena.enemies.values()
		var hit_count := 0
		candidates.sort_custom(func(a, b): return actor.global_position.distance_squared_to(a.global_position) < actor.global_position.distance_squared_to(b.global_position))
		for sentinel in candidates:
			if not sentinel.active or sentinel.health <= 0: continue
			var direction: Vector3 = sentinel.global_position - actor.global_position
			direction.y = 0
			if direction.length() > Combat.REACH or Combat.forward(actor.attack_yaw).dot(direction.normalized()) < cos(deg_to_rad(Combat.HALF_ARC)): continue
			var ray := PhysicsRayQueryParameters3D.create(actor.global_position + Vector3.UP, sentinel.global_position + Vector3.UP, 1)
			if not actor.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): continue
			var damage: int = roundi(actor.stats.melee_damage * arena.relic_for(hit.id).damage_multiplier(hit.id))
			sentinel.damage(damage)
			strike.emit(sentinel, hit.id)
			var step: int = clampi(int(hit.get("step", 0)), 0, Combat.KNOCKBACK.size() - 1)
			# Preserve a barricade's firing lane when the Warrior joins the fight.
			if not sentinel.has_mark("pinned") and sentinel._melee.kind != "defense":
				sentinel.knockback(direction.normalized(), Combat.KNOCKBACK_TIME[step], Combat.KNOCKBACK[step])
			hit_count += 1
			var contact: Vector3 = sentinel.global_position + Vector3.UP * 1.3 - direction.normalized() * 0.45
			arena.report_hit(hit.id, sentinel, contact, damage)
			if hit_count >= actor.stats.cleave_targets: break
		if hit_count > 0: _hits.remove_at(index)
