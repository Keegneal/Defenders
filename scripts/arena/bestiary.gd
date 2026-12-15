extends RefCounted
## Entries are stable wire IDs. Skeleton stats come from the existing enemy scene.
enum { SKELETON, IMP, PUGLIN }
const Motion = preload("res://scripts/arena/monster_motion.gd")
const MODELS := [
	preload("res://assets/characters/skeleton/skeleton.fbx"),
	preload("res://assets/characters/bestiary/Imp.glb"),
	preload("res://assets/characters/bestiary/Puglin.glb"),
]
const SCALES := [1.5, 1.02, 2.14]
const HEALTH := [1.0, 0.5, 2.25]
const SPEED := [1.0, 1.65, 0.72]
const NAMES := ["Skeleton", "Imp", "Puglin"]

## Start with two ranks of infantry. Stagger runners and brutes between lanes
## without changing the spawn budget, lane assignment or batch timing.
static func member(index: int, lanes: int, wave: int) -> int:
	var row := index / lanes
	if row < 2: return SKELETON
	var lane := index % lanes
	var slot := (row - 2 + 2 * lane + wave - 1) % 10
	if slot == 3 or (wave >= 3 and slot == 8): return PUGLIN
	if slot in [0, 4, 7]: return IMP
	return SKELETON

static func model_for(kind: int) -> Node3D:
	var model: Node3D = MODELS[kind].instantiate()
	model.name = "Model"
	model.scale = Vector3.ONE * SCALES[kind]
	if kind != SKELETON: Motion.attach(model, kind == PUGLIN)
	return model
