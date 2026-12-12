class_name CommandBuffer
extends Node
## Sequences local input, validates remote commands, and replays unacknowledged prediction.

var arena: Node
var input_source: Callable # Optional input provider for automated and network tests.
var _sequence := -1
var _pending: Array = []
var _queues: Dictionary = {}
var _last_input: Dictionary = {}

func add_peer(peer: int) -> void:
	_queues[peer] = []
	_last_input[peer] = -1

func remove_peer(peer: int) -> void:
	_queues.erase(peer)
	_last_input.erase(peer)

func reset() -> void:
	_sequence = -1
	_pending.clear()
	_queues.clear()
	_last_input.clear()

func reset_wave() -> void:
	for peer in _queues: _queues[peer] = []

func clear_pending() -> void:
	_pending.clear()

func last_sequence(peer: int) -> int:
	return _last_input[peer]

func simulate_local(actor: CharacterBody3D, delta: float) -> Array:
	var command := sample()
	_sequence += 1
	command.seq = _sequence
	command.round = arena.round_serial
	var attack: Dictionary = arena.melee.take_outgoing_attack()
	if not attack.is_empty(): command.attack = attack
	if Session.is_host():
		actor.simulate(command.motion, command.yaw, delta, command.get("jump", false), command.get("charge", false) and can_charge(actor.peer_id))
		_last_input[actor.peer_id] = _sequence
		return []
	actor.simulate_command(command, delta)
	_pending.append(command)
	if _pending.size() > 120:
		Session.leave("The host stopped responding.")
		return []
	return _pending.slice(maxi(0, _pending.size() - 8))

func simulate_remote(peer: int, actor: CharacterBody3D, delta: float) -> void:
	var queue: Array = _queues[peer]
	if queue.is_empty():
		actor.simulate(Vector2.ZERO, actor.facing, delta, actor.jump_held(), actor._charge_held and can_charge(peer))
		return
	var command: Dictionary = queue.pop_front()
	if not arena.is_round_over() and command.has("attack"):
		arena.melee.accept_attack(peer, command.attack.yaw, command.attack.request)
	var can_move: bool = arena.can_move()
	actor.simulate(command.motion if can_move else Vector2.ZERO, command.yaw, delta, can_move and command.get("jump", false), command.get("charge", false) and can_charge(peer))
	_last_input[peer] = command.seq

func reconcile(actor: CharacterBody3D, state: Dictionary) -> void:
	_pending = _pending.filter(func(command): return int(command.seq) > int(state.ack))
	actor.correct_prediction(state, _pending, arena.can_move(), arena.melee.outgoing_attack())

## The Warrior shares a predicted mobility dash across all paths.
func can_charge(peer: int = 0) -> bool:
	if peer == 0: peer = multiplayer.get_unique_id()
	return arena.round_state == RoundState.DEFENDING and arena.relic_id_for(peer) in ["knight", "warlord", "blood_knight", "blood"]

func sample() -> Dictionary:
	if not arena.can_move(): return movement_command(Vector2.ZERO)
	if input_source.is_valid():
		return input_source.call()
	var axis := Vector2.ZERO
	var jump := false
	var charge := false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not Session.overlay_active:
		axis = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		jump = Input.is_action_pressed("jump")
		charge = Input.is_physical_key_pressed(KEY_SHIFT) and can_charge() and not arena.builder.is_building()
	return movement_command(axis, jump, charge)

func movement_command(axis: Vector2, jump: bool = false, charge: bool = false) -> Dictionary:
	var world := Basis(Vector3.UP, arena.player_camera.yaw) * Vector3(axis.x, 0, axis.y)
	# Armed locomotion faces the camera aim. S backpedals; A/D strafe.
	return {"motion": Vector2(world.x, world.z), "yaw": wrapf(arena.player_camera.yaw + PI, -PI, PI), "jump": jump, "charge": charge}

func receive(id: int, commands: Array) -> void:
	if not Session.is_host() or not Session.started or commands.size() > 8:
		return
	if not _queues.has(id):
		return
	var queue: Array = _queues[id]
	for value in commands:
		if not value is Dictionary:
			continue
		var command: Dictionary = value
		if command.get("round", -1) != arena.round_serial:
			continue
		if not command.get("seq") is int or not command.get("motion") is Vector2:
			continue
		if not command.get("yaw") is float and not command.get("yaw") is int:
			continue
		var seq: int = command.seq
		var motion: Vector2 = command.motion
		var yaw: float = command.yaw
		if not command.get("jump", false) is bool or not command.get("charge", false) is bool:
			continue
		if seq <= int(_last_input[id]) or seq > int(_last_input[id]) + 120 or not motion.is_finite() or not is_finite(yaw):
			continue
		if queue.size() >= 30 or queue.any(func(c): return int(c.seq) == seq):
			continue
		var accepted := {"seq": seq, "motion": motion.limit_length(1.0), "yaw": wrapf(yaw, -PI, PI), "jump": command.get("jump", false), "charge": command.get("charge", false)}
		var attack = command.get("attack", {})
		if attack is Dictionary and attack.get("request") is int and attack.get("yaw") is float and is_finite(attack.yaw):
			accepted.attack = {"request":attack.request,"yaw":wrapf(attack.yaw,-PI,PI)}
		queue.append(accepted)
	queue.sort_custom(func(a, b): return int(a.seq) < int(b.seq))
