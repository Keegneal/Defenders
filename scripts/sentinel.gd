extends CharacterBody3D
## The host follows authored lane paths; clients interpolate authoritative state.
const MAX_HEALTH := 180
signal struck_player(actor: CharacterBody3D, amount: int)
@export var max_health := MAX_HEALTH
@export var player_damage := 12
@export_node_path("Path3D") var route_path: NodePath
@export var start_delay := 3.0
@export var lane_offset := 0.0
@export var spawn_back_offset := 0.0
@export var display_name := "Sentinel"
@export var hide_full_health_label := false
@export var body_color := Color("80889b")
@export var move_speed := 1.65
@export var attack_damage := 15
@export var defense_damage := 30
@export var attack_interval := 1.25
var health := MAX_HEALTH
var facing := 0.0
var spawn_position := Vector3.ZERO
var cooldown := 0.0
var deaths := 0
var active := false
var route_points := PackedVector3Array()
var waypoint := 0
var body: Node3D
var title: Label3D
var _remote := false
var _target := Vector3.ZERO
var _yaw := 0.0
var _stagger := 0.0
var _push := Vector3.ZERO
var _flash := 0.0
var _overlay: StandardMaterial3D

func _ready() -> void:
	body = $VisualRoot
	title = $Nameplate
	if display_name == "Bean":
		var material = $VisualRoot/Torso.material_override.duplicate()
		material.albedo_color = body_color
		$VisualRoot/Torso.material_override = material
	# Each enemy owns its hit flash; editing the scene's material still sets its appearance.
	_overlay = ($VisualRoot/Torso.material_overlay as StandardMaterial3D).duplicate()
	for piece in body.get_children():
		if piece is MeshInstance3D:
			piece.material_overlay = _overlay
	reset_for_round()

func reset_for_round() -> void:
	route_points.clear()
	var route := get_node_or_null(route_path) as Path3D if not route_path.is_empty() else null
	if route and route.curve:
		var points: PackedVector3Array = route.curve.get_baked_points()
		for i in range(points.size()):
			var point: Vector3 = points[i]
			var tangent: Vector3 = points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]
			var side := Vector3(tangent.z,0,-tangent.x).normalized()
			var fade := smoothstep(0.0,12.0,point.distance_to(points[-1]))
			route_points.append(route.to_global(point+side*lane_offset*fade))
	if route_points.size()>1 and spawn_back_offset>0.0:
		var backward: Vector3 = (route_points[0]-route_points[1]).normalized()
		route_points.insert(0,route_points[0]+backward*spawn_back_offset)
	if not route_points.is_empty(): global_position = route_points[0]
	spawn_position = position
	waypoint = 0
	health = max_health
	deaths = 0
	active = false
	cooldown = 0.0
	velocity = Vector3.ZERO
	reset_interpolation()
	if body: body.scale = Vector3.ONE
	_update_collision()

func _update_collision() -> void:
	visible = active
	collision_layer = 4 if active and health > 0 else 0
	collision_mask = 3 if active and health > 0 else 0

func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	_overlay.albedo_color.a = minf(0.85, _flash * 8.0)
	if _remote:
		position = position.lerp(_target, 1.0 - exp(-15.0 * delta))
		facing = lerp_angle(facing, _yaw, 1.0 - exp(-15.0 * delta))
	body.rotation.y = lerp_angle(body.rotation.y, facing, 1.0 - exp(-15.0 * delta))
	body.scale.y = lerpf(body.scale.y, 1.0 if health > 0 else 0.12, 1.0 - exp(-10.0 * delta))
	title.text = "%s  %d / %d" % [display_name.to_upper(),health,max_health] if health > 0 else "DEFEATED"
	title.visible = not hide_full_health_label or (health>0 and health<max_health)
	title.modulate = Color("f2b78b") if health > 0 else Color("a4c8c5")

func simulate(actors: Dictionary, delta: float, objective: Node3D, elapsed: float) -> void:
	_remote = false
	cooldown = maxf(0.0, cooldown - delta)
	if health <= 0:
		velocity = Vector3.ZERO
		return
	if not active:
		if elapsed < start_delay: return
		active = true
		_update_collision()
	_stagger = maxf(0.0, _stagger - delta)
	if _stagger > 0.0:
		velocity = _push
		velocity.y = -0.5 if is_on_floor() else maxf(velocity.y - 24.0 * delta, -30.0)
		_push = _push.move_toward(Vector3.ZERO, delta * 16.0)
		move_and_slide()
		return
	var target: CharacterBody3D
	var nearest := 1.85
	for actor in actors.values():
		var distance := global_position.distance_to(actor.global_position)
		if actor.health > 0 and distance < nearest and _line_clear(actor.global_position + Vector3.UP):
			target = actor
			nearest = distance
	velocity = Vector3.ZERO
	if target:
		_face(target.global_position)
		if cooldown <= 0.0:
			struck_player.emit(target,player_damage)
			cooldown = attack_interval
	else:
		while waypoint < route_points.size() and _flat_distance(route_points[waypoint]) < 0.32:
			waypoint += 1
		if waypoint < route_points.size():
			_walk_toward(route_points[waypoint])
		elif objective.health > 0:
			_face(objective.global_position)
			if _flat_distance(objective.global_position) > 2.85:
				_walk_toward(objective.global_position)
			elif cooldown <= 0.0 and _line_clear(objective.global_position, objective):
				objective.damage(attack_damage)
				cooldown = attack_interval
	# A physical defense in the next step becomes the target until destroyed.
	# Players behind it cannot pull the sentinel through the barricade.
	if Vector2(velocity.x,velocity.z).length_squared()>0.001:
		var defense := _blocking_defense(Vector3(velocity.x,0,velocity.z).normalized())
		if defense:
			_face(defense.global_position)
			velocity=Vector3.ZERO
			if cooldown<=0:
				defense.receive_damage(defense_damage)
				cooldown=attack_interval
	velocity.y = -0.5 if is_on_floor() else -10.0
	move_and_slide()

func _flat_distance(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()

func _face(point: Vector3) -> void:
	var direction := point - global_position
	if Vector2(direction.x, direction.z).length_squared() > 0.001:
		facing = atan2(direction.x, direction.z)

func _walk_toward(point: Vector3) -> void:
	var direction := point - global_position
	direction.y = 0
	_face(point)
	if direction.length_squared() > 0.001: velocity = direction.normalized() * move_speed

func _line_clear(point: Vector3, expected: Node3D = null) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP, point, 1)
	var result := get_world_3d().direct_space_state.intersect_ray(ray)
	return result.is_empty() or result.collider == expected

func damage(amount: int) -> void:
	if not active or health <= 0:
		return
	health = maxi(0, health - amount)
	if health == 0:
		deaths += 1
		_update_collision()

func snapshot() -> Dictionary:
	return {"p": position, "y": facing, "hp": health, "deaths": deaths, "active": active, "waypoint": waypoint}

func apply_snapshot(state: Dictionary) -> void:
	_remote = true
	_target = state.p
	_yaw = state.y
	health = state.hp
	deaths = state.deaths
	active = state.active
	waypoint = state.waypoint
	_update_collision()

func reset_interpolation() -> void:
	_remote = false
	_target = Vector3.ZERO
	facing = 0.0
	_yaw = 0.0
	_stagger = 0.0
	_push = Vector3.ZERO
	_flash = 0.0

func stagger(direction: Vector3) -> void:
	_stagger = 0.18
	_push = direction * 2.2

func flash_hit() -> void:
	_flash = 0.1

func _blocking_defense(direction: Vector3) -> StaticBody3D:
	var shape:=BoxShape3D.new()
	shape.size=Vector3(1.3,1.4,1.5)
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=shape
	query.collision_mask=8
	query.transform=Transform3D(Basis(Vector3.UP,atan2(direction.x,direction.z)),global_position+direction*0.9+Vector3.UP*0.85)
	for hit in get_world_3d().direct_space_state.intersect_shape(query,4):
		var defense=hit.collider
		if defense.is_in_group("placed_defenses") and defense.health>0:
			return defense
	return null
