extends Node3D
## The host resolves Q from the sender's preset, position and aim. Shields are
## temporary barricades so the lane AI, collision and late joins agree.
const Path = preload("res://scripts/warrior_path.gd")
const WALL_DURATION := 6.0
const WALL_HEALTH := 250
const FOCUS_DURATION := 6.0
const FOCUS_RANGE := 24.0
const PACT_COST := 15
const PACT_HEAL := 150
const PACT_RANGE := 6.0

@onready var arena = get_parent()
var ready_at := {}
var cast_counts := {}
var client_cooldown := 0.0
var feedback := ""
var _message_time := 0.0
var preview: Node3D
var _preview_clock := 0.0
var _walls := {}
var _next_request := 0
var _last_request := {}

func cooldown(peer: int) -> float:
	return maxf(0.0, float(ready_at.get(peer, 0.0)) - arena.now()) if Session.is_host() else client_cooldown

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Q): return
	if not Session.started or Session.overlay_active or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: return
	if arena.round_state != RoundState.DEFENDING or arena.builder.is_building(): return
	var peer := multiplayer.get_unique_id()
	if cooldown(peer) > 0.0: return
	var yaw: float = arena.player_camera.yaw + PI
	var target := ""
	if arena.relic_id_for(peer) == "warlord":
		var candidate = aim_target(arena.actors.get(peer), yaw)
		if candidate: target = str(candidate.name)
	_next_request += 1
	if Session.is_host(): accept(peer, yaw, arena.round_serial, target)
	else: request_cast.rpc_id(1, yaw, arena.round_serial, target, _next_request)
	get_viewport().set_input_as_handled()

@rpc("any_peer", "call_remote", "reliable")
func request_cast(yaw: float, epoch: int, target: String, serial: int) -> void:
	if not Session.is_host() or epoch != arena.round_serial: return
	var peer := multiplayer.get_remote_sender_id()
	if serial <= int(_last_request.get(peer, 0)): return
	_last_request[peer] = serial
	accept(peer, yaw, epoch, target)

func _tell(peer: int, text: String) -> bool:
	if peer == multiplayer.get_unique_id(): _show(text, arena.round_serial)
	elif not Session.is_solo(): _show.rpc_id(peer, text, arena.round_serial)
	return false

@rpc("authority", "call_remote", "reliable")
func _show(text: String, epoch: int) -> void:
	if epoch != arena.round_serial: return
	feedback = text
	_message_time = 1.65

func _process(delta: float) -> void:
	client_cooldown = maxf(0.0, client_cooldown - delta)
	_message_time = maxf(0.0, _message_time - delta)
	if _message_time <= 0: feedback = ""

func _physics_process(delta: float) -> void:
	_preview_clock -= delta
	if _preview_clock > 0.0: return
	_preview_clock = 0.075
	preview = null
	if not Session.started or arena.round_state != RoundState.DEFENDING: return
	var peer := multiplayer.get_unique_id()
	var actor = arena.actors.get(peer)
	if not actor or actor.health <= 0 or cooldown(peer) > 0: return
	match arena.relic_id_for(peer):
		"warlord": preview = aim_target(actor, arena.player_camera.yaw + PI)
		"blood_knight":
			if actor.health > PACT_COST: preview = pact_target(actor)

func _clear_ray(actor: Node3D, target: Node3D, height: float) -> bool:
	var query := PhysicsRayQueryParameters3D.create(actor.global_position + Vector3.UP * 1.7, target.global_position + Vector3.UP * height, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.collider == target

func _in_focus(actor: Node3D, enemy: Node3D, forward: Vector3) -> bool:
	if not enemy or not enemy.active or enemy.health <= 0: return false
	var offset := enemy.global_position - actor.global_position
	if offset.length() > FOCUS_RANGE: return false
	offset.y = 0
	return forward.dot(offset.normalized()) >= cos(deg_to_rad(22.0)) and _clear_ray(actor, enemy, 1.65)

func aim_target(actor: Node3D, yaw: float) -> Node3D:
	if not actor: return null
	var camera: Camera3D = arena.player_camera.camera
	var forward := Vector3(sin(yaw), 0, cos(yaw))
	var best: Node3D
	var score := INF
	for enemy in arena.enemies.values():
		if not enemy.active or enemy.health <= 0: continue
		var aim := 1.0 - forward.dot((enemy.global_position - actor.global_position).normalized())
		if camera:
			var point: Vector3 = enemy.global_position + Vector3.UP * 1.2
			aim = 1.0 + camera.global_basis.z.dot((point - camera.global_position).normalized())
		if aim < score and _in_focus(actor, enemy, forward):
			score = aim
			best = enemy
	return best

func pact_target(actor: Node3D) -> Node3D:
	var nearest := PACT_RANGE
	var best: Node3D
	for wall in arena.builder.placed.values():
		if wall.kind != "barricade" or wall.is_shield or wall.health <= 0 or wall.health >= wall.max_health: continue
		var distance := actor.global_position.distance_to(wall.global_position)
		if distance <= nearest and _clear_ray(actor, wall, 0.8):
			best = wall
			nearest = distance
	return best

func accept(peer: int, yaw: float, epoch: int, target := "") -> bool:
	if not Session.is_host() or not Session.started or arena.round_state != RoundState.DEFENDING: return false
	if not is_finite(yaw) or epoch != arena.round_serial or cooldown(peer) > 0: return false
	var actor = arena.actors.get(peer)
	if not actor or actor.health <= 0: return false
	var key: String = arena.relic_id_for(peer)
	var forward := Vector3(sin(yaw), 0, cos(yaw))
	match key:
		"knight":
			var result: Dictionary
			for reach in [2.5, 1.6, 3.5]:
				result = arena.builder.validate(peer, "barricade", actor.global_position + forward * float(reach), yaw, true)
				if result.reason.is_empty(): break
			if not result.reason.is_empty(): return _tell(peer, "Shield blocked • " + str(result.reason))
			var id := "Shield%d" % peer
			var shield = arena.builder._spawn(id, "barricade", result.position, yaw, peer)
			shield.make_shield()
			shield.max_health = WALL_HEALTH
			shield.health = WALL_HEALTH
			_walls[peer] = WALL_DURATION
			_tell(peer, "Shield Wall • 6s")
		"warlord":
			var enemy = arena.enemies.get(target)
			if not _in_focus(actor, enemy, forward): return _tell(peer, "Aim at an enemy within 24 m")
			var count := 0
			for defense in arena.builder.placed.values():
				if defense.kind == "ballista" and defense.can_target(enemy): count += 1
			if count == 0: return _tell(peer, "No ballista covers this target")
			for other in arena.enemies.values():
				if other.mark_peer("focus") == peer: other.set_mark("focus", 0.0)
			enemy.set_mark("focus", FOCUS_DURATION, peer)
			_tell(peer, "Focus Fire • %d covering" % count)
		"blood_knight":
			if actor.health <= PACT_COST: return _tell(peer, "Blood Pact needs more than 15 HP")
			var wall = pact_target(actor)
			if not wall: return _tell(peer, "Move within 6 m of a damaged barricade")
			var restored := mini(PACT_HEAL, wall.max_health - wall.health)
			actor.set_health(actor.health - PACT_COST)
			wall.heal(restored)
			_tell(peer, "Blood Pact • −15 HP   +%d wall" % restored)
		_: return false
	cast_counts[key] = int(cast_counts.get(key, 0)) + 1
	ready_at[peer] = arena.now() + float(Path.PATHS[key].cooldown)
	return true

func remove_peer(peer: int) -> void:
	if _walls.has(peer):
		arena.builder._erase("Shield%d" % peer)
		_walls.erase(peer)
	for enemy in arena.enemies.values():
		if enemy.mark_peer("focus") == peer: enemy.set_mark("focus", 0.0)
	ready_at.erase(peer)
	_last_request.erase(peer)

func simulate(delta: float) -> void:
	for peer in _walls.keys():
		_walls[peer] -= delta
		var id := "Shield%d" % int(peer)
		if _walls[peer] <= 0 or not arena.builder.placed.has(id):
			arena.builder._erase(id)
			_walls.erase(peer)

func cancel_active() -> void:
	for peer in _walls: arena.builder._erase("Shield%d" % int(peer))
	_walls.clear()
	preview = null
	feedback = ""
	for enemy in arena.enemies.values():
		enemy.set_mark("focus", 0.0)
		enemy.set_mark("pinned", 0.0)

func reset() -> void:
	cancel_active()
	cast_counts.clear()
	ready_at.clear()
	_last_request.clear()
	client_cooldown = 0.0

func snapshot() -> Dictionary:
	var remaining := {}
	for peer in ready_at:
		if cooldown(peer) > 0: remaining[peer] = cooldown(peer)
	return remaining

func apply_snapshot(state: Dictionary) -> void:
	client_cooldown = float(state.get(multiplayer.get_unique_id(), 0.0))
