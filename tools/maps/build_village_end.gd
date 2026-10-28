extends "res://tools/maps/build_relic_hollow.gd"
## One-shot authoring helper; saves editable Terrain3D data and ordinary scene nodes.
const DEST := "res://terrain/village_end/data"
var terrain_node: Terrain3D
var lane_curves: Array[Curve3D] = []
var samples: Array[PackedVector3Array] = []
var shortcut_samples: Array[PackedVector3Array] = []
const WEST := [Vector3(-30,0,55),Vector3(-26,0,34),Vector3(-31,0,17),Vector3(-35,0,0),Vector3(-32,0,-17),Vector3(-24,0,-32),Vector3(-12,0,-43),Vector3(-3,0,-49)]
const CENTER := [Vector3(0,0,55),Vector3(0,0,35),Vector3(-6,0,22),Vector3(-3,0,10),Vector3(4,0,-3),Vector3(4,0,-19),Vector3(0,0,-34),Vector3(0,0,-47)]
const EAST := [Vector3(33,0,55),Vector3(32,0,34),Vector3(34,0,17),Vector3(30,0,-1),Vector3(23,0,-18),Vector3(12,0,-27),Vector3(0,0,-34),Vector3(0,0,-47)]
const SHORTCUTS := [[Vector3(-27,0,31),Vector3(-16,0,31),Vector3(-1,0,31)],[Vector3(0,0,34),Vector3(15,0,34),Vector3(32,0,34)]]

func grade(z: float) -> float:
	return 3.0*(1.0-smoothstep(-42,15,z))
func nearest_distance(p: Vector2, points: PackedVector3Array) -> float:
	var result := 10000.0
	for i in range(points.size()-1):
		var a := Vector2(points[i].x,points[i].z)
		var b := Vector2(points[i+1].x,points[i+1].z)
		result = minf(result,p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b)))
	return result
func road_distance(p: Vector2) -> float:
	var result := 10000.0
	for points in samples: result = minf(result,nearest_distance(p,points))
	return result
func surface(x: float,z: float) -> float:
	var d := road_distance(Vector2(x,z))
	var hills := 2.8*exp(-Vector2((x+18)/10,(z+9)/22).length_squared()) + 3.3*exp(-Vector2((x-18)/9,(z-0)/17).length_squared())
	var boundary := 7.0*smoothstep(44,62,absf(x)) + 7.0*smoothstep(59,77,-z) + 5.0*smoothstep(65,81,z)
	var h := grade(z)+(hills+boundary)*smoothstep(5.5,13,d)
	if absf(x)<19 and z < -40 and z > -59: h = 3.0
	# Shallow stream remains entirely west of the playable roads; no crossing.
	var channel := absf(x-(-47+2*sin(z*0.065)))
	if channel<4.5 and z>-48 and z<61: h -= 1.2*(1-smoothstep(1.8,4.5,channel))
	return h
func grounded(p: Vector3) -> Vector3:
	return Vector3(p.x,surface(p.x,p.z),p.z)
func _run() -> void:
	level = Node3D.new()
	level.name = "VillageEnd"
	level.set_meta("active_approaches",3)
	level.set_meta("display_name","Village / Chapel's End")
	level.set_meta("greybox_pass","Terrain-painted lanes; free path defense space; no bridge or fixed defense pads.")
	for points in [WEST,CENTER,EAST]:
		var c := curve_for(points)
		c.bake_interval = 2.0
		lane_curves.append(c)
		samples.append(c.get_baked_points())
	for points in SHORTCUTS: shortcut_samples.append(curve_for(points).get_baked_points())
	terrain_node = Terrain3D.new()
	terrain_node.name = "Terrain"
	terrain_node.region_size = 128
	terrain_node.data_directory = DEST
	terrain_node.material = load("res://terrain/blank/terrain_material.tres").duplicate(true)
	terrain_node.assets = load("res://terrain/blank/terrain_assets.tres").duplicate(true)
	terrain_node.collision_mode = 4
	terrain_node.collision_mask = 0
	terrain_node.free_editor_textures = false
	level.add_child(terrain_node)
	root.add_child(level)
	for z in range(-128,128):
		for x in range(-128,128): terrain_node.data.set_height(Vector3(x,0,z),surface(x,z))
	# Paint the actual terrain control map, rather than laying mesh roads over it.
	for z in range(-128,128):
		for x in range(-128,128):
			var d := road_distance(Vector2(x,z))
			var shortcut := false
			for points in shortcut_samples: shortcut = shortcut or nearest_distance(Vector2(x,z),points)<1.7
			var plaza := absf(x)<17 and z>-58 and z< -41
			if d<4.7 or plaza or shortcut:
				terrain_node.data.set_control(Vector3(x,0,z),Terrain3DUtil.enc_base(1))
			else:
				terrain_node.data.set_control(Vector3(x,0,z),0)
	for region in terrain_node.data.get_regions_active(): region.set_modified(true)
	terrain_node.data.update_maps()
	DirAccess.make_dir_recursive_absolute(DEST)
	terrain_node.data.save_directory(DEST)
	terrain_node.data_directory = DEST
	ResourceSaver.save(terrain_node.material,"res://terrain/village_end/terrain_material.tres")
	ResourceSaver.save(terrain_node.assets,"res://terrain/village_end/terrain_assets.tres")
	var routes := group("Routes",level)
	for i in range(3):
		var path := Path3D.new()
		path.name = ["VillageRoad","MillRoad","CemeteryRoad"][i]
		var c := Curve3D.new()
		c.bake_interval = 0.5
		var baked := lane_curves[i].get_baked_points()
		for p in baked:
			p = grounded(p)
			p.y = terrain_node.data.get_height(p)+0.08
			c.add_point(p)
		path.curve = c
		routes.add_child(path)
	var buildings := group("Buildings",level)
	for data in [["Mill",Vector3(-40,0,16),Vector3(8,6,11)],["CottageWest",Vector3(-16,0,15),Vector3(9,5,8)],["CottageEast",Vector3(14,0,11),Vector3(9,6,9)],["Chapel",Vector3(0,0,-62),Vector3(12,9,9)]]:
		house(data[0],grounded(data[1]),data[2],0,buildings)
	var wheel := MeshInstance3D.new()
	wheel.name = "MillWheel"
	wheel.position = grounded(Vector3(-44.2,0,16))+Vector3.UP*2.4
	wheel.rotation.z = PI*0.5
	var ring := TorusMesh.new()
	ring.inner_radius = 1.6
	ring.outer_radius = 2.2
	wheel.mesh = ring
	buildings.add_child(wheel)
	var fences := group("VillageWalls",level)
	for data in [[Vector3(-22,0,6),Vector3(-22,0,23)],[Vector3(8,0,18),Vector3(20,0,18)],[Vector3(27,0,-7),Vector3(27,0,10)],[Vector3(-21,0,-18),Vector3(-16,0,-26)]]:
		segment("Wall%d"%fences.get_child_count(),grounded(data[0]),grounded(data[1]),0.5,0.8,Color("85838a"),fences)
	var landmarks := group("Landmarks",level)
	block("Well",Vector3(2.5,1,2.5),grounded(Vector3(12,0,23))+Vector3.UP*0.5,Color("80828a"),landmarks)
	# Primitive orchard trunks and crowns provide scale without detailed art.
	for z in [-5,3,11]:
		for x in [18,24]:
			var p := grounded(Vector3(x,0,z))
			block("OrchardTrunk_%d_%d"%[x,z],Vector3(0.5,2.7,0.5),p+Vector3.UP*1.35,Color("66616b"),landmarks)
			var crown = block("OrchardCrown_%d_%d"%[x,z],Vector3(3,2,3),p+Vector3.UP*3,Color("727d73"),landmarks)
			crown.collision_enabled = false
	var water := group("Stream",level)
	ribbon("Water",[Vector3(-46,-0.6,60),Vector3(-45,-0.6,35),Vector3(-47,-0.2,10),Vector3(-49,1,-18),Vector3(-47,1.6,-45)],3.2,Color("536b7a"),water,0,0,0,false)
	var walls := group("CourtyardWalls",level)
	for side in [-1,1]:
		segment("Side%d"%side,Vector3(side*18,3,-58),Vector3(side*18,3,-44),0.8,1.2,Color("85838a"),walls)
	segment("Rear",Vector3(-18,3,-68),Vector3(18,3,-68),0.8,1.2,Color("85838a"),walls)
	var core = Core.new()
	core.name = "DefenseCore"
	core.position = Vector3(0,4.25,-50)
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	core.add_child(mesh)
	var collider := CollisionShape3D.new()
	collider.name = "Collision"
	core.add_child(collider)
	core.size = Vector3(2.4,2.4,2.4)
	core.color = Color("8664d9")
	level.add_child(core)
	label("Nameplate","RELIC",Vector3(0,2,0),core,32)
	core.get_node("Nameplate").pixel_size = 0.005
	var preview_spawn := Marker3D.new()
	preview_spawn.name = "Spawn"
	preview_spawn.position = Vector3(0,0.15,49)
	level.add_child(preview_spawn)
	var spawns := group("Spawns",level)
	for i in range(4):
		var marker := Marker3D.new()
		marker.name = "Player%d"%[i+1]
		marker.position = Vector3(-6+i*4,3.15,-39)
		spawns.add_child(marker)
	var signs := group("Labels",level)
	for i in range(3): label("Entrance%d"%i,["A / MILL LANE","B / VILLAGE LANE","C / ORCHARD LANE"][i],grounded([WEST[0],CENTER[0],EAST[0]][i])+Vector3.UP*4,signs,28)
	var lighting := group("Lighting",level)
	var environment := WorldEnvironment.new()
	environment.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("777e91")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c5cadb")
	env.ambient_light_energy = 0.45
	environment.environment = env
	lighting.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-55,-25,0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	lighting.add_child(sun)
	var overview := Camera3D.new()
	overview.name = "Overview"
	overview.position = Vector3(0,99,79)
	level.add_child(overview)
	overview.look_at(Vector3(0,0,-6))
	overview.far = 500
	overview.fov = 58
	overview.current = true
	level.set_script(load("res://scripts/village_end.gd"))
	own(level)
	var packed := PackedScene.new()
	assert(packed.pack(level)==OK)
	assert(ResourceSaver.save(packed,"res://scenes/maps/village_end.tscn")==OK)
	print("VILLAGE_END_SAVED")
	quit()

func own(node: Node) -> void:
	# Terrain3D creates and owns its rendering/editor/collision children itself.
	# Serializing these produces duplicate Labels/MMI nodes when the scene loads.
	if node is Terrain3D: return
	for child in node.get_children():
		child.owner = level
		if child.scene_file_path.is_empty(): own(child)
