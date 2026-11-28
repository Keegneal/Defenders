extends Node
## Cross-relic reactions: one relic's mark meets another relic's effect and creates something neither
## does alone. Each rule names the relics it needs in the party, so a solo player never triggers one.
## Rules live here rather than inside either relic. See docs/relic-synergy-and-loot.md.
##
## Exsanguinate (Blood + Death): a bleeding enemy dies within RANGE of a Death player's defense or
## Thrall (or, with Gravecall, of a Death player) and rises as a Blood Thrall that spreads Bleed.
## The Death player gets a Soul and the Blood player keeps the Essence mote the bleeding death drops.

const EXSANGUINATE_RANGE := 6.0
const BURST_LIFE := 0.5

var arena: Node
## Enemies a reaction already raised this death: enemy name -> its death count. Death checks this so
## the same corpse is not raised twice.
var claimed: Dictionary = {}
## Presentation: serial -> {"p", "kind", "left"}, replicated so every peer sees the reaction.
var bursts: Dictionary = {}
var _serial := 0
var _shown := 0

func is_claimed(enemy: Node) -> bool:
	return int(claimed.get(str(enemy.name), -1)) == int(enemy.deaths)

## Host: called for every enemy death before the relics hear about it.
func on_enemy_death(enemy: Node, _source: String) -> void:
	if not Session.is_host(): return
	_exsanguinate(enemy)

func _exsanguinate(enemy: Node) -> void:
	if not enemy.has_mark("bleed"): return
	var death = arena.relic_by_id("death")
	if death == null: return
	var at: Vector3 = enemy.global_position
	var raiser := 0
	for peer in death.peers():
		if _death_presence(peer, at):
			raiser = peer
			break
	if raiser == 0: return
	var bleed_peer: int = enemy.mark_peer("bleed")
	var life: float = arena.thralls.KINDS.blood.life * (2.0 if arena.progression.stacks(raiser, "hemomancy") > 0 else 1.0)
	if arena.thralls.raise(at, "blood", raiser, bleed_peer, life).is_empty(): return
	claimed[str(enemy.name)] = int(enemy.deaths)
	death.grant_soul_at(at)
	arena.wave_stats.note_reaction("exsanguinate")
	_burst(at, "exsanguinate")

## Is this Death player's influence close enough: one of their defenses, one of their Thralls, or,
## when any Blood player in the party took Gravecall, the Death player themself.
func _death_presence(peer: int, at: Vector3) -> bool:
	for defense in arena.builder.placed.values():
		if defense.owner_peer == peer and defense.health > 0 and _flat_distance(defense.global_position - at) <= EXSANGUINATE_RANGE: return true
	if arena.thralls.near(at, EXSANGUINATE_RANGE, peer): return true
	var blood = arena.relic_by_id("blood")
	if blood and blood.peers().any(func(other): return arena.progression.stacks(other, "gravecall") > 0):
		var actor = arena.actors.get(peer)
		if actor and actor.health > 0 and _flat_distance(actor.global_position - at) <= EXSANGUINATE_RANGE: return true
	return false

static func _flat_distance(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()

func _burst(at: Vector3, kind: String) -> void:
	_serial += 1
	bursts[_serial] = {"p": at, "kind": kind, "left": BURST_LIFE}

func simulate(delta: float) -> void:
	for serial in bursts.keys():
		bursts[serial].left = float(bursts[serial].left) - delta
		if float(bursts[serial].left) <= 0.0: bursts.erase(serial)

func clear() -> void:
	claimed.clear()
	bursts.clear()

func snapshot() -> Dictionary:
	return {"bursts": bursts.duplicate(true)}

func apply_snapshot(state: Dictionary) -> void:
	bursts = state.get("bursts", {}).duplicate(true)

func _process(_delta: float) -> void:
	var newest := _shown
	for serial in bursts:
		if int(serial) <= _shown: continue
		newest = maxi(newest, int(serial))
		var burst: Dictionary = bursts[serial]
		# Two rings, the relics' two colours: the moment reads as both players' doing.
		_ring(burst.p, 2.2, Color(1.0, 0.24, 0.35, 0.9), 0.45)
		_ring(burst.p, 1.3, Color(0.56, 0.9, 0.7, 0.9), 0.35)
	_shown = newest

func _ring(at: Vector3, radius: float, color: Color, life: float) -> void:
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
	ring.name = "ReactionPulse"
	ring.mesh = mesh
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.top_level = true
	arena.add_child(ring)
	ring.global_position = at + Vector3.UP * 0.3
	ring.scale = Vector3(radius * 0.2, 1.0, radius * 0.2)
	var tween := ring.create_tween().set_parallel()
	tween.tween_property(ring, "scale", Vector3(radius, 2.0, radius), life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(material, "albedo_color:a", 0.0, life)
	tween.chain().tween_callback(ring.queue_free)
