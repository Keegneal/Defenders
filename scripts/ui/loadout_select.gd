extends PanelContainer
## Home-screen character and relic choice. Locked entries preview future content.
## The choice is stored on Session and travels to the host in the lobby roster, so a party can mix relics.

signal changed

const WARRIOR = preload("res://assets/characters/warrior.gltf")
const CHARACTERS := [
	{"id": "knight", "name": "KNIGHT", "role": "Sword frontliner", "text": "Holds the lane with a two-swing sword combo and a forward shockwave (Q). Builds barricades and ballistas.", "accent": "e5bd79"},
	{"id": "", "name": "LOCKED", "role": "Coming soon"},
	{"id": "", "name": "LOCKED", "role": "Coming soon"},
]
const RELICS := [
	{"id": "blood", "name": "BLOOD", "role": "Bleed and punish", "text": "Your hits bleed; bleeding kills drop Blood Essence. Crimson Sweep (RMB), Blood Oath (E) on a defense, Sanguine Charge (Shift), and the Blood Tide ultimate (R).", "accent": "ee8497", "emblem": "drop"},
	{"id": "death", "name": "DEATH", "role": "Raise the fallen", "text": "Your hits Doom; marked enemies that die drop Souls. Raise Dead (RMB) turns fresh corpses into Thralls, Haunt (E) makes a defense raise the dead around it. With a Blood ally, bleeding deaths near your defenses rise as Blood Thralls (Exsanguinate).", "accent": "8fe3b5", "emblem": "skull"},
	{"id": "", "name": "LOCKED", "role": "Coming soon", "emblem": "lock"},
]

const MODES := [
	{"id": "trial", "name": "RELIC TRIAL", "role": "3 waves · 2 lanes · relic upgrades"},
	{"id": "", "name": "FULL SIEGE", "role": "5 waves · 3 lanes · all Awakenings"},
]

var character := "knight"
var relic := "blood"
var mode := "trial"
var _mode_cards: Array[Button] = []
var _character_cards: Array[Button] = []
var _relic_cards: Array[Button] = []
@onready var details: Label = $Margin/Column/RelicInfo

func _ready() -> void:
	var characters := ButtonGroup.new()
	for entry in CHARACTERS:
		var card := _card(entry, characters, Vector2(164, 214))
		$Margin/Column/Characters.add_child(card)
		_character_cards.append(card)
		var portrait := _portrait() if entry.id == "knight" else _emblem("lock", Color("59616d"), 150.0)
		card.get_node("Column").add_child(portrait)
		card.get_node("Column").move_child(portrait, 0)
		card.pressed.connect(_select_character.bind(str(entry.id)))
	var relics := ButtonGroup.new()
	for entry in RELICS:
		var card := _card(entry, relics, Vector2(164, 132))
		$Margin/Column/Relics.add_child(card)
		_relic_cards.append(card)
		var accent := Color(str(entry.get("accent", "59616d")))
		var emblem := _emblem(str(entry.emblem), accent, 70.0)
		card.get_node("Column").add_child(emblem)
		card.get_node("Column").move_child(emblem, 0)
		card.pressed.connect(_select_relic.bind(str(entry.id)))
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
		var card := _card({"id": "mode", "name": entry.name, "role": entry.role, "text": entry.role, "accent": "ee8497" if entry.id == "trial" else "e5bd79"}, mode_group, Vector2(251, 52))
		card.name = "Trial" if entry.id == "trial" else "Siege"
		modes.add_child(card)
		_mode_cards.append(card)
		card.pressed.connect(_select_mode.bind(str(entry.id)))
	_select_character(character)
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
	camera.fov = 32.0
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

func _select_character(id: String) -> void:
	character = id
	for i in CHARACTERS.size(): _character_cards[i].button_pressed = CHARACTERS[i].id == id
	_update_details()

func _select_relic(id: String) -> void:
	relic = id
	for i in RELICS.size(): _relic_cards[i].button_pressed = RELICS[i].id == id
	_update_details()

func _select_mode(id: String) -> void:
	mode = id
	for i in MODES.size(): _mode_cards[i].button_pressed = MODES[i].id == id
	# Interface applies the mode to Session when this player hosts or plays solo.
	changed.emit()

func _entry(list: Array, id: String) -> Dictionary:
	for entry in list:
		if entry.id == id: return entry
	return {}

func _update_details() -> void:
	var hero := _entry(CHARACTERS, character)
	var power := _entry(RELICS, relic)
	details.text = "%s · %s RELIC\n%s\n%s" % [hero.name, power.name, hero.text, power.text]
	Session.character = character
	Session.set_relic(relic)
	changed.emit()
