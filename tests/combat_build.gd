extends SceneTree

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	var session = root.get_node("Session")
	session.scenario = "trial"
	session.host_local(17955, true)
	session.start_match()
	var a = main.get_node("Arena")
	a.set_physics_process(false)
	var b = a.builder
	b.set_process(false)
	var hero = a.actors[1]
	hero.position = Vector3(-27,0.05,17)
	var purse = a.relic_for(1)
	var p := Vector3(-32,0,20)
	var q := Vector3(-32,0,14)
	for i in range(4): await physics_frame
	a.skip_build()
	var epoch: int = a.round_serial
	var checks := {}
	b.select("barricade")
	b.placement_reason = ""
	b.candidate = p
	b.place_local()
	b._advance_jobs(1.5)
	checks.pending = b.working and b.placed.is_empty() and purse.balance(1)==60
	b.cancel()
	b._advance_jobs(1.0)
	checks.cancel = b.jobs.is_empty() and b.placed.is_empty() and purse.balance(1)==60
	b._begin_job(1,"barricade",p,0,"",epoch,2)
	a._on_enemy_struck(hero,5)
	b._advance_jobs(2.0)
	checks.damage = b.placed.is_empty() and purse.balance(1)==60 and "interrupted" in b.message
	b._begin_job(1,"barricade",p,0,"",epoch,3)
	b._advance_jobs(2.0)
	checks.built = b.placed.size()==1 and purse.balance(1)==45
	if not checks.built:
		print("BUILD FAILED ",b.message,checks)
		quit(1)
		return
	var wall = b.placed.values()[0]
	var id := str(wall.name)
	wall.health = 30
	for i in range(2): await physics_frame
	b._begin_job(1,"repair",p,0,id,epoch,4)
	b._advance_jobs(1.0)
	checks.repair_pending = wall.health==30 and purse.balance(1)==45
	b._advance_jobs(1.0)
	checks.repaired = wall.health==wall.max_health and purse.balance(1)==35
	b._begin_job(1,"repair",p,0,id,epoch,5)
	checks.full = b.jobs.is_empty()
	b._begin_job(1,"ballista",q,0,"",epoch,6)
	hero.position += Vector3(10,0,0)
	b._advance_jobs(0.2)
	checks.range = b.jobs.is_empty() and purse.balance(1)==35
	hero.position -= Vector3(10,0,0)
	b._begin_job(1,"ballista",q,0,"",epoch,7)
	b._advance_jobs(2.0)
	checks.ballista = b.placed.size()==2 and purse.balance(1)==5
	wall.health = 20
	b._begin_job(1,"repair",p,0,id,epoch,8)
	checks.no_funds = b.jobs.is_empty() and wall.health==20 and purse.balance(1)==5
	purse.refund(1,10)
	b._begin_job(1,"repair",p,0,id,epoch,9)
	wall.health = 0
	b._advance_jobs(2.0)
	checks.destroyed = b.jobs.is_empty() and purse.balance(1)==15 and wall.health==0
	b._begin_job(1,"barricade",p,0,"",epoch-1,10)
	checks.stale = b.jobs.is_empty()
	print("COMBAT_BUILD ",checks)
	session.leave("Combat construction test complete")
	for i in range(5): await process_frame
	quit(1 if checks.values().has(false) else 0)
