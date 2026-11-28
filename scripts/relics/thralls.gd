extends Node
## Raised allies shared by every relic: Death Thralls (Raise Dead, Haunt) and Blood Thralls (the
## Exsanguinate reaction). The host simulates them; clients draw them from the snapshot.
## Thralls hunt the nearest enemy, strike it and fade when their time runs out. Enemies ignore them,
## so they never take a defense slot or pull enemies off the lane.

const SPEED := 3.6
const SEEK_RANGE := 14.0
const ATTACK_RANGE := 1.5
const ATTACK_INTERVAL := 0.9
const LIMIT := 10 # living Thralls, whole party
const KINDS := {
	"death": {"damage": 14, "life": 10.0, "color": Color("8fe3b5")},
	"blood": {"damage": 10, "life": 8.0, "color": Color("ff3d5a")},
}

var arena: Node
## id -> {"p": Vector3, "kind", "peer" (owner, a Death player), "bleed_peer" (Blood Thralls: whose wound
## they spread), "left", "cooldown", "yaw"}
var thralls: Dictionary = {}
var _serial := 0
var _nodes: Dictionary = {}
static var _mesh: CapsuleMesh

## Host: raise a Thrall where a corpse lies. Returns its id, or "" when the party is at the limit.
func raise(at: Vector3, kind: String, peer: int, bleed_peer: int = 0, life: float = -1.0) -> String:
	if not Session.is_host() or thralls.size() >= LIMIT or not KINDS.has(kind): return ""
	_serial += 1
	var id := str(_serial)
	thralls[id] = {"p": at, "kind": kind, "peer": peer, "bleed_peer": bleed_peer, "left": life if life > 0.0 else float(KINDS[kind].life), "cooldown": 0.4, "yaw": 0.0}
	arena.wave_stats.note_thrall(kind)
	return id

func count(kind: String = "") -> int:
	if kind.is_empty(): return thralls.size()
	return thralls.values().filter(func(thrall): return thrall.kind == kind).size()

## Is a Thrall owned by this player within range of a point?
func near(point: Vector3, radius: float, peer: int = 0, kind: String = "") -> bool:
	for thrall in thralls.values():
		if peer != 0 and int(thrall.peer) != peer: continue
		if not kind.is_empty() and thrall.kind != kind: continue
		if _flat(thrall.p - point).length() <= radius: return true
	return false

func simulate(delta: float) -> void:
	if not Session.is_host(): return
	for id in thralls.keys():
		var thrall: Dictionary = thralls[id]
		thrall.left = float(thrall.left) - delta
		thrall.cooldown = maxf(0.0, float(thrall.cooldown) - delta)
		if float(thrall.left) <= 0.0:
			thralls.erase(id)
			continue
		var target: Node3D = arena.enemy_wave.nearest_enemy(thrall.p, SEEK_RANGE)
		if target == null: continue
		var offset := _flat(target.global_position - thrall.p)
		var distance := offset.length()
		if distance > 0.05: thrall.yaw = atan2(offset.x, offset.z)
		if distance > ATTACK_RANGE:
			var step := minf(SPEED * delta, distance - ATTACK_RANGE * 0.8)
			var p: Vector3 = thrall.p + offset / distance * step
			p.y = lerpf(float(thrall.p.y), target.global_position.y, 1.0 - exp(-8.0 * delta))
			thrall.p = p
		elif float(thrall.cooldown) <= 0.0:
			thrall.cooldown = ATTACK_INTERVAL
			_strike(thrall, target)

func _strike(thrall: Dictionary, enemy: Node3D) -> void:
	var damage: int = KINDS[thrall.kind].damage
	if thrall.kind == "blood":
		# A Blood Thrall opens a wound credited to the Blood player whose bleeding enemy it rose from.
		var blood = arena.relic_by_id("blood")
		if blood and arena.actors.has(int(thrall.bleed_peer)): blood.apply_bleed(enemy, int(thrall.bleed_peer))
	enemy.damage(damage, "thrall")
	arena.report_hit(int(thrall.peer), enemy, enemy.global_position + Vector3.UP * 1.3, damage)

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func clear() -> void:
	thralls.clear()

func snapshot() -> Dictionary:
	var out := {}
	for id in thralls: out[id] = [thralls[id].p, thralls[id].kind, snappedf(float(thralls[id].yaw), 0.01)]
	return out

func apply_snapshot(state: Dictionary) -> void:
	thralls.clear()
	for id in state:
		var entry: Array = state[id]
		thralls[id] = {"p": entry[0], "kind": entry[1], "yaw": entry[2], "peer": 0, "bleed_peer": 0, "left": 1.0, "cooldown": 0.0}

# --- Presentation (every peer) --------------------------------------------

func _process(delta: float) -> void:
	for id in _nodes.keys():
		if not thralls.has(id):
			_fade(_nodes[id])
			_nodes.erase(id)
	if thralls.is_empty(): return
	if _mesh == null:
		_mesh = CapsuleMesh.new()
		_mesh.radius = 0.3
		_mesh.height = 1.5
		_mesh.radial_segments = 10
		_mesh.rings = 3
	var bob := sin(Time.get_ticks_msec() * 0.005) * 0.06
	for id in thralls:
		var thrall: Dictionary = thralls[id]
		var node: MeshInstance3D = _nodes.get(id)
		var target: Vector3 = thrall.p + Vector3.UP * (0.8 + bob)
		if node == null:
			node = MeshInstance3D.new()
			node.name = "Thrall%s" % id
			node.mesh = _mesh
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.albedo_color = Color(KINDS[thrall.kind].color, 0.55)
			node.material_override = material
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.top_level = true
			arena.add_child(node)
			node.global_position = target - Vector3.UP * 0.8
			node.scale = Vector3(1, 0.2, 1)
			node.create_tween().tween_property(node, "scale", Vector3.ONE, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
			_nodes[id] = node
		node.global_position = node.global_position.lerp(target, 1.0 - exp(-12.0 * delta))
		node.rotation.y = lerp_angle(node.rotation.y, float(thrall.yaw), 1.0 - exp(-10.0 * delta))

func _fade(node: MeshInstance3D) -> void:
	if not is_instance_valid(node): return
	var tween := node.create_tween().set_parallel()
	tween.tween_property(node, "scale", Vector3(1.4, 0.05, 1.4), 0.3)
	tween.tween_property(node.material_override, "albedo_color:a", 0.0, 0.3)
	tween.chain().tween_callback(node.queue_free)
