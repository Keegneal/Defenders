extends Node3D
## F6 animation workbench. Uses the exact Player scene that multiplayer spawns.
@onready var player = $Player
@onready var animation: AnimationPlayer = $Player/VisualRoot/Facing/Model/AnimationPlayer
@onready var clips: OptionButton = $Interface/Panel/Content/Row/Clips
@onready var play_button: Button = $Interface/Panel/Content/Row/Play
@onready var loop_toggle: CheckButton = $Interface/Panel/Content/Row/Loop
@onready var speed: HSlider = $Interface/Panel/Content/Speed
var _names: PackedStringArray
var _selected := ""
var _loop_mode := Animation.LOOP_NONE

func _ready() -> void:
	player.set_process(false)
	player.get_node("VisualRoot/Nameplate").hide()
	_names = animation.get_animation_list()
	var initial := 0
	for index in range(_names.size()):
		clips.add_item(_names[index].split("|")[-1])
		if str(_names[index]) == "One_Hand_Sword_Combo":
			initial = index
	clips.item_selected.connect(_select_clip)
	play_button.pressed.connect(_toggle_play)
	loop_toggle.toggled.connect(_set_loop)
	speed.value_changed.connect(func(value: float): animation.speed_scale = value)
	animation.animation_finished.connect(func(_clip: StringName): play_button.text = "Replay")
	clips.select(initial)
	_select_clip(initial)

func _select_clip(index: int) -> void:
	if not _selected.is_empty():
		animation.get_animation(_selected).loop_mode = _loop_mode
	_selected = _names[index]
	_loop_mode = animation.get_animation(_selected).loop_mode
	_set_loop(loop_toggle.button_pressed)
	animation.play(_selected, 0.1)
	play_button.text = "Pause"

func _set_loop(enabled: bool) -> void:
	if not _selected.is_empty():
		animation.get_animation(_selected).loop_mode = Animation.LOOP_LINEAR if enabled else Animation.LOOP_NONE

func _toggle_play() -> void:
	if animation.is_playing():
		animation.pause()
		play_button.text = "Play"
	else:
		animation.play(_selected)
		play_button.text = "Pause"
