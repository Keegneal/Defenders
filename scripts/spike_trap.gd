@tool
extends Node3D
## Fixed-position prototype defense. Only the host evaluates overlaps and damage.
signal struck(enemy: Node3D, amount: int)
enum Phase { READY, WINDUP, COOLDOWN }
@export var footprint := Vector2(6,4):
	set(value):
		footprint = Vector2(clampf(value.x,0.5,20),clampf(value.y,0.5,20))
		_rebuild()
@export_range(1,500,1) var damage := 45
@export_range(0.05,2.0,0.05) var warning_time := 0.2
@export_range(0.2,20.0,0.1) var recharge_time := 2.5
@export var enabled := true:
	set(value):
		enabled = value
		_update_display(0)
@export var show_status := true:
	set(value):
		show_status = value
		_update_display(0)

var phase: int = Phase.READY
var time_left := 0.0
var trigger_serial := 0
var hit_count := 0
var _visual_flash := 0.0
var _lift := 0.0
var _initialized_snapshot := false
var _plate_material: StandardMaterial3D

func _ready() -> void:
	_rebuild()
	if not Engine.is_editor_hint(): reset_for_round()

func _rebuild() -> void:
	var plate := get_node_or_null("Plate") as MeshInstance3D
	var spikes := get_node_or_null("Spikes") as MultiMeshInstance3D
	if not plate or not spikes: return
	var box := BoxMesh.new()
	box.size = Vector3(footprint.x,0.08,footprint.y)
	plate.mesh = box
	plate.position.y = 0.04
	_plate_material = StandardMaterial3D.new()
	_plate_material.roughness = 0.85
	plate.material_override = _plate_material
	var cone := CylinderMesh.new()
	cone.top_radius = 0
	cone.bottom_radius = 0.18
	cone.height = 0.8
	cone.radial_segments = 4
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("b2b6c3")
	metal.metallic = 0.6
	metal.roughness = 0.4
	cone.material = metal
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = cone
	var columns := maxi(1,int(floor(footprint.x/0.8)))
	var rows := maxi(1,int(floor(footprint.y/0.8)))
	instances.instance_count = columns*rows
	for column in range(columns):
		for row in range(rows):
			var point := Vector3((column+0.5)*footprint.x/columns-footprint.x*0.5,0,(row+0.5)*footprint.y/rows-footprint.y*0.5)
			instances.set_instance_transform(column*rows+row,Transform3D(Basis.IDENTITY,point))
	spikes.multimesh = instances
	_update_display(0)

func reset_for_round() -> void:
	phase = Phase.READY
	time_left = 0
	trigger_serial = 0
	hit_count = 0
	_visual_flash = 0
	_lift = 0
	_initialized_snapshot = false
	_update_display(0)

func stop() -> void:
	phase = Phase.READY
	time_left = 0
	# Let the final burst retract; retain serial/hits for the final shared snapshot.

func _targets(enemies: Dictionary) -> Array:
	var result: Array = []
	for enemy in enemies.values():
		if not enemy.active or enemy.health<=0: continue
		var point := to_local(enemy.global_position)
		if absf(point.x)<=footprint.x*0.5 and absf(point.z)<=footprint.y*0.5 and point.y>=-0.25 and point.y<=1.8:
			result.append(enemy)
	return result

func simulate(enemies: Dictionary, delta: float) -> void:
	if Engine.is_editor_hint() or not Session.active or not Session.started or not Session.is_host() or not enabled: return
	time_left = maxf(0,time_left-delta)
	match phase:
		Phase.READY:
			if not _targets(enemies).is_empty():
				phase = Phase.WINDUP
				time_left = warning_time
		Phase.WINDUP:
			if time_left<=0:
				trigger_serial += 1
				_visual_flash = 0.4
				for enemy in _targets(enemies):
					var previous: int = enemy.health
					enemy.damage(damage, "trap")
					var dealt: int = previous-enemy.health
					if dealt>0:
						hit_count += 1
						struck.emit(enemy,dealt)
				phase = Phase.COOLDOWN
				time_left = recharge_time
		Phase.COOLDOWN:
			if time_left<=0: phase = Phase.READY

func snapshot() -> Dictionary:
	return {"phase":phase,"left":time_left,"serial":trigger_serial,"hits":hit_count,"flash":_visual_flash}

func apply_snapshot(state: Dictionary) -> void:
	var incoming := int(state.serial)
	if not _initialized_snapshot:
		_visual_flash = float(state.get("flash",0.0))
	elif incoming>trigger_serial:
		_visual_flash = maxf(_visual_flash,0.4)
	phase = clampi(int(state.phase),Phase.READY,Phase.COOLDOWN)
	time_left = float(state.left)
	trigger_serial = incoming
	hit_count = int(state.hits)
	_initialized_snapshot = true

func _process(delta: float) -> void:
	if Engine.is_editor_hint(): return
	_visual_flash = maxf(0,_visual_flash-delta)
	_update_display(delta)

func _update_display(delta: float) -> void:
	var spikes := get_node_or_null("Spikes") as MultiMeshInstance3D
	if spikes:
		var target := 0.7 if Engine.is_editor_hint() else 1.0 if _visual_flash>0.12 else 0.0
		_lift = target if delta==0 else move_toward(_lift,target,delta*14.0)
		spikes.position.y = lerpf(-0.45,0.5,_lift)
	if _plate_material:
		_plate_material.albedo_color = Color("8c6539") if phase==Phase.READY and enabled else Color("d36a29") if phase==Phase.WINDUP else Color("494c59")
		_plate_material.emission_enabled = enabled and (phase==Phase.WINDUP or _visual_flash>0)
		_plate_material.emission = Color("ed8139")
		_plate_material.emission_energy_multiplier = 0.65
	var status := get_node_or_null("Status") as Label3D
	if status:
		status.visible = show_status
		status.text = "SPIKES / "+("DISABLED" if not enabled else "READY" if phase==Phase.READY else "ARMING" if phase==Phase.WINDUP else "RECHARGING")
