@tool
extends "res://scripts/graybox_block.gd"
## Resizable house prefab; new scenes use a floor-level origin for easy placement.
@export var grounded := false:
	set(value):
		grounded = value
		_update_geometry()
@export_range(0.2, 8.0, 0.1) var roof_height := 2.5:
	set(value):
		roof_height = value
		_update_geometry()
@export var roof_color := Color("484650"):
	set(value):
		roof_color = value
		_update_geometry()
@export var show_details := true:
	set(value):
		show_details = value
		_update_geometry()
@export var detail_color := Color("514b50"):
	set(value):
		detail_color = value
		_update_geometry()
@export var window_color := Color("9b7a50"):
	set(value):
		window_color = value
		_update_geometry()

func _update_geometry() -> void:
	super._update_geometry()
	var base_y := 0.0 if grounded else -size.y * 0.5
	for child_name in ["Mesh", "Collision"]:
		var child := get_node_or_null(child_name) as Node3D
		if child: child.position.y = base_y + size.y * 0.5
	var roof := get_node_or_null("Roof") as MeshInstance3D
	if roof:
		var prism := PrismMesh.new()
		prism.size = Vector3(size.x + 0.5, roof_height, size.z + 0.5)
		roof.mesh = prism
		roof.position = Vector3(0, base_y + size.y + roof_height * 0.5, 0)
		var material := StandardMaterial3D.new()
		material.albedo_color = roof_color
		material.roughness = 0.95
		roof.material_override = material
	var details := get_node_or_null("Details") as Node3D
	if details:
		details.visible = show_details
		_set_detail(details,"Door",Vector3(1.2,minf(2.3,size.y*0.8),0.08),Vector3(0,base_y+minf(2.3,size.y*0.8)*0.5,size.z*0.5+0.04),detail_color)
		for side in [-1.0,1.0]:
			_set_detail(details,"WindowLeft" if side<0 else "WindowRight",Vector3(minf(1.2,size.x*0.2),minf(1.2,size.y*0.25),0.08),Vector3(side*size.x*0.28,base_y+size.y*0.62,size.z*0.5+0.04),window_color)
		_set_detail(details,"Chimney",Vector3(0.7,2.0,0.7),Vector3(size.x*0.25,base_y+size.y+roof_height*0.45+1.0,-size.z*0.15),detail_color)

func _set_detail(parent: Node3D, child_name: String, dimensions: Vector3, location: Vector3, tint: Color) -> void:
	var piece := parent.get_node_or_null(child_name) as MeshInstance3D
	if not piece: return
	var box := BoxMesh.new()
	box.size = dimensions
	piece.mesh = box
	piece.position = location
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.95
	piece.material_override = material
