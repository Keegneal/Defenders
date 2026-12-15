extends CharacterBody3D
## The host follows authored lane paths; clients interpolate authoritative state.
const Bestiary = preload("res://scripts/arena/bestiary.gd")
var species := Bestiary.SKELETON
var in_tar := false
var _base_combat: Dictionary
const MAX_HEALTH := 180
const ROUTE_LOOKAHEAD := 1.2
const DEFENDER_RADIUS := 0.34
signal struck_player(actor: CharacterBody3D, amount: int)
## Host: this enemy's health reached zero. Its marks are still on it, so relics can read them.
signal died(enemy: CharacterBody3D, source: String)
## Colours for the ground ring of each mark. A mark without an entry is still tracked, just not drawn.
const MARK_COLORS := {"bleed": Color("ee526d"), "doom": Color("8fe3b5"), "pinned": Color("82c9ff"), "focus": Color("ffbd49")}
@export var max_health := MAX_HEALTH
@export var player_damage := 12
@export_node_path("Path3D") var route_path: NodePath
@export var start_delay := 3.0
@export var lane_offset := 0.0
@export var spawn_back_offset := 0.0
@export var display_name := "Sentinel"
@export var hide_full_health_label := false
@export var body_color := Color("80889b")
## How strongly body_color tints the model's own materials (0 keeps them as authored).
@export_range(0.0, 1.0, 0.05) var lane_tint := 0.0
@export var move_speed := 1.65
@export var attack_damage := 15
@export var defense_damage := 30
@export var attack_interval := 1.25
@export_range(0.05, 1.0, 0.05) var attack_windup := 0.35
@export_range(0.0, 1.0, 0.05) var crowd_gap := 0.4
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
var _crowd_query := PhysicsShapeQueryParameters3D.new()
var body_radius := 0.5
var _melee
var _visible_windup := 0.0
var _stuck_time := 0.0
var _sidestep_left := 0.0
var _sidestep_side := 1.0
var _sidestep_direction := Vector3.ZERO
var _on_route := false # Walking the lane rather than fighting or queueing at a target.
## Shared marks any relic can read or apply: id -> {"left": seconds, "peer": who applied it last}.
## Only "left" is replicated; source peers stay on the host.
var marks: Dictionary = {}
## Bleed is the Blood relic's mark. Kept as a property so existing code reads it unchanged.
var bleed_remaining: float:
	get: return mark_left("bleed")
	set(value): set_mark("bleed", value)
var _defense_stall := 0.0 # seconds engaged on a defense without being able to hit it
var _ignored_defense: Node = null # a defense this body gave up on reaching
var _ignore_left := 0.0
var killed_by := "" # host: what landed the killing blow (wave stats)
var damage_by: Dictionary = {} # host: source -> damage dealt this wave
var _mark_rings: Dictionary = {} # mark id -> MeshInstance3D
var _animation: AnimationPlayer
var _clips: Dictionary = {}
var _clip_until := 0.0
var _shown_active := false
var _shown_dead := false
var _shown_windup := false
var _last_render_position := Vector3.ZERO
static var _mark_mesh: TorusMesh
static var _mark_materials: Dictionary = {}
static var _tinted_materials: Dictionary = {}

func _ready() -> void:
	_melee = preload("res://scripts/enemy_melee.gd").new(self)
	body_radius = ($Collider.shape as CapsuleShape3D).radius
	var neighborhood := SphereShape3D.new()
	neighborhood.radius = body_radius + 0.65 + crowd_gap
	_crowd_query.shape = neighborhood
	_crowd_query.collision_mask = 6 # Enemies, plus defenders to step around.
	_crowd_query.exclude = [get_rid()]
	_base_combat = {"player": player_damage, "core": attack_damage, "wall": defense_damage, "interval": attack_interval, "windup": attack_windup}
	body = $VisualRoot
	title = $Nameplate
	var pieces: Array[Node] = body.find_children("*", "MeshInstance3D", true, false)
	# Each enemy owns its hit flash; editing the scene's material still sets its appearance.
	for piece in pieces:
		if piece.material_overlay is StandardMaterial3D:
			_overlay = piece.material_overlay.duplicate()
			break
	if _overlay == null:
		_overlay = StandardMaterial3D.new()
		_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_overlay.albedo_color = Color(1, 0.85, 0.55, 0)
	_bind_model(pieces)
	if _mark_mesh == null:
		_mark_mesh = TorusMesh.new()
		_mark_mesh.inner_radius = 0.54
		_mark_mesh.outer_radius = 0.62
		_mark_mesh.rings = 16
		_mark_mesh.ring_segments = 6
	var ring_index := 0
	for id in MARK_COLORS:
		if not _mark_materials.has(id):
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = MARK_COLORS[id]
			_mark_materials[id] = material
		var ring := MeshInstance3D.new()
		ring.name = "BleedMarker" if id == "bleed" else "%sMarker" % str(id).capitalize()
		ring.mesh = _mark_mesh
		ring.material_override = _mark_materials[id]
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Nested rings, so two marks on one enemy both read.
		ring.position.y = 0.06 + ring_index * 0.02
		ring.scale = Vector3.ONE * (1.0 + ring_index * 0.22)
		ring.visible = false
		add_child(ring)
		_mark_rings[id] = ring
		ring_index += 1
	reset_for_round()

func configure_species(kind: int, base_hp: int, base_speed: float) -> void:
	max_health = maxi(1, roundi(base_hp * Bestiary.HEALTH[kind]))
	move_speed = base_speed * Bestiary.SPEED[kind]
	if species != kind: _set_model(kind)
	_restore_combat()

func _restore_combat() -> void:
	match species:
		Bestiary.IMP:
			player_damage = 2
			attack_damage = 3
			defense_damage = 5
			attack_interval = 1.1
			attack_windup = 0.30
		Bestiary.PUGLIN:
			player_damage = 8
			attack_damage = 10
			defense_damage = 28
			attack_interval = 2.0
			attack_windup = 0.54
		_:
			player_damage = _base_combat.player
			attack_damage = _base_combat.core
			defense_damage = _base_combat.wall
			attack_interval = _base_combat.interval
			attack_windup = _base_combat.windup

func _set_model(kind: int) -> void:
	species = kind
	display_name = Bestiary.NAMES[kind]
	var old := body.get_node("Model")
	body.remove_child(old)
	old.queue_free()
	var next := Bestiary.model_for(kind)
	body.add_child(next)
	_animation = null
	_clips.clear()
	title.position.y = [2.5, 1.95, 2.62][kind]
	_bind_model(next.find_children("*", "MeshInstance3D", true, false))

func _bind_model(pieces: Array[Node]) -> void:
	for piece in pieces:
		piece.material_overlay = _overlay
		if lane_tint > 0.0:
			var material := piece.get_active_material(0) as StandardMaterial3D
			if material == null: continue
			# Share one tinted material per lane colour instead of one per enemy.
			var key := "%s:%s:%s" % [material.get_instance_id(), body_color.to_html(), lane_tint]
			if not _tinted_materials.has(key):
				var tinted := material.duplicate() as StandardMaterial3D
				tinted.albedo_color = material.albedo_color.lerp(body_color, lane_tint)
				_tinted_materials[key] = tinted
			piece.material_override = _tinted_materials[key]
	_setup_animation()

## Seconds left on a mark (0 when absent).
func mark_left(id: String) -> float:
	return float(marks[id].left) if marks.has(id) else 0.0

func has_mark(id: String) -> bool:
	return mark_left(id) > 0.0

func has_any_mark() -> bool:
	for id in marks:
		if float(marks[id].left) > 0.0: return true
	return false

## The player who applied a mark most recently (host only; 0 when unknown).
func mark_peer(id: String) -> int:
	return int(marks[id].get("peer", 0)) if marks.has(id) else 0

## Sets a mark's remaining time; 0 or less removes it. peer < 0 keeps the previous source.
func set_mark(id: String, seconds: float, peer: int = -1) -> void:
	if seconds <= 0.0:
		marks.erase(id)
		return
	var source := peer if peer >= 0 else mark_peer(id)
	marks[id] = {"left": seconds, "peer": source}

## Applies a mark for at least this long; a longer mark already in place is kept.
func apply_mark(id: String, seconds: float, peer: int) -> void:
	set_mark(id, maxf(seconds, mark_left(id)), peer)

func clear_marks() -> void:
	marks.clear()

## Host: marks tick down on their own unless a relic owns their timing (Blood sets bleed itself).
func tick_marks(delta: float, skip: Array = []) -> void:
	for id in marks.keys():
		if id in skip: continue
		marks[id].left = float(marks[id].left) - delta
		if float(marks[id].left) <= 0.0: marks.erase(id)

func reset_for_round() -> void:
	in_tar = false
	marks.clear()
	killed_by = ""
	damage_by.clear()
	_defense_stall = 0.0
	_ignored_defense = null
	_ignore_left = 0.0
	_melee.reset()
	_visible_windup = 0.0
	route_points.clear()
	_stuck_time = 0.0
	_sidestep_left = 0.0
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
	reset_presentation()
	update_collision()

func reset_presentation() -> void:
	body.scale = Vector3.ONE
	title.visible = false
	for ring in _mark_rings.values(): ring.visible = false
	if _animation:
		_animation.stop()
		_play_clip("idle", 0.0)
		_animation.advance(0.0)
		_animation.pause()
	_shown_active = false
	_shown_dead = false
	_shown_windup = false
	_clip_until = 0.0
	_last_render_position = position

func update_collision() -> void:
	visible = active
	collision_layer = 4 if active and health > 0 else 0
	collision_mask = 7 if active and health > 0 else 0

func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	_overlay.albedo_color.a = minf(0.85, _flash * 8.0)
	if _remote:
		tick_marks(delta)
		_visible_windup = maxf(0.0, _visible_windup - delta)
		position = position.lerp(_target, 1.0 - exp(-15.0 * delta))
		facing = lerp_angle(facing, _yaw, 1.0 - exp(-15.0 * delta))
	body.rotation.y = lerp_angle(body.rotation.y, facing, 1.0 - exp(-15.0 * delta))
	var winding: bool = (_visible_windup > 0.0 if _remote else _melee.windup_left > 0.0) and health > 0
	_overlay.albedo_color.a = maxf(_overlay.albedo_color.a, 0.55 if winding else 0.0)
	if not active: return
	if _animation: _update_animation(delta, winding)
	else: body.scale.y = lerpf(body.scale.y, (0.88 if winding else 1.0) if health > 0 else 0.12, 1.0 - exp(-10.0 * delta))
	title.text = "%s  %d / %d" % [display_name.to_upper(),health,max_health] if health > 0 else "DEFEATED"
	if health > 0:
		for id in marks:
			if float(marks[id].left) > 0.0: title.text += " · " + str(id).to_upper()
	for id in _mark_rings: _mark_rings[id].visible = active and health > 0 and has_mark(id)
	title.visible = not hide_full_health_label or (health>0 and (health<max_health or has_mark("focus")))
	title.modulate = Color("ffce66") if has_mark("focus") else (Color("f2b78b") if health > 0 else Color("a4c8c5"))

func simulate(actors: Dictionary, delta: float, objective: Node3D, elapsed: float) -> void:
	_remote = false
	_on_route = false
	cooldown = maxf(0.0, cooldown - delta)
	if health <= 0:
		_melee.reset()
		velocity = Vector3.ZERO
		return
	if not active:
		if elapsed < start_delay: return
		active = true
		update_collision()
	if has_mark("pinned"):
		_melee.cancel_attack()
		velocity = Vector3.ZERO
		_push = Vector3.ZERO
		_stagger = 0.0
		return
	_stagger = maxf(0.0, _stagger - delta)
	if _stagger > 0.0:
		_melee.cancel_attack()
		velocity = _push
		_apply_crowd_spacing(_push.length())
		velocity.y = -0.5 if is_on_floor() else maxf(velocity.y - 24.0 * delta, -30.0)
		_push = _push.move_toward(Vector3.ZERO, delta * 16.0)
		move_and_slide()
		return
	if _melee.tick(delta):
		velocity = Vector3.ZERO
		_apply_crowd_spacing()
		velocity.y = -0.5 if is_on_floor() else -10.0
		move_and_slide()
		return
	var target: CharacterBody3D
	var nearest := 4.5
	for actor in actors.values():
		var distance := global_position.distance_to(actor.global_position)
		if actor.health > 0 and distance < nearest and line_clear(actor.global_position + Vector3.UP):
			target = actor
			nearest = distance
	velocity = Vector3.ZERO
	var arrival_distance := maxf(0.32, body_radius + crowd_gap)
	while waypoint < route_points.size() and flat_distance(route_points[waypoint]) < arrival_distance:
		waypoint += 1
	# A body pushed beside an occupied point (a player, the crowd) has passed it, so it never
	# keeps pressing toward a point it cannot reach.
	while waypoint + 1 < route_points.size() and flat_distance(route_points[waypoint + 1]) < flat_distance(route_points[waypoint]):
		waypoint += 1
	var route_goal: Vector3 = _route_lookahead() if waypoint < route_points.size() else objective.global_position
	var forward := route_goal - global_position
	forward.y = 0
	var defense: StaticBody3D
	_ignore_left = maxf(0.0, _ignore_left - delta)
	# Only a body already fighting at a defense stays on it; the rest re-check their path.
	if is_instance_valid(_melee.target) and _melee.kind == "defense" and _melee.slot >= 0 and _melee.target.health > 0 and flat_distance(_melee.target.global_position) < 8.0:
		defense = _melee.target
	else:
		defense = _blocking_defense(forward.normalized())
	if defense and defense == _ignored_defense and _ignore_left > 0.0: defense = null
	if defense:
		_melee.set_target(defense, "defense")
	elif target:
		_melee.set_target(target, "player")
	elif objective.health > 0 and flat_distance(objective.global_position) < 7.5 and waypoint >= maxi(0, route_points.size() - 20) and line_clear(objective.global_position, objective):
		_melee.set_target(objective, "core")
		if flat_distance(objective.global_position) < 3.5: waypoint = route_points.size()
	else:
		_melee.set_target(null, "")
	var engaged: bool = is_instance_valid(_melee.target) and _melee.approach()
	if engaged and _melee.kind == "defense" and _melee.windup_left <= 0.0 and not _melee.can_hit():
		# A body pinned short of its spot at a defense (a wall or another defense in the way)
		# sidesteps like a wedged walker, then gives up on that defense and returns to its lane.
		# Only time spent standing counts, so walking up to the spot is never a stall.
		if Vector2(get_real_velocity().x, get_real_velocity().z).length() < move_speed * 0.25 or _sidestep_left > 0.0: _defense_stall += delta
		if _defense_stall > 1.5: _unstick(delta)
		if _defense_stall > 4.0:
			_ignored_defense = _melee.target
			_ignore_left = 5.0
			_defense_stall = 0.0
			_melee.set_target(null, "")
			engaged = false
	elif not engaged or _melee.kind != "defense" or _melee.can_hit():
		_defense_stall = 0.0
	_on_route = not engaged and waypoint < route_points.size()
	if not engaged and waypoint < route_points.size():
		walk_toward(route_goal)
		_unstick(delta)
	_apply_crowd_spacing()
	if in_tar:
		var factor := 0.775 if species == Bestiary.PUGLIN else 0.55
		velocity.x *= factor
		velocity.z *= factor
	velocity.y = -0.5 if is_on_floor() else -10.0
	move_and_slide()

func _apply_crowd_spacing(push_speed: float = 0.0) -> void:
	# A bounded physics neighborhood avoids scanning the entire wave for each bean.
	# Only host simulate() calls this; clients display the resulting snapshots.
	if crowd_gap <= 0.0: return
	_crowd_query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP)
	var separation := Vector3.ZERO
	for hit in get_world_3d().direct_space_state.intersect_shape(_crowd_query, 16):
		var other = hit.collider
		if not other is CharacterBody3D: continue
		var defender: bool = other.get_script() != get_script()
		if defender:
			# A defender is an obstacle to step around, except for bodies fighting them.
			if other.health <= 0 or (_melee.target == other and _melee.slot >= 0): continue
		elif not other.active or other.health <= 0: continue
		var offset: Vector3 = global_position - other.global_position
		if absf(offset.y) > 1.2: continue
		offset.y = 0.0
		var distance := offset.length()
		var spacing: float = body_radius + (DEFENDER_RADIUS if defender else other.body_radius) + crowd_gap
		if distance >= spacing: continue
		# Resolve even identical spawn positions without random frame-to-frame jitter.
		var away := offset / distance if distance > 0.001 else (Vector3.RIGHT if str(name) < str(other.name) else Vector3.LEFT)
		separation += away * ((spacing - distance) / crowd_gap) * maxf(move_speed, 1.0) * 2.0
	var heading := Vector3(velocity.x, 0.0, velocity.z)
	if _on_route and _stagger <= 0.0 and heading.length_squared() > 0.01:
		# A body walking its lane slides around the crowd instead of being shoved back by it;
		# one directly behind another picks a consistent side.
		heading = heading.normalized()
		var against := separation.dot(heading)
		if against < 0.0:
			separation -= heading * against
			if separation.length() < maxf(move_speed, 1.0) * 0.5:
				separation += Vector3(heading.z, 0.0, -heading.x) * (1.0 if hash(str(name)) % 2 == 0 else -1.0) * maxf(move_speed, 1.0) * 0.6
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var walk_speed := maxf(move_speed, 1.0)
	# Keep separation active during knockback without capping the shove at walk speed.
	horizontal = (horizontal + separation.limit_length(walk_speed * 2.0)).limit_length(maxf(walk_speed, push_speed))
	velocity.x = horizontal.x
	velocity.z = horizontal.z

func _unstick(delta: float) -> void:
	# Last resort for a body wedged in the crowd: if it has barely moved while trying to
	# walk, it sidesteps briefly, alternating sides, then resumes its lane.
	if _sidestep_left > 0.0:
		_sidestep_left -= delta
		velocity = (_sidestep_direction + Vector3(velocity.x, 0.0, velocity.z).normalized() * 0.35).normalized() * move_speed
		return
	var trying := Vector2(velocity.x, velocity.z).length() > 0.1
	var moving := Vector2(get_real_velocity().x, get_real_velocity().z).length() > move_speed * 0.25
	_stuck_time = _stuck_time + delta if trying and not moving else 0.0
	if _stuck_time < 0.6: return
	_stuck_time = 0.0
	_sidestep_side = -_sidestep_side
	_sidestep_direction = Vector3(velocity.z, 0.0, -velocity.x).normalized() * _sidestep_side
	_sidestep_left = 0.7

func _route_lookahead() -> Vector3:
	# Steer slightly ahead along the lane so bodies slide around obstacles on the road.
	var index := waypoint
	var travelled := 0.0
	while index + 1 < route_points.size() and travelled < ROUTE_LOOKAHEAD:
		travelled += route_points[index].distance_to(route_points[index + 1])
		index += 1
	return route_points[index]

func flat_distance(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()

func face(point: Vector3) -> void:
	var direction := point - global_position
	if Vector2(direction.x, direction.z).length_squared() > 0.001:
		facing = atan2(direction.x, direction.z)

func walk_toward(point: Vector3) -> void:
	var direction := point - global_position
	direction.y = 0
	face(point)
	if direction.length_squared() > 0.001: velocity = direction.normalized() * move_speed

func line_clear(point: Vector3, expected: Node3D = null) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP, point, 1)
	var result := get_world_3d().direct_space_state.intersect_ray(ray)
	return result.is_empty() or result.collider == expected

## source tags the damage for the wave stats: "knight" (sword and abilities), "bleed", "ballista" or "trap".
func damage(amount: int, source := "knight") -> void:
	if not active or health <= 0:
		return
	damage_by[source] = int(damage_by.get(source, 0)) + mini(health, maxi(0, amount))
	health = maxi(0, health - amount)
	if health == 0:
		killed_by = source
		_melee.reset()
		deaths += 1
		update_collision()
		died.emit(self, source)

func snapshot() -> Dictionary:
	return {"p": position, "y": facing, "hp": health, "deaths": deaths, "active": active, "waypoint": waypoint, "windup": _melee.windup_left, "m": _mark_snapshot()}

func _mark_snapshot() -> Dictionary:
	var out := {}
	for id in marks: out[id] = snappedf(float(marks[id].left), 0.05)
	return out

func apply_snapshot(state: Dictionary) -> void:
	# A newly visible enemy may be reusing a body last seen in another lane.
	if state.active and (not active or not _shown_active):
		position = state.p
		_last_render_position = position
		facing = state.y
		body.rotation.y = facing
		reset_physics_interpolation()
	_remote = true
	_target = state.p
	_yaw = state.y
	health = state.hp
	deaths = state.deaths
	active = state.active
	waypoint = state.waypoint
	_visible_windup = float(state.get("windup", 0.0))
	var shown: Dictionary = state.get("m", {})
	marks.clear()
	for id in shown: marks[id] = {"left": float(shown[id]), "peer": 0}
	update_collision()

func reset_interpolation() -> void:
	_remote = false
	_target = Vector3.ZERO
	facing = 0.0
	_yaw = 0.0
	_stagger = 0.0
	_push = Vector3.ZERO
	_flash = 0.0

func stagger(direction: Vector3) -> void:
	knockback(direction, 0.18, 2.2)

func knockback(direction: Vector3, duration: float, strength: float) -> void:
	_melee.cancel_attack()
	_stagger = duration
	_push = direction * strength

func stop_combat() -> void:
	_melee.reset()
	_visible_windup = 0.0
	velocity = Vector3.ZERO

func flash_hit() -> void:
	_flash = 0.1

func _setup_animation() -> void:
	var players: Array[Node] = body.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty(): return
	_animation = players[0]
	# Imported clips are named "<armature>|<clip>"; key them by the short clip name.
	for clip in _animation.get_animation_list():
		_clips[str(clip).get_slice("|", str(clip).get_slice_count("|") - 1)] = clip
	for looping in ["idle", "run"]:
		if _clips.has(looping): _animation.get_animation(_clips[looping]).loop_mode = Animation.LOOP_LINEAR

func _play_clip(clip: String, blend: float = 0.15, speed: float = 1.0, backwards: bool = false) -> void:
	if not _clips.has(clip): return
	var animation: Animation = _animation.get_animation(_clips[clip])
	if backwards: _animation.play_backwards(_clips[clip], blend)
	else: _animation.play(_clips[clip], blend, speed)
	_animation.speed_scale = speed if species == Bestiary.SKELETON else 1.0
	_clip_until = animation.length / maxf(speed, 0.01)

func _update_animation(delta: float, winding: bool) -> void:
	# Presentation only: works the same on the host and on interpolating clients.
	var moved := Vector2(position.x - _last_render_position.x, position.z - _last_render_position.z).length()
	_last_render_position = position
	var speed := moved / maxf(delta, 0.0001)
	_clip_until = maxf(0.0, _clip_until - delta)
	if health > 0 and _shown_dead: reset_presentation()
	if health <= 0:
		if not _shown_dead:
			_shown_dead = true
			if _clips.has("fall"): _play_clip("fall", 0.08)
			else: _play_clip("spawn", 0.1, 1.6, true)
		elif _clip_until <= 0.0:
			body.scale.y = lerpf(body.scale.y, 0.12, 1.0 - exp(-10.0 * delta))
		return
	if active and not _shown_active:
		_shown_active = true
		_play_clip("spawn", 0.0, 1.6)
	if winding and not _shown_windup:
		_play_clip("attack", 0.08, 1.2 if species == Bestiary.SKELETON else 1.0)
	_shown_windup = winding
	if _clip_until > 0.0: return
	if speed > 0.3: _play_clip("run", 0.2, clampf(speed / maxf(move_speed, 0.5), 0.6, 1.6))
	else: _play_clip("idle", 0.25)
	_clip_until = 0.0

func _blocking_defense(direction: Vector3) -> StaticBody3D:
	var shape:=BoxShape3D.new()
	shape.size=Vector3(1.3,1.4,6.0)
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=shape
	query.collision_mask=8
	query.transform=Transform3D(Basis(Vector3.UP,atan2(direction.x,direction.z)),global_position+direction*3.0+Vector3.UP*0.85)
	for hit in get_world_3d().direct_space_state.intersect_shape(query,4):
		var defense=hit.collider
		if defense.is_in_group("placed_defenses") and defense.health>0 and line_clear(defense.global_position + Vector3.UP * 0.5, defense):
			return defense
	return null
