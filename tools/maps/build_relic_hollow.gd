extends SceneTree
## Offline authoring helper. Gameplay loads the saved scene; never generates the map.
const Block = preload("res://scripts/graybox_block.gd")
const Ribbon = preload("res://scripts/greybox_ribbon.gd")
const Core = preload("res://scripts/defense_core.gd")
const VILLAGE := [Vector3(-64,0,-56),Vector3(-54,0,-53),Vector3(-47,0,-51),Vector3(-45,0,-42),Vector3(-48,0,-31),Vector3(-46,0,-23),Vector3(-38,0,-18),Vector3(-28,0,-14),Vector3(-18,0,-9),Vector3(-10,0,-4),Vector3(-2.65,0,-0.6)]
const MILL := [Vector3(-7,0,-98),Vector3(-8,0,-87),Vector3(-5,0,-78),Vector3(0,0,-69),Vector3(8,0,-64),Vector3(16,0,-61),Vector3(20,0,-55),Vector3(18,0,-48),Vector3(9,0,-44),Vector3(0,0,-39),Vector3(0,0,-29),Vector3(0,0,-18),Vector3(0,0,-10),Vector3(0,0,-2.65)]
const CEMETERY := [Vector3(62,4,-88),Vector3(52,4,-83),Vector3(44,4,-76),Vector3(42,4,-67),Vector3(47,3.2,-59),Vector3(52,2,-52),Vector3(48,1,-43),Vector3(39,0,-37),Vector3(36,0,-29),Vector3(35,0,-22),Vector3(28,0,-17),Vector3(18,0,-11),Vector3(10,0,-4),Vector3(2.65,0,-0.6)]
const STREAM := [Vector3(5,0,-103),Vector3(7,0,-85),Vector3(12,0,-74),Vector3(11,0,-64),Vector3(10,0,-52),Vector3(12,0,-42),Vector3(5,0,-30),Vector3(-4,0,-26)]
var level: Node3D

func _initialize() -> void: call_deferred("_run")
func group(title: String,parent: Node) -> Node3D:
	var node := Node3D.new()
	node.name = title
	parent.add_child(node)
	return node
func block(title: String,dimensions: Vector3,location: Vector3,tint: Color,parent: Node) -> StaticBody3D:
	var node = Block.new()
	node.name = title
	node.position = location
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	node.add_child(mesh)
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	node.add_child(collision)
	node.size = dimensions
	node.color = tint
	parent.add_child(node)
	node._update_geometry()
	return node
func curve_for(points: Array, height_offset: float = 0.0) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 0.75
	for i in range(points.size()):
		var tangent: Vector3 = (points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)])*0.16
		if i == 0 or i == points.size()-1: tangent = Vector3.ZERO
		curve.add_point(points[i]+Vector3.UP*height_offset,-tangent,tangent)
	return curve
func ribbon(title: String,points: Array,width: float,tint: Color,parent: Node,offset: float = 0.03,shoulder: float = 0,drop: float = 0,solid: bool = true) -> Path3D:
	var node = Ribbon.new()
	node.name = title
	node.curve = curve_for(points,offset)
	node.width = width
	node.color = tint
	node.shoulder_width = shoulder
	node.shoulder_drop = drop
	node.collision_enabled = solid
	parent.add_child(node)
	node.rebuild()
	return node
func label(title: String,caption: String,location: Vector3,parent: Node,font: int = 46) -> void:
	var node := Label3D.new()
	node.name = title
	node.text = caption
	node.position = location
	node.font_size = font
	node.pixel_size = 0.015
	node.modulate = Color("d6cfbd")
	node.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	node.no_depth_test = false
	parent.add_child(node)
func house(title: String,location: Vector3,dimensions: Vector3,angle: float,parent: Node,kind: String = "house_small") -> Node3D:
	var node = load("res://scenes/buildings/%s.tscn" % kind).instantiate()
	node.name = title
	node.position = location
	node.rotation_degrees.y = angle
	node.size = dimensions
	node.color = Color("88858b")
	node.roof_color = Color("514e5d")
	parent.add_child(node)
	return node
func segment(title: String,a: Vector3,b: Vector3,width: float,height: float,tint: Color,parent: Node) -> StaticBody3D:
	var node = block(title,Vector3(width,height,Vector2(a.x-b.x,a.z-b.z).length()),(a+b)*0.5+Vector3.UP*height*0.5,tint,parent)
	node.rotation.y = atan2(b.x-a.x,b.z-a.z)
	return node
func torch(title: String,position: Vector3,parent: Node) -> void:
	var node := group(title,parent)
	node.position = position
	block("Post",Vector3(0.45,2.4,0.45),Vector3(0,1.2,0),Color("615c63"),node)
	var flame = block("LightBlock",Vector3(0.4,0.55,0.4),Vector3(0,2.5,0),Color("eea768"),node)
	flame.collision_enabled = false
	flame.emission_energy = 2.5
	var light := OmniLight3D.new()
	light.name = "Light"
	light.position.y = 2.8
	light.light_color = Color("ffc18d")
	light.light_energy = 2.0
	light.omni_range = 9
	node.add_child(light)
func own(node: Node) -> void:
	for child in node.get_children():
		child.owner = level
		if child.scene_file_path.is_empty(): own(child)
func near_stream(point: Vector3) -> bool:
	for i in range(STREAM.size()-1):
		var a := Vector2(STREAM[i].x,STREAM[i].z)
		var b := Vector2(STREAM[i+1].x,STREAM[i+1].z)
		if Vector2(point.x,point.z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(point.x,point.z),a,b)) < 5.0: return true
	return false
func ease_road_bends(road: Path3D,weight: float) -> void:
	var source_curve := road.curve
	var eased: Curve3D = source_curve.duplicate()
	for i in range(1,eased.point_count-1):
		var average := (source_curve.get_point_position(i-1)+source_curve.get_point_position(i+1))*0.5
		var point := source_curve.get_point_position(i).lerp(average,weight)
		point.y = source_curve.get_point_position(i).y
		eased.set_point_position(i,point)
	for i in range(eased.point_count):
		var tangent := (eased.get_point_position(mini(i+1,eased.point_count-1))-eased.get_point_position(maxi(i-1,0)))*0.18
		if i==0 or i==eased.point_count-1:tangent=Vector3.ZERO
		eased.set_point_in(i,-tangent)
		eased.set_point_out(i,tangent)
	road.curve=eased
	road.rebuild()

func configure_cemetery_terrace(terrace: Path3D,road_curve: Curve3D) -> void:
	var grade := Curve3D.new()
	grade.bake_interval = road_curve.bake_interval
	grade.add_point(Vector3(51,road_curve.get_point_position(0).y-0.08,-98))
	for i in range(mini(9,road_curve.point_count)):
		var point := road_curve.get_point_position(i)
		var incoming := road_curve.get_point_in(i)
		var outgoing := road_curve.get_point_out(i)
		point.x = 51
		point.y -= 0.08
		incoming.x = 0
		outgoing.x = 0
		grade.add_point(point,incoming,outgoing)
	terrace.conform_to = NodePath("../../Routes/CemeteryRoad")
	terrace.curve = grade
	terrace.width = 34
	terrace.shoulder_width = 5
	terrace.shoulder_drop = 4
	var profile := Curve.new()
	for point in [Vector2(0,1),Vector2(0.45,1),Vector2(0.61,18.0/34.0),Vector2(1,18.0/34.0)]: profile.add_point(point)
	terrace.width_profile = profile
	terrace.rebuild()

func ground_graveyard() -> void:
	await physics_frame
	await physics_frame
	var graves := level.get_node("Graveyard").get_children()
	var excluded: Array[RID] = []
	for grave in graves: excluded.append(grave.get_rid())
	for grave in graves:
		var start: Vector3 = grave.global_position
		start.y = 10
		var ray := PhysicsRayQueryParameters3D.create(start,start-Vector3.UP*12,1,excluded)
		var hit := level.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty(): grave.global_position.y = hit.position.y+grave.size.y*0.5

func _run() -> void:
	level = Node3D.new()
	level.name = "RelicHollow"
	level.set_meta("display_name","Relic Hollow / Three Approaches")
	level.set_meta("active_approaches",3)
	level.set_meta("greybox_pass","Authored roads, sloped banks, mill crossing and cemetery terraces. No placed defenses.")
	var floors := group("Floors",level)
	var ground := GridMap.new()
	ground.name = "VillageGround"
	ground.mesh_library = load("res://assets/greybox/greybox_tiles.tres")
	ground.cell_size = Vector3(2,2,2)
	ground.cell_center_y = false
	ground.collision_layer = 1
	ground.collision_mask = 0
	floors.add_child(ground)
	for ix in range(-39,39):
		for iz in range(-54,12):
			if not near_stream(Vector3(ix*2+1,0,iz*2+1)): ground.set_cell_item(Vector3i(ix,0,iz),2)
	var ward := block("RelicCourtyard",Vector3(32,0.4,27),Vector3(0,-0.19,0.5),Color("8a8792"),floors)
	ward.set_meta("purpose","Shared fallback area; keep the three road entrances open.")
	var roads := group("Routes",level)
	ribbon("VillageRoad",VILLAGE,10,Color("96919a"),roads)
	ribbon("MillRoad",MILL,10,Color("96919a"),roads)
	ribbon("CemeteryRoad",CEMETERY,10,Color("96919a"),roads)
	for road in roads.get_children(): ease_road_bends(road,0.1 if road.name=="MillRoad" else 0.3)
	var connections := group("Connections",level)
	ribbon("ChapelWalk",[Vector3(25,4,-70),Vector3(34,4,-70),Vector3(43,4,-70)],5,Color("8a8792"),connections,0.06)
	var terrain := group("Terrain",level)
	ribbon("WoodedBank",[Vector3(-65,2.5,-80),Vector3(-53,2.8,-77),Vector3(-43,2.7,-70),Vector3(-37,2.5,-60)],14,Color("646873"),terrain,0,5,3)
	ribbon("OuterVillageBank",[Vector3(-71,2,-48),Vector3(-70,2.2,-36),Vector3(-67,2,-23)],7,Color("646873"),terrain,0,5,2.3)
	ribbon("MarketBank",[Vector3(-29,2,-65),Vector3(-25,2,-55),Vector3(-22,2,-50)],8,Color("686b74"),terrain,0,4,2.2)
	# One continuous graded terrace follows the road's elevation profile.
	var cemetery = ribbon("CemeteryTerrace",CEMETERY.slice(0,9),34,Color("71717d"),terrain,-0.05,5,4)
	configure_cemetery_terrace(cemetery,roads.get_node("CemeteryRoad").curve)
	ribbon("ChapelTerrace",[Vector3(25,4,-92),Vector3(25,4,-80),Vector3(25,4,-65)],16,Color("777681"),terrain,-0.05,5,4)
	ribbon("EastBank",[Vector3(69,2.5,-58),Vector3(68,2.5,-42),Vector3(65,2,-26)],7,Color("646873"),terrain,0,5,2.5)
	var water := group("MillStream",level)
	var stream_bed = ribbon("StreamBed",STREAM,3,Color("535766"),water,0.02,2,0,true)
	stream_bed.channel_depth = 0.85
	stream_bed.edge_extension = 3.0
	stream_bed.rebuild()
	ribbon("WaterSurface",STREAM,4.5,Color("4f7087"),water,-0.5,0,0,false)
	var bridges := group("Bridges",level)
	var bridge := group("MillBridge",bridges)
	bridge.position = Vector3(11,0,-62.8)
	bridge.rotation_degrees.y = 67
	block("Deck",Vector3(10,0.5,11),Vector3(0,-0.21,0),Color("7e7780"),bridge)
	for side in [-1,1]:
		block("ParapetWest" if side<0 else "ParapetEast",Vector3(0.5,1.2,11),Vector3(side*5.4,0.6,0),Color("77727c"),bridge)
		block("PierWest" if side<0 else "PierEast",Vector3(1,2,2),Vector3(side*4,-1,0),Color("5c5b67"),bridge)
	var buildings := group("Buildings",level)
	var village := group("VillageStreet",buildings)
	house("GateCottage",Vector3(-61,0,-41),Vector3(8,5,7),-20,village)
	house("MarketHouse",Vector3(-29,0,-40),Vector3(11,7,8),15,village,"house_tall")
	house("Bakery",Vector3(-62,0,-26),Vector3(10,5,8),5,village,"house_long")
	house("Tavern",Vector3(-49,0,-10),Vector3(12,7,8),28,village,"house_long")
	house("WardHouse",Vector3(-28,0,0),Vector3(8,7,9),25,village,"house_tall")
	var mill := group("MillDistrict",buildings)
	house("NorthFarm",Vector3(-18,0,-76),Vector3(8,5,9),-12,mill)
	house("MillHouse",Vector3(-16,0,-53),Vector3(12,7,9),0,mill,"house_long")
	house("Storehouse",Vector3(33,0,-50),Vector3(10,6,8),-8,mill)
	house("Smithy",Vector3(-15,0,-34),Vector3(8,5,7),-8,mill)
	house("MillCottage",Vector3(17,0,-34),Vector3(8,5,6),10,mill)
	var wheel := MeshInstance3D.new()
	wheel.name = "MillWheel"
	wheel.position = Vector3(-9.6,2.7,-53)
	wheel.rotation.z = PI*0.5
	var ring := TorusMesh.new()
	ring.inner_radius = 1.8
	ring.outer_radius = 2.4
	var wheel_material := StandardMaterial3D.new()
	wheel_material.albedo_color = Color("5b535d")
	ring.material = wheel_material
	wheel.mesh = ring
	mill.add_child(wheel)
	var east := group("CemeteryDistrict",buildings)
	house("Chapel",Vector3(25,4,-81),Vector3(10,8,16),0,east,"house_long")
	house("ChapelTower",Vector3(25,4,-91),Vector3(5,12,5),0,east,"house_tall")
	house("GravediggerHouse",Vector3(58,0,-26),Vector3(9,5,8),-16,east)
	house("EastWardHouse",Vector3(32,0,1),Vector3(10,7,8),-18,east,"house_tall")
	var graves := group("Graveyard",level)
	for row in range(3):
		for col in range(3):
			var p := Vector3(54+col*3,4,-75+row*3)
			block("Grave_%d_%d" % [row,col],Vector3(0.8,0.8,0.35),p+Vector3.UP*0.4,Color("8d8990"),graves)
	var walls := group("Walls",level)
	var stone := Color("75727e")
	segment("WardWest",Vector3(-16,0,1),Vector3(-16,0,14),1,2.2,stone,walls)
	segment("WardEast",Vector3(16,0,1),Vector3(16,0,14),1,2.2,stone,walls)
	segment("WardRear",Vector3(-16,0,14),Vector3(16,0,14),1.2,3,stone,walls)
	segment("ChapelGardenWall",Vector3(18,4,-67),Vector3(28,4,-67),0.6,1.1,stone,walls)
	segment("GraveyardWall",Vector3(65,4,-83),Vector3(65,4,-68),0.6,1.1,stone,walls)
	var edges := group("MapBoundary",level)
	block("West",Vector3(2,8,132),Vector3(-79,3,-42),stone,edges)
	block("East",Vector3(2,8,132),Vector3(79,3,-42),stone,edges)
	block("North",Vector3(160,8,2),Vector3(0,3,-109),stone,edges)
	block("South",Vector3(160,8,2),Vector3(0,3,25),stone,edges)
	var gates := group("ApproachGates",level)
	for data in [["Village",Vector3(-60,0,-54),76.0],["Mill",Vector3(-7,0,-94),0.0],["Cemetery",Vector3(57,4,-85),-55.0]]:
		var gate := group(data[0],gates)
		gate.position = data[1]
		gate.rotation_degrees.y = data[2]
		for side in [-1,1]: block("PostWest" if side<0 else "PostEast",Vector3(1.2,6,1.2),Vector3(side*6,3,0),stone,gate)
		block("Lintel",Vector3(13.2,0.8,1.2),Vector3(0,6.2,0),stone,gate)
	var core = Core.new()
	core.name = "DefenseCore"
	core.position = Vector3(0,1.25,0)
	var core_mesh := MeshInstance3D.new()
	core_mesh.name = "Mesh"
	core.add_child(core_mesh)
	var core_collision := CollisionShape3D.new()
	core_collision.name = "Collision"
	core.add_child(core_collision)
	core.size = Vector3(2.4,2.4,2.4)
	core.color = Color("247bff")
	level.add_child(core)
	label("Nameplate","RELIC  300 / 300",Vector3(0,2,0),core,32)
	core.get_node("Nameplate").pixel_size = 0.005
	var spawns := group("Spawns",level)
	for i in range(4):
		var marker := Marker3D.new()
		marker.name = "Player%d" % [i+1]
		marker.position = Vector3(-3+i*2,0.15,7)
		spawns.add_child(marker)
	var checks := group("LayoutChecks",level)
	for data in [["VillageBend",Vector3(-46,0,-23)],["MillBridge",Vector3(11,0,-63)],["CemeteryTop",Vector3(44,4,-76)],["CemeteryDescent",Vector3(48,1,-43)],["RelicWard",Vector3(0,0,7)]]:
		var marker := Marker3D.new()
		marker.name = data[0]
		marker.position = data[1]
		checks.add_child(marker)
	var signs := group("Labels",level)
	label("Village","A  /  VILLAGE ROAD",Vector3(-45,5,-32),signs)
	label("Mill","B  /  MILL CROSSING",Vector3(8,6,-57),signs)
	label("Cemetery","C  /  CEMETERY",Vector3(47,8,-69),signs)
	label("Ward","RELIC COURTYARD",Vector3(0,5,13),signs)
	var lighting := group("Lighting",level)
	var environment := WorldEnvironment.new()
	environment.name = "WorldEnvironment"
	environment.environment = load("res://environments/cursed_courtyard.tres")
	lighting.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.name = "Moonlight"
	sun.rotation_degrees = Vector3(-48,-35,0)
	sun.light_color = Color("bdc4ed")
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 180
	lighting.add_child(sun)
	for data in [["Market",Vector3(-39,0,-26)],["Mill",Vector3(23,0,-62)],["Chapel",Vector3(31,4,-74)],["Cemetery",Vector3(42,1,-43)],["WardWest",Vector3(-13,0,10)],["WardEast",Vector3(13,0,10)]]: torch(data[0],data[1],lighting)
	var overview := Camera3D.new()
	overview.name = "Overview"
	overview.position = Vector3(0,88,53)
	level.add_child(overview)
	root.add_child(level)
	overview.look_at(Vector3(0,0,-43))
	overview.far = 400
	overview.fov = 72
	overview.current = true
	# Editor-visible geometry and prefab overrides are saved in the source scene.
	await ground_graveyard()
	own(level)
	var packed := PackedScene.new()
	assert(packed.pack(level) == OK)
	assert(ResourceSaver.save(packed,"res://scenes/maps/relic_hollow.tscn") == OK)
	print("RELIC_HOLLOW_SAVED nodes=",level.find_children("*","",true,false).size())
	quit()
