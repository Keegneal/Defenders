@tool
extends Path3D
## An authored road or bank. Edit the Curve in Godot; mesh and collision follow it.
@export_range(0.5, 40.0, 0.25) var width := 10.0:
	set(value):
		width = maxf(value, 0.5)
		_request_rebuild()
## Optional width multiplier from start (0) to end (1), for continuous terraces.
@export var width_profile: Curve:
	set(value):
		if width_profile and width_profile.changed.is_connected(_request_rebuild):
			width_profile.changed.disconnect(_request_rebuild)
		width_profile = value
		if width_profile and not width_profile.changed.is_connected(_request_rebuild):
			width_profile.changed.connect(_request_rebuild)
		_request_rebuild()
@export_range(0.0, 12.0, 0.25) var shoulder_width := 0.0:
	set(value):
		shoulder_width = maxf(value, 0.0)
		_request_rebuild()
@export_range(0.0, 12.0, 0.25) var shoulder_drop := 0.0:
	set(value):
		shoulder_drop = maxf(value, 0.0)
		_request_rebuild()
## A positive depth makes a trough; the curve stays at the bank's top height.
@export_range(0.0, 4.0, 0.05) var channel_depth := 0.0:
	set(value):
		channel_depth = maxf(value, 0.0)
		_request_rebuild()
## Flat ground beyond a sloped shoulder, to overlap a tiled shoreline cleanly.
@export_range(0.0, 6.0, 0.25) var edge_extension := 0.0:
	set(value):
		edge_extension = maxf(value, 0.0)
		_request_rebuild()
@export_range(0.05, 6.0, 0.05) var thickness := 0.3:
	set(value):
		thickness = maxf(value, 0.05)
		_request_rebuild()
@export var color := Color("777984"):
	set(value):
		color = value
		_request_rebuild()
@export var collision_enabled := true:
	set(value):
		collision_enabled = value
		_request_rebuild()
## Optional road to grade a broad bank against, avoiding folded ribbons on bends.
@export_node_path("Path3D") var conform_to: NodePath:
	set(value):
		conform_to = value
		_request_rebuild()
@export_range(0.02, 0.5, 0.01) var conform_clearance := 0.08:
	set(value):
		conform_clearance = value
		_request_rebuild()
var _grade_points := PackedVector3Array()
var _queued := false

func _ready() -> void:
	if not curve_changed.is_connected(_request_rebuild): curve_changed.connect(_request_rebuild)
	rebuild()

func _request_rebuild() -> void:
	if not is_inside_tree() or _queued: return
	_queued = true
	call_deferred("rebuild")

func rebuild() -> void:
	_queued = false
	var visual := get_node_or_null("Mesh") as MeshInstance3D
	if not visual:
		visual = MeshInstance3D.new()
		visual.name = "Mesh"
		add_child(visual)
	var body := get_node_or_null("Body") as StaticBody3D
	if not body:
		body = StaticBody3D.new()
		body.name = "Body"
		add_child(body)
	var collision := body.get_node_or_null("Collision") as CollisionShape3D
	if not collision:
		collision = CollisionShape3D.new()
		collision.name = "Collision"
		body.add_child(collision)
	if Engine.is_editor_hint() and is_inside_tree():
		var scene := get_tree().edited_scene_root
		if scene and (scene == self or scene.is_ancestor_of(self)):
			for node in [visual, body, collision]: node.owner = scene
	body.collision_layer = 1 if collision_enabled else 0
	body.collision_mask = 0
	if not curve or curve.point_count < 2:
		visual.mesh = null
		collision.shape = null
		return
	_grade_points.clear()
	var grade := get_node_or_null(conform_to) as Path3D if not conform_to.is_empty() else null
	if grade and grade != self and grade.curve:
		for point in grade.curve.get_baked_points(): _grade_points.append(to_local(grade.to_global(point)))
		if not grade.curve_changed.is_connected(_request_rebuild): grade.curve_changed.connect(_request_rebuild)
	var points := curve.get_baked_points()
	var sections: Array[PackedVector3Array] = []
	var traveled := 0.0
	var length := maxf(curve.get_baked_length(),0.001)
	for i in range(points.size()):
		if i>0: traveled += points[i].distance_to(points[i-1])
		var row_width := width * (maxf(0.05,width_profile.sample_baked(traveled/length)) if width_profile else 1.0)
		var tangent := points[mini(i+1,points.size()-1)] - points[maxi(i-1,0)]
		var side := Vector3(tangent.z,0,-tangent.x).normalized()
		if side.length_squared() < 0.01: side = Vector3.RIGHT
		var row := PackedVector3Array()
		if shoulder_width > 0.01 and edge_extension > 0.01: row.append(points[i] - side*(row_width*0.5+shoulder_width+edge_extension) - Vector3.UP*shoulder_drop)
		if shoulder_width > 0.01: row.append(points[i] - side*(row_width*0.5+shoulder_width) - Vector3.UP*shoulder_drop)
		row.append(points[i] - side*row_width*0.5 - Vector3.UP*channel_depth)
		if not _grade_points.is_empty():
			var divisions := int(ceil(width))
			for column in range(1,divisions):
				row.append(points[i]+side*row_width*(float(column)/divisions-0.5)-Vector3.UP*channel_depth)
		row.append(points[i] + side*row_width*0.5 - Vector3.UP*channel_depth)
		if shoulder_width > 0.01: row.append(points[i] + side*(row_width*0.5+shoulder_width) - Vector3.UP*shoulder_drop)
		if shoulder_width > 0.01 and edge_extension > 0.01: row.append(points[i] + side*(row_width*0.5+shoulder_width+edge_extension) - Vector3.UP*shoulder_drop)
		if not _grade_points.is_empty():
			for column in range(row.size()):
				var drop := points[i].y-row[column].y
				row[column].y = _grade_height(row[column])-conform_clearance-drop
		sections.append(row)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for i in range(sections.size()-1):
		var a := sections[i]
		var b := sections[i+1]
		# Smooth adjoining road faces while keeping the road's side edges sharp.
		surface.set_smooth_group(0 if shoulder_width<=0.01 and channel_depth<=0.01 and _grade_points.is_empty() else -1)
		for k in range(a.size()-1): _quad(surface,a[k],a[k+1],b[k],b[k+1])
		surface.set_smooth_group(-1)
		var al := _bottom(a[0],points[i].y)
		var ar := _bottom(a[-1],points[i].y)
		var bl := _bottom(b[0],points[i+1].y)
		var br := _bottom(b[-1],points[i+1].y)
		_quad(surface,al,a[0],bl,b[0])
		_quad(surface,a[-1],ar,b[-1],br)
		_quad(surface,ar,al,br,bl)
	for index in [0,sections.size()-1]:
		var row := sections[index]
		var low_left := _bottom(row[0],points[index].y)
		var low_right := _bottom(row[-1],points[index].y)
		for k in range(row.size()-1): _triangle(surface,low_left,row[k],row[k+1])
		_triangle(surface,low_left,row[-1],low_right)
	surface.generate_normals()
	var mesh := surface.commit()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0,material)
	visual.mesh = mesh
	if collision_enabled:
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(mesh.get_faces())
		collision.shape = shape
	else:
		collision.shape = null

func _grade_height(point: Vector3) -> float:
	var closest := INF
	var height := point.y
	var query := Vector2(point.x,point.z)
	for i in range(_grade_points.size()-1):
		var a := Vector2(_grade_points[i].x,_grade_points[i].z)
		var b := Vector2(_grade_points[i+1].x,_grade_points[i+1].z)
		var segment := b-a
		var fraction := clampf((query-a).dot(segment)/maxf(segment.length_squared(),0.0001),0.0,1.0)
		var distance := query.distance_squared_to(a+segment*fraction)
		if distance<closest:
			closest = distance
			height = lerpf(_grade_points[i].y,_grade_points[i+1].y,fraction)
	return height

func _bottom(point: Vector3,center_y: float) -> Vector3:
	return Vector3(point.x,center_y-maxf(shoulder_drop,channel_depth)-thickness,point.z)

func _triangle(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3) -> void:
	for vertex in [a,b,c]: surface.add_vertex(vertex)

func _quad(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	_triangle(surface,a,b,c)
	_triangle(surface,b,d,c)
