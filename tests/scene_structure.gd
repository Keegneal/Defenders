extends SceneTree
## Verifies the scene refactor preserves reusable instances and session teardown.
var checks: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _snapshot(level: Node) -> Dictionary:
	var data := {}
	for node in level.find_children("*", "Node3D", true, false):
		var props := {"type": node.get_class(), "transform": var_to_str(node.transform)}
		if node is MeshInstance3D and node.mesh is BoxMesh: props.mesh_size = var_to_str(node.mesh.size)
		if node is MeshInstance3D and node.material_override is StandardMaterial3D: props.color = var_to_str(node.material_override.albedo_color)
		if node is CollisionShape3D and node.shape is BoxShape3D: props.collider_size = var_to_str(node.shape.size)
		data[str(level.get_path_to(node))] = props
	return data

func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	# Small fixture keeps this focused regression independent of wave pacing.
	main.get_node("Arena").build_duration = 0.0
	main.get_node("Arena").wave_size = 3
	main.get_node("Arena").enemy_health = 180
	main.get_node("Arena/Courtyard/DefenseCore").max_health = 300
	root.add_child(main)
	current_scene = main
	var session = root.get_node("Session")
	var arena = main.get_node("Arena")
	var ui = main.get_node("Interface")
	checks.main_owns_world_container = arena.scene_file_path.is_empty() and arena.owner == main and arena.get_script().resource_path == "res://scripts/arena.gd"
	checks.menu_and_hud_are_scenes = ui.scene_file_path == "res://scenes/ui/main_menu.tscn" and ui.get_node("Root/HUD").scene_file_path == "res://scenes/ui/hud.tscn"
	var menu_content = ui.get_node("Root/MenuCenter/Screen/Layout/Menu/Content")
	checks.menu_owns_lobby_and_dialog = menu_content.get_node("MainMenu").owner == ui and menu_content.get_node("Lobby").owner == ui and ui.get_node("Root/InviteFriends").owner == ui
	checks.enemies_are_scene_instances = arena.enemies.size() == 3 and arena.enemies.values().all(func(s): return s.scene_file_path == "res://scenes/actors/bean_enemy.tscn" and s.get_node("Collider").owner == s)
	checks.core_and_routes_belong_to_level = arena.objective.owner == arena.get_node("Courtyard") and arena.get_node("Courtyard/Routes").get_children().all(func(p): return p is Path3D and p.owner == arena.get_node("Courtyard"))
	checks.session_is_script_autoload = session.scene_file_path.is_empty() and session.get_script().resource_path == "res://scripts/session.gd"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--baseline="):
			var baseline = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--baseline=")))
			checks.authored_map_preserved = baseline == _snapshot(arena.get_node("Courtyard"))
	var player_scene = load("res://scenes/actors/player.tscn")
	var first = player_scene.instantiate()
	var second = player_scene.instantiate()
	var saved_children: int = first.get_child_count()
	first.configure(1, "First")
	second.configure(2, "Second")
	root.add_child(first)
	root.add_child(second)
	checks.player_does_not_generate_scene_children = first.get_child_count() == saved_children and first.get_node("Collider").owner == first
	checks.player_has_animation_and_camera = first.animation.has_animation("Sword_Attack") and first.get_node("PlayerCamera/SpringArm/Camera") is Camera3D
	checks.camera_belongs_to_player = first.get_node("PlayerCamera").scene_file_path.is_empty() and first.get_node("PlayerCamera/SpringArm/Camera").owner == first
	checks.independent_team_materials = first.get_node("VisualRoot/TeamRing").material_override != second.get_node("VisualRoot/TeamRing").material_override
	checks.independent_animation_players = first.animation != second.animation
	first.set_health(40)
	checks.independent_player_state = second.health == 100 and first.title.text.contains("40")
	first.queue_free()
	second.queue_free()
	await process_frame
	for cycle in range(2):
		session.host_local(7777, true)
		session.start_match()
		var own = arena.actors[1]
		checks["spawned_player_scene_%d" % cycle] = own.scene_file_path == "res://scenes/actors/player.tscn" and arena.player_camera.pivot == own.get_node("PlayerCamera") and arena.player_camera.camera.current
		session.leave("Scene lifecycle check")
		await process_frame
		checks["camera_cleanup_%d" % cycle] = arena.player_camera.pivot == null and arena.player_camera.camera == null and arena.actors.is_empty() and arena.overview.current
	main.queue_free()
	await process_frame
	var preview = load("res://scenes/previews/character_preview.tscn").instantiate()
	root.add_child(preview)
	var preview_clips: PackedStringArray = preview.animation.get_animation_list()
	checks.preview_has_pack_clips = preview.clips.item_count == preview_clips.size() and "Sword_Attack" in preview_clips and "Sword_Cast" in preview_clips and "Jump_Up" in preview_clips and not preview.player.is_processing()
	var sword_index := -1
	for index in range(preview.clips.item_count):
		if preview.clips.get_item_text(index) == "Sword_Attack": sword_index = index
	if sword_index >= 0:
		preview.clips.select(sword_index)
		preview.clips.item_selected.emit(sword_index)
		checks.preview_selects_animation = str(preview.animation.current_animation).ends_with("Sword_Attack")
		preview.play_button.pressed.emit()
		checks.preview_pause = not preview.animation.is_playing()
		preview.play_button.pressed.emit()
		checks.preview_resume = preview.animation.is_playing()
		preview.speed.value = 0.5
		checks.preview_speed = is_equal_approx(preview.animation.speed_scale, 0.5)
		preview.loop_toggle.button_pressed = false
		checks.preview_loop = preview.animation.get_animation(preview._selected).loop_mode == Animation.LOOP_NONE
	var passed := true
	for value in checks.values(): passed = passed and bool(value)
	print("SCENE_TEST ", JSON.stringify({"passed": passed, "checks": checks}))
	quit(0 if passed else 1)
