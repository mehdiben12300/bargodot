extends CanvasLayer
## Crosshair + "E - action" prompt + hands display + short feedback messages.
## Any script can show a message with:
##   get_tree().call_group("hud", "show_message", "Espresso ready")

@export var interactor: Interactor
@export var hands: Hands

@onready var _crosshair: Crosshair = $Crosshair
@onready var _prompt: Label = $Prompt
@onready var _message: Label = $Message
@onready var _left_slot: Label = $HandsPanel/Left/Label
@onready var _right_slot: Label = $HandsPanel/Right/Label
@onready var _left_panel: PanelContainer = $HandsPanel/Left
@onready var _right_panel: PanelContainer = $HandsPanel/Right

var _message_tween: Tween


func _ready() -> void:
	add_to_group("hud")
	_prompt.text = ""
	_message.modulate.a = 0.0
	if interactor:
		interactor.focus_changed.connect(_on_focus_changed)
	if hands:
		hands.changed.connect(_update_hands)
	_update_hands()


func _process(_delta: float) -> void:
	# Prompt can change while looking at the same object (e.g. "Brewing...").
	if interactor and interactor.current:
		_prompt.text = interactor.get_prompt_text()


func _on_focus_changed(target: Interactable) -> void:
	_crosshair.active = target != null
	_prompt.text = interactor.get_prompt_text() if target else ""


func _update_hands() -> void:
	var next := hands.next_slot() if hands else -1
	_fill(_left_panel, _left_slot, "L", hands.get_item(Hands.Slot.LEFT) if hands else null, next == Hands.Slot.LEFT)
	_fill(_right_panel, _right_slot, "R", hands.get_item(Hands.Slot.RIGHT) if hands else null, next == Hands.Slot.RIGHT)


func _fill(panel: PanelContainer, label: Label, side: String, item: HoldableItem, is_next: bool) -> void:
	label.text = "%s  %s" % [side, item.item_name if item else "—"]
	# Dim empty hands; the hand that E will put down next is highlighted.
	panel.modulate = Color(1, 0.85, 0.55) if is_next else (Color(1, 1, 1, 0.9) if item else Color(1, 1, 1, 0.45))


func show_message(text: String, seconds := 2.0) -> void:
	_message.text = text
	if _message_tween:
		_message_tween.kill()
	_message.modulate.a = 1.0
	_message_tween = create_tween()
	_message_tween.tween_interval(seconds)
	_message_tween.tween_property(_message, "modulate:a", 0.0, 0.4)
