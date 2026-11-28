extends Relic
## Knight + Death kit (prototype). The host owns Souls, corpses, Haunts and every ability.
## Reap (passive): sword hits Doom enemies. Any enemy that dies carrying any mark (Doom, or another
##   relic's, such as Bleed) drops a Soul for the party's Death players.
## Raise Dead (RMB): raise the freshest corpses near you as Thralls that hunt enemies.
## Haunt (E): spend Souls to haunt the nearest defense; enemies dying near it rise as Thralls.
## In the Relic Trial, Souls also pay for defenses, as Essence does for Blood.
## Exsanguinate, the Blood + Death reaction, lives in reactions.gd.

const DOOM_DURATION := 4.0
const MAX_SOULS := 100.0
const SOUL_VALUE := 10.0
const SOUL_LIFETIME := 12.0
const SOUL_PICKUP := 1.6
const SOUL_MAGNET := 4.5
const SOUL_SPEED := 7.0
const CORPSE_LIFETIME := 10.0
const CORPSE_LIMIT := 30
const RAISE_COOLDOWN := 8.0
const RAISE_RANGE := 8.0
const RAISE_COUNT := 2
const LEGION_EXTRA := 2 # Legion
const HAUNT_COST := 25.0
const HAUNT_DURATION := 12.0
const HAUNT_RANGE := 6.0 # how close the player must be to the defense
const HAUNT_RADIUS := 6.0 # deaths this close to a haunted defense rise
const HAUNT_RAISE_GAP := 1.5 # seconds between free raises from one haunted defense
const LINGER_EXTRA := 4.0 # Lingering Dead (full siege), per stack
const BURST_LIFE := 0.4

var souls: Dictionary = {} # peer -> Soul meter, kept for the whole run
var granted: Dictionary = {}
var floored: Dictionary = {}
var wisps: Dictionary = {} # id -> {"p", "left"}: Souls waiting to be collected
var corpses: Array = [] # host: [{"p", "left"}], freshest last
var raise_ready: Dictionary = {} # host: peer -> time Raise Dead is next allowed
var raises: Dictionary = {} # peer -> latest {"serial", "p"} for the effect
var bursts: Dictionary = {}
var client_raise_cooldown := 0.0
var _feedback_left := 0.0
var _wisp_serial := 0
var _raise_serial := 0
var _burst_serial := 0
var _haunt_next: Dictionary = {} # host: defense name -> time it may raise again
var _wisp_nodes: Dictionary = {}
var _shown_raises: Dictionary = {}
var _shown_burst := 0
static var _wisp_mesh: SphereMesh
static var _wisp_material: StandardMaterial3D

func id() -> String:
	return "death"

func display_name() -> String:
	return "Death"

func accent() -> Color:
	return Color("6fd39f")

func hud_status(peer: int) -> String:
	return "%s  ·  Thralls %d  ·  Doom %ds" % [display_name().to_upper(), arena.thralls.count(), roundi(DOOM_DURATION)]

func has_upgrade(peer: int, card: String) -> bool:
	return arena.progression.stacks(peer, card) > 0

func souls_for(peer: int) -> float:
	return float(souls.get(peer, 0.0))

func meter(peer: int) -> Dictionary:
	return {"name": "SOULS", "value": souls_for(peer), "max": MAX_SOULS, "threshold": -1.0, "active": 0.0, "active_max": 1.0, "active_name": ""}

func ability_slots(peer: int) -> Array:
	return [
		{"kind": "raise", "key": "RMB", "cooldown": raise_cooldown(peer), "total": RAISE_COOLDOWN},
		{"kind": "haunt", "key": "E", "cost": HAUNT_COST, "usable": souls_for(peer) >= HAUNT_COST},
	]

func raise_cooldown(peer: int) -> float:
	if Session.is_host(): return maxf(0.0, float(raise_ready.get(peer, 0.0)) - arena.now())
	return client_raise_cooldown if peer == multiplayer.get_unique_id() else 0.0

func thrall_life(peer: int) -> float:
	return arena.thralls.KINDS.death.life + LINGER_EXTRA * arena.progression.stacks(peer, "lingering_dead")

# --- Relic Trial build economy: defenses are paid in Souls ----------------

func build_cost(kind: String) -> int:
	if not arena.is_trial(): return 0
	return arena.trial_ballista_cost if kind == "ballista" else arena.trial_barricade_cost

func balance(peer: int) -> float:
	return souls_for(peer) if arena.is_trial() else INF

func pay(peer: int, amount: int) -> void:
	if not Session.is_host() or amount <= 0: return
	souls[peer] = souls_for(peer) - amount
	arena.wave_stats.note_blood("build", amount)

func refund(peer: int, amount: int) -> void:
	if not Session.is_host() or amount <= 0: return
	souls[peer] = souls_for(peer) + amount
	arena.wave_stats.note_blood("refund", amount)

func grant_start(peer: int) -> void:
	if not Session.is_host() or not arena.is_trial() or granted.has(peer) or not arena.actors.has(peer) or not serves(peer): return
	granted[peer] = true
	floored[peer] = arena.round_serial
	var lift := maxf(0.0, arena.trial_start_blood - souls_for(peer))
	souls[peer] = souls_for(peer) + lift
	arena.wave_stats.note_blood("grant", lift)

func begin_build_phase() -> void:
	if not Session.is_host() or not arena.is_trial(): return
	for peer in peers():
		if not granted.has(peer):
			grant_start(peer)
			continue
		if int(floored.get(peer, -1)) == arena.round_serial: continue
		floored[peer] = arena.round_serial
		var lift := maxf(0.0, arena.trial_prep_floor - souls_for(peer))
		souls[peer] = souls_for(peer) + lift
		arena.wave_stats.note_blood("floor", lift)

func soul_value() -> float:
	return arena.trial_mote_value if arena.is_trial() else SOUL_VALUE

# --- Passive: Reap --------------------------------------------------------

func on_melee_hit(enemy: Node, peer: int) -> void:
	apply_doom(enemy, peer)

func apply_doom(enemy: Node, peer: int) -> void:
	if not Session.is_host() or arena.round_state != RoundState.DEFENDING: return
	if not enemy.active or enemy.health <= 0: return
	enemy.apply_mark("doom", DOOM_DURATION, peer)

func on_defense_hit(defense: Node, enemy: Node) -> void:
	# Bone Bolts: the owner's ballista bolts Doom what they hit.
	if defense.kind == "ballista" and has_upgrade(defense.owner_peer, "bone_bolts"): apply_doom(enemy, defense.owner_peer)

## Host, every death in the party: marked deaths feed Souls, corpses wait to be raised, and
## haunted defenses raise their own.
func on_enemy_death(enemy: Node, _source: String) -> void:
	if not Session.is_host() or arena.round_state != RoundState.DEFENDING or peers().is_empty(): return
	var at: Vector3 = enemy.global_position
	if enemy.has_any_mark(): grant_soul_at(at)
	if arena.reactions.is_claimed(enemy): return # Exsanguinate already raised it
	var haunted := _haunted_defense_near(at)
	if haunted:
		_haunt_next[str(haunted.name)] = arena.now() + HAUNT_RAISE_GAP
		if not arena.thralls.raise(at, "death", haunted.haunt_peer, 0, thrall_life(haunted.haunt_peer)).is_empty():
			_burst(at, "raise")
			return
	corpses.append({"p": at, "left": CORPSE_LIFETIME})
	if corpses.size() > CORPSE_LIMIT: corpses.pop_front()

func _haunted_defense_near(at: Vector3) -> Node:
	for defense in arena.builder.placed.values():
		if defense.health <= 0 or defense.haunt_remaining <= 0.0: continue
		if arena.now() < float(_haunt_next.get(str(defense.name), 0.0)): continue
		var offset: Vector3 = defense.global_position - at
		if Vector2(offset.x, offset.z).length() <= HAUNT_RADIUS: return defense
	return null

## Host: a Soul appears here for the nearest Death player to collect.
func grant_soul_at(at: Vector3) -> void:
	if not Session.is_host() or peers().is_empty(): return
	_wisp_serial += 1
	wisps[str(_wisp_serial)] = {"p": at + Vector3.UP * 0.9, "left": SOUL_LIFETIME}

func simulate(delta: float) -> void:
	if not Session.is_host() or arena.round_state != RoundState.DEFENDING: return
	for corpse in corpses: corpse.left = float(corpse.left) - delta
	corpses = corpses.filter(func(corpse): return float(corpse.left) > 0.0)
	for serial in bursts.keys():
		bursts[serial].left = float(bursts[serial].left) - delta
		if float(bursts[serial].left) <= 0.0: bursts.erase(serial)
	_simulate_wisps(delta)

func _simulate_wisps(delta: float) -> void:
	for id in wisps.keys():
		var wisp: Dictionary = wisps[id]
		wisp.left = float(wisp.left) - delta
		if float(wisp.left) <= 0.0:
			wisps.erase(id)
			continue
		var collector := -1
		var nearest := SOUL_MAGNET
		for peer in peers():
			var actor = arena.actors[peer]
			if actor.health <= 0: continue
			var distance: float = (actor.global_position + Vector3.UP * 0.8).distance_to(wisp.p)
			if distance < nearest:
				nearest = distance
				collector = peer
		if collector < 0: continue
		if nearest <= SOUL_PICKUP:
			var before := souls_for(collector)
			souls[collector] = maxf(before, minf(MAX_SOULS, before + soul_value()))
			arena.wave_stats.note_blood("earned", souls_for(collector) - before)
			wisps.erase(id)
		else:
			wisp.p = (wisp.p as Vector3).move_toward(arena.actors[collector].global_position + Vector3.UP * 0.8, SOUL_SPEED * delta)

# --- Input ----------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not Session.started or Session.overlay_active or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: return
	if arena.builder.is_building() or not serves(multiplayer.get_unique_id()): return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		raise_local()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		haunt_local()
		get_viewport().set_input_as_handled()

# --- Ability 1: Raise Dead ------------------------------------------------

func raise_local() -> void:
	if not Session.started or arena.round_state != RoundState.DEFENDING: return
	var peer := multiplayer.get_unique_id()
	if raise_cooldown(peer) > 0.0: return
	if Session.is_host():
		if not accept_raise(peer, arena.round_serial): _feedback("No fresh corpses nearby")
	else: request_raise.rpc_id(1, arena.round_serial)

@rpc("any_peer", "call_remote", "reliable")
func request_raise(epoch: int) -> void:
	if Session.is_host(): accept_raise(multiplayer.get_remote_sender_id(), epoch)

func accept_raise(peer: int, epoch: int) -> bool:
	if not Session.is_host() or not Session.started or arena.round_state != RoundState.DEFENDING or epoch != arena.round_serial: return false
	var actor = arena.actors.get(peer)
	if not actor or actor.health <= 0 or raise_cooldown(peer) > 0.0 or not serves(peer): return false
	var count := RAISE_COUNT + (LEGION_EXTRA if has_upgrade(peer, "legion") else 0)
	var nearby: Array = []
	for i in range(corpses.size() - 1, -1, -1):
		if actor.global_position.distance_to(corpses[i].p) <= RAISE_RANGE: nearby.append(i)
	if nearby.is_empty(): return false
	var raised := 0
	for i in nearby.slice(0, count):
		if arena.thralls.raise(corpses[i].p, "death", peer, 0, thrall_life(peer)).is_empty(): break
		_burst(corpses[i].p, "raise")
		raised += 1
	if raised == 0: return false
	# Remove raised corpses, highest index first so the rest keep their places.
	var used: Array = nearby.slice(0, raised)
	used.sort()
	used.reverse()
	for i in used: corpses.remove_at(i)
	raise_ready[peer] = arena.now() + RAISE_COOLDOWN
	_raise_serial += 1
	raises[peer] = {"serial": _raise_serial, "p": actor.global_position}
	return true

# --- Ability 2: Haunt -----------------------------------------------------

func haunt_target(actor: Node3D) -> Node:
	var target: Node
	var nearest := HAUNT_RANGE
	for defense in arena.builder.placed.values():
		if defense.health <= 0: continue
		var distance: float = actor.global_position.distance_to(defense.global_position)
		if distance < nearest:
			nearest = distance
			target = defense
	return target

func haunt_local() -> void:
	var peer := multiplayer.get_unique_id()
	var actor = arena.actors.get(peer)
	if not Session.started or not actor or actor.health <= 0: return
	if arena.round_state != RoundState.DEFENDING:
		_feedback("Haunt works during combat")
		return
	var defense := haunt_target(actor)
	if not defense:
		_feedback("Stand within 6 m of a defense")
		return
	if souls_for(peer) < HAUNT_COST:
		_feedback("Haunt needs %d Souls" % HAUNT_COST)
		return
	if Session.is_host(): accept_haunt(peer, str(defense.name), arena.round_serial)
	else: request_haunt.rpc_id(1, str(defense.name), arena.round_serial)

@rpc("any_peer", "call_remote", "reliable")
func request_haunt(defense_id: String, epoch: int) -> void:
	if Session.is_host(): accept_haunt(multiplayer.get_remote_sender_id(), defense_id, epoch)

func accept_haunt(peer: int, defense_id: String, epoch: int) -> bool:
	if not Session.is_host() or not Session.started or arena.round_state != RoundState.DEFENDING: return false
	if epoch != arena.round_serial or souls_for(peer) < HAUNT_COST or not serves(peer): return false
	var actor = arena.actors.get(peer)
	var defense = arena.builder.placed.get(defense_id)
	if not actor or actor.health <= 0 or not defense or defense.health <= 0: return false
	if actor.global_position.distance_to(defense.global_position) > HAUNT_RANGE + 0.5: return false
	souls[peer] = souls_for(peer) - HAUNT_COST
	arena.wave_stats.note_blood("haunt", HAUNT_COST)
	var bound: Array = [defense]
	var duration := HAUNT_DURATION
	if has_upgrade(peer, "gravewarden"):
		# Gravewarden: twice as long, and every living defense in range is haunted too.
		duration *= 2.0
		for other in arena.builder.placed.values():
			if other != defense and other.health > 0 and actor.global_position.distance_to(other.global_position) <= HAUNT_RANGE + 0.5: bound.append(other)
	for target in bound:
		target.haunt_remaining = duration
		target.haunt_peer = peer
	return true

# --- Presentation, replication and lifecycle -----------------------------

func _burst(at: Vector3, kind: String) -> void:
	_burst_serial += 1
	bursts[_burst_serial] = {"p": at, "kind": kind, "left": BURST_LIFE}

func _feedback(text: String) -> void:
	feedback = text
	_feedback_left = 1.8

func _process(delta: float) -> void:
	_feedback_left = maxf(0.0, _feedback_left - delta)
	if _feedback_left <= 0.0: feedback = ""
	client_raise_cooldown = maxf(0.0, client_raise_cooldown - delta)
	_sync_wisp_nodes(delta)
	for peer in raises:
		var serial := int(raises[peer].serial)
		if serial > int(_shown_raises.get(peer, 0)):
			_shown_raises[peer] = serial
			_spawn_ring(raises[peer].p, RAISE_RANGE, Color(0.5, 1.0, 0.7, 0.6), 0.5)
	var newest := _shown_burst
	for serial in bursts:
		if int(serial) <= _shown_burst: continue
		newest = maxi(newest, int(serial))
		_spawn_ring(bursts[serial].p, 1.2, Color(0.55, 1.0, 0.72, 0.85), 0.35)
	_shown_burst = newest

func _spawn_ring(at: Vector3, radius: float, color: Color, life: float) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.92
	mesh.outer_radius = 1.0
	mesh.rings = 32
	mesh.ring_segments = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = color
	var ring := MeshInstance3D.new()
	ring.name = "DeathPulse"
	ring.mesh = mesh
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.top_level = true
	arena.add_child(ring)
	ring.global_position = at + Vector3.UP * 0.25
	ring.scale = Vector3(radius * 0.2, 1.0, radius * 0.2)
	var tween := ring.create_tween().set_parallel()
	tween.tween_property(ring, "scale", Vector3(radius, 2.0, radius), life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(material, "albedo_color:a", 0.0, life)
	tween.chain().tween_callback(ring.queue_free)

func _sync_wisp_nodes(delta: float) -> void:
	for id in _wisp_nodes.keys():
		if not wisps.has(id):
			_wisp_nodes[id].queue_free()
			_wisp_nodes.erase(id)
	if wisps.is_empty(): return
	if _wisp_mesh == null:
		_wisp_mesh = SphereMesh.new()
		_wisp_mesh.radius = 0.15
		_wisp_mesh.height = 0.3
		_wisp_mesh.radial_segments = 10
		_wisp_mesh.rings = 5
		_wisp_material = StandardMaterial3D.new()
		_wisp_material.albedo_color = Color("b9ffd8")
		_wisp_material.emission_enabled = true
		_wisp_material.emission = Color("5cf0a0")
		_wisp_material.emission_energy_multiplier = 2.5
	var bob := sin(Time.get_ticks_msec() * 0.004) * 0.12
	for id in wisps:
		var node: MeshInstance3D = _wisp_nodes.get(id)
		var target: Vector3 = wisps[id].p + Vector3.UP * bob
		if node == null:
			node = MeshInstance3D.new()
			node.name = "SoulWisp%s" % id
			node.mesh = _wisp_mesh
			node.material_override = _wisp_material
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.top_level = true
			arena.add_child(node)
			node.global_position = target
			_wisp_nodes[id] = node
		node.global_position = node.global_position.lerp(target, 1.0 - exp(-14.0 * delta))

func snapshot() -> Dictionary:
	var cooldowns := {}
	for peer in raise_ready: cooldowns[peer] = raise_cooldown(peer)
	var positions := {}
	for id in wisps: positions[id] = wisps[id].p
	return {"souls": souls.duplicate(), "cooldowns": cooldowns, "wisps": positions, "raises": raises.duplicate(true), "bursts": bursts.duplicate(true)}

func apply_snapshot(state: Dictionary) -> void:
	souls = state.get("souls", {}).duplicate()
	client_raise_cooldown = float(state.get("cooldowns", {}).get(multiplayer.get_unique_id(), 0.0))
	wisps.clear()
	var positions: Dictionary = state.get("wisps", {})
	for id in positions: wisps[id] = {"p": positions[id], "left": SOUL_LIFETIME}
	raises = state.get("raises", {}).duplicate(true)
	bursts = state.get("bursts", {}).duplicate(true)

func clear() -> void:
	wisps.clear()
	corpses.clear()
	raises.clear()
	_shown_raises.clear()
	bursts.clear()
	_haunt_next.clear()
	for enemy in arena.enemies.values(): enemy.set_mark("doom", 0.0)
	for defense in arena.builder.placed.values(): defense.haunt_remaining = 0.0

func reset_run() -> void:
	clear()
	souls.clear()
	granted.clear()
	floored.clear()
	raise_ready.clear()
