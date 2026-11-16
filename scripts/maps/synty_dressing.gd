extends Node3D
## Visual-only Synty dressing for a greybox map (built by tools/build_synty_dressing.gd).
## At runtime it strips the prefabs' own colliders, so the greybox collision and enemy routes
## stay exactly as they were, hides the greybox meshes it stands in for, and retextures the terrain.

## Hide the greybox pieces this dressing replaces (their collision is kept).
@export var hide_greybox := true
## Map groups whose meshes are hidden when hide_greybox is on. Labels (lane names) stay visible.
## A constant, so a saved dressing scene can't keep a stale copy of the list.
const REPLACED_GROUPS := ["Buildings/MillDistrict/MillHouse", "Buildings/VillageStreet", "Buildings/OrchardDistrict", "Buildings/Chapel", "Orchard", "FencesAndLowWalls", "Boundary", "RelicCourtyard", "ApproachGates", "Graveyard", "VillageLandmarks", "Lighting"]
@export_group("Terrain")
## Synty ground and path textures for the terrain, built by the generator; empty keeps the greybox look.
@export var terrain_assets: Resource
@export_group("Sky")
## Replace the greybox's flat night background with a soft daylight sky the Synty art is lit for.
@export var daylight_sky := true
@export var sky_top := Color("6f9fd8")
@export var sky_horizon := Color("cfe0ec")
@export_group("Water")
## Material for the mill stream's surface (from the Synty water plane).
@export var water_prefab: PackedScene = preload("res://assets/synty/fantasy_kingdom/Prefabs/Environments/SM_Env_Water_Plane_01.tscn")

func _ready() -> void:
	if Engine.is_editor_hint(): return
	for body in find_children("*", "StaticBody3D", true, false):
		body.get_parent().remove_child(body)
		body.queue_free()
	var map := get_parent()
	var terrain := map.get_node_or_null("Terrain")
	if terrain and terrain_assets: terrain.assets = terrain_assets
	if daylight_sky: _sky(map.get_node_or_null("Lighting/WorldEnvironment"))
	_water(map.get_node_or_null("MillStream/WaterSurface"))
	if not hide_greybox: return
	for path in REPLACED_GROUPS:
		var group := map.get_node_or_null(NodePath(path))
		if group == null: continue
		if group is GeometryInstance3D and not (group is Label3D): group.visible = false
		for mesh in group.find_children("*", "GeometryInstance3D", true, false):
			if not (mesh is Label3D): mesh.visible = false

func _water(surface: MeshInstance3D) -> void:
	if surface == null or water_prefab == null: return
	var plane := water_prefab.instantiate()
	var material: Material = null
	if plane is MeshInstance3D:
		material = plane.get_surface_override_material(0)
		if material == null and plane.mesh: material = plane.mesh.surface_get_material(0)
	plane.free()
	if material: surface.material_override = material

func _sky(holder: WorldEnvironment) -> void:
	if holder == null or holder.environment == null: return
	var environment: Environment = holder.environment.duplicate()
	var material := ProceduralSkyMaterial.new()
	material.sky_top_color = sky_top
	material.sky_horizon_color = sky_horizon
	material.ground_horizon_color = sky_horizon.darkened(0.15)
	material.ground_bottom_color = Color("4d5b45")
	var sky := Sky.new()
	sky.sky_material = material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.7
	holder.environment = environment
