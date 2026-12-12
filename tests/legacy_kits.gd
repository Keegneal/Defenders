extends RefCounted
## Isolate archived relic fixtures from the playable roster.
static func equip(session: Node, kit := "blood") -> void:
	session.loadout_ids = ["blood", "death"]
	session.relic = kit

static func mount_sword_cast(arena: Node) -> void:
	# This isolated cast fixture predates the Warrior HUD.
	arena.get_parent().get_node("Interface").process_mode = Node.PROCESS_MODE_DISABLED
	arena.get_parent().get_node("Interface/Root").hide()
	arena.abilities.free()
	arena.abilities = load("res://scripts/shockwave_ability.gd").new()
	arena.abilities.name = "Abilities"
	arena.add_child(arena.abilities)
