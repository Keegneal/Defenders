extends Control
const Catalog = preload("res://scripts/run_progression.gd")
var arena: Node
var _epoch := -1
var _pending := false
var _offer: Array = []
@onready var column = $Center/Panel/Margin/Column

func _ready() -> void:
	var ancestor := get_parent()
	while ancestor:
		if ancestor.has_node("Arena"):
			arena = ancestor.get_node("Arena")
			break
		ancestor = ancestor.get_parent()
	visible = arena == null
	for i in range(3):
		column.get_node("Cards/Card%d/Column/Choose" % (i + 1)).pressed.connect(_choose.bind(i))
	column.get_node("Leave").pressed.connect(Session.leave)

func _process(_delta: float) -> void:
	if not arena: return
	visible = Session.started and arena.round_state == "drafting"
	if not visible:
		_pending = false
		return
	var progression = arena.progression
	var peer := multiplayer.get_unique_id()
	if _epoch != arena.round_serial:
		_epoch = arena.round_serial
		_pending = false
		if not Session.overlay_active and DisplayServer.get_name() != "headless": Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_offer = progression.offers.get(peer, [])
	var picked: bool = progression.chosen.has(peer)
	column.get_node("Title").text = "Wave %d cleared — choose your upgrade" % progression.wave
	column.get_node("Subtitle").text = "Choose 1 of 3. Your cards stack for this run. Next: wave %d / %d." % [progression.wave + 1, arena.wave_count]
	for i in range(3):
		var card = column.get_node("Cards/Card%d/Column" % (i + 1))
		var available := i < _offer.size()
		var id: String = str(_offer[i]) if available else ""
		card.get_node("Title").text = str(Catalog.CARDS[id].title) if available else "Receiving offer…"
		card.get_node("Description").text = str(Catalog.CARDS[id].text) if available else "Waiting for the host."
		var stacks: int = progression.stacks(peer, id)
		card.get_node("Stacks").text = "Owned: %d  →  %d" % [stacks, stacks + 1] if available else ""
		card.get_node("Choose").disabled = not available or picked or _pending
		card.get_node("Choose").text = "Chosen" if picked and progression.chosen[peer] == id else "Choose [%d]" % (i + 1)
	var ready := 0
	for id in arena.actors:
		if progression.chosen.has(id): ready += 1
	column.get_node("Status").text = ("Upgrade selected. " if picked else ("Confirming selection… " if _pending else "")) + "%d / %d players ready. The 60-second build phase starts when everyone has chosen." % [ready, arena.actors.size()]
	var summary: String = progression.summary(peer)
	column.get_node("Owned").text = "Your run: " + (summary if not summary.is_empty() else "No upgrades yet")

func _choose(index: int) -> void:
	if not arena or arena.round_state != "drafting" or _pending or index >= _offer.size(): return
	if arena.progression.chosen.has(multiplayer.get_unique_id()): return
	_pending = true
	arena.progression.choose_local(str(_offer[index]))

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not arena or Session.overlay_active: return
	if event is InputEventKey and event.pressed and not event.echo:
		var index: int = event.physical_keycode - KEY_1
		if index >= 0 and index < 3:
			_choose(index)
			get_viewport().set_input_as_handled()
