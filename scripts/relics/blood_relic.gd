extends Relic
## Knight + Blood kit. The host owns wounds, blood motes, every Blood meter and both abilities.
## Blood Price (passive): attacks bleed; bleeding enemies that die drop motes that fill Blood.
## Red Harvest (RMB): wide sweep, stronger against bleeding enemies.
## Blood Oath (E): spend Blood to empower the nearest defense for a short time.
const Combat = preload("res://scripts/combat.gd")
const BLEED_DPS := 4
const BLEED_DURATION := 3.0
const TICK_INTERVAL := 0.5
const BALLISTA_BONUS := 0.25
const MAX_BLOOD := 100.0
const MOTE_VALUE := 10.0
const MOTE_LIFETIME := 12.0
const MOTE_PICKUP := 1.6
const MOTE_MAGNET := 4.5
const MOTE_SPEED := 7.0
const HARVEST_COOLDOWN := 6.0
const HARVEST_DELAY := 0.15
const HARVEST_RANGE := 3.8
const HARVEST_HALF_ARC := 80.0
const HARVEST_DAMAGE := 35
const HARVEST_BLEED_MULTIPLIER := 1.75
const OATH_COST := 30.0
const OATH_DURATION := 12.0
const OATH_RANGE := 6.0
const OATH_HEAL := 15
var wounds: Dictionary = {}
var blood: Dictionary = {} # peer -> Blood meter, kept for the whole run
var motes: Dictionary = {} # id -> {"p": Vector3, "left": float}
var harvest_ready: Dictionary = {} # host: peer -> time the next Red Harvest is allowed
var harvests: Dictionary = {} # peer -> latest {"serial", "yaw"}; host also tracks the pending hit
var client_harvest_cooldown := 0.0
var feedback := ""
var _feedback_left := 0.0
var _mote_serial := 0
var _harvest_serial := 0
var _mote_nodes: Dictionary = {}
var _shown_harvests: Dictionary = {}
static var _mote_mesh: SphereMesh
static var _mote_material: StandardMaterial3D
static var _sweep_mesh: ArrayMesh

func id() -> String:
	return "blood"

func display_name() -> String:
	return "Blood"

func hud_status(peer: int) -> String:
	return "%s  ·  Bleed %d/s  ·  Ballistas +%d%%" % [display_name().to_upper(), bleed_damage(peer), roundi(defense_damage_bonus(peer) * 100)]

func bleed_damage(peer: int) -> int:
	return BLEED_DPS + 2 * arena.progression.stacks(peer, "deep_wounds")

func defense_damage_bonus(peer: int) -> float:
	return BALLISTA_BONUS + 0.15 * arena.progression.stacks(peer, "crimson_bolts")

func defense_damage_multiplier(defense: Node, enemy: Node) -> float:
	return 1.0 + defense.relic_damage_bonus if enemy.bleed_remaining > 0.0 else 1.0

func blood_for(peer: int) -> float:
	return float(blood.get(peer, 0.0))

func harvest_cooldown(peer: int) -> float:
	if Session.is_host(): return maxf(0.0, float(harvest_ready.get(peer, 0.0)) - arena.now())
	return client_harvest_cooldown if peer == multiplayer.get_unique_id() else 0.0

# --- Passive: Blood Price -------------------------------------------------

func on_melee_hit(enemy: Node, peer: int) -> void:
	apply_bleed(enemy, peer)

func apply_bleed(enemy: Node, peer: int, extra_duration: float = 0.0) -> void:
	if not Session.is_host() or arena.round_state != RoundState.DEFENDING: return
	if not arena.actors.has(peer) or not enemy.active or enemy.health <= 0: return
	var id := str(enemy.name)
	if not wounds.has(id): wounds[id] = {}
	var sources: Dictionary = wounds[id]
	var previous: Dictionary = sources.get(peer, {})
	sources[peer] = {
		"left": BLEED_DURATION + extra_duration,
		"tick": float(previous.get("tick", TICK_INTERVAL)),
		"dps": bleed_damage(peer),
	}
	_update_marker(enemy, sources)

func on_shockwave_hit(enemy: Node, peer: int) -> void:
	var count: int = arena.progression.stacks(peer, "blood_tide")
	if count > 0: apply_bleed(enemy, peer, (count - 1) * 1.5)

func simulate(delta: float) -> void:
	if not Session.is_host() or arena.round_state != RoundState.DEFENDING: return
	for id in wounds.keys():
		var enemy = arena.enemies.get(id)
		if not is_instance_valid(enemy) or not enemy.active:
			if is_instance_valid(enemy): enemy.bleed_remaining = 0.0
			wounds.erase(id)
			continue
		if enemy.health <= 0:
			# Killed by any source while still bleeding: Blood Price drops a mote.
			_drop_mote(enemy.global_position)
			enemy.bleed_remaining = 0.0
			wounds.erase(id)
			continue
		var sources: Dictionary = wounds[id]
		var damage := 0
		for peer in sources.keys():
			var wound: Dictionary = sources[peer]
			var active_delta := minf(delta, float(wound.left))
			wound.left = maxf(0.0, float(wound.left) - delta)
			wound.tick = float(wound.tick) - active_delta
			while float(wound.tick) <= 0.00001:
				damage += roundi(float(wound.dps) * TICK_INTERVAL)
				wound.tick = float(wound.tick) + TICK_INTERVAL
			if float(wound.left) <= 0.0: sources.erase(peer)
		if damage > 0: enemy.damage(damage)
		if enemy.health <= 0: _drop_mote(enemy.global_position)
		_update_marker(enemy, sources)
		if sources.is_empty() or enemy.health <= 0: wounds.erase(id)
	_simulate_motes(delta)
	_simulate_harvests()

func _update_marker(enemy: Node, sources: Dictionary) -> void:
	enemy.bleed_remaining = 0.0
	if enemy.health <= 0: return
	for wound in sources.values():
		enemy.bleed_remaining = maxf(enemy.bleed_remaining, float(wound.left))

func _drop_mote(at: Vector3) -> void:
	_mote_serial += 1
	motes[str(_mote_serial)] = {"p": at + Vector3.UP * 0.6, "left": MOTE_LIFETIME}

func _simulate_motes(delta: float) -> void:
	for id in motes.keys():
		var mote: Dictionary = motes[id]
		mote.left = float(mote.left) - delta
		if float(mote.left) <= 0.0:
			motes.erase(id)
			continue
		var collector := -1
		var nearest := MOTE_MAGNET
		for peer in arena.actors:
			var actor = arena.actors[peer]
			if actor.health <= 0 or arena.relic_for(peer) != self: continue
			var distance: float = (actor.global_position + Vector3.UP * 0.8).distance_to(mote.p)
			if distance < nearest:
				nearest = distance
				collector = peer
		if collector < 0: continue
		if nearest <= MOTE_PICKUP:
			blood[collector] = minf(MAX_BLOOD, blood_for(collector) + MOTE_VALUE)
			motes.erase(id)
		else:
			mote.p = (mote.p as Vector3).move_toward(arena.actors[collector].global_position + Vector3.UP * 0.8, MOTE_SPEED * delta)

# --- Ability 1: Red Harvest -----------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not Session.started or Session.overlay_active or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: return
	if arena.builder.is_building(): return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		harvest_local()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		oath_local()
		get_viewport().set_input_as_handled()

func harvest_local() -> void:
	if not Session.started or arena.round_state != RoundState.DEFENDING: return
	var yaw: float = arena.player_camera.yaw + PI
	if Session.is_host(): accept_harvest(multiplayer.get_unique_id(), yaw, arena.round_serial)
	else: request_harvest.rpc_id(1, yaw, arena.round_serial)

@rpc("any_peer", "call_remote", "reliable")
func request_harvest(yaw: float, epoch: int) -> void:
	if Session.is_host(): accept_harvest(multiplayer.get_remote_sender_id(), yaw, epoch)

func accept_harvest(peer: int, yaw: float, epoch: int) -> bool:
	if not Session.is_host() or not Session.started or arena.round_state != RoundState.DEFENDING: return false
	if epoch != arena.round_serial or not is_finite(yaw): return false
	var actor = arena.actors.get(peer)
	if not actor or actor.health <= 0 or actor.cast_remaining > 0 or harvest_cooldown(peer) > 0.0: return false
	yaw = wrapf(yaw, -PI, PI)
	_harvest_serial += 1
	harvest_ready[peer] = arena.now() + HARVEST_COOLDOWN
	harvests[peer] = {"serial": _harvest_serial, "yaw": yaw, "fire_at": arena.now() + HARVEST_DELAY, "fired": false}
	# Reuse the backhand swing; its serial already replicates to every peer.
	arena.cancel_buffered_attack(peer)
	actor.attack_yaw = yaw
	actor.facing = yaw
	actor.attack_remaining = Combat.DURATION
	actor.show_attack(actor.attack_serial + 1, 1, 0)
	return true

func _simulate_harvests() -> void:
	for peer in harvests:
		var harvest: Dictionary = harvests[peer]
		if harvest.get("fired", true) or arena.now() < float(harvest.fire_at): continue
		harvest.fired = true
		var actor = arena.actors.get(peer)
		if actor and actor.health > 0: _fire_harvest(peer, actor, float(harvest.yaw))

func _fire_harvest(peer: int, actor: Node3D, yaw: float) -> void:
	var forward := Vector3(sin(yaw), 0, cos(yaw))
	for enemy in arena.enemies.values():
		if not enemy.active or enemy.health <= 0: continue
		var offset: Vector3 = enemy.global_position - actor.global_position
		offset.y = 0
		var distance := offset.length()
		if distance > HARVEST_RANGE: continue
		var direction := offset / distance if distance > 0.05 else forward
		if distance > 1.0 and forward.dot(direction) < cos(deg_to_rad(HARVEST_HALF_ARC)): continue
		var ray := PhysicsRayQueryParameters3D.create(actor.global_position + Vector3.UP, enemy.global_position + Vector3.UP, 1)
		if not actor.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): continue
		var bleeding: bool = enemy.bleed_remaining > 0.0
		var damage := roundi(HARVEST_DAMAGE * (HARVEST_BLEED_MULTIPLIER if bleeding else 1.0))
		enemy.damage(damage)
		# Hits bleed afterwards, so the bonus rewards enemies that were already wounded.
		apply_bleed(enemy, peer)
		enemy.stagger(direction)
		arena.report_hit(peer, enemy, enemy.global_position + Vector3.UP * 1.3, damage)

# --- Ability 2: Blood Oath ------------------------------------------------

func oath_target(actor: Node3D) -> Node:
	var target: Node
	var nearest := OATH_RANGE
	for defense in arena.builder.placed.values():
		if defense.health <= 0: continue
		var distance: float = actor.global_position.distance_to(defense.global_position)
		if distance < nearest:
			nearest = distance
			target = defense
	return target

func oath_local() -> void:
	var peer := multiplayer.get_unique_id()
	var actor = arena.actors.get(peer)
	if not Session.started or not actor or actor.health <= 0: return
	if arena.round_state != RoundState.DEFENDING:
		_feedback("Blood Oath works during combat")
		return
	var defense := oath_target(actor)
	if not defense:
		_feedback("Stand near a defense to bind it")
		return
	if blood_for(peer) < OATH_COST:
		_feedback("Blood Oath needs %d Blood" % OATH_COST)
		return
	if Session.is_host(): accept_oath(peer, str(defense.name), arena.round_serial)
	else: request_oath.rpc_id(1, str(defense.name), arena.round_serial)

@rpc("any_peer", "call_remote", "reliable")
func request_oath(defense_id: String, epoch: int) -> void:
	if Session.is_host(): accept_oath(multiplayer.get_remote_sender_id(), defense_id, epoch)

func accept_oath(peer: int, defense_id: String, epoch: int) -> bool:
	if not Session.is_host() or not Session.started or arena.round_state != RoundState.DEFENDING: return false
	if epoch != arena.round_serial or blood_for(peer) < OATH_COST: return false
	var actor = arena.actors.get(peer)
	var defense = arena.builder.placed.get(defense_id)
	if not actor or actor.health <= 0 or not defense or defense.health <= 0: return false
	if actor.global_position.distance_to(defense.global_position) > OATH_RANGE + 0.5: return false
	blood[peer] = blood_for(peer) - OATH_COST
	defense.oath_remaining = OATH_DURATION
	defense.oath_peer = peer
	return true

func on_defense_hit(defense: Node, enemy: Node) -> void:
	# Oath-bound ballista bolts open wounds that count as the oath-giver's.
	if defense.kind == "ballista" and defense.oath_remaining > 0.0: apply_bleed(enemy, defense.oath_peer)

func absorb_defense_hit(defense: Node, attacker: Node, _amount: int) -> bool:
	# An oath-bound barricade feeds on bleeding attackers instead of taking their hits.
	if defense.kind != "barricade" or defense.oath_remaining <= 0.0: return false
	if not attacker or attacker.bleed_remaining <= 0.0: return false
	defense.heal(OATH_HEAL)
	return true

# --- Presentation, replication and lifecycle -----------------------------

func _feedback(text: String) -> void:
	feedback = text
	_feedback_left = 1.8

func _process(delta: float) -> void:
	_feedback_left = maxf(0.0, _feedback_left - delta)
	if _feedback_left <= 0.0: feedback = ""
	client_harvest_cooldown = maxf(0.0, client_harvest_cooldown - delta)
	_sync_mote_nodes(delta)
	for peer in harvests:
		var serial := int(harvests[peer].serial)
		if serial > int(_shown_harvests.get(peer, 0)):
			_shown_harvests[peer] = serial
			var actor = arena.actors.get(peer)
			if actor: _spawn_sweep(actor.global_position, float(harvests[peer].yaw))

func _sync_mote_nodes(delta: float) -> void:
	for id in _mote_nodes.keys():
		if not motes.has(id):
			_mote_nodes[id].queue_free()
			_mote_nodes.erase(id)
	if motes.is_empty(): return
	if _mote_mesh == null:
		_mote_mesh = SphereMesh.new()
		_mote_mesh.radius = 0.16
		_mote_mesh.height = 0.32
		_mote_mesh.radial_segments = 10
		_mote_mesh.rings = 5
		_mote_material = StandardMaterial3D.new()
		_mote_material.albedo_color = Color("ff3d5a")
		_mote_material.emission_enabled = true
		_mote_material.emission = Color("ff2848")
		_mote_material.emission_energy_multiplier = 2.5
	var bob := sin(Time.get_ticks_msec() * 0.006) * 0.08
	for id in motes:
		var node: MeshInstance3D = _mote_nodes.get(id)
		var target: Vector3 = motes[id].p + Vector3.UP * bob
		if node == null:
			node = MeshInstance3D.new()
			node.name = "BloodMote%s" % id
			node.mesh = _mote_mesh
			node.material_override = _mote_material
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.top_level = true
			arena.add_child(node)
			node.global_position = target
			_mote_nodes[id] = node
		node.global_position = node.global_position.lerp(target, 1.0 - exp(-14.0 * delta))

func _spawn_sweep(at: Vector3, yaw: float) -> void:
	if _sweep_mesh == null:
		# Flat crescent covering Red Harvest's reach and arc.
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var steps := 24
		for i in range(steps):
			var a0 := deg_to_rad(-HARVEST_HALF_ARC + 2.0 * HARVEST_HALF_ARC * i / steps)
			var a1 := deg_to_rad(-HARVEST_HALF_ARC + 2.0 * HARVEST_HALF_ARC * (i + 1) / steps)
			var inner0 := Vector3(sin(a0), 0, cos(a0)) * 1.0
			var inner1 := Vector3(sin(a1), 0, cos(a1)) * 1.0
			var outer0 := Vector3(sin(a0), 0, cos(a0)) * HARVEST_RANGE
			var outer1 := Vector3(sin(a1), 0, cos(a1)) * HARVEST_RANGE
			for v in [inner0, outer0, outer1, inner0, outer1, inner1]: tool.add_vertex(v)
		_sweep_mesh = tool.commit()
	var sweep := MeshInstance3D.new()
	sweep.name = "RedHarvestSweep"
	sweep.mesh = _sweep_mesh
	sweep.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(1.0, 0.16, 0.26, 0.7)
	sweep.material_override = material
	sweep.top_level = true
	arena.add_child(sweep)
	sweep.global_position = at + Vector3.UP * 0.9
	sweep.rotation.y = yaw
	sweep.scale = Vector3.ONE * 0.55
	var tween := sweep.create_tween().set_parallel()
	tween.tween_property(sweep, "scale", Vector3.ONE, 0.22).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.32)
	tween.chain().tween_callback(sweep.queue_free)

func snapshot() -> Dictionary:
	var cooldowns := {}
	for peer in harvest_ready: cooldowns[peer] = harvest_cooldown(peer)
	var positions := {}
	for id in motes: positions[id] = motes[id].p
	var swings := {}
	for peer in harvests: swings[peer] = {"serial": harvests[peer].serial, "yaw": harvests[peer].yaw}
	return {"blood": blood.duplicate(), "cooldowns": cooldowns, "motes": positions, "harvests": swings}

func apply_snapshot(state: Dictionary) -> void:
	blood = state.get("blood", {}).duplicate()
	client_harvest_cooldown = float(state.get("cooldowns", {}).get(multiplayer.get_unique_id(), 0.0))
	motes.clear()
	var positions: Dictionary = state.get("motes", {})
	for id in positions: motes[id] = {"p": positions[id], "left": MOTE_LIFETIME}
	harvests = state.get("harvests", {}).duplicate(true)

func clear() -> void:
	wounds.clear()
	motes.clear()
	harvests.clear()
	_shown_harvests.clear()
	for enemy in arena.enemies.values(): enemy.bleed_remaining = 0.0
	for defense in arena.builder.placed.values(): defense.oath_remaining = 0.0

func reset_run() -> void:
	clear()
	blood.clear()
	harvest_ready.clear()
