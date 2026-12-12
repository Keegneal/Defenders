extends Node3D
## Local preview/input; host validates, owns and snapshots every placed defense.
const Defense = preload("res://scripts/placed_defense.gd")
const SCENES = {
	"barricade": preload("res://scenes/defenses/barricade.tscn"),
	"ballista": preload("res://scenes/defenses/ballista.tscn"),
}
const LIMIT := 12
const REACH := 8.0
const GRID := 0.5
var placed: Dictionary = {}
var selected := ""
var rotation_offset := 0.0
var preview: StaticBody3D
var range_preview: MeshInstance3D
var candidate := Vector3.ZERO
var candidate_yaw := 0.0
var placement_reason := ""
var message := ""
var _message_left := 0.0
var _next_id := 0
var _request := 0
var _waiting := false
var _wait_left := 0.0
var _last_request: Dictionary = {}
var _last_time: Dictionary = {}
var zone_hint := "" # build HUD: what the defense being placed means for kill zones
var _zone_clock := 0.0
@onready var arena = get_parent()

func is_building() -> bool:
	return not selected.is_empty()

func cancel() -> void:
	selected = ""
	zone_hint = ""
	for defense in placed.values(): defense.zone_preview = false
	if is_instance_valid(preview): preview.queue_free()
	preview = null
	if is_instance_valid(range_preview): range_preview.queue_free()
	range_preview = null

func clear() -> void:
	cancel()
	for defense in placed.values():
		defense.collision_layer = 0
		defense.queue_free()
	placed.clear()
	_last_request.clear()
	_last_time.clear()
	_next_id = 0
	_waiting = false
	_wait_left = 0.0
	message = ""
	_message_left = 0.0

func select(kind: String) -> void:
	if not SCENES.has(kind) or not Session.started or arena.round_state != RoundState.BUILDING: return
	if selected == kind:
		cancel()
		return
	cancel()
	selected = kind
	rotation_offset = 0.0
	preview = SCENES[kind].instantiate()
	preview.ghost = true
	preview.name = "PlacementPreview"
	add_child(preview)
	if kind == "ballista":
		range_preview = MeshInstance3D.new()
		range_preview.name = "BallistaRangePreview"
		add_child(range_preview)

func _unhandled_input(event: InputEvent) -> void:
	if not Session.started or Session.overlay_active or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1: select("barricade")
			KEY_2: select("ballista")
			KEY_R:
				if is_building(): rotation_offset = wrapf(rotation_offset + PI / 4, -PI, PI)
			KEY_X: reclaim_aimed()
			KEY_ESCAPE:
				cancel()
				return # Arena opens the normal menu.
			_: return
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and is_building():
		if event.button_index == MOUSE_BUTTON_LEFT: place_local()
		elif event.button_index == MOUSE_BUTTON_RIGHT: cancel()
		else: return
		get_viewport().set_input_as_handled()

## Every peer works out which barricades sit in a ballista's arc; defenses never move, so a few
## checks a second are plenty.
func _update_kill_zones(delta: float) -> void:
	_zone_clock -= delta
	if _zone_clock > 0.0: return
	_zone_clock = 0.25
	var ballistas: Array = placed.values().filter(func(d): return d.kind == "ballista" and d.health > 0)
	for defense in placed.values():
		if defense.kind == "barricade": defense.zone_covered = defense.health > 0 and ballistas.any(func(b): return b.covers(defense.global_position))

func _process(delta: float) -> void:
	_message_left = maxf(0.0, _message_left - delta)
	_update_kill_zones(delta)
	if _waiting:
		_wait_left -= delta
		if _wait_left <= 0.0: _waiting = false
	if not is_building(): return
	var own = arena.actors.get(multiplayer.get_unique_id())
	if not Session.started or arena.round_state != RoundState.BUILDING or not own or own.health <= 0:
		cancel()
		return
	preview.visible = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not Session.overlay_active
	if range_preview: range_preview.visible = preview.visible
	if not preview.visible or not arena.player_camera.camera: return
	var origin: Vector3 = arena.player_camera.camera.global_position
	var direction: Vector3 = -arena.player_camera.camera.global_basis.z
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 40, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var desired: Vector3 = hit.position if not hit.is_empty() else own.global_position + Vector3(sin(arena.player_camera.yaw + PI), 0, cos(arena.player_camera.yaw + PI)) * 5
	var flat := Vector2(desired.x - own.global_position.x, desired.z - own.global_position.z)
	if flat.length() > 6.5:
		flat = flat.normalized() * 6.5
		desired = own.global_position + Vector3(flat.x, 0, flat.y)
	candidate_yaw = wrapf(arena.player_camera.yaw + PI + rotation_offset, -PI, PI)
	var result := validate(multiplayer.get_unique_id(), selected, desired, candidate_yaw)
	candidate = result.position
	placement_reason = result.reason
	preview.global_position = candidate
	preview.global_rotation.y = candidate_yaw
	preview.preview_valid(placement_reason.is_empty() and not _waiting)
	if range_preview: _draw_range()
	_preview_kill_zone()

## Kill-zone preview: a barricade spot inside a ballista's arc, or the barricades a new ballista would cover.
func _preview_kill_zone() -> void:
	zone_hint = ""
	for defense in placed.values(): defense.zone_preview = false
	if selected == "barricade":
		var covered := placed.values().any(func(d): return d.kind == "ballista" and d.covers(candidate))
		preview.zone_preview = covered
		if covered: zone_hint = "KILL ZONE: a ballista covers this spot"
	elif selected == "ballista":
		var count := 0
		for defense in placed.values():
			if defense.kind == "barricade" and defense.health > 0 and preview.covers(defense.global_position):
				defense.zone_preview = true
				count += 1
		if count > 0: zone_hint = "KILL ZONE: covers %d barricade%s" % [count, "" if count == 1 else "s"]

func _draw_range() -> void:
	var mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.4, 0.85, 0.95, 1)
	mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, material)
	mesh.surface_add_vertex(candidate + Vector3.UP * 0.08)
	for i in range(41):
		var angle := candidate_yaw + deg_to_rad(-preview.half_arc_degrees + 2 * preview.half_arc_degrees * i / 40.0)
		var p: Vector3 = candidate + Vector3(sin(angle), 0, cos(angle)) * preview.attack_range
		var h := _terrain_height(p)
		p.y = (h if is_finite(h) else candidate.y) + 0.08
		mesh.surface_add_vertex(p)
	mesh.surface_add_vertex(candidate + Vector3.UP * 0.08)
	mesh.surface_end()
	range_preview.mesh = mesh

func _terrain_height(p: Vector3) -> float:
	var terrain = arena.get_node("Courtyard").get_node_or_null("Terrain")
	return terrain.data.get_height(p) if terrain is Terrain3D else NAN

func _corners(p: Vector3, yaw: float, half: Vector2) -> PackedVector3Array:
	var points := PackedVector3Array([p])
	for x in [-half.x, half.x]:
		for z in [-half.y, half.y]:
			points.append(p + Basis(Vector3.UP, yaw) * Vector3(x, 0, z))
	return points

func _overlaps(a: Vector3, ay: float, ah: Vector2, b: Vector3, by: float, bh: Vector2) -> bool:
	var axes := [Vector2(cos(ay), -sin(ay)), Vector2(sin(ay), cos(ay)), Vector2(cos(by), -sin(by)), Vector2(sin(by), cos(by))]
	var d := Vector2(b.x - a.x, b.z - a.z)
	for axis in axes:
		var ra: float = absf(axis.dot(axes[0])) * ah.x + absf(axis.dot(axes[1])) * ah.y
		var rb: float = absf(axis.dot(axes[2])) * bh.x + absf(axis.dot(axes[3])) * bh.y
		if absf(d.dot(axis)) >= ra + rb + 0.08: return false
	return true

func validate(peer: int, kind: String, p: Vector3, yaw: float, shield := false) -> Dictionary:
	var result := {"position": Vector3.ZERO, "reason": ""}
	if not SCENES.has(kind) or not p.is_finite() or not is_finite(yaw) or absf(p.x) > 512 or absf(p.z) > 512:
		result.reason = "Invalid placement"
		return result
	p.x = snappedf(p.x, GRID)
	p.z = snappedf(p.z, GRID)
	var height := _terrain_height(p)
	if not is_finite(height):
		result.reason = "Aim at the terrain"
		result.position = Vector3(p.x, 0, p.z)
		return result
	p.y = height
	result.position = p
	var own = arena.actors.get(peer)
	var phase := RoundState.DEFENDING if shield else RoundState.BUILDING
	if not Session.started or arena.round_state != phase or not own or own.health <= 0:
		result.reason = "Build during the build phase while alive"
		return result
	if own.global_position.distance_to(p) > REACH:
		result.reason = "Move closer (8 m reach)"
		return result
	if not shield and placed.size() >= LIMIT:
		result.reason = "Team limit reached (12 defenses)"
		return result
	var cost: int = 0 if shield else arena.relic_for(peer).build_cost(kind)
	var have: float = arena.relic_for(peer).balance(peer)
	if cost > 0 and have < cost:
		result.reason = "Needs %d supplies (you have %d)" % [cost, floori(have)]
		return result
	var half: Vector2 = Defense.footprint(kind) * 0.5
	var low := height
	var high := height
	for corner in _corners(p, yaw, half):
		var h := _terrain_height(corner)
		if not is_finite(h):
			result.reason = "Keep the whole defense on terrain"
			return result
		low = minf(low, h)
		high = maxf(high, h)
	if high - low > 0.5:
		result.reason = "Ground is too uneven"
		return result
	p.y = high + 0.025
	result.position = p
	for defense in placed.values():
		if defense.health > 0 and _overlaps(p, yaw, half, defense.global_position, defense.global_rotation.y, Defense.footprint(defense.kind) * 0.5):
			result.reason = "Another defense is in the way"
			return result
	var shape := BoxShape3D.new()
	shape.size = Vector3(half.x * 2, Defense.body_height(kind) - 0.12, half.y * 2)
	var volume := PhysicsShapeQueryParameters3D.new()
	volume.shape = shape
	volume.transform = Transform3D(Basis(Vector3.UP, yaw), p + Vector3.UP * (Defense.body_height(kind) * 0.5 + 0.12))
	volume.collision_mask = 7
	if not get_world_3d().direct_space_state.intersect_shape(volume, 1).is_empty():
		result.reason = "Blocked by a building, player, or enemy"
		return result
	var query := PhysicsRayQueryParameters3D.create(own.global_position + Vector3.UP * 1.3, p + Vector3.UP * 0.7, 1)
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty(): result.reason = "Cannot build through walls"
	return result

## Warrior Trial: what this defense costs to place (0 when building is free).
func cost_of(kind: String) -> int:
	return arena.relic_for(multiplayer.get_unique_id()).build_cost(kind)

func place_local() -> void:
	if not is_building() or _waiting: return
	if not placement_reason.is_empty():
		_feedback(placement_reason)
		return
	_request += 1
	_waiting = true
	_wait_left = 3.0
	if Session.is_host(): _accept(multiplayer.get_unique_id(), selected, candidate, candidate_yaw, arena.round_serial, _request)
	else: _request_place.rpc_id(1, selected, candidate, candidate_yaw, arena.round_serial, _request)

@rpc("any_peer", "call_remote", "reliable")
func _request_place(kind: String, p: Vector3, yaw: float, epoch: int, request: int) -> void:
	if Session.is_host(): _accept(multiplayer.get_remote_sender_id(), kind, p, yaw, epoch, request)

func _accept(peer: int, kind: String, p: Vector3, yaw: float, epoch: int, request: int) -> void:
	if not Session.is_host() or not Session.started or not arena.actors.has(peer): return
	if epoch != arena.round_serial or request <= int(_last_request.get(peer, 0)): return
	_last_request[peer] = request
	var reason := ""
	if arena.now() - float(_last_time.get(peer, -10)) < 0.15: reason = "Place one at a time"
	_last_time[peer] = arena.now()
	var result := validate(peer, kind, p, yaw)
	if reason.is_empty(): reason = result.reason
	if reason.is_empty():
		_next_id += 1
		var defense = _spawn("Defense%d" % _next_id, kind, result.position, yaw, peer)
		# Charged only once the defense exists; rejected and duplicate requests never reach here.
		var cost: int = arena.relic_for(peer).build_cost(kind)
		defense.paid = cost
		arena.relic_for(peer).pay(peer, cost)
		arena.wave_stats.note_built(kind, 1)
		_feedback_to(peer, request, "Placed %s%s" % [kind, "  −%d supplies" % cost if cost > 0 else ""])
	else:
		_feedback_to(peer, request, reason)

func _spawn(id: String, kind: String, p: Vector3, yaw: float, peer: int) -> StaticBody3D:
	var defense = SCENES[kind].instantiate()
	defense.name = id
	defense.owner_peer = peer
	add_child(defense)
	arena.progression.configure_defense(defense)
	defense.global_position = p
	defense.global_rotation.y = yaw
	defense.aim = yaw
	defense.struck.connect(arena.report_trap_hit)
	placed[id] = defense
	return defense

func simulate(delta: float) -> void:
	if not Session.is_host(): return
	for id in placed.keys():
		var defense = placed[id]
		if defense.health <= 0: _erase(id)
		else: defense.simulate(arena.enemies, delta)

func _erase(id: String) -> void:
	if not placed.has(id): return
	var defense = placed[id]
	defense.collision_layer = 0
	defense.hide()
	remove_child(defense)
	defense.queue_free()
	placed.erase(id)

func reclaim_aimed() -> void:
	if not arena.player_camera.camera: return
	var origin: Vector3 = arena.player_camera.camera.global_position
	var query := PhysicsRayQueryParameters3D.create(origin, origin - arena.player_camera.camera.global_basis.z * 25, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or not hit.collider.is_in_group("placed_defenses"):
		_feedback("Aim at your defense to reclaim it")
		return
	var id := str(hit.collider.name)
	if Session.is_host(): _remove_owned(multiplayer.get_unique_id(), id, arena.round_serial)
	else: _request_remove.rpc_id(1, id, arena.round_serial)

@rpc("any_peer", "call_remote", "reliable")
func _request_remove(id: String, epoch: int) -> void:
	if Session.is_host(): _remove_owned(multiplayer.get_remote_sender_id(), id, epoch)

func _remove_owned(peer: int, id: String, epoch: int) -> void:
	if not Session.started or arena.round_state != RoundState.BUILDING or epoch != arena.round_serial or not placed.has(id) or not arena.actors.has(peer): return
	var defense = placed[id]
	var own = arena.actors[peer]
	if defense.owner_peer != peer or own.health <= 0 or own.global_position.distance_to(defense.global_position) > REACH:
		_feedback_to(peer, 0, "Reclaim your own defense within 8 m")
		return
	var ray := PhysicsRayQueryParameters3D.create(own.global_position + Vector3.UP * 1.3, defense.global_position + Vector3.UP * 0.7, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and hit.collider != defense: return
	var paid: int = defense.paid
	var kind: String = defense.kind
	_erase(id)
	# Exact refund to the owner; defenses destroyed in combat are erased elsewhere and refund nothing.
	arena.relic_for(peer).refund(peer, paid)
	arena.wave_stats.note_built(kind, -1)
	_feedback_to(peer, 0, "Defense reclaimed%s" % ("  +%d supplies" % paid if paid > 0 else ""))

func _feedback_to(peer: int, request: int, text: String) -> void:
	if peer == multiplayer.get_unique_id(): _result(request, text, arena.round_serial)
	else: _result.rpc_id(peer, request, text, arena.round_serial)

@rpc("authority", "call_remote", "reliable")
func _result(request: int, text: String, epoch: int) -> void:
	if epoch != arena.round_serial: return
	if request == _request: _waiting = false
	_feedback(text)

func _feedback(text: String) -> void:
	message = text
	_message_left = 2.5

func snapshot() -> Dictionary:
	var states := {}
	for id in placed: states[id] = placed[id].snapshot()
	return states

func apply_snapshot(states: Dictionary) -> void:
	for id in placed.keys():
		if not states.has(id): _erase(id)
	for id in states:
		var state: Dictionary = states[id]
		if not placed.has(id): _spawn(id, state.k, to_global(state.p), state.y, state.owner)
		placed[id].apply_snapshot(state)

func hint() -> String:
	var count := "Defenses %d / %d" % [placed.size(), LIMIT]
	if is_building():
		var reason := "Ready" if placement_reason.is_empty() else placement_reason
		if _waiting: reason = "Placing..."
		return "%s  |  %s  |  %s\nClick Place  •  R Rotate 45°  •  Right-click Cancel  •  X Reclaim yours" % [selected.to_upper(), count, reason]
	return (message + "  |  " if _message_left > 0 else "") + count + "\n1 Barricade  •  2 Ballista  •  X Reclaim yours"
