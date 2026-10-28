extends "res://tools/maps/build_relic_hollow.gd"
## OFFLINE authoring only. The game loads the saved, editable scene and terrain.
## Refuses to overwrite an authored map. Build in a staging copy of the project.
const DEST := "res://terrain/chapel_defense/data"
const SCENE := "res://scenes/maps/chapel_defense.tscn"
const WEST := [Vector3(-34,0,37),Vector3(-32,0,24),Vector3(-35,0,10),Vector3(-32,0,-3),Vector3(-25,0,-12),Vector3(-16,0,-20),Vector3(-14,0,-26),Vector3(-6,0,-31),Vector3(-3.6,0,-32)]
const CENTER := [Vector3(0,0,38),Vector3(1,0,26),Vector3(-5,0,14),Vector3(-3,0,5),Vector3(4,0,-4),Vector3(3,0,-14),Vector3(0,0,-23),Vector3(0,0,-28)]
const EAST := [Vector3(34,0,37),Vector3(34,0,25),Vector3(29,0,13),Vector3(34,0,1),Vector3(30,0,-10),Vector3(16,0,-18),Vector3(16,0,-26),Vector3(7,0,-31),Vector3(3.6,0,-32)]
const CONNECTIONS := [[Vector3(-30,0,-6),Vector3(-20,0,-7),Vector3(-10,0,-8),Vector3(4,0,-8)],[Vector3(4,0,-8),Vector3(17,0,-7),Vector3(31,0,-5)]]
const HOUSES := [
	["MillHouse",Vector3(-41.5,0,24),Vector3(5.5,6,9),90.0,"house_long"],
	["BakersCottage",Vector3(-17,0,19),Vector3(8,5,8),18.0,"house_small"],
	["Tavern",Vector3(-16,0,2),Vector3(9,6.5,8),-8.0,"house_long"],
	["WardCottage",Vector3(-10,0,-16),Vector3(8,5,7),0.0,"house_small"],
	["MarketHouse",Vector3(17,0,18),Vector3(8,7,8),-15.0,"house_tall"],
	["OrchardCottage",Vector3(17,0,1),Vector3(7,5,8),10.0,"house_small"],
	["GatekeepersHouse",Vector3(-34,0,-23),Vector3(7,5.5,7),25.0,"house_small"],
	["GravediggersHouse",Vector3(40,0,-24),Vector3(7,5,7),-20.0,"house_small"],
	["Chapel",Vector3(1,0,-43),Vector3(12,9,10),0.0,"house_long"],
	["BellTower",Vector3(-8,0,-44),Vector3(4.5,12,5),0.0,"house_tall"]
]
var terrain_node: Terrain3D
var lane_samples: Array[PackedVector3Array] = []
var connection_samples: Array[PackedVector3Array] = []
var heights := PackedFloat32Array()
var controls := PackedByteArray()
const STONE := Color("777682")
const LOW_WALL := Color("85828c")

func grade(z: float) -> float:
	return 2.0 * (1.0 - smoothstep(-22.0,10.0,z))

func nearest(p: Vector2, points: PackedVector3Array) -> float:
	var result := 10000.0
	for i in range(points.size()-1):
		var a := Vector2(points[i].x,points[i].z)
		var b := Vector2(points[i+1].x,points[i+1].z)
		result = minf(result,p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b)))
	return result

func distance_to_paths(p: Vector2, paths: Array[PackedVector3Array]) -> float:
	var result := 10000.0
	for points in paths: result = minf(result,nearest(p,points))
	return result

func compute_surface(x: float,z: float,walk_distance: float) -> float:
	var hills := 2.4 * exp(-Vector2((x+18)/9.0,(z-6)/20.0).length_squared())
	hills += 2.0 * exp(-Vector2((x-18)/8.0,(z-4)/17.0).length_squared())
	var h := grade(z) + hills*smoothstep(5.4,12.0,walk_distance)
	h += 6.0*smoothstep(45.0,60.0,absf(x)) + 6.0*smoothstep(46.0,61.0,absf(z))
	# Level pads under ordinary editable building instances.
	for data in HOUSES:
		var center: Vector3 = data[1]
		var size: Vector3 = data[2]
		var radius := maxf(size.x,size.z)*0.6
		var delta := Vector2(maxf(absf(x-center.x)-radius,0.0),maxf(absf(z-center.z)-radius,0.0)).length()
		h = lerpf(h,grade(center.z),1.0-smoothstep(0.0,2.0,delta))
	if absf(x)<26 and z < -22 and z > -50: h = 2.0
	# Shallow, gently banked channel: a player can walk out without jumping.
	if z>7 and z<41:
		var river := (1.0-smoothstep(1.3,4.3,absf(x+45.0))) * smoothstep(7.0,10.0,z) * (1.0-smoothstep(38.0,41.0,z))
		h -= 1.2*river
	return h

func ground(p: Vector3) -> Vector3:
	var height := terrain_node.data.get_height(p)
	assert(is_finite(height),"Missing terrain height at %s"%p)
	return Vector3(p.x,height,p.z)

func curve_on_ground(points: PackedVector3Array) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 0.5
	for p in points: curve.add_point(ground(p)+Vector3.UP*0.08)
	return curve

func gate(title: String,center: Vector3,parent: Node,tint: Color) -> void:
	var node := group(title,parent)
	node.position = ground(center)
	for side in [-1,1]:
		block("PierWest" if side<0 else "PierEast",Vector3(1.1,4.2,1.4),Vector3(side*5.6,2.1,0),STONE,node)
		var cap := block("CapWest" if side<0 else "CapEast",Vector3(1.5,0.3,1.8),Vector3(side*5.6,4.25,0),tint,node)
		cap.collision_enabled = false
	block("Lintel",Vector3(12.3,0.6,1.4),Vector3(0,4.8,0),STONE,node)

func fence(title: String,a: Vector3,b: Vector3,parent: Node) -> void:
	var node := group(title,parent)
	var count := maxi(1,ceili(a.distance_to(b)/3.0))
	for i in range(count+1):
		var p := ground(a.lerp(b,float(i)/count))
		block("Post%d"%i,Vector3(0.24,1.1,0.24),p+Vector3.UP*0.55,Color("666473"),node)
	for y in [0.45,0.9]:
		var rail := segment("Rail%d"%int(y*100),ground(a)+Vector3.UP*y,ground(b)+Vector3.UP*y,0.12,0.12,Color("777282"),node)
		rail.collision_enabled = false

func tree(title: String,p: Vector3,parent: Node) -> void:
	var node := group(title,parent)
	node.position = ground(p)
	block("Trunk",Vector3(0.45,2.6,0.45),Vector3(0,1.3,0),Color("655e68"),node)
	var crown := MeshInstance3D.new()
	crown.name = "Crown"
	crown.position.y = 3.1
	var mesh := SphereMesh.new()
	mesh.radius = 1.6
	mesh.height = 2.5
	mesh.radial_segments = 8
	mesh.rings = 4
	crown.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("66746b")
	material.roughness = 1.0
	crown.material_override = material
	node.add_child(crown)

func _run() -> void:
	if FileAccess.file_exists(SCENE):
		push_error("Chapel defense already exists. Edit the saved scene; this authoring helper never overwrites it.")
		quit(1)
		return
	level = Node3D.new()
	level.name = "ChapelDefense"
	level.set_meta("display_name","Chapel's End / Three Lanes")
	level.set_meta("active_approaches",3)
	level.set_meta("spawn_camera_yaw",PI)
	level.set_meta("greybox_pass","Gameplay blockout: 10m lanes, three courtyard entries, 4.6m rotation paths, shallow escapable stream. No defenses placed.")
	for points in [WEST,CENTER,EAST]:
		var c := curve_for(points)
		c.bake_interval = 1.5
		lane_samples.append(c.get_baked_points())
	for points in CONNECTIONS:
		var c := curve_for(points)
		c.bake_interval = 1.5
		connection_samples.append(c.get_baked_points())
	terrain_node = Terrain3D.new()
	terrain_node.name = "Terrain"
	terrain_node.region_size = 128
	DirAccess.make_dir_recursive_absolute(DEST)
	terrain_node.data_directory = DEST
	terrain_node.material = load("res://terrain/blank/terrain_material.tres").duplicate(true)
	terrain_node.assets = load("res://terrain/blank/terrain_assets.tres").duplicate(true)
	terrain_node.collision_mode = 4
	terrain_node.collision_mask = 0
	terrain_node.free_editor_textures = false
	level.add_child(terrain_node)
	root.add_child(level)
	for location in [Vector2i(-1,-1),Vector2i(0,-1),Vector2i(-1,0),Vector2i(0,0)]:
		terrain_node.data.add_region_blank(location)
	assert(terrain_node.data.get_regions_active().size()==4)
	heights.resize(256*256)
	controls.resize(256*256)
	for z in range(-128,128):
		for x in range(-128,128):
			var p := Vector2(x,z)
			var road_distance := 10000.0
			var connection_distance := 10000.0
			if absf(x)<57 and z > -55 and z < 47:
				road_distance = distance_to_paths(p,lane_samples)
				connection_distance = distance_to_paths(p,connection_samples)
			var h := compute_surface(x,z,minf(road_distance,connection_distance+2.7))
			var i := (z+128)*256+x+128
			heights[i] = h
			controls[i] = 1 if road_distance<5.0 or connection_distance<2.3 or (absf(x)<24.5 and z > -48 and z < -22) else 0
			terrain_node.data.set_height(Vector3(x,0,z),h)
	for z in range(-128,128):
		for x in range(-128,128):
			var i := (z+128)*256+x+128
			terrain_node.data.set_control(Vector3(x,0,z),Terrain3DUtil.enc_base(controls[i]))
	for region in terrain_node.data.get_regions_active(): region.set_modified(true)
	terrain_node.data.update_maps()
	DirAccess.make_dir_recursive_absolute(DEST)
	terrain_node.data.save_directory(DEST)
	ResourceSaver.save(terrain_node.material,"res://terrain/chapel_defense/terrain_material.tres")
	ResourceSaver.save(terrain_node.assets,"res://terrain/chapel_defense/terrain_assets.tres")
	var routes := group("Routes",level)
	for i in range(3):
		var path := Path3D.new()
		path.name = ["MillLane","VillageLane","OrchardLane"][i]
		path.curve = curve_on_ground(lane_samples[i])
		path.set_meta("purpose","Enemy centerline only. Select Terrain to sculpt or paint the visible road.")
		routes.add_child(path)
	var paths := group("PlayerConnections",level)
	for i in range(2):
		var path := Path3D.new()
		path.name = ["MillToVillage","VillageToOrchard"][i]
		path.curve = curve_on_ground(connection_samples[i])
		path.set_meta("purpose","4.6m-wide painted player rotation path. Not an enemy route.")
		paths.add_child(path)
	var buildings := group("Buildings",level)
	var mill := group("MillDistrict",buildings)
	var village := group("VillageStreet",buildings)
	var orchard := group("OrchardDistrict",buildings)
	var chapel := group("Chapel",buildings)
	for data in HOUSES:
		var parent: Node = village
		if data[0]=="MillHouse": parent = mill
		elif data[0] in ["MarketHouse","OrchardCottage","GravediggersHouse"]: parent = orchard
		elif data[0] in ["Chapel","BellTower"]: parent = chapel
		var node := house(data[0],ground(data[1]),data[2],data[3],parent,data[4])
		node.color = Color("89858d")
		node.roof_color = Color("4f4b60")
	# Water wheel is a simple landmark, not a gameplay obstacle.
	var wheel := MeshInstance3D.new()
	wheel.name = "MillWheel"
	wheel.position = Vector3(-44.6,2.2,24)
	wheel.rotation.z = PI*0.5
	var ring := TorusMesh.new()
	ring.inner_radius = 1.25
	ring.outer_radius = 1.9
	ring.rings = 16
	ring.ring_segments = 8
	wheel.mesh = ring
	var wheel_material := StandardMaterial3D.new()
	wheel_material.albedo_color = Color("686273")
	wheel.material_override = wheel_material
	mill.add_child(wheel)
	var waters := group("MillStream",level)
	var water := MeshInstance3D.new()
	water.name = "WaterSurface"
	water.position = Vector3(-45,-0.65,24)
	var water_mesh := PlaneMesh.new()
	water_mesh.size = Vector2(3.5,30)
	water.mesh = water_mesh
	var water_material := StandardMaterial3D.new()
	water_material.albedo_color = Color("4c6c88")
	water_material.roughness = 0.45
	water.material_override = water_material
	waters.add_child(water)
	var orchard_props := group("Orchard",level)
	for z in [-1,6,13]:
		for x in [42,46]: tree("Tree_%d_%d"%[x,z],Vector3(x,0,z),orchard_props)
	var fences := group("FencesAndLowWalls",level)
	fence("OrchardWest",Vector3(39,0,-3),Vector3(39,0,14),fences)
	fence("OrchardSouth",Vector3(39,0,17),Vector3(47,0,17),fences)
	fence("MillGarden",Vector3(-24,0,13),Vector3(-24,0,25),fences)
	fence("VillageGarden",Vector3(10,0,13),Vector3(10,0,23),fences)
	segment("MillBendWall",ground(Vector3(-25,0,-1)),ground(Vector3(-25,0,7)),0.6,1.0,LOW_WALL,fences)
	segment("VillageStreetWall",ground(Vector3(9,0,1)),ground(Vector3(9,0,7)),0.6,1.0,LOW_WALL,fences)
	var graves := group("Graveyard",level)
	for row in range(3):
		for col in range(3):
			var p := ground(Vector3(37+col*3,0,-17+row*3))
			block("Grave_%d_%d"%[row,col],Vector3(0.7,0.9,0.3),p+Vector3.UP*0.45,Color("92909a"),graves)
	segment("GraveyardWest",ground(Vector3(34,0,-18)),ground(Vector3(34,0,-10)),0.5,0.9,LOW_WALL,graves)
	segment("GraveyardRear",ground(Vector3(34,0,-20)),ground(Vector3(47,0,-20)),0.5,0.9,LOW_WALL,graves)
	var square := group("VillageLandmarks",level)
	block("WellBase",Vector3(2.4,0.7,2.4),ground(Vector3(10,0,27))+Vector3.UP*0.35,LOW_WALL,square)
	for side in [-1,1]: block("WellPost%d"%side,Vector3(0.2,2.5,0.2),ground(Vector3(10+side,0,27))+Vector3.UP*1.25,STONE,square)
	block("WellBeam",Vector3(2.5,0.25,0.3),ground(Vector3(10,0,27))+Vector3.UP*2.6,STONE,square)
	var walls := group("RelicCourtyard",level)
	for side in [-1,1]:
		segment("SideWest" if side<0 else "SideEast",Vector3(side*25,2,-49),Vector3(side*25,2,-23),1.0,2.2,STONE,walls)
	segment("Rear",Vector3(-25,2,-49),Vector3(25,2,-49),1.0,2.5,STONE,walls)
	for data in [[-25.0,-21.5],[-10.5,-5.5],[5.5,10.5],[21.5,25.0]]:
		segment("FrontWall%d"%walls.get_child_count(),Vector3(data[0],2,-22),Vector3(data[1],2,-22),1.0,2.2,STONE,walls)
	for x in [-16,0,16]: gate("Entrance%d"%x,Vector3(x,0,-22),walls,Color("898091"))
	for x in [-24,24]:
		block("WatchPost%d"%x,Vector3(3.5,5.5,3.5),Vector3(x,4.75,-24),STONE,walls)
		block("WatchCap%d"%x,Vector3(4.1,0.5,4.1),Vector3(x,7.7,-24),LOW_WALL,walls)
	var boundary := group("Boundary",level)
	for side in [-1,1]: block("West" if side<0 else "East",Vector3(1.4,7,100),Vector3(side*49,3.5,-1),Color("5e5e70"),boundary)
	block("North",Vector3(99,7,1.4),Vector3(0,3.5,-51),Color("5e5e70"),boundary)
	block("South",Vector3(99,5,1.4),Vector3(0,2.5,44),Color("5e5e70"),boundary)
	var entries := group("ApproachGates",level)
	for i in range(3):
		var start: Vector3 = [WEST[0],CENTER[0],EAST[0]][i]
		gate(["A_Mill","B_Village","C_Orchard"][i],start,entries,[Color("8eaaa8"),Color("b7a580"),Color("a092b8")][i])
		label("Lane%d"%i,["A / MILL","B / VILLAGE","C / ORCHARD"][i],ground(start)+Vector3.UP*5.8,entries,30)
	var core = Core.new()
	core.name = "DefenseCore"
	core.position = Vector3(0,3.25,-32)
	var core_mesh := MeshInstance3D.new()
	core_mesh.name = "Mesh"
	core.add_child(core_mesh)
	var collider := CollisionShape3D.new()
	collider.name = "Collision"
	core.add_child(collider)
	core.size = Vector3(2.4,2.4,2.4)
	core.color = Color("438ee9")
	level.add_child(core)
	label("Nameplate","BLUE CORE",Vector3(0,2,0),core,30)
	core.get_node("Nameplate").pixel_size = 0.005
	var spawn := Marker3D.new()
	spawn.name = "Spawn"
	spawn.position = Vector3(-5,2.15,-35)
	level.add_child(spawn)
	var spawns := group("Spawns",level)
	for i in range(4):
		var marker := Marker3D.new()
		marker.name = "Player%d"%[i+1]
		marker.position = Vector3(-7.5+i*5.0,2.15,-35)
		spawns.add_child(marker)
	var lighting := group("Lighting",level)
	var environment := WorldEnvironment.new()
	environment.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("39334f")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c5bfdc")
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.environment = env
	lighting.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52,-28,0)
	sun.light_color = Color("e0d5ef")
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120
	lighting.add_child(sun)
	for p in [Vector3(-22,2,-27),Vector3(22,2,-27),Vector3(-9,2,-36),Vector3(9,2,-36),Vector3(-25,0,-5),Vector3(11,0,-9),Vector3(36,0,-3),Vector3(-38,0,28)]:
		torch("Torch%d"%lighting.get_child_count(),ground(p),lighting)
	var overview := Camera3D.new()
	overview.name = "Overview"
	overview.position = Vector3(0,78,64)
	level.add_child(overview)
	overview.look_at(Vector3(0,0,-4))
	overview.far = 400
	overview.fov = 58
	overview.current = true
	level.set_script(load("res://scripts/village_end.gd"))
	own(level)
	var packed := PackedScene.new()
	assert(packed.pack(level)==OK)
	assert(ResourceSaver.save(packed,SCENE)==OK)
	var stats := {"scene":SCENE,"routes":[],"buildings":HOUSES.size(),"terrain_regions":terrain_node.data.get_regions_active().size()}
	for route in routes.get_children(): stats.routes.append({"name":str(route.name),"length_m":route.curve.get_baked_length()})
	print("CHAPEL_DEFENSE_SAVED ",JSON.stringify(stats))
	quit()

func own(node: Node) -> void:
	# Terrain3D owns generated internals; serialize only our authored scene nodes.
	if node is Terrain3D: return
	for child in node.get_children():
		child.owner = level
		if child.scene_file_path.is_empty(): own(child)
