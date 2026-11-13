extends RefCounted
## One timing definition for the host, local prediction, animation and hit window.
const ATTACK_SPEED := 1.30
const DURATION := 0.52 / ATTACK_SPEED
const ANIMATION_RATE := 1.65 * ATTACK_SPEED
const INPUT_BUFFER := 0.20
const COMBO_RESET := 0.90
const DAMAGE := 30
const REACH := 2.70
const HALF_ARC := 60.0
const ASSIST_REACH := 3.2
const ASSIST_HALF_ARC := 55.0
## Sword hit shove per combo step (m/s, fades at 16 m/s²): ~0.4 m so the follow-up still reaches, then ~1.1 m on the finisher.
const KNOCKBACK := [3.5, 6.0]
const KNOCKBACK_TIME := [0.3, 0.4]
const ACTIVE_START := [0.24 / ATTACK_SPEED, 0.21 / ATTACK_SPEED]
const ACTIVE_END := [0.34 / ATTACK_SPEED, 0.33 / ATTACK_SPEED]

static func forward(yaw: float) -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))

static func aim_yaw(origin: Vector3, desired: float, target: Vector3, target_alive: bool) -> float:
	var offset := target - origin
	offset.y = 0
	if target_alive and offset.length() <= ASSIST_REACH and offset.length_squared() > 0.01:
		if forward(desired).dot(offset.normalized()) >= cos(deg_to_rad(ASSIST_HALF_ARC)):
			return atan2(offset.x, offset.z)
	return wrapf(desired, -PI, PI)
