extends SceneTree
## One-off generator: reads the Chapel's End greybox and saves a Synty dressing scene that matches it.
## godot --headless --path . --script res://tools/build_synty_dressing.gd
## The result (scenes/maps/dressing/chapel_synty_dressing.tscn) is an ordinary scene: move, swap or
## delete pieces in the editor afterwards. Re-running overwrites it.

const MAP := "res://scenes/maps/chapel_defense.tscn"
const OUT := "res://scenes/maps/dressing/chapel_synty_dressing.tscn"
const KIT := "res://assets/synty/fantasy_kingdom/Prefabs/"
const DRESSING_SCRIPT := "res://scripts/maps/synty_dressing.gd"

# Everything is placed at one scale so the kit matches the Knight: the Knight is 1.93 m from feet
# to head and Synty's own men are about 1.81 m, and the kit's doors and props are sized for them.
const CHARACTER_SCALE := 1.07
const HOUSE := "Buildings/Preset_Houses/SM_Bld_Preset_"
# Landmarks keep their building; other slots pick from candidates by how well the footprint, at
# CHARACTER_SCALE, matches the greybox collision box (least overhang, then least gap).
const LANDMARKS := {
	"Buildings/Chapel/Chapel": [HOUSE + "Church_01_A_Optimized"],
	"Buildings/MillDistrict/MillHouse": [HOUSE + "House_Windmill_01_Optimized"],
	"Buildings/Chapel/BellTower": [HOUSE + "Tower_01_Optimized", "Buildings/SM_Bld_Wooden_Tower_01", "Buildings/SM_Bld_Wooden_Tower_02"],
}
const HOUSE_SLOTS := ["Buildings/VillageStreet/Tavern", "Buildings/VillageStreet/BakersCottage", "Buildings/VillageStreet/WardCottage", "Buildings/VillageStreet/GatekeepersHouse", "Buildings/OrchardDistrict/MarketHouse", "Buildings/OrchardDistrict/OrchardCottage", "Buildings/OrchardDistrict/GravediggersHouse"]
const HOUSES := [HOUSE + "Tavern_01_Optimized", HOUSE + "Blacksmith_01_Optimized", HOUSE + "House_01_A_Optimized", HOUSE + "House_02_A_Optimized", HOUSE + "House_03_Optimized", HOUSE + "House_04_Optimized", HOUSE + "House_05_Optimized", HOUSE + "House_06_Optimized", HOUSE + "House_07_Optimized", HOUSE + "House_08_Optimized", HOUSE + "House_09_A_Optimized", HOUSE + "House_10_Optimized", HOUSE + "Hut_01_Optimized", HOUSE + "Hut_02_Optimized", HOUSE + "Stables_01_Optimized"]
const TREES := ["Environments/SM_Env_Tree_Round_01", "Environments/SM_Env_Tree_Round_02"]
const PROPS := ["Props/SM_Prop_Barrel_Stack_01", "Props/SM_Prop_Crate_Stack_01", "Props/SM_Prop_Sack_Stack_01", "Props/SM_Prop_Hay_Bale_01", "Props/SM_Prop_Barrel_01", "Props/SM_Prop_Crate_Wood_01", "Props/SM_Prop_Hay_Cart_01"]

var dressing: Node3D
var map: Node3D
var terrain
var rng := RandomNumberGenerator.new()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	rng.seed = 7
	map = load(MAP).instantiate()
	get_root().add_child(map)
	await process_frame
	terrain = map.get_node_or_null("Terrain")
	dressing = Node3D.new()
	dressing.name = "SyntyDressing"
	dressing.set_script(load(DRESSING_SCRIPT))
	var groups := {}
	for group in ["Buildings", "Trees", "Fences", "Walls", "Props", "Lights", "Boundary", "Courtyard", "Gates", "Graveyard", "Landmarks", "Floor", "Nature", "Backdrop"]:
		var node := Node3D.new()
		node.name = group
		dressing.add_child(node)
		node.owner = dressing
		groups[group] = node
	_buildings(groups.Buildings, groups.Props)
	_trees(groups.Trees)
	_fences(groups.Fences)
	_walls(groups.Walls)
	_lamps(groups.Lights)
	_boundary(groups.Boundary)
	_courtyard(groups.Courtyard, groups.Floor)
	_gates(groups.Gates)
	_graveyard(groups.Graveyard)
	_landmarks(groups.Landmarks)
	_backdrop(groups.Backdrop)
	_nature(groups.Nature)
	_terrain_assets()
	var packed := PackedScene.new()
	var result := packed.pack(dressing)
	DirAccess.make_dir_recursive_absolute(OUT.get_base_dir())
	if result == OK: result = ResourceSaver.save(packed, OUT)
	print("DRESSING ", "saved " + OUT if result == OK else "failed %d" % result, "  pieces=", dressing.find_children("*", "Node3D", false, true).size())
	quit(0 if result == OK else 1)

# --- Helpers --------------------------------------------------------------

func _place(parent: Node3D, prefab: String, at: Vector3, yaw: float, scale_by: float = 1.0, name_hint: String = "") -> Node3D:
	var node: Node3D = load(_find(prefab)).instantiate()
	if not name_hint.is_empty(): node.name = name_hint
	parent.add_child(node, true)
	node.owner = dressing
	node.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_by), at)
	return node

var _index := {}

## Prefab path from "Folder/Name" or just "Name": the kit nests some prefabs in subfolders.
func _find(prefab: String) -> String:
	if ResourceLoader.exists(KIT + prefab + ".tscn"): return KIT + prefab + ".tscn"
	if _index.is_empty(): _scan(KIT.trim_suffix("/"))
	return _index.get(prefab.get_file(), KIT + prefab + ".tscn")

func _scan(path: String) -> void:
	var dir := DirAccess.open(path)
	for file in dir.get_files(): if file.ends_with(".tscn"): _index[file.get_basename()] = path + "/" + file
	for sub in dir.get_directories(): _scan(path + "/" + sub)

func _bounds(prefab: String) -> AABB:
	var node: Node3D = load(_find(prefab)).instantiate()
	var box := AABB()
	var first := true
	for mesh in [node] + node.find_children("*", "MeshInstance3D", true, false):
		if not (mesh is MeshInstance3D) or mesh.mesh == null: continue
		var t := Transform3D.IDENTITY
		var current: Node = mesh
		while current and current != node:
			t = current.transform * t
			current = current.get_parent()
		var b: AABB = t * mesh.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	node.free()
	return box

func _ground(p: Vector3) -> float:
	if terrain is Terrain3D:
		var h: float = terrain.data.get_height(p)
		if is_finite(h): return h
	return p.y

# --- Buildings and the props around them -----------------------------------

func _buildings(parent: Node3D, props: Node3D) -> void:
	var used := {}
	var slots := {}
	for path in LANDMARKS: slots[path] = LANDMARKS[path]
	# Huts read as shacks, so only the gravedigger gets one; the village proper is real houses.
	for path in HOUSE_SLOTS: slots[path] = HOUSES.filter(func(p): return ("Hut_" in p) == path.ends_with("GravediggersHouse"))
	for path in slots:
		var house := map.get_node_or_null(NodePath(path)) as Node3D
		if house == null:
			print("MISSING ", path)
			continue
		var size: Vector3 = house.size
		# Best candidate and orientation: least overhang past the greybox box, then least gap.
		var best := {}
		for prefab in slots[path]:
			var box := _bounds(prefab)
			for turn in [0.0, PI / 2]:
				var w: float = (box.size.x if turn == 0.0 else box.size.z) * CHARACTER_SCALE
				var d: float = (box.size.z if turn == 0.0 else box.size.x) * CHARACTER_SCALE
				var over := maxf(0.0, w - size.x) + maxf(0.0, d - size.z)
				var gap := maxf(0.0, size.x - w) + maxf(0.0, size.z - d)
				# Variety matters more than a perfect fit: a repeat must fit much better to win.
				var score := over * 3.0 + gap + (6.0 if used.has(prefab) else 0.0)
				if best.is_empty() or score < best.score:
					best = {"score": score, "prefab": prefab, "box": box, "turn": turn, "over": over, "w": w, "d": d}
		used[best.prefab] = true
		var yaw: float = house.global_rotation.y + best.turn
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * CHARACTER_SCALE)
		var centre: Vector3 = best.box.get_center()
		centre.y = 0.0
		var base_y: float = house.global_position.y if house.get("grounded") else house.global_position.y - size.y * 0.5
		var at: Vector3 = Vector3(house.global_position.x, base_y, house.global_position.z) - basis * centre
		_place(parent, best.prefab, at, yaw, CHARACTER_SCALE, String(house.name))
		print("BUILDING %s <- %s  art %.1f x %.1f m on greybox %.1f x %.1f m, overhang %.1f m" % [house.name, String(best.prefab).get_file(), best.w, best.d, size.x, size.z, best.over])
		# Two or three props against the building's sides, outside whichever is wider.
		var side := house.global_basis.x.normalized()
		var depth := house.global_basis.z.normalized()
		var half_w: float = maxf(size.x, best.w) * 0.5
		var half_d: float = minf(size.z, best.d) * 0.5
		for i in range(rng.randi_range(2, 3)):
			var flip := -1.0 if i % 2 == 0 else 1.0
			var spot: Vector3 = house.global_position + side * flip * (half_w + 1.4) + depth * rng.randf_range(-half_d * 0.7, half_d * 0.7)
			spot.y = _ground(spot)
			_place(props, PROPS[rng.randi_range(0, PROPS.size() - 1)], spot, rng.randf_range(-PI, PI), CHARACTER_SCALE)

# --- Orchard trees -----------------------------------------------------------

func _trees(parent: Node3D) -> void:
	var orchard := map.get_node_or_null("Orchard")
	if orchard == null: return
	var i := 0
	for tree in orchard.get_children():
		if not (tree is Node3D): continue
		var at: Vector3 = tree.global_position
		at.y = _ground(at)
		_place(parent, TREES[i % TREES.size()], at, rng.randf_range(-PI, PI), CHARACTER_SCALE * rng.randf_range(1.0, 1.2), String(tree.name))
		i += 1

# --- Fences: one Synty panel from post to post ---------------------------------

func _fences(parent: Node3D) -> void:
	var fences := map.get_node_or_null("FencesAndLowWalls")
	if fences == null: return
	for group in fences.get_children():
		var posts: Array = group.get_children().filter(func(n): return String(n.name).begins_with("Post"))
		posts.sort_custom(func(a, b): return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
		for i in range(posts.size() - 1):
			var a: Vector3 = posts[i].global_position
			var b: Vector3 = posts[i + 1].global_position
			var flat := Vector3(b.x - a.x, 0, b.z - a.z)
			var length := flat.length()
			if length < 0.3: continue
			var mid := (a + b) * 0.5
			mid.y = _ground(mid)
			var yaw := atan2(-flat.z, flat.x) # the panel's local X runs post to post
			var panel := _place(parent, "Props/SM_Prop_Fence_0%d" % (1 + i % 2), mid, yaw, 1.0, "%s_%d" % [group.name, i])
			panel.scale = Vector3(length / 2.5, CHARACTER_SCALE, CHARACTER_SCALE)

# --- Low walls: stone wall pieces along the greybox wall ------------------------

func _walls(parent: Node3D) -> void:
	for path in ["FencesAndLowWalls/MillBendWall", "FencesAndLowWalls/VillageStreetWall"]:
		var wall := map.get_node_or_null(NodePath(path)) as Node3D
		if wall == null: continue
		var size: Vector3 = wall.size
		var along := wall.global_basis.z.normalized() if size.z >= size.x else wall.global_basis.x.normalized()
		var length := maxf(size.x, size.z)
		var pieces := maxi(1, roundi(length / 5.0))
		var step := length / pieces
		var yaw := atan2(-along.z, along.x)
		for i in range(pieces):
			var at: Vector3 = wall.global_position + along * (-length * 0.5 + step * (i + 0.5))
			at.y = _ground(at)
			var piece := _place(parent, "Environments/SM_Env_StoneWall_0%d" % (1 + i % 2), at, yaw, 1.0, "%s_%d" % [wall.name, i])
			piece.scale = Vector3(step / 5.0, CHARACTER_SCALE, CHARACTER_SCALE)

# --- Street lamps and torches by the relic courtyard entrances -------------------

func _lamps(parent: Node3D) -> void:
	var courtyard := map.get_node_or_null("RelicCourtyard")
	if courtyard == null: return
	for entrance in courtyard.get_children():
		if not String(entrance.name).begins_with("Entrance") or not (entrance is Node3D): continue
		var at: Vector3 = entrance.global_position
		var right: Vector3 = entrance.global_basis.x.normalized()
		for flip in [-1.0, 1.0]:
			var spot: Vector3 = at + right * flip * 3.2
			spot.y = _ground(spot)
			_place(parent, "Props/SM_Prop_Street_Lamp_01", spot, entrance.global_rotation.y, CHARACTER_SCALE)

# =============================================================================
# Whole-map rebuild: walls, gates, courtyard, graveyard, landmarks and nature.
# =============================================================================

const WALL := "Castle/SM_Bld_Castle_Wall_01"
const WALL_ALT := "Castle/SM_Bld_Castle_Wall_02"
const BATTLEMENTS := "Castle/SM_Bld_Castle_Battlements_01"
const TOWER := "Castle/SM_Bld_Castle_Wall_Tower_M_01"
const TOWER_CAP := "Castle/SM_Bld_Castle_Roof_Cap_Square_01"
const PILLAR := "Castle/SM_Bld_Castle_Pillar_Stone_01"
const WALKWAY := "Castle/SM_Bld_Walkway_Stone_01"
const BANNER := "Props/Banners/SM_Prop_Banner_01"
const MODULE := 5.0 # castle wall, battlement and walkway pieces are 5 m long, starting at their origin

## Greybox box -> its two end points along its long axis, at its centre height.
func _ends(box: Node3D) -> Array:
	var size: Vector3 = box.size
	var along: Vector3 = (box.global_basis.z if size.z >= size.x else box.global_basis.x).normalized()
	var half := maxf(size.x, size.z) * 0.5
	return [box.global_position - along * half, box.global_position + along * half]

## Tiles a 5 m module from a to b at a fixed height (y), stretched so whole pieces fit exactly.
func _span(parent: Node3D, prefab: String, a: Vector3, b: Vector3, y: float, height_scale: float = CHARACTER_SCALE, alt: String = "") -> void:
	var flat := Vector3(b.x - a.x, 0, b.z - a.z)
	var length := flat.length()
	if length < 0.2: return
	var along := flat / length
	var count := maxi(1, roundi(length / (MODULE * CHARACTER_SCALE)))
	var yaw := atan2(-along.z, along.x)
	for i in range(count):
		var start: Vector3 = a + along * (length * i / count)
		var piece := _place(parent, alt if not alt.is_empty() and i % 3 == 1 else prefab, Vector3(start.x, y, start.z), yaw)
		piece.scale = Vector3(length / count / MODULE, height_scale, CHARACTER_SCALE)

## A castle wall run that follows the ground: each piece sits at the lower of its two ends.
func _wall_run(parent: Node3D, a: Vector3, b: Vector3, height: float, crenellated: bool) -> void:
	var flat := Vector3(b.x - a.x, 0, b.z - a.z)
	var length := flat.length()
	var along := flat / length
	var count := maxi(1, roundi(length / (MODULE * CHARACTER_SCALE)))
	for i in range(count):
		var p0: Vector3 = a + along * (length * i / count)
		var p1: Vector3 = a + along * (length * (i + 1) / count)
		var y := minf(_ground(p0), _ground(p1)) - 0.4
		_span(parent, WALL, p0, p1, y, (height + 0.4) / MODULE, WALL_ALT)
		if crenellated: _span(parent, BATTLEMENTS, p0, p1, y + height + 0.4)

func _tower(parent: Node3D, at: Vector3, top: float, width: float = 3.1) -> void:
	# Tower meshes reach 2.5 m below their origin and 5 m above it; put the top at "top".
	var ground := _ground(at)
	var origin_y := top - 5.0 * CHARACTER_SCALE
	if origin_y - 2.5 * CHARACTER_SCALE > ground: origin_y = ground + 2.5 * CHARACTER_SCALE
	var tower := _place(parent, TOWER, Vector3(at.x, origin_y, at.z), 0.0, CHARACTER_SCALE * width / 3.1)
	tower.scale.y = CHARACTER_SCALE
	_place(parent, TOWER_CAP, Vector3(at.x, origin_y + 5.0 * CHARACTER_SCALE, at.z), 0.0, CHARACTER_SCALE * width / 2.4)

## Whether a point is within distance of an enemy lane (towers there would stand in the lane).
func _near_route(at: Vector3, distance: float) -> bool:
	var routes := map.get_node_or_null("Routes")
	if routes == null: return false
	for route in routes.get_children():
		if not (route is Path3D) or route.curve == null: continue
		for p in route.curve.get_baked_points():
			var g: Vector3 = route.to_global(p)
			if Vector2(g.x - at.x, g.z - at.z).length() < distance: return true
	return false

# --- Outer boundary: full castle walls with corner and mid towers ----------------

func _boundary(parent: Node3D) -> void:
	var boundary := map.get_node_or_null("Boundary")
	if boundary == null: return
	var corners := {}
	for wall in boundary.get_children():
		if not ("size" in wall): continue
		var ends := _ends(wall)
		var height: float = maxf(wall.size.y - 1.5, 3.5) # battlements add the rest
		_wall_run(parent, ends[0], ends[1], height, true)
		for end in ends: corners[Vector2i(roundi(end.x / 3.0), roundi(end.z / 3.0))] = end
		var mid: Vector3 = (ends[0] + ends[1]) * 0.5
		if not _near_route(mid, 12.0): _tower(parent, mid, _ground(mid) + wall.size.y + 1.0)
	for key in corners:
		var c: Vector3 = corners[key]
		_tower(parent, c, _ground(c) + 8.0, 3.6)

# --- Relic courtyard: crenellated walls, watch towers and a cobbled floor ----------

func _courtyard(parent: Node3D, floor_parent: Node3D) -> void:
	var yard := map.get_node_or_null("RelicCourtyard")
	if yard == null: return
	for piece in yard.get_children():
		if not ("size" in piece): continue
		var name := String(piece.name)
		if name.begins_with("WatchPost"):
			_tower(parent, piece.global_position, piece.global_position.y + piece.size.y * 0.5 + 1.2, 3.5)
		elif name.begins_with("WatchCap"):
			continue
		else:
			var ends := _ends(piece)
			_wall_run(parent, ends[0], ends[1], piece.size.y - 0.6, true)
	# Cobbles: brick path groups across the courtyard floor.
	for x in range(-23, 24, 3):
		for z in range(-47, -23, 3):
			var at := Vector3(x + rng.randf_range(-0.6, 0.6), 0, z + rng.randf_range(-0.6, 0.6))
			at.y = _ground(at) - 0.12
			_place(floor_parent, "Environments/SM_Env_Path_Brick_Group_0%d" % (1 if rng.randf() < 0.5 else 3), at, rng.randf_range(-PI, PI), CHARACTER_SCALE)

# --- Gateways: stone pillars on the piers and a crenellated walkway as the lintel ---

func _gates(parent: Node3D) -> void:
	var gates: Array = []
	var yard := map.get_node_or_null("RelicCourtyard")
	if yard: gates += yard.get_children().filter(func(n): return n.has_node("Lintel"))
	var approach := map.get_node_or_null("ApproachGates")
	if approach: gates += approach.get_children().filter(func(n): return n.has_node("Lintel"))
	for gate in gates:
		var lintel: Node3D = gate.get_node("Lintel")
		var slab_y: float = lintel.global_position.y - lintel.size.y * 0.5
		for pier_name in ["PierWest", "PierEast"]:
			var pier: Node3D = gate.get_node(pier_name)
			var ground := _ground(pier.global_position)
			var pillar := _place(parent, PILLAR, Vector3(pier.global_position.x, ground - 0.3, pier.global_position.z), gate.global_rotation.y)
			pillar.scale = Vector3(CHARACTER_SCALE, (slab_y - ground + 0.3) / MODULE, CHARACTER_SCALE)
		var ends := _ends(lintel)
		_span(parent, WALKWAY, ends[0], ends[1], slab_y + 0.2)
		_span(parent, BATTLEMENTS, ends[0], ends[1], slab_y + 0.3)
		for flip in [-1.0, 1.0]:
			var at: Vector3 = lintel.global_position + lintel.global_basis.x.normalized() * flip * 3.5 + lintel.global_basis.z.normalized() * 0.8
			_place(parent, BANNER, Vector3(at.x, slab_y, at.z), gate.global_rotation.y, CHARACTER_SCALE)

# --- Graveyard: gravestones and a stone wall ------------------------------------

func _graveyard(parent: Node3D) -> void:
	var yard := map.get_node_or_null("Graveyard")
	if yard == null: return
	var stones := ["Props/SM_Prop_Gravestone_01", "Props/SM_Prop_Gravestone_02", "Props/SM_Prop_Gravestone_03", "Props/SM_Prop_Gravestone_Broken_01"]
	for piece in yard.get_children():
		if not ("size" in piece): continue
		if String(piece.name).begins_with("Grave_"):
			var at: Vector3 = piece.global_position
			at.y = _ground(at)
			_place(parent, stones[rng.randi_range(0, stones.size() - 1)], at, piece.global_rotation.y + rng.randf_range(-0.15, 0.15), CHARACTER_SCALE)
			_place(parent, "Props/SM_Prop_Gravestone_Dirt_01", at + piece.global_basis.z.normalized() * 0.9, piece.global_rotation.y, CHARACTER_SCALE)
		else:
			var ends := _ends(piece)
			var length: float = ends[0].distance_to(ends[1])
			var count := maxi(1, roundi(length / 5.0))
			var along: Vector3 = (ends[1] - ends[0]).normalized()
			for i in range(count):
				var at: Vector3 = ends[0] + along * (length * (i + 0.5) / count)
				at.y = _ground(at)
				var wall := _place(parent, "Environments/SM_Env_StoneWall_0%d" % (1 + i % 2), at, atan2(-along.z, along.x))
				wall.scale = Vector3(length / count / 5.0, CHARACTER_SCALE, CHARACTER_SCALE)

# --- Landmarks: the well, and lamps where the greybox torches stand ---------------

func _landmarks(parent: Node3D) -> void:
	var well := map.get_node_or_null("VillageLandmarks/WellBase") as Node3D
	if well:
		var at: Vector3 = well.global_position
		at.y = _ground(at)
		_place(parent, "Props/SM_Prop_Well_01", at, 0.0, CHARACTER_SCALE * 1.2)
	var lighting := map.get_node_or_null("Lighting")
	if lighting:
		for torch in lighting.get_children():
			if not torch.has_node("Post"): continue
			var at: Vector3 = torch.global_position
			at.y = _ground(at)
			_place(parent, "Props/SM_Prop_Street_Lamp_01", at, rng.randf_range(-PI, PI), CHARACTER_SCALE * 1.15)

# --- Backdrop: hills and pine forest beyond the walls ---------------------------

func _backdrop(parent: Node3D) -> void:
	for i in range(28):
		var angle := TAU * i / 28.0 + rng.randf_range(-0.05, 0.05)
		var radius := rng.randf_range(68.0, 80.0)
		var at := Vector3(sin(angle) * radius, 0, cos(angle) * radius - 3.0)
		at.y = _ground(at) - 0.5
		if i % 3 == 0:
			_place(parent, "Generic/SM_Generic_Mountains_Grass_0%d" % (1 + i % 2), at + at.normalized() * 16.0, rng.randf_range(-PI, PI), rng.randf_range(1.3, 1.9))
		_place(parent, "Environments/SM_Env_Tree_Pine_Cluster_0%d" % (1 if i % 2 == 0 else 2), at, rng.randf_range(-PI, PI), CHARACTER_SCALE * rng.randf_range(0.9, 1.2))
	# A closer band of single trees just outside the walls.
	for i in range(44):
		var angle := TAU * i / 44.0
		var at := Vector3(clampf(sin(angle) * 90.0, -56.0, 56.0), 0, clampf(cos(angle) * 90.0, -58.0, 51.0))
		at += Vector3(rng.randf_range(-2, 2), 0, rng.randf_range(-2, 2))
		at.y = _ground(at)
		_place(parent, "Generic/SM_Generic_Tree_0%d" % (1 if i % 2 == 0 else 3), at, rng.randf_range(-PI, PI), CHARACTER_SCALE * rng.randf_range(2.2, 3.0))

# --- Nature inside the walls, kept off lanes, paths, buildings and the courtyard ----

func _nature(parent: Node3D) -> void:
	var avoid: Array = [] # [point, radius]
	for group in ["Routes", "PlayerConnections"]:
		var node := map.get_node_or_null(group)
		if node == null: continue
		for path in node.get_children():
			if not (path is Path3D) or path.curve == null: continue
			for p in path.curve.get_baked_points(): avoid.append([path.to_global(p), 6.5])
	for house in map.get_node("Buildings").find_children("*", "StaticBody3D", true, false):
		if "size" in house: avoid.append([house.global_position, maxf(house.size.x, house.size.z) * 0.75 + 2.0])
	for spot in [Vector3(10, 0, 27), Vector3(40, 0, -14)]: avoid.append([spot, 6.0]) # well, graveyard
	var kinds := ["Environments/SM_Env_Grass_Tuft_01", "Environments/SM_Env_Grass_Tuft_02", "Environments/SM_Env_Grass_Tuft_01", "Environments/SM_Env_Flowers_01", "Environments/SM_Env_Flowers_03", "Environments/SM_Env_Fern_01", "Environments/SM_Env_Bush_01", "Environments/SM_Env_Bush_03"]
	var placed := 0
	for attempt in range(1400):
		if placed >= 220: break
		var at := Vector3(rng.randf_range(-46, 46), 0, rng.randf_range(-19, 42))
		var blocked := false
		for entry in avoid:
			if Vector2(at.x - entry[0].x, at.z - entry[0].z).length() < entry[1]:
				blocked = true
				break
		if blocked: continue
		at.y = _ground(at)
		var kind: String = kinds[rng.randi_range(0, kinds.size() - 1)]
		var size := CHARACTER_SCALE * (rng.randf_range(0.5, 0.8) if "Bush" in kind else rng.randf_range(0.9, 1.4))
		_place(parent, kind, at, rng.randf_range(-PI, PI), size)
		placed += 1
	print("NATURE placed ", placed)

# --- Terrain: a ready-made texture set, swapped in whole at runtime -----------------

const TERRAIN_OUT := "res://scenes/maps/dressing/chapel_synty_terrain.tres"
const GROUND_TEXTURES := [["Ground", "res://assets/synty/fantasy_kingdom/Textures/Ground/PFK_Texture_Ground_Grass_01.png", 0.12], ["Path", "res://assets/synty/fantasy_kingdom/Textures/Ground/PFK_Texture_Ground_Mud_01.png", 0.18]]

func _terrain_assets() -> void:
	# Terrain3D wants every texture the same size and format, so the set is built once here
	# (complaints while it is half-built are expected) rather than edited on a live terrain.
	if not (terrain is Terrain3D) or terrain.assets == null: return
	var old: Terrain3DAssets = terrain.assets
	var assets := Terrain3DAssets.new()
	for i in range(GROUND_TEXTURES.size()):
		var entry: Array = GROUND_TEXTURES[i]
		var texture := Terrain3DTextureAsset.new()
		texture.name = entry[0]
		texture.albedo_texture = load(entry[1])
		texture.uv_scale = entry[2]
		assets.set_texture(i, texture)
	for i in range(old.get_mesh_count()): assets.set_mesh_asset(i, old.get_mesh_asset(i))
	var result := ResourceSaver.save(assets, TERRAIN_OUT)
	print("TERRAIN ", "saved " + TERRAIN_OUT if result == OK else "failed %d" % result)
	dressing.set("terrain_assets", load(TERRAIN_OUT))
