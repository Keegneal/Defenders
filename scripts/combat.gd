extends RefCounted
## One timing definition for the host, local prediction, animation and hit window.
const DURATION := 0.52
const ANIMATION_RATE := 1.65
const INPUT_BUFFER := 0.20
const COMBO_RESET := 0.90
const DAMAGE := 30
const REACH := 2.70
const HALF_ARC := 60.0
const ASSIST_REACH := 3.2
const ASSIST_HALF_ARC := 55.0
const ACTIVE_START := [0.24, 0.21]
const ACTIVE_END := [0.34, 0.33]

static func forward(yaw: float) -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))

static func aim_yaw(origin: Vector3, desired: float, target: Vector3, target_alive: bool) -> float:
	var offset := target - origin
	offset.y = 0
	if target_alive and offset.length() <= ASSIST_REACH and offset.length_squared() > 0.01:
		if forward(desired).dot(offset.normalized()) >= cos(deg_to_rad(ASSIST_HALF_ARC)):
			return atan2(offset.x, offset.z)
	return wrapf(desired, -PI, PI)
