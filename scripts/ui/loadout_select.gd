extends PanelContainer
## Home-screen Warrior presets. The roster carries the selected path.
signal changed

const WARRIOR = preload("res://assets/characters/warrior.gltf")
const Path = preload("res://scripts/warrior_path.gd")
const MODES := [
	{"id": "trial", "name": "WARRIOR TRIAL", "role": "3 waves · 2 lanes · fixed budget"},
	{"id": "", "name": "FULL SIEGE", "role": "5 waves · 3 lanes · upgrades"},
]

var character := "warrior"
var relic := "knight"
var mode := "trial"
var _mode_cards: Array[Button] = []
var _path_cards := {}
@onready var details: Label = $Margin/Column/RelicInfo
@onready var overview := Label.new()

func _ready() -> void:
	var portrait := _portrait()
	portrait.custom_minimum_size = Vector2(174, 190)
	$Margin/Column/Characters.add_child(portrait)
	overview.custom_minimum_size.x = 324
	overview.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	overview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	overview.add_theme_font_size_override("font_size", 17)
	$Margin/Column/Characters.add_child(overview)
	var group := ButtonGroup.new()
	for key in Path.PATHS:
		var path: Dictionary = Path.PATHS[key]
		var entry := {"id": key, "name": path.title.to_upper(), "role": path.role, "text": path.action, "accent": path.accent}
		var card := _card(entry, group, Vector2(164, 140))
		$Margin/Column/Relics.add_child(card)
		_path_cards[key] = card
		var emblem := _emblem(path.emblem, Color(path.accent), 70.0)
		card.get_node("Column").add_child(emblem)
		card.get_node("Column").move_child(emblem, 0)
		card.pressed.connect(_select_relic.bind(key))
	var mode_label: Label = $Margin/Column/RelicLabel.duplicate()
	mode_label.name = "ModeLabel"
	mode_label.text = "CHOOSE A MODE"
	$Margin/Column.add_child(mode_label)
	$Margin/Column.move_child(mode_label, details.get_index())
	var modes := HBoxContainer.new()
	modes.name = "Modes"
	modes.add_theme_constant_override("separation", 10)
	$Margin/Column.add_child(modes)
	$Margin/Column.move_child(modes, details.get_index())
	var mode_group := ButtonGroup.new()
	for entry in MODES:
		var card := _card({"id": "mode", "name": entry.name, "role": entry.role, "text": entry.role, "accent": "ee8497" if entry.id == "trial" else "e5bd79"}, mode_group, Vector2(251, 64))
		card.name = "Trial" if entry.id == "trial" else "Siege"
		modes.add_child(card)
		_mode_cards.append(card)
		card.pressed.connect(_select_mode.bind(str(entry.id)))
	_select_relic(relic)
	_select_mode(mode)

func _card(entry: Dictionary, group: ButtonGroup, size: Vector2) -> Button:
	var locked: bool = str(entry.id).is_empty()
	var accent := Color(str(entry.get("accent", "59616d")))
	var card := Button.new()
	card.name = str(entry.id).capitalize() if not locked else "Locked"
	card.custom_minimum_size = size
	card.toggle_mode = true
	card.button_group = group
	card.disabled = locked
	card.focus_mode = Control.FOCUS_NONE
	card.tooltip_text = "Coming soon" if locked else str(entry.text)
	card.mouse_default_cursor_shape = Control.CURSOR_ARROW if locked else Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		card.add_theme_stylebox_override(state, _card_style(state, accent))
	var column := VBoxContainer.new()
	column.name = "Column"
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	card.add_child(column)
	var title := Label.new()
	title.text = str(entry.name)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", accent if not locked else Color("6b7380"))
	column.add_child(title)
	var role := Label.new()
	role.text = str(entry.role).to_upper()
	role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	role.add_theme_font_size_override("font_size", 11)
	role.add_theme_color_override("font_color", Color("8c9aa8") if not locked else Color("4f5761"))
	column.add_child(role)
	return card

func _card_style(state: String, accent: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(5)
	style.set_border_width_all(1)
	style.set_content_margin_all(0)
	style.bg_color = Color(0.07, 0.1, 0.14, 0.95)
	style.border_color = Color(0.22, 0.25, 0.3)
	match state:
		"hover":
			style.bg_color = Color(0.1, 0.13, 0.18, 0.95)
			style.border_color = accent.darkened(0.3)
		"pressed", "hover_pressed":
			style.bg_color = accent.darkened(0.82)
			style.border_color = accent
			style.set_border_width_all(2)
			style.shadow_color = Color(accent, 0.35)
			style.shadow_size = 8
		"disabled":
			style.bg_color = Color(0.05, 0.065, 0.09, 0.9)
			style.border_color = Color(0.15, 0.17, 0.2)
	return style

func _portrait() -> Control:
	# A live idle Knight rendered into the card through its own small 3D world.
	var frame := SubViewportContainer.new()
	frame.name = "Portrait"
	frame.stretch = true
	frame.custom_minimum_size = Vector2(0, 150)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	frame.add_child(viewport)
	var model: Node3D = WARRIOR.instantiate()
	model.scale = Vector3.ONE * 0.6672677
	model.rotation.y = deg_to_rad(-18.0)
	viewport.add_child(model)
	var player := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for clip in player.get_animation_list():
		if str(clip).ends_with("Idle_Weapon"):
			player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			player.play(clip)
	var camera := Camera3D.new()
	camera.fov = 36.0
	camera.position = Vector3(0, 1.22, 3.3)
	camera.rotation.x = deg_to_rad(-4.0)
	viewport.add_child(camera)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-35.0), deg_to_rad(30.0), 0)
	key.light_energy = 1.4
	viewport.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-1.2, 2.0, -1.5)
	rim.light_color = Color("e5bd79")
	rim.light_energy = 2.0
	rim.omni_range = 5.0
	viewport.add_child(rim)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("6d7a99")
	environment.environment.ambient_light_energy = 0.8
	viewport.add_child(environment)
	return frame

func _emblem(kind: String, color: Color, height: float) -> Control:
	var emblem := preload("res://scripts/ui/relic_emblem.gd").new()
	emblem.name = "Emblem"
	emblem.kind = kind
	emblem.color = color
	emblem.custom_minimum_size = Vector2(0, height)
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return emblem

func _select_relic(id: String) -> void:
	if not _path_cards.has(id): return
	relic = id
	for key in _path_cards: _path_cards[key].button_pressed = key == id
	var path: Dictionary = Path.PATHS[id]
	overview.text = "%s\n\nQ   %s   /   %ds\n%s" % [path.title.to_upper(), path.skill, int(path.cooldown), path.action]
	overview.add_theme_color_override("font_color", Color(path.accent))
	details.text = "LMB   Sword combo      SHIFT   Charge\n" + path.passive
	Session.character = character
	Session.set_relic(relic)
	changed.emit()

func _select_mode(id: String) -> void:
	mode = id
	for i in MODES.size(): _mode_cards[i].button_pressed = MODES[i].id == id
	# Interface applies the mode to Session when this player hosts or plays solo.
	changed.emit()
