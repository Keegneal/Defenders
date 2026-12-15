extends SceneTree

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	var session = root.get_node("Session")
	session.scenario = "trial"
	session.host_local(17961,true)
	session.start_match()
	var a = main.get_node("Arena")
	a.set_physics_process(false)
	var b = a.builder
	var p := Vector3(-32,0,20)
	a.actors[1].position = Vector3(-27,0.05,17)
	for i in range(4): await physics_frame
	var checks := {}
	for kind in ["tar","spikes"]:
		b.select(kind)
		checks[kind+"_ghost"] = b.preview.ghost and b.preview.collision_layer==0
		b.cancel()
		a._now += 0.2
		b._accept(1,kind,p,0,a.round_serial,b.placed.size()+1)
		print(kind," ",b.message)
		for i in range(2): await physics_frame
	if b.placed.size()!=2:
		quit(1)
		return
	var pit = b.placed.values()[0]
	var trap = b.placed.values()[1]
	checks.cost = a.relic_for(1).balance(1)==25
	checks.overlap = not b.validate(1,"spikes",p,0).reason.is_empty() and not b.validate(1,"tar",p,0).reason.is_empty()
	checks.walkable = trap.collision_layer==16 and pit.collision_layer==16
	b._remove_owned(1,str(trap.name),a.round_serial)
	checks.refund = b.placed.size()==1 and a.relic_for(1).balance(1)==45
	a.skip_build()
	b._begin_job(1,"spikes",p,0,"",a.round_serial,3)
	b._advance_jobs(2.0)
	checks.field = b.placed.size()==2 and a.relic_for(1).balance(1)==25
	trap = b.placed.values().back()
	var team := {}
	for i in range(3):
		var e = a.enemies.values()[i]
		e.position = p + Vector3(i-1,0.05,0)
		e.active = true
		e.health = 120
		e.route_points = PackedVector3Array([p + Vector3(0,0,5)])
		e.waypoint = 0
		e.crowd_gap = 0
		e.update_collision()
		team[i] = e
	team[2].position.y += 2
	team[1].species = 2
	b.update_tar(team)
	checks.tar = team[0].in_tar and team[1].in_tar and not team[2].in_tar
	for i in range(2):
		team[i].simulate({},1.0/60,a.objective,10)
		var speed := Vector2(team[i].velocity.x,team[i].velocity.z).length()
		checks["slow"+str(i)] = is_equal_approx(speed,team[i].move_speed*(0.55 if i==0 else 0.775))
	trap.simulate(team,0.01)
	checks.area = team[0].health==55 and team[1].health==55 and team[2].health==120
	trap.simulate(team,2.95)
	checks.reset = trap.shot_serial==1
	trap.simulate(team,0.05)
	checks.rearm = trap.shot_serial==2 and trap.kills==2
	team[2].position = p + Vector3(3,0,0)
	b.update_tar(team)
	checks.leave = not team[2].in_tar
	print("FLOOR_TEST ",checks)
	session.leave("Done")
	for i in range(5): await process_frame
	quit(1 if checks.values().has(false) else 0)
