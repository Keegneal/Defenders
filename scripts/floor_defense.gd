extends "res://scripts/placed_defense.gd"
## Floor defenses share placement, ownership and snapshots with standing defenses.
## Only the reclaim ray sees layer 16. Nothing walks into a solid body here.
var teeth: Node3D
var lamps: StandardMaterial3D
var ripples: Array[MeshInstance3D] = []
var pulse := 0.0
var extent := 0.0

func _ready() -> void:
	extent = footprint(kind).x * 0.5
	_base_max_health = max_health
	_base_shot_damage = shot_damage
	health = max_health
	if ghost:
		_ghost_material = StandardMaterial3D.new()
		_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		preview_valid(true)
	else:
		add_to_group("placed_defenses")
		collision_layer = 16
		var hit := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(extent*2, 0.14 if kind == "spikes" else 0.065, extent*2)
		hit.shape = box
		hit.position.y = box.size.y * 0.5
		add_child(hit)
	if kind == "spikes": _make_spikes()
	else: _make_tar()

func _surface(hex: String, shine := 0.5) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = shine
	return mat

func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = _ghost_material if ghost else mat
	part.position = pos
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part

func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh

func _make_spikes() -> void:
	var iron := _surface("384156")
	var trim := _surface("aa7341")
	var steel := _surface("e1ecf1",0.27)
	lamps = _surface("ff9032")
	lamps.emission_enabled = true
	lamps.emission = Color("ff781e")
	for i in range(4):
		var edge := Node3D.new()
		add_child(edge)
		edge.rotation.y = i * PI * 0.5
		_part(edge,_box(Vector3(2.98,0.13,0.15)),iron,Vector3(0,0.07,1.41))
		_part(edge,_box(Vector3(0.28,0.16,0.28)),trim,Vector3(1.36,0.09,1.36))
		_part(edge,_box(Vector3(0.54,0.025,0.072)),lamps,Vector3(0,0.14,1.41))
	teeth = Node3D.new()
	add_child(teeth)
	teeth.position.y = 0.125
	var spike := CylinderMesh.new()
	spike.radial_segments = 5
	spike.top_radius = 0.0
	spike.bottom_radius = 0.155
	spike.height = 1.15
	var rail := _box(Vector3(2.73,0.11,0.24))
	for z in range(-2,3):
		_part(self,rail,iron,Vector3(0,0.075,z*0.54))
		for x in range(-2,3):
			_part(teeth,spike,steel,Vector3(x*0.54,0.575,z*0.54))
	teeth.scale.y = 0.44 if ghost else 0.12

func _make_tar() -> void:
	var dark := _surface("201627",0.16)
	var edge := _surface("603f74",0.34)
	var sheen := _surface("bc8cde",0.23)
	sheen.emission_enabled = true
	sheen.emission = Color("502464")
	_part(self,_box(Vector3(3.97,0.035,3.97)),edge,Vector3(0,0.013,0))
	_part(self,_box(Vector3(3.84,0.044,3.84)),dark,Vector3(0,0.023,0))
	var ring := TorusMesh.new()
	ring.rings = 16
	ring.ring_segments = 5
	ring.inner_radius = 0.24
	ring.outer_radius = 0.278
	for i in range(8):
		var p := Vector3(cos(i*2.4),0,sin(i*2.4)) * (0.44 + i*0.155)
		p.y = 0.054
		ripples.append(_part(self,ring,sheen,p))
	for i in range(4):
		var rim := Node3D.new()
		add_child(rim)
		rim.rotation.y = PI*0.5*i
		_part(rim,_box(Vector3(1.55,0.033,0.04)),sheen,Vector3(0,0.043,1.93))

func _process(delta: float) -> void:
	if ghost: return
	if kind == "tar":
		var t := Time.get_ticks_msec()*0.001
		for i in range(ripples.size()):
			var f := fmod(t*0.59 + i*0.38,1.0)
			ripples[i].scale = Vector3(0.15+f,0.1+sin(f*PI),0.15+f)
		return
	if _remote: _cooldown = maxf(0,_cooldown-delta)
	pulse = maxf(0,pulse-delta)
	teeth.scale.y = lerpf(0.12,1,clampf(pulse*4,0,1))
	lamps.emission_energy_multiplier = 1.7 if _cooldown <= 0 else 0.0
	lamps.albedo_color = Color("ffb351") if _cooldown <= 0 else Color("513327")

func touches(enemy: Node3D) -> bool:
	if not enemy.active or enemy.health <= 0: return false
	var p := to_local(enemy.global_position)
	return absf(p.x)<=extent and absf(p.z)<=extent and absf(p.y)<=0.65

func simulate(enemies: Dictionary, delta: float) -> void:
	if ghost or _remote or kind!="spikes": return
	_cooldown = maxf(0,_cooldown-delta)
	if _cooldown > 0.00001: return
	for enemy in enemies.values():
		if not touches(enemy): continue
		if _cooldown <= 0.00001:
			_cooldown = shot_interval
			shot_serial += 1
			pulse = 0.52
		var dealt := mini(shot_damage,enemy.health)
		enemy.damage(shot_damage,"trap")
		if enemy.health == 0: kills += 1
		struck.emit(enemy,dealt)

func set_upgrade_stats(_damage: float, _health: float) -> void:
	# Ballista upgrades do not change floor damage.
	pass

func stop_attack() -> void:
	_cooldown = 0.0
	pulse = 0.0

func snapshot() -> Dictionary:
	return {"k":kind,"p":position,"y":rotation.y,"owner":owner_peer,"shot":shot_serial,"cd":_cooldown,"kills":kills}

func apply_snapshot(state: Dictionary) -> void:
	_remote = true
	position = state.p
	rotation.y = state.y
	if state.shot != shot_serial and state.cd > shot_interval-0.52:
		pulse = 0.52-(shot_interval-state.cd)
	shot_serial = state.shot
	_cooldown = state.cd
	kills = state.kills
