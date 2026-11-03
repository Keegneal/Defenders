extends SceneTree
## Focused real-scene placement, collision, enemy blocking and projectile check.
var checks:={}
var arena:Node
var builder:Node
var session:Node
var actor:CharacterBody3D
var request:=0
func _initialize() -> void:call_deferred("_run")
func place(kind: String,p: Vector3,yaw: float=0.0) -> void:
	request+=1
	arena._now+=0.2
	builder._accept(1,kind,p,yaw,arena.round_serial,request)
func _run() -> void:
	Engine.physics_ticks_per_second=240
	Engine.time_scale=4
	var main=load("res://scenes/main.tscn").instantiate()
	main.get_node("Arena").wave_count = 1 # Focused single-wave fixture.
	main.get_node("Arena").scale_with_players = false
	root.add_child(main)
	current_scene=main
	arena=main.get_node("Arena")
	builder=arena.builder
	session=root.get_node("Session")
	session.host_local(7777,true)
	session.start_match()
	arena.set_physics_process(false)
	builder.set_process(false)
	actor=arena.actors[1]
	actor.position=Vector3(-27,0.05,17)
	for i in range(3):await physics_frame
	place("barricade",Vector3(-32,0,20))
	checks.place_barricade=builder.placed.size()==1
	if builder.placed.is_empty():
		print("PLACEMENT_FAILED ",builder.message)
		quit(1)
		return
	var barricade=builder.placed.values()[0]
	place("ballista",Vector3(-32,0,20))
	checks.reject_overlap=builder.placed.size()==1
	place("ballista",Vector3(70,0,70))
	checks.reject_distance=builder.placed.size()==1
	place("unknown",Vector3(-32,0,14))
	checks.reject_unknown=builder.placed.size()==1
	place("ballista",Vector3(-32,NAN,14))
	checks.reject_nonfinite=builder.placed.size()==1
	builder._accept(1,"ballista",Vector3(-32,0,14),0,arena.round_serial-1,request+1)
	checks.reject_old_round=builder.placed.size()==1
	place("barricade",actor.position)
	checks.reject_player_overlap=builder.placed.size()==1
	# Actual collision must stop a walking player at the barricade.
	actor.position=Vector3(-32,0.05,17)
	actor.velocity=Vector3.ZERO
	actor.reset_jump()
	for tick in range(100):
		actor.simulate(Vector2(0,1),0,1.0/60)
		await physics_frame
	checks.player_collision=actor.position.z<19.3 and actor.position.z>18.5
	actor.position=Vector3(-27,0.05,17)
	# An enemy that reaches the barrier attacks it, destroys it, then advances.
	var enemy=arena.enemies["SentinelWest"]
	enemy.active=true
	enemy._update_collision()
	enemy.global_position=Vector3(-32,0.05,22)
	enemy.route_points=PackedVector3Array([Vector3(-32,0,14)])
	enemy.waypoint=0
	barricade.health=20
	arena._begin_wave()
	var barricade_id:=str(barricade.name)
	var saw_damage:=false
	for tick in range(300):
		enemy.simulate({},1.0/60,arena.objective,100)
		if builder.placed.has(barricade_id):saw_damage=saw_damage or barricade.health<20
		builder.simulate(1.0/60)
		await physics_frame
	checks.enemy_attacks_barrier=saw_damage
	checks.destroyed_barrier_removed=builder.placed.is_empty()
	checks.enemy_continues_after_break=enemy.position.z<18
	enemy.active=false
	enemy._update_collision()
	# This focused interaction fixture controls phases directly; bean_wave.gd
	# verifies the real timed transition and full wave.
	arena.round_state="building"
	actor.position=Vector3(-27,0.05,17)
	for i in range(3):await physics_frame
	place("barricade",Vector3(-32,0,20))
	place("ballista",Vector3(-32,0,14))
	checks.place_ballista=builder.placed.size()==2
	print("PLACEMENT_STAGE ",JSON.stringify(checks)," message=",builder.message)
	var ballista:Node
	for defense in builder.placed.values():
		if defense.kind=="ballista":ballista=defense
	if ballista:
		arena._begin_wave()
		enemy.health=enemy.max_health
		enemy.cooldown=0
		enemy.active=true
		enemy._update_collision()
		enemy.global_position=Vector3(-32,0.05,24)
		enemy.route_points=PackedVector3Array([Vector3(-32,0,12)])
		enemy.waypoint=0
		var saw_bolt:=false
		for tick in range(600):
			enemy.simulate({},1.0/60,arena.objective,100)
			builder.simulate(1.0/60)
			saw_bolt=saw_bolt or ballista._bolt_active
			await physics_frame
			if enemy.health<=0:break
		checks.ballista_fires=ballista.shot_serial>=1 and saw_bolt
		checks.projectiles_kill_enemy=enemy.health==0
		checks.barrier_holds=builder.placed.size()==2
		# Rear arc and world obstruction must prevent fire.
		enemy.health=enemy.max_health
		enemy.active=true
		enemy._update_collision()
		enemy.position=ballista.position-Vector3(0,0,5)
		ballista._cooldown=0
		ballista._bolt_active=false
		var before:int=ballista.shot_serial
		builder.simulate(1.0/60)
		checks.ballista_respects_arc=ballista.shot_serial==before
		enemy.position=ballista.position+Vector3(0,0,ballista.attack_range+5)
		builder.simulate(1.0/60)
		checks.ballista_respects_range=ballista.shot_serial==before
		var wall:=StaticBody3D.new()
		var collision:=CollisionShape3D.new()
		var shape:=BoxShape3D.new()
		shape.size=Vector3(5,4,0.4)
		collision.shape=shape
		wall.add_child(collision)
		root.add_child(wall)
		wall.global_position=ballista.global_position+Vector3(0,2,3)
		enemy.global_position=ballista.global_position+Vector3(0,0,8)
		for i in range(3):await physics_frame
		builder.simulate(1.0/60)
		checks.ballista_cannot_shoot_through_walls=ballista.shot_serial==before
		wall.queue_free()
		arena.round_state="building"
		builder._remove_owned(999,str(ballista.name),arena.round_serial)
		checks.ownership_enforced=builder.placed.size()==2
		builder._remove_owned(1,str(ballista.name),arena.round_serial)
		checks.reclaim_own_defense=builder.placed.size()==1
	builder.select("ballista")
	checks.preview_has_no_collision=builder.preview!=null and builder.preview.collision_layer==0
	builder.cancel()
	checks.cancel_restores_combat=not builder.is_building()
	arena._start_round()
	checks.round_restart_clears=builder.placed.is_empty()
	session.leave("Placement check complete")
	checks.leave_cleans_up=builder.placed.is_empty() and not builder.is_building()
	var passed:bool=checks.values().all(func(value):return bool(value))
	print("DEFENSE_PLACEMENT_TEST ",JSON.stringify({"passed":passed,"checks":checks}))
	quit(0 if passed else 1)
