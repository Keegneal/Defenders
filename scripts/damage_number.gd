extends Label3D
## Short-lived presentation; the host has already decided damage.
func _init() -> void:
	name = "DamageNumber"
	pixel_size = 0.006
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	modulate = Color("ffde9b")
	font_size = 64

func _ready() -> void:
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "position:y", position.y + 0.65, 0.45)
	tween.tween_property(self, "modulate:a", 0.0, 0.45)
	tween.chain().tween_callback(queue_free)
