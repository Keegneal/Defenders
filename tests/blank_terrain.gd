extends SceneTree
## Basic blank-scene check: saved regions, editable data, floor, movement and jump.
func _initialize() -> void: call_deferred("_run")
func _run() -> void:
	Engine.physics_ticks_per_second=240
	Engine.time_scale=4
	var scene=load("res://scenes/maps/blank_terrain.tscn").instantiate()
	root.add_child(scene)
	current_scene=scene
	var terrain=scene.get_node("Terrain")
	var checks:Dictionary={}
	scene.set_physics_process(false)
	checks.four_flat_regions=terrain.data.region_locations.size()==4 and is_zero_approx(terrain.data.get_height(Vector3(60,0,60))) and is_zero_approx(terrain.data.get_height(Vector3(-60,0,-60)))
	print("ASSETS count=",terrain.assets.get_texture_count()," entries=",terrain.assets.texture_list.size()," region_size=",terrain.region_size)
	checks.two_paint_materials=terrain.assets.get_texture(0)!=null and terrain.assets.get_texture(0).name=="Ground" and terrain.assets.get_texture(1)!=null and terrain.assets.get_texture(1).name=="Path"
	checks.full_collision_for_entire_map=terrain.collision.mode==Terrain3DCollision.FULL_GAME
	checks.blank_buildings_group=scene.get_node("Buildings").get_child_count()==0
	await physics_frame
	var supported:=true
	for position in [Vector3(-120,0,-120),Vector3(-120,0,120),Vector3(120,0,-120),Vector3(120,0,120),Vector3.ZERO]:
		var ray:=PhysicsRayQueryParameters3D.create(position+Vector3.UP*3,position-Vector3.UP*3,1)
		supported=supported and not terrain.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	checks.floor_in_all_regions=supported
	var actor=scene.player
	for i in range(100):
		actor.simulate(Vector2.ZERO,PI,1.0/60.0)
		await physics_frame
	checks.player_lands=actor.grounded and absf(actor.position.y)<0.06
	var start:Vector3=actor.position
	for i in range(80):
		actor.simulate(Vector2(1,0),PI*0.5,1.0/60.0)
		await physics_frame
	checks.player_moves=actor.position.x>start.x+5 and absf(actor.position.y)<0.06
	var peak:=0.0
	for i in range(100):
		actor.simulate(Vector2.ZERO,PI,1.0/60.0,i<3)
		await physics_frame
		peak=maxf(peak,actor.position.y)
	checks.jump_and_land=peak>1.1 and actor.grounded
	# Verify an edit can be saved and reloaded without changing the blank source data.
	var sample:=Vector3(36,0,28)
	terrain.data.set_height(sample,2)
	var region=terrain.data.get_regionp(sample)
	region.set_modified(true)
	var directory:="user://blank-terrain-test"
	DirAccess.make_dir_recursive_absolute(directory)
	terrain.data.save_directory(directory)
	var saved=ResourceLoader.load(directory+"/terrain3d_00_00.res","",ResourceLoader.CACHE_MODE_IGNORE)
	checks.sculpted_height_saved=saved!=null and is_equal_approx(saved.get_height_map().get_pixel(36,28).r,2)
	terrain.data.set_height(sample,0)
	var passed:=checks.values().all(func(v):return bool(v))
	print("BLANK_TERRAIN_TEST ",JSON.stringify({"passed":passed,"checks":checks}))
	quit(0 if passed else 1)
