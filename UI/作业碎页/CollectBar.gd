extends Control
## 作业碎页 HUD。由关卡调用 collect_page()，读档时调用 set_count(n)。
signal completed
const MAX_PAGES := 3
@export_range(0, 3) var initial_count: int = 0
@export var show_pickup := true
var count := 0
var _float_tween: Tween
@onready var _parts: Array[TextureRect] = [$Segment1, $Segment2, $Segment3]
@onready var _label: Label = $Count
@onready var _plus: TextureRect = $Plus1

func _ready() -> void:
	set_count(initial_count)

## 静默同步，不播放拾取反馈，也不会因加载存档触发通关。
func set_count(value: int) -> void:
	count = clampi(value, 0, MAX_PAGES)
	if not is_node_ready() and not is_instance_valid(_label):
		initial_count = count
		return
	if _float_tween != null and _float_tween.is_valid():
		_float_tween.kill()
	_plus.hide()
	for i in _parts.size():
		_parts[i].visible = i < count
	_label.text = "作业碎页 %d/%d" % [count, MAX_PAGES]
	$Glow.visible = count == MAX_PAGES
	$Stars.visible = count == MAX_PAGES

## 可直接连接到 GameEvents.page_collected，也允许无参数调用。
func collect_page(_page: Node = null) -> void:
	if count >= MAX_PAGES:
		return
	set_count(count + 1)
	if show_pickup and is_node_ready():
		_plus.position = Vector2(115, 110)
		_plus.modulate.a = 1.0
		_plus.show()
		_float_tween = create_tween()
		_float_tween.set_parallel(true)
		_float_tween.tween_property(_plus, "position:y", 84.0, 0.78).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_float_tween.tween_property(_plus, "modulate:a", 0.0, 0.32).set_delay(0.46)
		_float_tween.chain().tween_callback(_plus.hide)
	if count == MAX_PAGES:
		completed.emit()
