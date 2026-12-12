extends Relic
## Knight + Blood kit. The host owns wounds, Essence motes, every Essence meter and all abilities.
## Blood Mark (passive): sword hits bleed; bleeding enemies that die drop Essence motes.
## Crimson Sweep (RMB): wide sweep, stronger against bleeding enemies.
## Blood Oath (E): spend Essence to empower the nearest defense for a short time.
## Sanguine Charge (Shift): forward dash through enemies; movement lives in warrior.gd.
## Blood Tide (R, ultimate): spend all Essence to empower the Knight and nearby defenses.
## Blood Trial upgrades (CardCatalog "side" cards) change these; one of each side forms the Covenant.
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
const HARVEST_KNOCKBACK := 7.0 # m/s; about 1.5 m, so the sweep clears space around the Knight.
const HARVEST_KNOCKBACK_TIME := 0.45
const OATH_COST := 30.0
const OATH_DURATION := 12.0
const OATH_RANGE := 6.0
const OATH_HEAL := 15
const CHARGE_DAMAGE := 45
const CHARGE_RADIUS := 1.8
const CHARGE_PUSH := 13.0 # about 5 m: enemies are hurled out of the Knight's path
const CHARGE_PUSH_TIME := 0.8
const SLAM_RADIUS := 3.2 # the charge ends in a blast around the Knight
const SLAM_DAMAGE := 25
const SLAM_PUSH := 10.0
const SLAM_PUSH_TIME := 0.7
const TIDE_MIN := 50.0 # Essence needed; Blood Tide spends the whole meter.
const TIDE_BASE := 6.0 # seconds at 50 Essence, up to +6 more at a full meter
const TIDE_BONUS := 6.0
const TIDE_RANGE := 12.0
const TIDE_DAMAGE := 1.5 # Knight damage multiplier
const TIDE_HEAL := 0.25 # fraction of a barricade's health restored on cast
# Blood Trial upgrades
const SPREAD_RANGE := 3.0 # Red Harvest
const SPREAD_COUNT := 2
const ECHO_RADIUS := 2.5 # Blood Echo
const ECHO_DAMAGE := 15
const BARRIER_RANGE := 6.0 # Sanguine Barrier
const BARRIER_HEAL := 25
const WAKE_REFUND := 1.5 # Crimson Wake
const COVENANT_BONUS := 0.5 # Blood Covenant: +50 points on the ballista bleed bonus
const BURST_LIFE := 0.4
var wounds: Dictionary = {}
var blood: Dictionary = {} # peer -> Essence meter, kept for the whole run
var granted: Dictionary = {} # host: peers who got the Blood Trial starting Essence this run
var floored: Dictionary = {} # host: peer -> round serial of the build phase whose floor they got
var motes: Dictionary = {} # id -> {"p": Vector3, "left": float}
var harvest_ready: Dictionary = {} # host: peer -> time the next Crimson Sweep is allowed
var harvests: Dictionary = {} # peer -> latest {"serial", "yaw"}; host also tracks the pending hit
var tide_left: Dictionary = {} # peer -> seconds of Blood Tide remaining
var tides: Dictionary = {} # peer -> latest cast {"serial", "p"} for the pulse effect
var bursts: Dictionary = {} # serial -> {"p", "kind", "left"}: Blood Echo, Covenant and spread effects
var client_harvest_cooldown := 0.0
var _feedback_left := 0.0
var _mote_serial := 0
var _harvest_serial := 0
var _tide_serial := 0
var _burst_serial := 0
var _charge_hits: Dictionary = {} # host: peer -> {"serial", "hits"}
var _mote_nodes: Dictionary = {}
var _shown_harvests: Dictionary = {}
var _shown_tides: Dictionary = {}
var _shown_burst := 0
var _auras: Dictionary = {}
var _trail_clock := 0.0
static var _mote_mesh: SphereMesh
static var _mote_material: StandardMaterial3D
static var _sweep_mesh: ArrayMesh
static var _ring_mesh: TorusMesh
static var _ghost_mesh: CapsuleMesh

func id() -> String:
	return "blood"

func display_name() -> String:
	return "Blood"

func accent() -> Color:
	return Color("d6233f")

func meter(peer: int) -> Dictionary:
	return {"name": "BLOOD", "value": blood_for(peer), "max": MAX_BLOOD, "threshold": TIDE_MIN / MAX_BLOOD, "active": tide_for(peer), "active_max": TIDE_BASE + TIDE_BONUS, "active_name": "TIDE"}

func ability_slots(peer: int) -> Array:
	var actor = arena.actors.get(peer)
	var charge: float = actor.charge_cooldown if actor else 0.0
	var total: float = actor.CHARGE_COOLDOWN if actor else 1.0
	return [
		{"kind": "sweep", "key": "RMB", "cooldown": harvest_cooldown(peer), "total": HARVEST_COOLDOWN},
		{"kind": "oath", "key": "E", "cost": OATH_COST, "usable": blood_for(peer) >= OATH_COST},
		{"kind": "charge", "key": "SHIFT", "cooldown": charge, "total": total},
	]

func hud_status(peer: int) -> String:
	return "%s  ·  Bleed %d/s  ·  Ballistas +%d%%" % [display_name().to_upper(), bleed_damage(peer), roundi(defense_damage_bonus(peer) * 100)]

func has_upgrade(peer: int, card: String) -> bool:
	return arena.progression.stacks(peer, card) > 0

func covenant(peer: int) -> bool:
	return serves(peer) and CardCatalog.has_covenant(arena.progression.picks.get(peer, []))

func bleed_damage(peer: int) -> int:
	return BLEED_DPS + 2 * arena.progression.stacks(peer, "deep_wounds")

func defense_damage_bonus(peer: int) -> float:
	return BALLISTA_BONUS + 0.15 * arena.progression.stacks(peer, "crimson_bolts") + (COVENANT_BONUS if covenant(peer) else 0.0)

func defense_damage_multiplier(defense: Node, enemy: Node) -> float:
	return 1.0 + defense.relic_damage_bonus if enemy.bleed_remaining > 0.0 else 1.0

func damage_multiplier(peer: int) -> float:
	return TIDE_DAMAGE if tide_for(peer) > 0.0 else 1.0

func blood_for(peer: int) -> float:
	return float(blood.get(peer, 0.0))

# --- Blood Trial build economy: defenses are paid in Essence ---------------

func build_cost(kind: String) -> int:
	if not arena.is_trial(): return 0
	return arena.trial_ballista_cost if kind == "ballista" else arena.trial_barricade_cost

func balance(peer: int) -> float:
	return blood_for(peer) if arena.is_trial() else INF

func pay(peer: int, amount: int) -> void:
	if not Session.is_host() or amount <= 0: return
	blood[peer] = blood_for(peer) - amount
	arena.wave_stats.note_blood("build", amount)

func refund(peer: int, amount: int) -> void:
	# Exact: a refund may lift the meter past its cap; pickups never take it back down.
	if not Session.is_host() or amount <= 0: return
	blood[peer] = blood_for(peer) + amount
	arena.wave_stats.note_blood("refund", amount)

## Starting Essence, once per player per run.
func grant_start(peer: int) -> void:
	if not Session.is_host() or not arena.is_trial() or granted.has(peer) or not arena.actors.has(peer) or not serves(peer): return
	granted[peer] = true
	floored[peer] = arena.round_serial
	var lift := maxf(0.0, arena.trial_start_blood - blood_for(peer))
	blood[peer] = blood_for(peer) + lift
	arena.wave_stats.note_blood("grant", lift)

## Each later build phase lifts low balances to the floor, once per wave.
func begin_build_phase() -> void:
	if not Session.is_host() or not arena.is_trial(): return
	for peer in peers():
		if not granted.has(peer):
			grant_start(peer)
			continue
		if int(floored.get(peer, -1)) == arena.round_serial: continue
		floored[peer] = arena.round_serial
		var lift := maxf(0.0, arena.trial_prep_floor - blood_for(peer))
		blood[peer] = blood_for(peer) + lift
		arena.wave_stats.note_blood("floor", lift)

func mote_value() -> float:
	return arena.trial_mote_value if arena.is_trial() else MOTE_VALUE

func tide_for(peer: int) -> float:
	return float(tide_left.get(peer, 0.0))

func harvest_cooldown(peer: int) -> float:
	if Session.is_host(): return maxf(0.0, float(harvest_ready.get(peer, 0.0)) - arena.now())
	return client_harvest_cooldown if peer == multiplayer.get_unique_id() else 0.0

# --- Passive: Blood Mark --------------------------------------------------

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
	_update_marker(enemy, sources, peer)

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
		var sources: Dictionary = wounds[id]
		if enemy.health <= 0:
			# Killed by any source while still bleeding.
			_on_bleeding_death(enemy, sources.keys())
			enemy.bleed_remaining = 0.0
			wounds.erase(id)
			continue
		var damage := 0
		for peer in sources.keys():
			var wound: Dictionary = sources[peer]
			var active_delta := minf(delta, float(wound.left))
			wound.left = maxf(0.0, float(wound.left) - delta)
			wound.tick = float(wound.tick) - active_delta
			while float(wound.tick) <= 0.00001:
				damage += roundi(float(wound.dps) * TICK_INTERVAL)
				wound.tick = float(wound.tick) + TICK_INTERVAL
			if float(wound.left) <= 0.0 and enemy.health > damage: sources.erase(peer)
		if damage > 0: enemy.damage(damage, "bleed")
		if enemy.health <= 0: _on_bleeding_death(enemy, sources.keys())
		_update_marker(enemy, sources)
		if sources.is_empty() or enemy.health <= 0: wounds.erase(id)
	for peer in tide_left.keys():
		tide_left[peer] = maxf(0.0, float(tide_left[peer]) - delta)
		if float(tide_left[peer]) <= 0.0: tide_left.erase(peer)
	for serial in bursts.keys():
		bursts[serial].left = float(bursts[serial].left) - delta
		if float(bursts[serial].left) <= 0.0: bursts.erase(serial)
	_simulate_charges()
	_simulate_motes(delta)
	_simulate_harvests()

func _update_marker(enemy: Node, sources: Dictionary, applied_by: int = -1) -> void:
	# Clearing the mark before refreshing its duration erases the player credited by Exsanguinate.
	var owner: int = applied_by if applied_by >= 0 else enemy.mark_peer("bleed")
	var keep_owner := sources.has(owner)
	var remaining := 0.0
	if enemy.health > 0:
		for peer in sources:
			var left := float(sources[peer].left)
			if left > remaining:
				remaining = left
				if not keep_owner: owner = int(peer)
	enemy.set_mark("bleed", remaining, owner)

## Host: a bleeding enemy died. Blood Mark drops Essence; upgrades react to the death.
func _on_bleeding_death(enemy: Node, peers: Array) -> void:
	var at: Vector3 = enemy.global_position
	if self.peers().is_empty(): return # Warrior Bleed uses the wound timer without Essence.
	_drop_mote(at)
	for defense in arena.builder.placed.values():
		if defense.kind == "barricade" and defense.health > 0 and has_upgrade(defense.owner_peer, "sanguine_barrier") and defense.global_position.distance_to(at) <= BARRIER_RANGE:
			defense.heal(BARRIER_HEAL)
			_burst(defense.global_position, "barrier")
	for peer in peers:
		if not has_upgrade(peer, "blood_echo"): continue
		_burst(at, "echo")
		for other in arena.enemies.values():
			if other == enemy or not other.active or other.health <= 0: continue
			var offset: Vector3 = other.global_position - at
			offset.y = 0
			if offset.length() > ECHO_RADIUS: continue
			# Wound first, so an enemy the burst kills is bleeding and can burst in turn.
			apply_bleed(other, peer)
			var damage := roundi(ECHO_DAMAGE * damage_multiplier(peer))
			other.damage(damage)
			arena.report_hit(peer, other, other.global_position + Vector3.UP * 1.3, damage)
		break

func _burst(at: Vector3, kind: String) -> void:
	_burst_serial += 1
	bursts[_burst_serial] = {"p": at, "kind": kind, "left": BURST_LIFE}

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
			var before := blood_for(collector)
			blood[collector] = maxf(before, minf(MAX_BLOOD, before + mote_value()))
			arena.wave_stats.note_blood("earned", blood_for(collector) - before)
			motes.erase(id)
		else:
			mote.p = (mote.p as Vector3).move_toward(arena.actors[collector].global_position + Vector3.UP * 0.8, MOTE_SPEED * delta)

# --- Input ----------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not Session.started or Session.overlay_active or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: return
	if arena.builder.is_building() or not serves(multiplayer.get_unique_id()): return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		harvest_local()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		oath_local()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R and arena.round_state == RoundState.DEFENDING:
		tide_local()
		get_viewport().set_input_as_handled()

# --- Ability 1: Crimson Sweep ---------------------------------------------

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
	if not actor or actor.health <= 0 or actor.cast_remaining > 0 or harvest_cooldown(peer) > 0.0 or not serves(peer): return false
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
	var struck: Array = []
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
		var damage := roundi(HARVEST_DAMAGE * (HARVEST_BLEED_MULTIPLIER if bleeding else 1.0) * damage_multiplier(peer))
		enemy.damage(damage)
		# Hits bleed afterwards, so the bonus rewards enemies that were already wounded.
		apply_bleed(enemy, peer)
		enemy.knockback(direction, HARVEST_KNOCKBACK_TIME, HARVEST_KNOCKBACK)
		arena.report_hit(peer, enemy, enemy.global_position + Vector3.UP * 1.3, damage)
		struck.append(enemy)
	if has_upgrade(peer, "red_harvest"): _spread_bleed(peer, struck)

## Red Harvest: each swept enemy passes its wound to the nearest unswept enemies around it.
func _spread_bleed(peer: int, struck: Array) -> void:
	for source in struck:
		var nearby: Array = []
		for other in arena.enemies.values():
			if other in struck or not other.active or other.health <= 0: continue
			var distance: float = other.global_position.distance_to(source.global_position)
			if distance <= SPREAD_RANGE: nearby.append([distance, other])
		nearby.sort_custom(func(a, b): return a[0] < b[0])
		for entry in nearby.slice(0, SPREAD_COUNT):
			apply_bleed(entry[1], peer)
			_burst(entry[1].global_position, "spread")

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
		_feedback("Stand within 6 m of a defense")
		return
	if blood_for(peer) < OATH_COST:
		_feedback("Blood Oath needs %d Essence" % OATH_COST)
		return
	if Session.is_host(): accept_oath(peer, str(defense.name), arena.round_serial)
	else: request_oath.rpc_id(1, str(defense.name), arena.round_serial)

@rpc("any_peer", "call_remote", "reliable")
func request_oath(defense_id: String, epoch: int) -> void:
	if Session.is_host(): accept_oath(multiplayer.get_remote_sender_id(), defense_id, epoch)

func accept_oath(peer: int, defense_id: String, epoch: int) -> bool:
	if not Session.is_host() or not Session.started or arena.round_state != RoundState.DEFENDING: return false
	if epoch != arena.round_serial or blood_for(peer) < OATH_COST or not serves(peer): return false
	var actor = arena.actors.get(peer)
	var defense = arena.builder.placed.get(defense_id)
	if not actor or actor.health <= 0 or not defense or defense.health <= 0: return false
	if actor.global_position.distance_to(defense.global_position) > OATH_RANGE + 0.5: return false
	blood[peer] = blood_for(peer) - OATH_COST
	arena.wave_stats.note_blood("oath", OATH_COST)
	var bound: Array = [defense]
	if has_upgrade(peer, "oathkeeper"):
		# Oathkeeper: every living defense in range shares the oath.
		for other in arena.builder.placed.values():
			if other != defense and other.health > 0 and actor.global_position.distance_to(other.global_position) <= OATH_RANGE + 0.5: bound.append(other)
	for target in bound:
		target.oath_remaining = OATH_DURATION
		target.oath_peer = peer
		target.oath_relic = self
	return true

func on_defense_hit(defense: Node, enemy: Node) -> void:
	var owner: int = defense.owner_peer
	if defense.kind == "ballista":
		# Oath-bound bolts open the oath-giver's wound; Barbed Bolts open the owner's.
		if defense.oath_remaining > 0.0: apply_bleed(enemy, defense.oath_peer)
		elif has_upgrade(owner, "barbed_bolts"): apply_bleed(enemy, owner)
	if enemy.health <= 0 and enemy.bleed_remaining > 0.0 and covenant(owner):
		# Blood Covenant: the defense's kill pays out a second Essence mote.
		_drop_mote(enemy.global_position + Vector3(0.35, 0.0, 0.35))
		_burst(enemy.global_position, "covenant")

func absorb_defense_hit(defense: Node, attacker: Node, _amount: int) -> bool:
	# An oath-bound barricade feeds on bleeding attackers instead of taking their hits.
	if defense.kind != "barricade" or defense.oath_remaining <= 0.0: return false
	if not attacker or attacker.bleed_remaining <= 0.0: return false
	defense.heal(OATH_HEAL)
	return true

# --- Ability 3: Sanguine Charge (hits) ------------------------------------

func _simulate_charges() -> void:
	for peer in peers():
		var actor = arena.actors[peer]
		var record: Dictionary = _charge_hits.get(peer, {})
		if actor.health <= 0: continue
		if actor.charge_left <= 0.0:
			if int(record.get("serial", -1)) == actor.charge_serial and not record.get("slammed", true):
				record.slammed = true
				_charge_slam(peer, actor)
			continue
		if int(record.get("serial", -1)) != actor.charge_serial:
			record = {"serial": actor.charge_serial, "hits": {}, "slammed": false}
			_charge_hits[peer] = record
		var forward: Vector3 = Combat.forward(actor.charge_yaw)
		var wake: bool = has_upgrade(peer, "crimson_wake")
		for enemy in arena.enemies.values():
			if not enemy.active or enemy.health <= 0 or record.hits.has(str(enemy.name)): continue
			var offset: Vector3 = enemy.global_position - actor.global_position
			offset.y = 0
			if offset.length() > CHARGE_RADIUS: continue
			record.hits[str(enemy.name)] = true
			var bleeding: bool = enemy.bleed_remaining > 0.0
			if wake: apply_bleed(enemy, peer)
			var damage := roundi(CHARGE_DAMAGE * damage_multiplier(peer))
			enemy.damage(damage)
			# Throw enemies aside and slightly ahead so the Knight carves a path.
			var side := offset - forward * offset.dot(forward)
			if side.length() < 0.1: side = Vector3(forward.z, 0, -forward.x)
			enemy.knockback((side.normalized() * 0.8 + forward * 0.6).normalized(), CHARGE_PUSH_TIME, CHARGE_PUSH)
			arena.report_hit(peer, enemy, enemy.global_position + Vector3.UP * 1.3, damage)
			if wake and bleeding: actor.charge_cooldown = maxf(0.0, actor.charge_cooldown - WAKE_REFUND)

## The charge's landing: damages and blasts back everything around where the Knight stops.
func _charge_slam(peer: int, actor: Node3D) -> void:
	var at: Vector3 = actor.global_position
	_burst(at, "slam")
	var wake: bool = has_upgrade(peer, "crimson_wake")
	for enemy in arena.enemies.values():
		if not enemy.active or enemy.health <= 0: continue
		var offset: Vector3 = enemy.global_position - at
		offset.y = 0
		var distance := offset.length()
		if distance > SLAM_RADIUS: continue
		if wake: apply_bleed(enemy, peer)
		var damage := roundi(SLAM_DAMAGE * damage_multiplier(peer))
		enemy.damage(damage)
		enemy.knockback(offset / distance if distance > 0.05 else Combat.forward(actor.charge_yaw), SLAM_PUSH_TIME, SLAM_PUSH)
		arena.report_hit(peer, enemy, enemy.global_position + Vector3.UP * 1.3, damage)

# --- Ultimate: Blood Tide -------------------------------------------------

func tide_local() -> void:
	var peer := multiplayer.get_unique_id()
	var actor = arena.actors.get(peer)
	if not Session.started or not actor or actor.health <= 0 or arena.round_state != RoundState.DEFENDING: return
	if tide_for(peer) > 0.0: return
	if blood_for(peer) < TIDE_MIN:
		_feedback("Blood Tide needs %d Essence" % TIDE_MIN)
		return
	if Session.is_host(): accept_tide(peer, arena.round_serial)
	else: request_tide.rpc_id(1, arena.round_serial)

@rpc("any_peer", "call_remote", "reliable")
func request_tide(epoch: int) -> void:
	if Session.is_host(): accept_tide(multiplayer.get_remote_sender_id(), epoch)

func accept_tide(peer: int, epoch: int) -> bool:
	if not Session.is_host() or not Session.started or arena.round_state != RoundState.DEFENDING or epoch != arena.round_serial: return false
	var actor = arena.actors.get(peer)
	if not actor or actor.health <= 0 or tide_for(peer) > 0.0 or blood_for(peer) < TIDE_MIN or not serves(peer): return false
	var spent := blood_for(peer)
	blood[peer] = 0.0
	arena.wave_stats.note_blood("tide", spent)
	var duration := TIDE_BASE + TIDE_BONUS * clampf((spent - TIDE_MIN) / (MAX_BLOOD - TIDE_MIN), 0.0, 1.0)
	tide_left[peer] = duration
	for defense in arena.builder.placed.values():
		if defense.health <= 0 or defense.global_position.distance_to(actor.global_position) > TIDE_RANGE: continue
		defense.tide_remaining = maxf(defense.tide_remaining, duration)
		if defense.kind == "barricade": defense.heal(roundi(defense.max_health * TIDE_HEAL))
	_tide_serial += 1
	tides[peer] = {"serial": _tide_serial, "p": actor.global_position}
	return true

# --- Presentation, replication and lifecycle -----------------------------

func _feedback(text: String) -> void:
	feedback = text
	_feedback_left = 1.8

func _process(delta: float) -> void:
	_feedback_left = maxf(0.0, _feedback_left - delta)
	if _feedback_left <= 0.0: feedback = ""
	client_harvest_cooldown = maxf(0.0, client_harvest_cooldown - delta)
	if not Session.is_host():
		for peer in tide_left: tide_left[peer] = maxf(0.0, float(tide_left[peer]) - delta)
	_sync_mote_nodes(delta)
	for peer in harvests:
		var serial := int(harvests[peer].serial)
		if serial > int(_shown_harvests.get(peer, 0)):
			_shown_harvests[peer] = serial
			var actor = arena.actors.get(peer)
			if actor: _spawn_sweep(actor.global_position, float(harvests[peer].yaw))
	for peer in tides:
		var serial := int(tides[peer].serial)
		if serial > int(_shown_tides.get(peer, 0)):
			_shown_tides[peer] = serial
			_spawn_ring(tides[peer].p, TIDE_RANGE, Color(1.0, 0.12, 0.22, 0.85), 0.6)
	var newest := _shown_burst
	for serial in bursts:
		if int(serial) <= _shown_burst: continue
		newest = maxi(newest, int(serial))
		var burst: Dictionary = bursts[serial]
		match str(burst.kind):
			"echo": _spawn_ring(burst.p, ECHO_RADIUS, Color(1.0, 0.2, 0.3, 0.8), 0.3)
			"covenant": _spawn_ring(burst.p, 1.4, Color(1.0, 0.62, 0.3, 0.9), 0.35)
			"barrier": _spawn_ring(burst.p, 2.6, Color(0.45, 1.0, 0.6, 0.7), 0.35)
			"slam":
				_spawn_ring(burst.p, SLAM_RADIUS, Color(1.0, 0.25, 0.3, 1.0), 0.35)
				_spawn_ring(burst.p, SLAM_RADIUS * 0.6, Color(1.0, 0.85, 0.7, 0.9), 0.22)
				arena.player_camera.shake(0.6 if burst.p.distance_to(arena.player_camera.focus()) < 12.0 else 0.0)
			_: _spawn_ring(burst.p, 0.9, Color(1.0, 0.3, 0.4, 0.6), 0.25)
	_shown_burst = newest
	_update_auras(delta)

func _update_auras(delta: float) -> void:
	_trail_clock -= delta
	var trail := _trail_clock <= 0.0
	if trail: _trail_clock = 0.02
	for peer in _auras.keys():
		if not is_instance_valid(_auras[peer]) or not arena.actors.has(peer): _auras.erase(peer)
	for peer in arena.actors:
		var actor = arena.actors[peer]
		var empowered: bool = tide_for(peer) > 0.0 and actor.health > 0
		var aura: MeshInstance3D = _auras.get(peer)
		if empowered and aura == null:
			aura = MeshInstance3D.new()
			aura.name = "BloodTideAura"
			aura.mesh = _ring()
			aura.material_override = _glow(Color(1.0, 0.15, 0.25, 0.8))
			aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			aura.position.y = 0.08
			aura.scale = Vector3.ONE * 0.9
			actor.add_child(aura)
			_auras[peer] = aura
		if aura:
			aura.visible = empowered
			aura.rotation.y += delta * 3.0
		if trail and actor.charge_left > 0.0 and actor.health > 0: _spawn_ghost(actor.global_position, actor.charge_yaw)

func _ring() -> TorusMesh:
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.92
		_ring_mesh.outer_radius = 1.0
		_ring_mesh.rings = 32
		_ring_mesh.ring_segments = 4
	return _ring_mesh

func _glow(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	return material

func _spawn_ring(at: Vector3, radius: float, color: Color, life: float) -> void:
	var ring := MeshInstance3D.new()
	ring.name = "BloodPulse"
	ring.mesh = _ring()
	var material := _glow(color)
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

func _spawn_ghost(at: Vector3, yaw: float) -> void:
	# Sanguine Charge afterimage.
	if _ghost_mesh == null:
		_ghost_mesh = CapsuleMesh.new()
		_ghost_mesh.radius = 0.32
		_ghost_mesh.height = 1.6
		_ghost_mesh.radial_segments = 8
		_ghost_mesh.rings = 2
	var ghost := MeshInstance3D.new()
	ghost.name = "ChargeTrail"
	ghost.mesh = _ghost_mesh
	var material := _glow(Color(1.0, 0.12, 0.2, 0.6))
	ghost.material_override = material
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.top_level = true
	arena.add_child(ghost)
	ghost.global_position = at + Vector3.UP * 0.85
	ghost.rotation.y = yaw
	var tween := ghost.create_tween().set_parallel()
	tween.tween_property(material, "albedo_color:a", 0.0, 0.4)
	tween.tween_property(ghost, "scale", Vector3(1.3, 0.9, 1.3), 0.4)
	tween.chain().tween_callback(ghost.queue_free)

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
		# Flat crescent covering Crimson Sweep's reach and arc.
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
	sweep.name = "CrimsonSweep"
	sweep.mesh = _sweep_mesh
	sweep.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := _glow(Color(1.0, 0.16, 0.26, 0.7))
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
	var effects := {}
	for serial in bursts: effects[serial] = {"p": bursts[serial].p, "kind": bursts[serial].kind, "left": bursts[serial].left}
	return {"blood": blood.duplicate(), "cooldowns": cooldowns, "motes": positions, "harvests": swings, "tide": tide_left.duplicate(), "tides": tides.duplicate(true), "bursts": effects}

func apply_snapshot(state: Dictionary) -> void:
	blood = state.get("blood", {}).duplicate()
	client_harvest_cooldown = float(state.get("cooldowns", {}).get(multiplayer.get_unique_id(), 0.0))
	motes.clear()
	var positions: Dictionary = state.get("motes", {})
	for id in positions: motes[id] = {"p": positions[id], "left": MOTE_LIFETIME}
	harvests = state.get("harvests", {}).duplicate(true)
	tide_left = state.get("tide", {}).duplicate()
	tides = state.get("tides", {}).duplicate(true)
	bursts = state.get("bursts", {}).duplicate(true)

func clear() -> void:
	wounds.clear()
	motes.clear()
	harvests.clear()
	_shown_harvests.clear()
	tide_left.clear()
	tides.clear()
	_shown_tides.clear()
	bursts.clear()
	_charge_hits.clear()
	for enemy in arena.enemies.values(): enemy.bleed_remaining = 0.0
	for defense in arena.builder.placed.values():
		defense.oath_remaining = 0.0
		defense.tide_remaining = 0.0

func reset_run() -> void:
	clear()
	blood.clear()
	granted.clear()
	floored.clear()
	harvest_ready.clear()
