extends StaticBody3D
## Reusable greybox defense. Simulation/damage run only through the host builder.
signal struck(enemy: Node3D, amount: int)
@export_enum("barricade","ballista") var kind := "barricade"
@export var max_health := 600
@export var shot_damage := 40
@export var shot_interval := 1.6
@export var attack_range := 18.0
@export var half_arc_degrees := 45.0
const BOLT_SPEED := 32.0
var health := 600
var _base_max_health := 600
var _base_shot_damage := 40
var owner_peer := 0
var paid := 0 # host: Blood paid to place this defense, refunded in full if its owner reclaims it
var relic: Relic
var relic_damage_bonus := 0.0
var oath_remaining := 0.0 # Blood Oath: the owning relic decides what a bound defense does.
var oath_peer := 0
var tide_remaining := 0.0 # Blood Tide: ballistas reload twice as fast, barricades take half damage.
var covenant := false # The owner's upgrades form the Blood Covenant (set by RunProgression).
var _oath_ring: MeshInstance3D
var _heal_flash := 0.0
var ghost := false
var shot_serial := 0
var aim := 0.0
var _cooldown := 0.0
var _remote := false
var _flash := 0.0
var _overlay: StandardMaterial3D
var _ghost_material: StandardMaterial3D
var _bolt_active := false
var _bolt_p := Vector3.ZERO
var _bolt_v := Vector3.ZERO
var _bolt_life := 0.0
var _since_snapshot := 0.0

static func footprint(defense_kind: String) -> Vector2:
	return Vector2(4.2,1.2) if defense_kind=="barricade" else Vector2(2.4,3.2)

static func body_height(defense_kind: String) -> float:
	return 1.45 if defense_kind=="barricade" else 1.8

func _ready() -> void:
	_base_max_health = max_health
	_base_shot_damage = shot_damage
	health=max_health
	add_to_group("placed_defenses")
	_overlay=StandardMaterial3D.new()
	_overlay.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.albedo_color=Color(1,0.3,0.15,0)
	for mesh in find_children("*","MeshInstance3D",true,false):
		if mesh.name!="Bolt":mesh.material_overlay=_overlay
	$Direction.visible=ghost
	$Nameplate.visible=not ghost
	$Bolt.top_level=true
	$Bolt.visible=false
	if ghost:
		_ghost_material=StandardMaterial3D.new()
		_ghost_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		_ghost_material.no_depth_test=false
		for mesh in find_children("*","MeshInstance3D",true,false):mesh.material_override=_ghost_material
	else:
		var ring := TorusMesh.new()
		var half := footprint(kind) * 0.5
		ring.inner_radius = half.length() + 0.15
		ring.outer_radius = half.length() + 0.35
		ring.rings = 24
		ring.ring_segments = 4
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = Color("ff3d5a")
		_oath_ring = MeshInstance3D.new()
		_oath_ring.name = "OathRing"
		_oath_ring.mesh = ring
		_oath_ring.material_override = glow
		_oath_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_oath_ring.position.y = 0.06
		_oath_ring.visible = false
		add_child(_oath_ring)
	_update_collision()

func set_upgrade_stats(damage_multiplier: float, health_multiplier: float) -> void:
	var previous_max := max_health
	max_health = roundi(_base_max_health * health_multiplier)
	shot_damage = roundi(_base_shot_damage * damage_multiplier)
	health = clampi(health + max_health - previous_max, 0, max_health)

func stop_attack() -> void:
	_bolt_active = false
	_cooldown = 0.0

func _update_collision() -> void:
	collision_layer=9 if health>0 and not ghost else 0
	collision_mask=0
	$Collision.disabled=ghost or health<=0
	visible=ghost or health>0

func preview_valid(valid: bool) -> void:
	if _ghost_material:_ghost_material.albedo_color=Color(0.25,1,0.6,0.5) if valid else Color(1,0.22,0.18,0.5)

func receive_damage(amount: int, attacker: Node = null) -> void:
	if ghost or _remote or health<=0:return
	if relic and relic.absorb_defense_hit(self, attacker, amount):return
	if tide_remaining>0:amount=ceili(amount*0.5)
	health=maxi(0,health-maxi(0,amount))
	_flash=0.15
	_update_collision()

func heal(amount: int) -> void:
	if ghost or _remote or health<=0:return
	health=mini(max_health,health+maxi(0,amount))
	_heal_flash=0.25

func simulate(enemies: Dictionary,delta: float) -> void:
	if ghost or health<=0:return
	_remote=false
	_cooldown=maxf(0,_cooldown-delta*(2.0 if tide_remaining>0 else 1.0))
	oath_remaining=maxf(0,oath_remaining-delta)
	tide_remaining=maxf(0,tide_remaining-delta)
	_step_bolt(enemies,delta)
	if kind!="ballista" or _cooldown>0 or _bolt_active:return
	var target:Node3D
	var nearest:=attack_range
	var forward:=Vector3(sin(rotation.y),0,cos(rotation.y))
	for enemy in enemies.values():
		if not enemy.active or enemy.health<=0:continue
		var offset:Vector3=enemy.global_position-global_position
		offset.y=0
		var distance:=offset.length()
		if distance>nearest or distance<0.05 or forward.dot(offset/distance)<cos(deg_to_rad(half_arc_degrees)):continue
		var origin:=global_position+Vector3.UP*1.85
		var query:=PhysicsRayQueryParameters3D.create(origin,enemy.global_position+Vector3.UP*1.6,1,[get_rid()])
		if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():continue
		target=enemy
		nearest=distance
	if not target:return
	var muzzle:=global_position+Vector3.UP*1.85
	var lead:Vector3=target.global_position+Vector3.UP*1.6+target.velocity*(nearest/BOLT_SPEED)
	var direction:Vector3=(lead-muzzle).normalized()
	aim=atan2(direction.x,direction.z)
	_bolt_p=muzzle+direction*0.7
	_bolt_v=direction*BOLT_SPEED
	_bolt_life=attack_range/BOLT_SPEED+0.1
	_bolt_active=true
	shot_serial+=1
	_cooldown=shot_interval

func _step_bolt(enemies: Dictionary,delta: float) -> void:
	if not _bolt_active:return
	var next:=_bolt_p+_bolt_v*delta
	var query:=PhysicsRayQueryParameters3D.create(_bolt_p,next,5,[get_rid()])
	var hit:=get_world_3d().direct_space_state.intersect_ray(query)
	_bolt_life-=delta
	if not hit.is_empty():
		_bolt_p=hit.position
		_bolt_active=false
		if hit.collider in enemies.values() and hit.collider.health>0:
			var multiplier := relic.defense_damage_multiplier(self, hit.collider) if relic else 1.0
			var damage := roundi(shot_damage * multiplier)
			hit.collider.damage(damage, "ballista")
			if relic: relic.on_defense_hit(self, hit.collider)
			struck.emit(hit.collider,damage)
	else:
		_bolt_p=next
		if _bolt_life<=0:_bolt_active=false

func _process(delta: float) -> void:
	if ghost:return
	_flash=maxf(0,_flash-delta)
	_heal_flash=maxf(0,_heal_flash-delta)
	if _remote:
		oath_remaining=maxf(0,oath_remaining-delta)
		tide_remaining=maxf(0,tide_remaining-delta)
	var bound:=oath_remaining>0 and health>0
	var tide:=tide_remaining>0 and health>0
	var glow:=(0.12 if bound else 0.0)+(0.18 if tide else 0.0)+(0.06 if covenant else 0.0)
	_overlay.albedo_color=Color(1,0.3,0.15,minf(0.7,_flash*5)) if _flash>0 else (Color(0.4,1,0.55,minf(0.6,_heal_flash*3)) if _heal_flash>0 else Color(1,0.12,0.25,glow))
	_oath_ring.visible=bound or tide
	if _oath_ring.visible:_oath_ring.rotation.y+=delta*(4.0 if tide else 1.2)
	var lines:=("BARRICADE" if kind=="barricade" else "BALLISTA")+"  %d / %d"%[health,max_health]
	if bound:lines+="\nBLOOD OATH  %ds"%ceili(oath_remaining)
	if tide:lines+="\nBLOOD TIDE  %ds"%ceili(tide_remaining)
	if covenant:lines+="\n◆ COVENANT"
	$Nameplate.text=lines
	$Nameplate.visible = (health < max_health or bound or tide or covenant) and health > 0
	if kind=="ballista":
		$Weapon.rotation.y=lerp_angle($Weapon.rotation.y,wrapf(aim-rotation.y,-PI,PI),1-exp(-14*delta))
	if _remote and _bolt_active:
		var step:=minf(delta,maxf(0,0.1-_since_snapshot))
		_since_snapshot+=delta
		_bolt_p+=_bolt_v*step
	$Bolt.visible=_bolt_active
	if _bolt_active:
		$Bolt.global_position=_bolt_p
		$Bolt.look_at(_bolt_p+_bolt_v,Vector3.UP,true)

func snapshot() -> Dictionary:
	return {"k":kind,"p":position,"y":rotation.y,"hp":health,"mh":max_health,"sd":shot_damage,"blood_bonus":relic_damage_bonus,"oath":oath_remaining,"oath_peer":oath_peer,"tide":tide_remaining,"cov":covenant,"owner":owner_peer,"aim":aim,"shot":shot_serial,"ba":_bolt_active,"bp":_bolt_p if _bolt_active else Vector3.ZERO,"bv":_bolt_v if _bolt_active else Vector3.ZERO}

func apply_snapshot(state: Dictionary) -> void:
	_remote=true
	if int(state.hp)<health:_flash=0.15
	if int(state.hp)>health:_heal_flash=0.25
	health=int(state.hp)
	max_health=int(state.get("mh",max_health))
	shot_damage=int(state.get("sd",shot_damage))
	relic_damage_bonus=float(state.get("blood_bonus",0.0))
	oath_remaining=float(state.get("oath",0.0))
	oath_peer=int(state.get("oath_peer",0))
	tide_remaining=float(state.get("tide",0.0))
	covenant=bool(state.get("cov",false))
	owner_peer=int(state.owner)
	aim=float(state.aim)
	shot_serial=int(state.shot)
	_bolt_active=bool(state.ba)
	_bolt_p=state.bp
	_bolt_v=state.bv
	_since_snapshot=0
	_update_collision()
