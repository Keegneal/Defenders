extends RefCounted
## Host-only approach positions and interruptible melee wind-ups.
var actor: CharacterBody3D
var target: Node3D
var kind := ""
var slot := -1
var side := 1.0
var windup_left := 0.0

func _init(owner_actor: CharacterBody3D) -> void:
	actor = owner_actor

func reset() -> void:
	cancel_attack()
	set_target(null, "")

func cancel_attack() -> void:
	windup_left = 0.0

func set_target(next: Node3D, next_kind: String) -> void:
	if target == next and kind == next_kind: return
	if is_instance_valid(target) and slot >= 0:
		var claims: Dictionary = target.get_meta("enemy_melee_slots", {})
		var key := _key(slot)
		if claims.has(key) and claims[key].get_ref() == actor: claims.erase(key)
		if claims.is_empty(): target.remove_meta("enemy_melee_slots")
	cancel_attack()
	target = next
	kind = next_kind
	slot = -1
	if is_instance_valid(target) and kind == "defense":
		side = -1.0 if target.to_local(actor.global_position).z < 0.0 else 1.0

func _key(index: int) -> String:
	return "%d:%d" % [int(side), index] if kind == "defense" else str(index)

func _count() -> int:
	if kind == "defense":
		return maxi(1, int((target.footprint(target.kind).x - actor.body_radius * 2.0) / 1.3) + 1)
	return 6 if kind == "player" else 12

func _point(index: int) -> Vector3:
	var point: Vector3
	if kind == "defense":
		var footprint: Vector2 = target.footprint(target.kind)
		var width: float = maxf(0.0, footprint.x - actor.body_radius * 2.0 - 0.2)
		var x := lerpf(-width * 0.5, width * 0.5, float(index) / maxf(1.0, _count() - 1.0)) if _count() > 1 else 0.0
		point = target.to_global(Vector3(x, 0, side * (footprint.y * 0.5 + actor.body_radius + 0.15)))
	else:
		var angle := TAU * index / _count()
		point = target.global_position + Vector3(sin(angle), 0, cos(angle)) * (1.3 if kind == "player" else 2.65)
	point.y = actor.global_position.y
	return point

## Returns false when this body has no place in the fight and should keep following its route.
func approach() -> bool:
	if not is_instance_valid(target) or target.health <= 0:
		reset()
		return false
	# A body already at the front can take over from a claimant stuck behind it.
	# Keep a distance margin so neighboring bodies do not exchange places each tick.
	var claims: Dictionary = target.get_meta("enemy_melee_slots", {})
	var nearest := INF
	var chosen := -1
	for index in range(_count()):
		var key := _key(index)
		var occupant = claims[key].get_ref() if claims.has(key) else null
		var point := _point(index)
		var distance: float = actor.global_position.distance_to(point)
		if is_instance_valid(occupant) and occupant != actor and occupant.health > 0:
			if occupant._melee.windup_left > 0 or distance + 0.6 >= occupant.global_position.distance_to(point): continue
		var score := distance - (0.2 if index == slot else 0.0)
		if score < nearest:
			nearest = score
			chosen = index
	if chosen != slot:
		if slot >= 0 and claims.has(_key(slot)) and claims[_key(slot)].get_ref() == actor: claims.erase(_key(slot))
		if chosen >= 0:
			var displaced = claims[_key(chosen)].get_ref() if claims.has(_key(chosen)) else null
			if is_instance_valid(displaced) and displaced != actor: displaced._melee.slot = -1
			claims[_key(chosen)] = weakref(actor)
			target.set_meta("enemy_melee_slots", claims)
		slot = chosen
	# Players are not a wall: bodies without a slot keep marching on the relic.
	if slot < 0 and kind == "player": return false
	var goal: Vector3
	if slot >= 0:
		goal = _point(slot)
	elif kind == "defense":
		# Extra bodies press into the front, without choosing positions behind it.
		goal = _point(int(actor.get_index()) % _count())
		var backward := target.global_basis.z * side
		goal += backward * 1.4
	else:
		var away: Vector3 = actor.global_position - target.global_position
		away.y = 0
		if away.length_squared() < 0.01: away = Vector3.FORWARD
		goal = target.global_position + away.normalized() * 4.0
	actor.walk_toward(goal)
	if actor.flat_distance(goal) < (0.75 if slot >= 0 else 0.25) and (slot < 0 or can_hit()):
		actor.velocity = Vector3.ZERO
		actor.face(target.global_position)
		if slot >= 0 and actor.cooldown <= 0.0 and can_hit():
			windup_left = maxf(0.01, actor.attack_windup)
	return true

func can_hit() -> bool:
	if not is_instance_valid(target) or target.health <= 0 or absf(actor.global_position.y - target.global_position.y) > 3.0: return false
	if kind == "defense":
		var local: Vector3 = target.to_local(actor.global_position)
		var footprint: Vector2 = target.footprint(target.kind)
		if local.z * side < 0 or absf(local.x) > footprint.x * 0.5 + 0.1 or absf(local.z) > footprint.y * 0.5 + actor.body_radius + 0.5: return false
	elif actor.flat_distance(target.global_position) > (1.85 if kind == "player" else 2.85):
		return false
	return actor.line_clear(target.global_position + Vector3.UP * (1.0 if kind == "player" else 0.5), target)

func tick(delta: float) -> bool:
	if windup_left <= 0.0: return false
	if not can_hit():
		cancel_attack()
		actor.cooldown = maxf(actor.cooldown, 0.2)
		return false
	actor.face(target.global_position)
	windup_left = maxf(0.0, windup_left - delta)
	if windup_left <= 0.0:
		if kind == "player": actor.struck_player.emit(target, actor.player_damage)
		elif kind == "defense": target.receive_damage(actor.defense_damage, actor)
		else: target.damage(actor.attack_damage)
		actor.cooldown = maxf(0.0, actor.attack_interval - actor.attack_windup)
	return true
