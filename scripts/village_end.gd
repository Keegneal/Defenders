extends "res://scripts/terrain_sandbox.gd"
## F6 offers a walk preview; F5 uses the arena's co-op players and enemy simulation.
func _ready() -> void:
	if get_parent() == get_tree().root:
		camera_yaw = float(get_meta("spawn_camera_yaw", 0.0))
		super._ready()
