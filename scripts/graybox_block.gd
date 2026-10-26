@tool
extends StaticBody3D
## Editable primitive: changing Size updates both the visible box and its collider.
@export var size := Vector3.ONE:
	set(value):
		size = Vector3(maxf(value.x, 0.01), maxf(value.y, 0.01), maxf(value.z, 0.01))
		_update_geometry()
@export var color := Color("424d5a"):
	set(value):
		color = value
		_update_geometry()
@export var collision_enabled := true:
	set(value):
		collision_enabled = value
		_update_geometry()
@export_range(0.0, 8.0, 0.1) var emission_energy := 0.0:
	set(value):
		emission_energy = value
		_update_geometry()

func _ready() -> void:
	_update_geometry()

func _update_geometry() -> void:
	var mesh := get_node_or_null("Mesh") as MeshInstance3D
	var collider := get_node_or_null("Collision") as CollisionShape3D
	if mesh:
		var box := BoxMesh.new()
		box.size = size
		mesh.mesh = box
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.95
		material.emission_enabled = emission_energy > 0.0
		material.emission = color
		material.emission_energy_multiplier = emission_energy
		mesh.material_override = material
	if collider:
		var shape := BoxShape3D.new()
		shape.size = size
		collider.shape = shape
	collision_layer = 1 if collision_enabled else 0
	collision_mask = 0
