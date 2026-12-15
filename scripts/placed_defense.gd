extends StaticBody3D
## Reusable greybox defense. Simulation/damage run only through the host builder.
signal struck(enemy: Node3D, amount: int)
@export_enum("barricade","ballista","spikes","tar") var kind := "barricade"
@export var max_health := 600
@export var shot_damage := 40
@export var shot_interval := 1.6
@export var attack_range := 18.0
@export var half_arc_degrees := 45.0
const BOLT_SPEED := 32.0
## Kill zone: an enemy stopped at a barricade is pinned, and ballistas hit pinned enemies harder.
const KILL_ZONE_BONUS := 0.5
const KILL_ZONE_PRIORITY := 6.0 # metres: a ballista prefers a pinned target this much farther away
const EMBER := Color("ff7a2a")
const WOOD := Color("c9a463")
var health := 600
var _base_max_health := 600
var _base_shot_damage := 40
var owner_peer := 0
var paid := 0 # host: Blood paid to place this defense, refunded in full if its owner reclaims it
var relic: Relic
var relic_damage_bonus := 0.0
var oath_remaining := 0.0 # Blood Oath: the owning relic decides what a bound defense does.
var oath_peer := 0
var oath_relic: Relic # host: the relic of whoever bound the oath, which may not be the owner's
var tide_remaining := 0.0 # Blood Tide: ballistas reload twice as fast, barricades take half damage.
var haunt_remaining := 0.0 # Death Haunt: enemies dying near this defense rise as Thralls (death_relic.gd).
var haunt_peer := 0
var _haunt_ring: MeshInstance3D
var covenant := false # The owner's upgrades form the Blood Covenant (set by RunProgression).
var _oath_ring: MeshInstance3D
var _heal_flash := 0.0
var ghost := false
var is_shield := false
var _bolt_exclusions: Array[RID] = []
var _pierces_left := 0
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
var kills := 0 # ballista: enemies its bolts finished
var zone_covered := false # barricade: inside a ballista's arc (set by the builder on every peer)
var zone_preview := false # barricade: the ballista being placed would cover it; ghost barricade: this spot is covered
var impact_serial := 0 # ballista: last bolt impact, replicated so every peer shows it
var impact_p := Vector3.ZERO
var impact_zone := false
var _shown_shot := -1
var _shown_impact := -1
var _recoil := 0.0
var _shake := 0.0
var _stage := -1
var _base := {} # visual mesh -> rest transform (barricade damage stages and shake)
var _weapon_rest := Vector3.ZERO
var _zone_plate: MeshInstance3D
var _zone_material: StandardMaterial3D
var _tally: Label3D
static var _chip_mesh: BoxMesh
static var _flash_mesh: SphereMesh

## Enemies stopped at a living barricade: fighting it or queueing behind it.
static func pinned(enemy: Node) -> bool:
	return enemy.has_mark("pinned") or enemy._melee.kind == "defense" and is_instance_valid(enemy._melee.target) and enemy._melee.target.kind == "barricade" and enemy._melee.target.health > 0

## Ballista: would a target at this point be inside the firing arc, in range and in sight?
func covers(point: Vector3) -> bool:
	if kind != "ballista" or (health <= 0 and not ghost): return false
	var offset := point - global_position
	offset.y = 0
	var distance := offset.length()
	if distance > attack_range or distance < 0.05: return false
	var forward := Vector3(sin(global_rotation.y), 0, cos(global_rotation.y))
	if forward.dot(offset / distance) < cos(deg_to_rad(half_arc_degrees)): return false
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.85, point + Vector3.UP * 0.9, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or (hit.collider is Node and hit.collider.is_in_group("placed_defenses"))

static func footprint(defense_kind: String) -> Vector2:
	if defense_kind == "spikes": return Vector2(3,3)
	if defense_kind == "tar": return Vector2(4,4)
	return Vector2(4.2,1.2) if defense_kind=="barricade" else Vector2(2.4,3.2)

static func body_height(defense_kind: String) -> float:
	if defense_kind in ["spikes","tar"]: return 0.36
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
		_add_zone_plate()
	else:
		for mesh in find_children("*","MeshInstance3D",true,false):
			if mesh.name not in ["Bolt","Direction"]: _base[mesh]=mesh.transform
		if has_node("Weapon"): _weapon_rest=$Weapon.position
		_add_zone_plate()
		if kind=="ballista":
			_tally=Label3D.new()
			_tally.name="Tally"
			_tally.billboard=BaseMaterial3D.BILLBOARD_ENABLED
			_tally.font_size=24
			_tally.pixel_size=0.004
			_tally.outline_size=6
			_tally.modulate=Color("eadfc8")
			_tally.position=Vector3(0,2.35,0)
			_tally.visible=false
			add_child(_tally)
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
		var haunt_glow := glow.duplicate() as StandardMaterial3D
		haunt_glow.albedo_color = Color("8fe3b5")
		_haunt_ring = _oath_ring.duplicate() as MeshInstance3D
		_haunt_ring.name = "HauntRing"
		_haunt_ring.material_override = haunt_glow
		_haunt_ring.position.y = 0.1
		_haunt_ring.scale = Vector3.ONE * 1.12
		add_child(_haunt_ring)
	_update_collision()

func make_shield() -> void:
	if is_shield: return
	is_shield = true
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("49adff96")
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var rim := glass.duplicate() as StandardMaterial3D
	rim.albedo_color = Color("b7ebff")
	for mesh in _base:
		mesh.material_override = rim if mesh.name in ["Beam", "UpperBeam"] else glass
	# Join the slats with a translucent face, matching the real collision volume.
	var panel := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(4.16, 1.4, 0.1)
	panel.mesh = box
	panel.position.y = 0.75
	panel.material_override = glass
	add_child(panel)

func _add_zone_plate() -> void:
	# Barricades show an ember strip on the ground while a ballista covers them.
	if kind!="barricade":return
	var plate:=BoxMesh.new()
	var size:=footprint(kind)
	plate.size=Vector3(size.x+0.8,0.02,size.y+2.2)
	_zone_material=StandardMaterial3D.new()
	_zone_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_zone_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	_zone_material.albedo_color=Color(EMBER,0.0)
	_zone_plate=MeshInstance3D.new()
	_zone_plate.name="KillZone"
	_zone_plate.mesh=plate
	_zone_plate.material_override=_zone_material
	_zone_plate.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_zone_plate.position.y=0.05
	_zone_plate.visible=false
	add_child(_zone_plate)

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
	# A bound oath speaks for the binder's relic, so a Blood ally's Oath works on anyone's defense.
	if oath_relic and oath_remaining>0 and oath_relic != relic and oath_relic.absorb_defense_hit(self, attacker, amount):return
	if relic and relic.absorb_defense_hit(self, attacker, amount):return
	if tide_remaining>0:amount=ceili(amount*0.5)
	health=maxi(0,health-maxi(0,amount))
	_flash=0.15
	_on_hit_visual()
	_update_collision()

func heal(amount: int) -> void:
	if ghost or _remote or health<=0:return
	health=mini(max_health,health+maxi(0,amount))
	_heal_flash=0.25

func can_target(enemy: Node3D) -> bool:
	if kind != "ballista" or health <= 0 or not enemy.active or enemy.health <= 0: return false
	var offset := enemy.global_position - global_position
	offset.y = 0
	if offset.length() > attack_range or offset.length() < 0.05: return false
	if global_basis.z.dot(offset.normalized()) < cos(deg_to_rad(half_arc_degrees)): return false
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.85, enemy.global_position + Vector3.UP * 1.6, 1, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func simulate(enemies: Dictionary,delta: float) -> void:
	if ghost or health<=0:return
	_remote=false
	_cooldown=maxf(0,_cooldown-delta*(2.0 if tide_remaining>0 else 1.0))
	oath_remaining=maxf(0,oath_remaining-delta)
	tide_remaining=maxf(0,tide_remaining-delta)
	haunt_remaining=maxf(0,haunt_remaining-delta)
	_step_bolt(enemies,delta)
	if kind!="ballista" or _cooldown>0 or _bolt_active:return
	var target:Node3D
	var nearest:=attack_range
	var best:=INF
	for enemy in enemies.values():
		if not enemy.active or enemy.health <= 0: continue
		var offset: Vector3 = enemy.global_position - global_position
		var distance := Vector2(offset.x, offset.z).length()
		var score := distance - (KILL_ZONE_PRIORITY if pinned(enemy) else 0.0)
		if enemy.has_mark("focus"): score -= attack_range + KILL_ZONE_PRIORITY + 1.0
		if score >= best or not can_target(enemy): continue
		target=enemy
		nearest=distance
		best=score
	if not target:return
	var muzzle:=global_position+Vector3.UP*1.85
	var lead:Vector3=target.global_position+Vector3.UP*1.6+target.velocity*(nearest/BOLT_SPEED)
	var direction:Vector3=(lead-muzzle).normalized()
	aim=atan2(direction.x,direction.z)
	_bolt_p=muzzle+direction*0.7
	_bolt_v=direction*BOLT_SPEED
	_bolt_life=attack_range/BOLT_SPEED+0.1
	_bolt_exclusions = [get_rid()]
	_pierces_left = 2 if relic and relic.id() == "warlord" else 0
	_bolt_active=true
	shot_serial+=1
	_cooldown=shot_interval

func _step_bolt(enemies: Dictionary, delta: float) -> void:
	if not _bolt_active: return
	var next := _bolt_p + _bolt_v * delta
	_bolt_life -= delta
	# Complete the remaining segment after a pierce, even for overlapping bodies.
	# Ignore each hit collider for the rest of this flight. Terrain always stops it.
	while _bolt_active:
		var query := PhysicsRayQueryParameters3D.create(_bolt_p, next, 5, _bolt_exclusions)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			_bolt_p = next
			if _bolt_life <= 0: _bolt_active = false
			return
		_bolt_p = hit.position
		impact_serial += 1
		impact_p = hit.position
		impact_zone = false
		_bolt_active = false
		var enemy = hit.collider
		if enemy not in enemies.values() or enemy.health <= 0: return
		impact_zone = pinned(enemy)
		var multiplier := relic.defense_damage_multiplier(self, enemy) if relic else 1.0
		if impact_zone: multiplier *= 1.0 + KILL_ZONE_BONUS
		var damage := roundi(shot_damage * multiplier)
		enemy.damage(damage, "ballista")
		if enemy.health <= 0: kills += 1
		if relic: relic.on_defense_hit(self, enemy)
		if oath_relic and oath_remaining > 0 and oath_relic != relic: oath_relic.on_defense_hit(self, enemy)
		struck.emit(enemy, damage)
		if _pierces_left <= 0 or _bolt_life <= 0: return
		_pierces_left -= 1
		_bolt_exclusions.append(hit.rid)
		_bolt_active = true
		if _bolt_p.is_equal_approx(next): return

func _process(delta: float) -> void:
	if ghost:return
	_flash=maxf(0,_flash-delta)
	_heal_flash=maxf(0,_heal_flash-delta)
	if _remote:
		oath_remaining=maxf(0,oath_remaining-delta)
		tide_remaining=maxf(0,tide_remaining-delta)
		haunt_remaining=maxf(0,haunt_remaining-delta)
	var haunted:=haunt_remaining>0 and health>0
	_haunt_ring.visible=haunted
	if haunted:_haunt_ring.rotation.y-=delta*1.5
	var bound:=oath_remaining>0 and health>0
	var tide:=tide_remaining>0 and health>0
	var glow:=(0.12 if bound else 0.0)+(0.18 if tide else 0.0)+(0.06 if covenant else 0.0)
	_overlay.albedo_color=Color(1,0.3,0.15,minf(0.7,_flash*5)) if _flash>0 else (Color(0.4,1,0.55,minf(0.6,_heal_flash*3)) if _heal_flash>0 else Color(1,0.12,0.25,glow))
	_oath_ring.visible=bound or tide
	if _oath_ring.visible:_oath_ring.rotation.y+=delta*(4.0 if tide else 1.2)
	var lines:=("BARRICADE" if kind=="barricade" else "BALLISTA")+"  %d / %d"%[health,max_health]
	if is_shield: lines = "SHIELD WALL  %d / %d" % [health, max_health]
	if bound:lines+="\nBLOOD OATH  %ds"%ceili(oath_remaining)
	if tide:lines+="\nBLOOD TIDE  %ds"%ceili(tide_remaining)
	if haunted:lines+="\nHAUNTED  %ds"%ceili(haunt_remaining)
	if covenant:lines+="\n◆ COVENANT"
	if zone_covered:lines+="\nKILL ZONE"
	$Nameplate.text=lines
	$Nameplate.visible = (is_shield or health < max_health or bound or tide or haunted or covenant) and health > 0
	_update_feel(delta)
	if kind=="ballista":
		$Weapon.rotation.y=lerp_angle($Weapon.rotation.y,wrapf(aim-rotation.y,-PI,PI),1-exp(-14*delta))
		# Recoil: the weapon kicks back along its aim and tips up, then settles.
		var back:=Vector3(sin($Weapon.rotation.y),0,cos($Weapon.rotation.y))
		$Weapon.position=_weapon_rest-back*0.38*_recoil+Vector3.UP*0.05*_recoil
		$Weapon.rotation.x=-0.16*_recoil
	if _remote and _bolt_active:
		var step:=minf(delta,maxf(0,0.1-_since_snapshot))
		_since_snapshot+=delta
		_bolt_p+=_bolt_v*step
	$Bolt.visible=_bolt_active
	if _bolt_active:
		$Bolt.global_position=_bolt_p
		$Bolt.look_at(_bolt_p+_bolt_v,Vector3.UP,true)

# --- Feel -----------------------------------------------------------------

func _update_feel(delta: float) -> void:
	_recoil=maxf(0.0,_recoil-delta*4.5)
	_shake=maxf(0.0,_shake-delta)
	if _shown_shot<0:_shown_shot=shot_serial
	if _shown_impact<0:_shown_impact=impact_serial
	if shot_serial!=_shown_shot:
		_shown_shot=shot_serial
		_recoil=1.0
		_burst(global_position+Vector3.UP*1.9+Vector3(sin(aim),0,cos(aim))*1.2,Color(1,0.9,0.7),4,2.5,0.06)
	if impact_serial!=_shown_impact:
		_shown_impact=impact_serial
		if impact_zone:
			_burst(impact_p,EMBER,12,6.0,0.11)
			_flash_at(impact_p,EMBER,0.9)
		else:
			_burst(impact_p,WOOD,6,4.0,0.08)
	if _tally:
		_tally.visible=kills>0 and health>0
		_tally.text="✕ %d"%kills
	if _zone_plate:
		var show:=(zone_covered or zone_preview) and (health>0 or ghost)
		_zone_plate.visible=show
		var pulse:=0.5+0.5*sin(Time.get_ticks_msec()*0.006)
		_zone_material.albedo_color=Color(EMBER,(0.32+0.25*pulse) if zone_preview else 0.2)
	if kind=="barricade" and not ghost:_pose()

## Barricade: palings lean and break as it loses health, and it shudders when struck.
func _pose() -> void:
	var fraction:=float(health)/maxf(1.0,max_health)
	var stage:=0 if fraction>0.66 else (1 if fraction>0.33 else 2)
	if stage==_stage and _shake<=0.0:return
	_stage=stage
	var i:=0
	for mesh in _base:
		var rest:Transform3D=_base[mesh]
		var pose:=rest
		var side:=1.0 if hash(str(name)+str(i))%2==0 else -1.0
		if stage>=1 and str(mesh.name).begins_with("Paling"):
			pose=pose.rotated_local(Vector3.FORWARD,0.09*side)
		if stage>=2:
			if mesh.name in ["Paling1","Paling3"]:
				pose=Transform3D(pose.basis.scaled_local(Vector3(1,0.55,1)),pose.origin-Vector3(0,0.3,0)).rotated_local(Vector3.RIGHT,0.3*side)
			elif mesh.name=="UpperBeam":
				pose=pose.rotated_local(Vector3.FORWARD,0.1)
		if _shake>0.0:
			var s:=_shake*0.25
			pose.origin+=Vector3(sin(Time.get_ticks_msec()*0.09+i)*s,0,cos(Time.get_ticks_msec()*0.07+i)*s)
		mesh.transform=pose
		i+=1

func _on_hit_visual() -> void:
	if kind!="barricade":return
	_shake=0.22
	var along:=global_basis.x*randf_range(-1.6,1.6)
	_burst(global_position+along+Vector3.UP*randf_range(0.6,1.2),WOOD,5,3.0,0.09)

func _effect_parent() -> Node:
	return get_parent() if get_parent() else self

## A short spray of chips: wood splinters, sparks or embers.
func _burst(at: Vector3, color: Color, count: int, speed: float, size: float) -> void:
	if not is_inside_tree():return
	if _chip_mesh==null:
		_chip_mesh=BoxMesh.new()
		_chip_mesh.size=Vector3.ONE
	var material:=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color=color
	for i in range(count):
		var chip:=MeshInstance3D.new()
		chip.mesh=_chip_mesh
		chip.material_override=material
		chip.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chip.top_level=true
		_effect_parent().add_child(chip)
		chip.global_position=at
		chip.scale=Vector3.ONE*size*randf_range(0.6,1.3)
		var velocity:=Vector3(randf_range(-1,1),randf_range(0.4,1.4),randf_range(-1,1)).normalized()*speed*randf_range(0.5,1.0)
		var life:=randf_range(0.35,0.6)
		var tween:=chip.create_tween()
		tween.tween_method(func(t: float) -> void: _fly(chip, at, velocity, t), 0.0, life, life)
		tween.parallel().tween_property(material,"albedo_color:a",0.0,life)
		tween.tween_callback(chip.queue_free)

static func _fly(chip: Node3D, from: Vector3, velocity: Vector3, t: float) -> void:
	if is_instance_valid(chip):chip.global_position=from+velocity*t+Vector3.DOWN*4.5*t*t

func _flash_at(at: Vector3, color: Color, radius: float) -> void:
	if not is_inside_tree():return
	if _flash_mesh==null:
		_flash_mesh=SphereMesh.new()
		_flash_mesh.radius=0.5
		_flash_mesh.height=1.0
		_flash_mesh.radial_segments=12
		_flash_mesh.rings=6
	var material:=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color=Color(color,0.7)
	var flash:=MeshInstance3D.new()
	flash.mesh=_flash_mesh
	flash.material_override=material
	flash.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.top_level=true
	_effect_parent().add_child(flash)
	flash.global_position=at
	flash.scale=Vector3.ONE*radius*0.5
	var tween:=flash.create_tween().set_parallel()
	tween.tween_property(flash,"scale",Vector3.ONE*radius*2.0,0.18).set_ease(Tween.EASE_OUT)
	tween.tween_property(material,"albedo_color:a",0.0,0.22)
	tween.chain().tween_callback(flash.queue_free)

func snapshot() -> Dictionary:
	return {"shield":is_shield,"kills":kills,"imp":impact_serial,"ip":impact_p,"iz":impact_zone,"k":kind,"p":position,"y":rotation.y,"hp":health,"mh":max_health,"sd":shot_damage,"blood_bonus":relic_damage_bonus,"oath":oath_remaining,"oath_peer":oath_peer,"tide":tide_remaining,"haunt":haunt_remaining,"haunt_peer":haunt_peer,"cov":covenant,"owner":owner_peer,"aim":aim,"shot":shot_serial,"ba":_bolt_active,"bp":_bolt_p if _bolt_active else Vector3.ZERO,"bv":_bolt_v if _bolt_active else Vector3.ZERO}

func apply_snapshot(state: Dictionary) -> void:
	if state.get("shield", false): make_shield()
	_remote=true
	if int(state.hp)<health:
		_flash=0.15
		_on_hit_visual()
	if int(state.hp)>health:_heal_flash=0.25
	health=int(state.hp)
	max_health=int(state.get("mh",max_health))
	shot_damage=int(state.get("sd",shot_damage))
	relic_damage_bonus=float(state.get("blood_bonus",0.0))
	oath_remaining=float(state.get("oath",0.0))
	oath_peer=int(state.get("oath_peer",0))
	tide_remaining=float(state.get("tide",0.0))
	haunt_remaining=float(state.get("haunt",0.0))
	haunt_peer=int(state.get("haunt_peer",0))
	covenant=bool(state.get("cov",false))
	owner_peer=int(state.owner)
	aim=float(state.aim)
	shot_serial=int(state.shot)
	kills=int(state.get("kills",0))
	impact_serial=int(state.get("imp",impact_serial))
	impact_p=state.get("ip",impact_p)
	impact_zone=bool(state.get("iz",false))
	_bolt_active=bool(state.ba)
	_bolt_p=state.bp
	_bolt_v=state.bv
	_since_snapshot=0
	_update_collision()
