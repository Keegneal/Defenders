extends SceneTree
## Retargeting checks: valid bone paths, stable root, and the actual combat selection.
var checks: Dictionary = {}
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var player = load("res://scenes/actors/player.tscn").instantiate()
	root.add_child(player)
	player.set_process(false)
	player.animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var skeleton: Skeleton3D = player.find_children("*", "Skeleton3D", true, false)[0]
	var full: Animation = player.animation.get_animation("One_Hand_Sword_Combo")
	var original = load("res://assets/characters/warrior.gltf").instantiate()
	var original_animation: AnimationPlayer = original.get_node("AnimationPlayer")
	var originals_preserved := true
	for name in original_animation.get_animation_list():
		var expected := original_animation.get_animation(name)
		var actual: Animation = player.animation.get_animation(name)
		originals_preserved = originals_preserved and is_equal_approx(expected.length, actual.length)
		for track in range(expected.get_track_count()):
			var target := actual.find_track(expected.track_get_path(track), expected.track_get_type(track))
			originals_preserved = originals_preserved and target >= 0
			if target < 0: continue
			originals_preserved = originals_preserved and expected.track_get_key_count(track) == actual.track_get_key_count(target)
			for key in range(expected.track_get_key_count(track)):
				# Saved resources and fresh imports can round vector/quaternion components differently.
				var expected_value: Variant = expected.track_get_key_value(track, key)
				var actual_value: Variant = actual.track_get_key_value(target, key)
				var same_value: bool = expected_value.is_equal_approx(actual_value) if expected_value is Vector3 or expected_value is Quaternion else expected_value == actual_value
				originals_preserved = originals_preserved and same_value and expected.track_get_key_time(track, key) == actual.track_get_key_time(target, key)
	checks.original_pack_preserved = originals_preserved
	original.free()
	checks.full_combo_preserved = is_equal_approx(full.length, 136.0 / 30.0)
	var paths_valid := true
	for track in range(full.get_track_count()):
		var path := full.track_get_path(track)
		paths_valid = paths_valid and player.get_node("VisualRoot/Facing/Model").has_node(NodePath(path.get_concatenated_names())) and skeleton.find_bone(path.get_subname(0)) >= 0
	checks.tracks_target_existing_bones = paths_valid
	player.animation.play("One_Hand_Sword_Combo")
	var root_bone := skeleton.find_bone("Root")
	var feet := [skeleton.find_bone("Foot.L"), skeleton.find_bone("Foot.R")]
	var root_center := Vector2.ZERO
	var max_drift := 0.0
	var lowest_foot := 100.0
	var highest_foot := -100.0
	var max_finger_length := 0.0
	for frame in range(137):
		player.animation.seek(float(frame) / 30.0, true)
		skeleton.force_update_all_bone_transforms()
		var root_position := skeleton.get_bone_global_pose(root_bone).origin
		if frame == 0: root_center = Vector2(root_position.x, root_position.z)
		max_drift = maxf(max_drift, root_center.distance_to(Vector2(root_position.x, root_position.z)))
		for foot in feet:
			var height: float = skeleton.get_bone_global_pose(foot).origin.y
			lowest_foot = minf(lowest_foot, height)
			highest_foot = maxf(highest_foot, height)
		# Thumb1 is parented to LowerArm and includes the forearm-length offset.
		for finger in ["Fist1.R", "Fist2.R", "Thumb2.R"]:
			max_finger_length = maxf(max_finger_length, skeleton.get_bone_pose_position(skeleton.find_bone(finger)).length())
	checks.root_motion_removed = max_drift < 0.01 and player.position == Vector3.ZERO
	checks.feet_stay_on_stage = lowest_foot > -0.06 and highest_foot < 0.75
	checks.no_stretched_fingers = max_finger_length < 0.18
	var jump: Animation = player.animation.get_animation("Jump_Up")
	checks.jump_is_non_looping = jump.loop_mode == Animation.LOOP_NONE
	checks.jump_skips_grounded_crouch = is_equal_approx(jump.length, 0.3)
	var jump_root_stable := true
	var jump_rotation_stable := true
	var root_rest_rotation := skeleton.get_bone_rest(root_bone).basis.get_rotation_quaternion()
	var jump_feet_bounded := true
	var jump_gaze_level := true
	player.animation.play("Jump_Up", 0.0)
	for frame in range(19):
		player.animation.seek(float(frame) / 60.0, true)
		skeleton.force_update_all_bone_transforms()
		jump_root_stable = jump_root_stable and skeleton.get_bone_pose_position(root_bone).length() < 0.001
		jump_rotation_stable = jump_rotation_stable and skeleton.get_bone_pose_rotation(root_bone).angle_to(root_rest_rotation) < 0.001
		var gaze := skeleton.get_bone_global_pose(skeleton.find_bone("Head")).basis.z.normalized()
		jump_gaze_level = jump_gaze_level and gaze.z > 0.95 and gaze.y > -0.25
		for foot in feet:
			var height := skeleton.get_bone_global_pose(foot).origin.y
			jump_feet_bounded = jump_feet_bounded and height > -0.06 and height < 0.9
	checks.jump_has_no_extra_root_displacement = jump_root_stable and player.position == Vector3.ZERO
	checks.jump_preserves_facing_without_root_tilt = jump_rotation_stable
	checks.jump_feet_stay_near_body = jump_feet_bounded
	checks.jump_head_looks_ahead = jump_gaze_level
	var combat = load("res://scripts/combat.gd")
	for step in range(2):
		player._attack_animation(step)
		var name := "One_Hand_Slash" if step == 0 else "One_Hand_Backhand"
		checks["combat_selects_new_clip_%d" % step] = str(player.animation.current_animation) == name
		checks["animation_matches_hit_clock_%d" % step] = is_equal_approx(player.animation.get_animation(name).length / combat.ANIMATION_RATE, combat.DURATION)
		# Check the actual attached blade at the opening of each damage window.
		player.animation.advance(0.05) # Complete the 45 ms transition before sampling.
		player.animation.seek((combat.ACTIVE_START[step] + 0.02) * combat.ANIMATION_RATE, true)
		skeleton.force_update_all_bone_transforms()
		var sword: MeshInstance3D = skeleton.get_node("Weapon_R/Warrior_Sword")
		var bounds := sword.get_aabb()
		var tip_vertex := bounds.get_center()
		var longest := bounds.get_longest_axis_index()
		tip_vertex[longest] = bounds.end[longest] if absf(bounds.end[longest]) > absf(bounds.position[longest]) else bounds.position[longest]
		var tip: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Weapon.R")) * sword.transform * tip_vertex
		print("SWORD_CONTACT ", step, " ", tip)
		checks["damage_window_matches_forward_blade_%d" % step] = tip.z > 0.7 and absf(tip.x) < 1.0
	var first: Animation = player.animation.get_animation("One_Hand_Slash")
	var second: Animation = player.animation.get_animation("One_Hand_Backhand")
	var wrist_track := first.find_track("CharacterArmature/Skeleton3D:Fist.R", Animation.TYPE_ROTATION_3D)
	checks.distinct_swing_poses = first.rotation_track_interpolate(wrist_track, 0.4).angle_to(second.rotation_track_interpolate(wrist_track, 0.4)) > 0.1
	var passed := true
	for value in checks.values(): passed = passed and bool(value)
	print("SWORD_ANIMATION_TEST ", JSON.stringify({"passed":passed,"checks":checks,"root_drift":max_drift,"foot_height_range":[lowest_foot,highest_foot],"max_finger_length":max_finger_length}))
	quit(0 if passed else 1)
