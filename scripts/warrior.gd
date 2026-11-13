extends CharacterBody3D
## A character's simulation and presentation; never decides damage itself.
const SPEED := 5.0
## Run clip playback rate; above 1 so the stride keeps up with SPEED and movement feels snappy.
const RUN_ANIMATION_SPEED := 1.3
const Combat = preload("res://scripts/combat.gd")
const GRAVITY := 24.0
const COYOTE_TIME := 0.10
const JUMP_BUFFER := 0.12
## Sanguine Charge (Shift): a predicted forward dash through enemies. The relic resolves its hits.
const CHARGE_SPEED := 18.0
const CHARGE_TIME := 0.5 # about 9 m, ending in a slam (blood_relic.gd)
const CHARGE_COOLDOWN := 8.0
@export_range(1.0, 20.0) var jump_speed := 8.0

var grounded := false
var charge_left := 0.0
var charge_cooldown := 0.0
var charge_yaw := 0.0
var charge_serial := 0
var _charge_held := false
var _jump_held := false
var _coyote_left := 0.0
var _jump_buffer_left := 0.0

var peer_id := 0
var spawn_slot := 0
var stats := PlayerStats.new()
var health := PlayerStats.KNIGHT_HEALTH
var facing := 0.0
var respawn_position := Vector3(0, 0.1, 6)
var cast_serial := 0
var cast_remaining := 0.0
var cast_yaw := 0.0
var attack_serial := 0
var attack_step := 0
var attack_request := 0
var attack_remaining := 0.0
var attack_yaw := 0.0
var _predicted_request := 0
var _hit_pause := 0.0
var acknowledged := -1
var visual: Node3D
var pivot: Node3D
var animation: AnimationPlayer
var title: Label3D
var _clips: Dictionary = {}
var _action_time := 0.0
var _target_position := Vector3.ZERO
var _target_facing := 0.0
var _remote := false
var _display_name := "Defender"
var _previous_position := Vector3.ZERO
var _current_position := Vector3.ZERO
var _prediction_offset := Vector3.ZERO

func stop_actions() -> void:
	attack_remaining = 0.0
	_action_time = 0.0
	_hit_pause = 0.0
	_jump_buffer_left = 0.0
	animation.speed_scale = 1.0

func jump_held() -> bool:
	return _jump_held

func _ready() -> void:
	visual = $VisualRoot
	pivot = $VisualRoot/Facing
	animation = $VisualRoot/Facing/Model/AnimationPlayer
	title = $VisualRoot/Nameplate
	for clip in animation.get_animation_list():
		var short_name: String = str(clip).split("|")[-1]
		_clips[short_name] = clip
		if short_name.begins_with("Idle") or short_name.begins_with("Run") or short_name == "Walk":
			animation.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var ring := $VisualRoot/TeamRing as MeshInstance3D
	var material := ring.material_override as StandardMaterial3D
	material.albedo_color = Color("e6b86b") if peer_id == 1 else Color("64d7cf")
	material.emission = material.albedo_color
	_update_title()
	_play("Idle_Weapon")
	_reset_render_history()

func _reset_render_history() -> void:
	_previous_position = position
	_current_position = position

func _physics_process(_delta: float) -> void:
	# Runs after Arena's simulation and all prediction replays, once per tick.
	# Replay steps must never become separate presentation samples.
	if _remote: return
	if _current_position.distance_to(position) > 2.0:
		_reset_render_history()
	else:
		_previous_position = _current_position
		_current_position = position

func configure(id: int, display_name: String) -> void:
	peer_id = id
	_display_name = display_name
	if title:
		_update_title()

func _update_title() -> void:
	title.visible = peer_id != multiplayer.get_unique_id()
	title.text = "%s  •  %d" % [_display_name, health]
	title.modulate = Color("f0d5a5") if peer_id == 1 else Color("a1e9e2")

func simulate(motion: Vector2, yaw: float, delta: float, jump: bool = false, charge: bool = false) -> void:
	var charge_pressed := charge and not _charge_held
	_charge_held = charge
	charge_cooldown = maxf(0.0, charge_cooldown - delta)
	var jump_pressed := jump and not _jump_held
	_jump_held = jump
	_coyote_left = COYOTE_TIME if grounded else maxf(0.0, _coyote_left - delta)
	_jump_buffer_left = JUMP_BUFFER if jump_pressed else maxf(0.0, _jump_buffer_left - delta)
	if health <= 0:
		motion = Vector2.ZERO
		_jump_buffer_left = 0.0
	var casting := cast_remaining>0 and health>0
	cast_remaining=maxf(0,cast_remaining-delta)
	if casting:
		motion=Vector2.ZERO
		yaw=cast_yaw
		_jump_buffer_left=0
	if charge_pressed and charge_cooldown <= 0.0 and health > 0 and not casting:
		charge_left = CHARGE_TIME
		charge_cooldown = CHARGE_COOLDOWN
		charge_yaw = yaw
		charge_serial += 1
		attack_remaining = 0.0
	var charging := charge_left > 0.0 and health > 0
	charge_left = maxf(0.0, charge_left - delta)
	var phase := Combat.DURATION - attack_remaining
	var swinging := attack_remaining > 0.0 and health > 0
	attack_remaining = maxf(0.0, attack_remaining - delta)
	if swinging:
		yaw = attack_yaw
		motion *= 0.25 if attack_remaining > 0.13 / Combat.ATTACK_SPEED else 0.65
	elif motion.dot(Vector2(sin(yaw), cos(yaw))) < -0.1:
		motion *= 0.65
	facing = yaw
	velocity.x = motion.x * SPEED
	velocity.z = motion.y * SPEED
	# A small collision-aware step gives the swing weight without skating at run speed.
	if swinging and phase >= 0.07 / Combat.ATTACK_SPEED and phase < 0.19 / Combat.ATTACK_SPEED:
		var step: Vector3 = Combat.forward(attack_yaw) * 1.5
		velocity.x += step.x
		velocity.z += step.z
	if charging:
		# Pass through enemies (layer 3) but not walls or defenses.
		var dash: Vector3 = Combat.forward(charge_yaw) * CHARGE_SPEED
		velocity.x = dash.x
		velocity.z = dash.z
		facing = charge_yaw
		_jump_buffer_left = 0.0
	collision_mask = 1 if charging else 5
	velocity.y = -0.5 if grounded else maxf(velocity.y - GRAVITY * delta, -30.0)
	if _jump_buffer_left > 0.0 and _coyote_left > 0.0:
		velocity.y = jump_speed
		_jump_buffer_left = 0.0
		_coyote_left = 0.0
	move_and_slide()
	grounded = is_on_floor()
	if position.y < respawn_position.y - 25.0:
		position = respawn_position
		reset_jump()
	_remote = false

func reset_jump() -> void:
	velocity.y = 0.0
	grounded = false
	_jump_held = false
	_coyote_left = 0.0
	_jump_buffer_left = 0.0

func charge_state() -> Dictionary:
	return {"left": charge_left, "cooldown": charge_cooldown, "yaw": charge_yaw, "serial": charge_serial, "held": _charge_held}

func _restore_charge(state: Dictionary) -> void:
	if state.is_empty(): return
	charge_left = float(state.left)
	charge_cooldown = float(state.cooldown)
	charge_yaw = float(state.yaw)
	charge_serial = int(state.serial)
	_charge_held = bool(state.held)

func jump_state() -> Dictionary:
	return {"grounded": grounded, "held": _jump_held, "coyote": _coyote_left, "buffer": _jump_buffer_left}

func _restore_jump(state: Dictionary) -> void:
	grounded = state.grounded
	_jump_held = state.held
	_coyote_left = state.coyote
	_jump_buffer_left = state.buffer

func _process(delta: float) -> void:
	if not visual:
		return
	if _remote:
		position = position.lerp(_target_position, 1.0 - exp(-18.0 * delta))
		facing = lerp_angle(facing, _target_facing, 1.0 - exp(-18.0 * delta))
	_prediction_offset = _prediction_offset.lerp(Vector3.ZERO, 1.0 - exp(-16.0 * delta))
	if _remote:
		visual.position = Vector3.ZERO
	elif _current_position.distance_to(position) > 2.0:
		# Snap presentation with respawns/teleports instead of sweeping across the map.
		_reset_render_history()
		_prediction_offset = Vector3.ZERO
		visual.position = Vector3.ZERO
	else:
		var rendered := _previous_position.lerp(_current_position, Engine.get_physics_interpolation_fraction())
		visual.position = rendered - position + _prediction_offset
	pivot.rotation.y = lerp_angle(pivot.rotation.y, facing, 1.0 - exp(-35.0 * delta))
	if charge_left <= 0.0 and _hit_pause <= 0.0 and animation and animation.speed_scale == 2.0:
		animation.speed_scale = 1.0
	if _remote: charge_left = maxf(0.0, charge_left - delta)
	if _hit_pause > 0.0:
		_hit_pause = maxf(0.0, _hit_pause - delta)
		if animation:
			animation.speed_scale = 0.0 if _hit_pause > 0.0 else 1.0
	else:
		_action_time = maxf(0.0, _action_time - delta)
	if health <= 0:
		_play("Death", 0.1)
	elif charge_left > 0.0:
		_play("Run_Weapon", 0.05, RUN_ANIMATION_SPEED)
		animation.speed_scale = 2.0
	elif _action_time <= 0.0:
		var moving := Vector2(velocity.x, velocity.z)
		if not grounded:
			_play_jump()
		elif moving.length() <= 0.25:
			_play("Idle_Weapon")
		elif moving.dot(Vector2(sin(facing), cos(facing))) < -0.1:
			_play("Walk", 0.12, -1.5)
		else:
			_play("Run_Weapon", 0.1, RUN_ANIMATION_SPEED)

func _play(clip: String, blend: float = 0.15, speed: float = 1.0) -> void:
	if animation == null:
		return
	var key: String = str(_clips.get(clip, _clips.get("Idle", "")))
	if not key.is_empty() and str(animation.current_animation) != key:
		animation.play(key, blend, speed)

func _play_jump() -> void:
	if not _clips.has("Jump_Up"):
		_play("Idle_Weapon", 0.08)
		return
	var key: String = str(_clips["Jump_Up"])
	# Non-looping clips clear current_animation when finished, but keep their pose.
	if str(animation.assigned_animation) == key: return
	_play("Jump_Up", 0.06)
	# Enter at the current flight phase after attacks or a remote snapshot.
	# Falling off a ledge uses the tucked pose without replaying a takeoff.
	var age := maxf(0.0, (jump_speed - velocity.y) / GRAVITY)
	animation.seek(minf(age, animation.get_animation(key).length), true)

func predict_attack(request: int, step: int, yaw: float) -> void:
	if health <= 0 or cast_remaining>0:
		return
	_predicted_request = request
	attack_step = step
	attack_yaw = yaw
	attack_remaining = Combat.DURATION
	facing = yaw
	_attack_animation(step)

func replay_attack(command: Dictionary) -> void:
	# Physics only. Reconciliation must not restart an already playing animation.
	if command.is_empty() or health <= 0 or cast_remaining>0 or int(command.request) <= attack_request:
		return
	attack_request = int(command.request)
	attack_step = int(command.step)
	attack_yaw = float(command.predicted_yaw)
	attack_remaining = Combat.DURATION
	facing = attack_yaw

func simulate_command(command: Dictionary, delta: float, allow_input: bool = true) -> void:
	if allow_input: replay_attack(command.get("attack", {}))
	simulate(command.motion if allow_input else Vector2.ZERO, command.yaw, delta, allow_input and command.get("jump", false), allow_input and command.get("charge", false))

func _attack_animation(step: int, age: float = 0.0) -> void:
	_action_time = maxf(0.0, Combat.DURATION - age)
	_hit_pause = 0.0
	var clip := "One_Hand_Slash" if step == 0 else "One_Hand_Backhand"
	if not _clips.has(clip):
		clip = "Sword_Attack" if step == 0 else "Sword_Attack2"
	if animation:
		animation.speed_scale = 1.0
		animation.play(_clips.get(clip, ""), 0.045, Combat.ANIMATION_RATE)
		if age > 0.05:
			animation.seek(age * Combat.ANIMATION_RATE, true)

func show_attack(serial: int, step: int = 0, request: int = 0, age: float = 0.0) -> void:
	if serial <= attack_serial or health <= 0:
		return
	attack_serial = serial
	if _predicted_request > 0 and request > 0 and request < _predicted_request:
		return # This acknowledgement belongs to the previous swing, not the one on screen.
	attack_step = step
	attack_request = request
	if request > 0 and request == _predicted_request:
		_predicted_request = 0 # Acknowledged: don't restart the locally predicted swing.
		return
	if age < Combat.DURATION:
		_attack_animation(step, age)

func show_cast(serial: int, yaw: float, remaining: float) -> void:
	if serial<=cast_serial or health<=0: return
	cast_serial=serial
	cast_yaw=yaw
	cast_remaining=remaining
	if remaining<=0: return
	attack_remaining=0
	_predicted_request=0
	facing=yaw
	_action_time=remaining
	_hit_pause=0
	animation.speed_scale=1.0
	animation.play(_clips.get("Sword_Cast",""),0.08,1.4)
	animation.seek(maxf(0,(2.9666667/1.4-remaining)*1.4),true)

func show_hit_stop() -> void:
	# Presentation only: never pause the network or authoritative physics clock.
	_hit_pause = 0.045

func set_health(value: int) -> void:
	var before := health
	health = clampi(value, 0, stats.max_health)
	if title:
		_update_title()
	if health < before and health > 0 and _action_time <= 0.0:
		_action_time = 0.35
		_play("RecieveHit", 0.05)
	if health<=0: cast_remaining=0
	if before == 0 and health > 0:
		cast_remaining=0
		reset_jump()
		attack_remaining = 0.0
		_predicted_request = 0
		_action_time = 0.0
		_play("Idle_Weapon", 0.1)

func remote_state(state: Dictionary) -> void:
	_remote = true
	_target_position = state.p
	_target_facing = state.y
	velocity = state.v
	set_health(state.hp)
	_restore_jump(state.jump)
	_restore_charge(state.get("charge", {}))
	attack_yaw = state.attack_yaw
	attack_remaining = state.attack_left
	show_attack(state.attack, state.attack_step, state.attack_request, Combat.DURATION - state.attack_left)

func reset_for_round(spawn: Vector3) -> void:
	cast_remaining=0
	cast_serial=0
	charge_left = 0.0
	charge_cooldown = 0.0
	_charge_held = false
	collision_mask = 5
	position = spawn
	velocity = Vector3.ZERO
	reset_jump()
	facing = PI
	attack_remaining = 0.0
	_predicted_request = 0
	_action_time = 0.0
	_hit_pause = 0.0
	_prediction_offset = Vector3.ZERO
	visual.position = Vector3.ZERO
	pivot.rotation.y = facing
	animation.speed_scale = 1.0
	set_health(stats.max_health)
	_play("Idle_Weapon", 0.1)
	_reset_render_history()

func correct_prediction(state: Dictionary, pending: Array, allow_input: bool = true, queued_attack: Dictionary = {}) -> void:
	var old := position
	position = state.p
	velocity = state.v
	facing = state.y
	set_health(state.hp)
	_restore_jump(state.jump)
	_restore_charge(state.get("charge", {}))
	show_attack(state.attack, state.attack_step, state.attack_request, Combat.DURATION - state.attack_left)
	attack_yaw = state.attack_yaw
	attack_remaining = state.attack_left
	attack_request = state.attack_request
	attack_step = state.attack_step
	acknowledged = state.ack
	for command in pending:
		simulate_command(command, 1.0 / 60.0, allow_input)
	if allow_input: replay_attack(queued_attack)
	if old.distance_to(position) < 2.0:
		var correction := position - old
		# Translate the interpolation history with the simulation correction, then
		# cancel it once in presentation. Otherwise each snapshot causes a one-frame hop.
		_previous_position += correction
		_current_position += correction
		_prediction_offset -= correction
	else:
		_reset_render_history()
		_prediction_offset = Vector3.ZERO
		visual.position = Vector3.ZERO
