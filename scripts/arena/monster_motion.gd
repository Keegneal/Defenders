extends RefCounted
## Shared local-space animation tracks for the two unanimated Bestiary rigs.
## Each rig has its own rest axes and limb lengths. Body motion stays visual.
static var _libraries := {}

static func attach(model: Node3D, heavy: bool) -> void:
	var rig := model.get_node("Armature/Skeleton3D") as Skeleton3D
	if not _libraries.has(heavy):
		var library := AnimationLibrary.new()
		library.add_animation("idle", _clip(rig, heavy, "idle", 2.2 if heavy else 1.45))
		library.add_animation("run", _clip(rig, heavy, "run", 0.86 if heavy else 0.50))
		library.add_animation("attack", _clip(rig, heavy, "attack", 1.0 if heavy else 0.58))
		library.add_animation("fall", _clip(rig, heavy, "fall", 0.68 if heavy else 0.46))
		_libraries[heavy] = library
	var player := AnimationPlayer.new()
	model.add_child(player)
	player.add_animation_library("", _libraries[heavy])
	player.play("idle")
	player.advance(0.0)

static func _clip(rig: Skeleton3D, heavy: bool, action: String, duration: float) -> Animation:
	var anim := Animation.new()
	anim.length = duration
	if action in ["idle", "run"]: anim.loop_mode = Animation.LOOP_LINEAR
	var tracks := {}
	var axes := {}
	var rest := {}
	for bone in ["pelvis", "spine_01", "Head", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r"]:
		var index := rig.find_bone(bone)
		var track := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, NodePath("Armature/Skeleton3D:" + bone))
		tracks[bone] = track
		axes[bone] = rig.get_bone_global_rest(rig.get_bone_parent(index)).basis.orthonormalized()
		rest[bone] = rig.get_bone_rest(index).basis.orthonormalized()
	var hips := rig.find_bone("pelvis")
	var offset_track := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(offset_track, ^"Armature/Skeleton3D:pelvis")
	var height := rig.get_bone_global_rest(hips).origin.y
	for frame in range(25):
		var t := frame / 24.0
		var phase := t * TAU
		var walking := action == "run"
		var stride := sin(phase) if walking else 0.0
		var breath := sin(phase) if action == "idle" else 0.0
		var swing := 0.0
		var raise_arm := 0.0
		var fall := 0.0
		if action == "attack":
			raise_arm = smoothstep(0.0, 0.34, t) * (1.0 - smoothstep(0.34, 0.54, t))
			swing = smoothstep(0.34, 0.54, t) * (1.0 - smoothstep(0.62, 1.0, t))
		if action == "fall": fall = smoothstep(0.0, 0.84, t)
		var bob := (0.065 * stride * stride - 0.035) if walking else breath * 0.014
		var shift := Vector3(0.038 * stride, bob - 0.07 * swing - 0.72 * fall, 0.13 * swing - 0.22 * fall)
		var hip_axis: Basis = axes.pelvis
		anim.position_track_insert_key(offset_track, duration * t, rig.get_bone_rest(hips).origin + hip_axis.inverse() * shift * height)
		var pose := {}
		pose.pelvis = Basis(Vector3.RIGHT, -1.36 * fall) * Basis(Vector3.UP, -0.13 * stride)
		var lean := (0.22 if walking and not heavy else 0.08) + 0.24 * swing - 0.18 * raise_arm
		pose.spine_01 = Basis(Vector3.UP, 0.29 * stride - 0.45 * raise_arm + 0.48 * swing) * Basis(Vector3.RIGHT, lean + 0.03 * breath)
		pose.Head = Basis(Vector3.RIGHT, -lean * 0.78) * Basis(Vector3.UP, -0.15 * stride)
		for side in [-1, 1]:
			var suffix := "_l" if side == 1 else "_r"
			var step: float = stride * side
			var lift := maxf(0, cos(phase) * side) if walking else 0.0
			var reach := 0.36 if heavy else 0.64
			var bend := 0.13 + lift * (0.52 if heavy else 0.86) + 0.32 * swing
			pose["thigh" + suffix] = Basis(Vector3.RIGHT, -reach * step - bend * 0.55)
			pose["calf" + suffix] = Basis(Vector3.RIGHT, bend)
			pose["foot" + suffix] = Basis(Vector3.RIGHT, reach * step - bend * 0.45 + 0.24 * lift)
			var pitch := step * reach * 0.78 - 0.14 + breath * 0.04
			if side == -1: pitch += -2.25 * raise_arm - 0.95 * swing
			else: pitch += -0.55 * raise_arm + 0.48 * swing
			pose["upperarm" + suffix] = Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, -side * (1.12 - 0.48 * fall))
			pose["lowerarm" + suffix] = Basis(Vector3.UP, -side * (0.59 + 0.20 * lift - 0.38 * swing))
		for bone in tracks:
			var axis: Basis = axes[bone]
			var local: Basis = axis.inverse() * pose[bone] * axis * rest[bone]
			anim.rotation_track_insert_key(tracks[bone], duration * t, local.get_rotation_quaternion())
	return anim
