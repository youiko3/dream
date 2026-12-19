extends Control
## 存档数据由游戏传入。存档编号从 1 开始，空字典表示空位。
signal start_requested
signal load_requested(slot_number: int)
signal quit_requested
signal saves_requested

const DESIGN := Vector2(1920, 1080)
@onready var stage: Control = $Stage
@onready var shade: ColorRect = $Stage/Shade
@onready var close_button: TextureButton = $Stage/Shade/Panel/Close
@onready var main_buttons: Array[TextureButton] = [$Stage/Start, $Stage/Continue, $Stage/Quit]
@onready var slots: Array[TextureButton] = [
	$Stage/Shade/Panel/Slot1, $Stage/Shade/Panel/Slot2, $Stage/Shade/Panel/Slot3
]
var records: Array = []

func _ready() -> void:
	resized.connect(_fit)
	_fit()
	shade.hide()
	main_buttons[0].pressed.connect(_start)
	main_buttons[1].pressed.connect(_open)
	main_buttons[2].pressed.connect(_quit)
	close_button.pressed.connect(_close)
	shade.gui_input.connect(_on_shade)
	for i in slots.size():
		slots[i].pressed.connect(_select.bind(i))
	for btn in main_buttons + slots + [close_button]:
		btn.focus_entered.connect(_highlight.bind(btn, true))
		btn.focus_exited.connect(_highlight.bind(btn, false))
	_refresh()

func _fit() -> void:
	var ratio := minf(size.x / DESIGN.x, size.y / DESIGN.y)
	stage.scale = Vector2.ONE * ratio
	stage.position = (size - DESIGN * ratio) / 2.0

func _highlight(btn: TextureButton, active: bool) -> void:
	btn.self_modulate = Color(1.08, 1.07, 1.03) if active else Color.WHITE

func _start() -> void:
	if not shade.visible:
		start_requested.emit()

func _quit() -> void:
	if not shade.visible:
		quit_requested.emit()

func set_saves(data: Array) -> void:
	records = data.duplicate(true)
	if is_node_ready():
		_refresh()

func _refresh() -> void:
	for i in slots.size():
		var entry: Dictionary = {}
		if i < records.size() and records[i] is Dictionary:
			entry = records[i]
		var slot := slots[i]
		slot.disabled = entry.is_empty()
		slot.mouse_default_cursor_shape = Control.CURSOR_ARROW if slot.disabled else Control.CURSOR_POINTING_HAND
		var title: Label = slot.get_node("Title")
		var detail: Label = slot.get_node("Detail")
		title.text = "空存档" if slot.disabled else str(entry.get("title", "存档 %02d" % (i + 1)))
		detail.text = str(entry.get("detail", ""))
		title.position.y = 39 if detail.text.is_empty() else 15
		title.add_theme_color_override("font_color", Color("#9679ae") if slot.disabled else Color("#522969"))

func _open() -> void:
	if shade.visible:
		return
	saves_requested.emit()
	for btn in main_buttons:
		btn.focus_mode = Control.FOCUS_NONE
	shade.show()
	for slot in slots:
		if not slot.disabled:
			slot.grab_focus()
			return
	close_button.grab_focus()

func _close() -> void:
	shade.hide()
	for btn in main_buttons:
		btn.focus_mode = Control.FOCUS_ALL
	main_buttons[1].grab_focus()

func _select(i: int) -> void:
	if shade.visible and not slots[i].disabled:
		_close()
		load_requested.emit(i + 1)

func _on_shade(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		shade.accept_event()
		_close()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if shade.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
	elif not shade.visible and get_viewport().gui_get_focus_owner() == null:
		if event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up"):
			get_viewport().set_input_as_handled()
			main_buttons[0].grab_focus()
