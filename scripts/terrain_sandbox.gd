extends Node3D
## F6 walk preview for the blank terrain. The editor scene stays clear for sculpting.
const PLAYER = preload("res://scenes/actors/player.tscn")
var player: CharacterBody3D
var camera_pivot: Node3D
var camera_yaw := 0.0
var camera_pitch := -0.35
var input_source: Callable

func _enter_tree() -> void:
	$Terrain.collision.mode = Terrain3DCollision.FULL_GAME

func _ready() -> void:
	player = PLAYER.instantiate()
	player.name = "PreviewPlayer"
	player.configure(1,"Defender")
	player.position = $Spawn.position
	var height: float = $Terrain.data.get_height(player.position)
	if not is_nan(height): player.position.y = maxf(player.position.y,height+0.15)
	player.respawn_position = player.position
	add_child(player)
	camera_pivot = player.get_node("PlayerCamera")
	player.get_node("PlayerCamera/SpringArm/Camera").current = true
	$Terrain.set_camera(player.get_node("PlayerCamera/SpringArm/Camera"))
	if DisplayServer.get_name()!="headless": Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _physics_process(delta: float) -> void:
	if not player: return
	var command := {"motion":Vector2.ZERO,"jump":false}
	if input_source.is_valid():
		command = input_source.call()
	elif Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		var axis := Input.get_vector("move_left","move_right","move_forward","move_back")
		var world := Basis(Vector3.UP,camera_yaw)*Vector3(axis.x,0,axis.y)
		command = {"motion":Vector2(world.x,world.z),"jump":Input.is_action_pressed("jump")}
	player.simulate(command.motion,wrapf(camera_yaw+PI,-PI,PI),delta,command.get("jump",false))
	# Return to the marker if the player leaves the allocated terrain entirely.
	if is_nan($Terrain.data.get_height(player.position)) and player.position.y < -6:
		player.position = $Spawn.position
		var height: float = $Terrain.data.get_height(player.position)
		if not is_nan(height): player.position.y = maxf(player.position.y,height+0.15)
		player.reset_jump()

func _process(_delta: float) -> void:
	if not player or not camera_pivot: return
	camera_pivot.global_position = player.visual.global_position+Vector3.UP*1.45
	camera_pivot.rotation = Vector3(camera_pitch,camera_yaw,0)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		camera_yaw -= event.relative.x*0.003
		camera_pitch = clampf(camera_pitch-event.relative.y*0.0025,-1.05,-0.12)
