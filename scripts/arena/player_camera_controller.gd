class_name PlayerCameraController
extends Node
## Binds the local player's authored camera and controls its view.

const FOLLOW_OFFSET := Vector3(0, 1.45, 0)

var camera: Camera3D
var pivot: Node3D
var yaw := 0.0
var pitch := -0.4

func attach(actor: CharacterBody3D) -> void:
	if not actor: return
	pivot = actor.get_node("PlayerCamera")
	camera = pivot.get_node("SpringArm/Camera")
	snap(actor)
	camera.current = true

func detach() -> void:
	camera = null
	pivot = null

func snap(actor: CharacterBody3D) -> void:
	if actor and pivot:
		pivot.global_position = actor.visual.global_position + FOLLOW_OFFSET

func follow(actor: CharacterBody3D, delta: float) -> void:
	if not pivot: return
	if actor:
		var target: Vector3 = actor.visual.global_position + FOLLOW_OFFSET
		pivot.global_position = pivot.global_position.lerp(target, 1.0 - exp(-16.0 * delta))
	pivot.rotation = Vector3(pitch, yaw, 0)

func capture() -> void:
	if DisplayServer.get_name() != "headless": Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func release() -> void:
	if DisplayServer.get_name() != "headless": Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func handle_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and event is InputEventMouseMotion:
		yaw -= event.relative.x * 0.003
		pitch = clampf(pitch - event.relative.y * 0.0025, -0.95, -0.12)
