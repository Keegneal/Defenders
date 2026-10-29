extends SceneTree
const OUTPUT := "res://assets/animations/player_animations.tres"
var source: Dictionary
var casting := false

func _initialize() -> void:
	call_deferred("_run")

func _matrix(values: Array) -> Transform3D:
	var transform := Transform3D(
		Basis(Vector3(values[0], values[4], values[8]), Vector3(values[1], values[5], values[9]), Vector3(values[2], values[6], values[10])),
		Vector3(values[3], values[7], values[11]))
	# Blender Z-up to glTF/Godot Y-up: (x,y,z) -> (x,z,-y).
	var conversion := Transform3D(Basis(Vector3.RIGHT, Vector3(0, 0, -1), Vector3.UP), Vector3.ZERO)
	transform = conversion * transform * conversion.affine_inverse()
	transform.basis = transform.basis.orthonormalized()
	return transform

func _run() -> void:
	casting = "--casting" in OS.get_cmdline_user_args()
	source = JSON.parse_string(FileAccess.get_file_as_string("res://assets/animations/source/sword_cast.json" if casting else "res://assets/animations/source/one_hand_sword_combo.json"))
	var model = load("res://assets/characters/warrior.gltf").instantiate()
	root.add_child(model)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var animator: AnimationPlayer = model.get_node("AnimationPlayer")
	animator.stop()
	var library := load(OUTPUT).duplicate(true) as AnimationLibrary if casting else AnimationLibrary.new()
	for clip in ([] if casting else animator.get_animation_list()):
		var animation: Animation = animator.get_animation(clip).duplicate(true)
		_complete_pose_tracks(animation, model, skeleton)
		library.add_animation(clip, animation)
	if not casting and FileAccess.file_exists(OUTPUT):
		var previous := load(OUTPUT) as AnimationLibrary
		for name in ["Sword_Cast","Sword_Cast_Source"]:
			if previous.has_animation(name): library.add_animation(name,previous.get_animation(name).duplicate(true))
	var clip := Animation.new()
	clip.length = source.length
	clip.step = 1.0 / float(source.fps)
	var skeleton_transform: Transform3D = model.global_transform.affine_inverse() * skeleton.global_transform
	var rests: Array[Transform3D] = []
	var source_rests: Dictionary = {}
	var tracks: Array = []
	var bind_rests: Dictionary = {}
	# The glTF's default node pose is armed idle, while the skin binds use T-pose.
	# Transfer from the inverse bind matrices to avoid baking that idle pose twice.
	var mesh: MeshInstance3D = skeleton.get_node("Warrior_Body")
	var skin := mesh.skin
	for bind in range(skin.get_bind_count()):
		var bind_name := str(skin.get_bind_name(bind))
		var bind_bone := skin.get_bind_bone(bind)
		if bind_name.is_empty() and bind_bone >= 0: bind_name = skeleton.get_bone_name(bind_bone)
		bind_rests[bind_name] = skeleton_transform * skin.get_bind_pose(bind).affine_inverse()
	print("BIND_NAMES ", bind_rests.keys())
	for bone in range(skeleton.get_bone_count()):
		var bone_name := skeleton.get_bone_name(bone)
		rests.append(bind_rests.get(bone_name, skeleton_transform * skeleton.get_bone_global_rest(bone)))
		if source.rest.has(bone_name): source_rests[bone_name] = _matrix(source.rest[bone_name]).affine_inverse()
		var bone_tracks: Array[int] = []
		for type in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
			var track := clip.add_track(type)
			clip.track_set_path(track, NodePath(str(model.get_path_to(skeleton)) + ":" + bone_name))
			bone_tracks.append(track)
		tracks.append(bone_tracks)
	for frame in source.frames:
		var global_poses: Array[Transform3D] = []
		for bone in range(skeleton.get_bone_count()):
			var bone_name := skeleton.get_bone_name(bone)
			if source_rests.has(bone_name):
				global_poses.append(_matrix(frame.bones[bone_name]) * source_rests[bone_name] * rests[bone])
			else:
				# Unanimated pole controls follow the root; they do not affect the skinned mesh.
				global_poses.append(skeleton_transform * skeleton.get_bone_global_rest(bone))
		for bone in range(skeleton.get_bone_count()):
			var parent := skeleton.get_bone_parent(bone)
			var parent_pose := global_poses[parent] if parent >= 0 else skeleton_transform
			var local_pose := parent_pose.affine_inverse() * global_poses[bone]
			clip.position_track_insert_key(tracks[bone][0], frame.time, local_pose.origin)
			clip.rotation_track_insert_key(tracks[bone][1], frame.time, local_pose.basis.get_rotation_quaternion().normalized())
			clip.scale_track_insert_key(tracks[bone][2], frame.time, Vector3.ONE)
	if casting:
		for name in ["Sword_Cast","Sword_Cast_Source"]:
			if library.has_animation(name): library.remove_animation(name)
		library.add_animation("Sword_Cast_Source",clip)
		library.add_animation("Sword_Cast",_cast_gameplay(clip))
	else:
		library.add_animation("One_Hand_Sword_Combo", clip)
		library.add_animation("One_Hand_Slash", _cut(clip, 21.0 / 30.0, 45.0 / 30.0))
		library.add_animation("One_Hand_Backhand", _cut(clip, 51.0 / 30.0, 75.0 / 30.0))
	print("SKELETON ", model.get_path_to(skeleton), " BONE_COUNT ", skeleton.get_bone_count(), " CLIPS ", library.get_animation_list())
	print("ORIGINAL_TRACK ", animator.get_animation("Sword_Attack").track_get_path(0))
	assert(ResourceSaver.save(library, OUTPUT) == OK)
	print("SWORD_LIBRARY_SAVED ", OUTPUT)
	quit()

func _complete_pose_tracks(animation: Animation, model: Node, skeleton: Skeleton3D) -> void:
	# The importer removes constant tracks. A clip that omits Root leaves the
	# preceding Mixamo rotation/translation active, including during locomotion.
	# Explicit rest keys make each animation a complete pose while retaining
	# every authored key from the pack.
	for bone in range(skeleton.get_bone_count()):
		var path := NodePath(str(model.get_path_to(skeleton)) + ":" + skeleton.get_bone_name(bone))
		var rest := skeleton.get_bone_rest(bone)
		for type in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
			if animation.find_track(path, type) >= 0: continue
			var track := animation.add_track(type)
			animation.track_set_path(track, path)
			match type:
				Animation.TYPE_POSITION_3D: animation.position_track_insert_key(track, 0.0, rest.origin)
				Animation.TYPE_ROTATION_3D: animation.rotation_track_insert_key(track, 0.0, rest.basis.get_rotation_quaternion())
				Animation.TYPE_SCALE_3D: animation.scale_track_insert_key(track, 0.0, rest.basis.get_scale())

func _cut(full: Animation, start: float, end: float) -> Animation:
	var cut := Animation.new()
	var combat = load("res://scripts/combat.gd")
	cut.length = combat.DURATION * combat.ANIMATION_RATE
	cut.step = 1.0 / float(source.fps)
	var intervals := roundi((end - start) * float(source.fps))
	for track in range(full.get_track_count()):
		var type := full.track_get_type(track)
		var added := cut.add_track(type)
		cut.track_set_path(added, full.track_get_path(track))
		for key in range(intervals + 1):
			var fraction := float(key) / float(intervals)
			var sample := lerpf(start, end, fraction)
			var time := fraction * cut.length
			match type:
				Animation.TYPE_POSITION_3D: cut.position_track_insert_key(added, time, full.position_track_interpolate(track, sample))
				Animation.TYPE_ROTATION_3D: cut.rotation_track_insert_key(added, time, full.rotation_track_interpolate(track, sample))
				Animation.TYPE_SCALE_3D: cut.scale_track_insert_key(added, time, full.scale_track_interpolate(track, sample))
	return cut

func _cast_gameplay(full: Animation) -> Animation:
	# The source puts the sword hand below ground after the strike. Hold the
	# last grounded contact pose, then blend into recovery without that plunge.
	var clip := full.duplicate(true) as Animation
	var contact := 50.0/30.0
	var recovery := 82.0/30.0
	for track in range(clip.get_track_count()):
		for key in range(clip.track_get_key_count(track)):
			var time := clip.track_get_key_time(track,key)
			if time<=contact or time>=recovery: continue
			var weight := smoothstep(2.45,recovery,time)
			match clip.track_get_type(track):
				Animation.TYPE_POSITION_3D: clip.track_set_key_value(track,key,full.position_track_interpolate(track,contact).lerp(full.position_track_interpolate(track,recovery),weight))
				Animation.TYPE_ROTATION_3D: clip.track_set_key_value(track,key,full.rotation_track_interpolate(track,contact).slerp(full.rotation_track_interpolate(track,recovery),weight))
				Animation.TYPE_SCALE_3D: clip.track_set_key_value(track,key,Vector3.ONE)
	return clip
