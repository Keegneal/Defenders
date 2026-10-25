@tool
extends "res://scripts/graybox_block.gd"
## The blue objective is an ordinary editable block in the courtyard.
@export_range(1, 5000) var max_health := 300
var health := 300
var _flash := 0.0

func _ready() -> void:
	super._ready()
	reset()

func reset() -> void:
	health = max_health
	_flash = 0.0
	_update_title()

func damage(amount: int) -> void:
	if health <= 0: return
	health = maxi(0, health - maxi(0, amount))
	_flash = 0.18
	_update_title()

func apply_health(value: int) -> void:
	if value < health: _flash = 0.18
	health = clampi(value, 0, max_health)
	_update_title()

func _update_title() -> void:
	var label := get_node_or_null("Nameplate") as Label3D
	if label: label.text = "BLUE CORE  %d / %d" % [health, max_health] if health > 0 else "CORE DESTROYED"

func _process(delta: float) -> void:
	if Engine.is_editor_hint(): return
	_flash = maxf(0.0, _flash - delta)
	var material := $Mesh.material_override as StandardMaterial3D
	material.albedo_color = color.lerp(Color.WHITE, minf(0.8, _flash * 4.0)) if health > 0 else Color("14243e")
	material.emission_enabled = health > 0
	material.emission = color
	material.emission_energy_multiplier = 0.5
