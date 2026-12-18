extends Node2D
## 界面提示（对应界面规范 UI01–UI11）。
## 用法：把本场景放进关卡，然后在需要的地方调用：
##   show_toast("UI02")     显示一条上方提示
##   show_victory()         显示通关面板
##   hide_victory()         关闭通关面板
## 也会自动响应：开局提示、玩家掉落、收集到作业碎页。

## 上方提示：编号 → 标题 / 正文 / 显示秒数 / 是否小尺寸
const MESSAGES := {
	"UI01": {"title": "冒险开始！", "body": "WASD 移动，鼠标调整视角，Space 跳跃。", "seconds": 6.0},
	"UI02": {"title": "小心掉落！", "body": "跌落桌面将返回检查点，高处坠落还会损失一颗爱心。", "seconds": 6.0},
	"UI03": {"title": "小心橡皮屑小怪！", "body": "碰撞小怪会损失爱心，从上方踩踏即可击败小怪。", "seconds": 6.0},
	"UI04": {"title": "旋转胶卷！", "body": "胶卷会带着你一起转动，看准方向，按 Space 跳向下一个平台！", "seconds": 6.0},
	"UI05": {"title": "准备起飞！", "body": "长按 E 蓄力，松开 E 弹射，蓄力越久，飞得越远！", "seconds": 6.0},
	"UI06": {"title": "", "body": "检查点已激活！", "seconds": 2.0, "small": true},
	"UI07": {"title": "", "body": "跳跃失败，返回检查点。", "seconds": 2.0, "small": true},
	"UI08": {"title": "", "body": "高处坠落，损失一颗爱心！", "seconds": 2.0, "small": true},
	"UI09": {"title": "", "body": "爱心耗尽，重新挑战！", "seconds": 2.0, "small": true},
}

const VICTORY_TITLE := "通关成功！"
const VICTORY_BODY := "恭喜你找到了作业碎页！"
const RESTART_TEXT := "重新挑战"

## 背景音乐
@export var bgm: AudioStream = preload("res://UI/音效/游戏背景音乐/sfx_bgm_kidding_around_yjy.mp3")
## 背景音乐音量（分贝）
@export var bgm_volume_db: float = -12.0
## 面板底色
@export var panel_color: Color = Color(1.0, 0.97, 0.92, 0.96)
## 面板描边颜色
@export var border_color: Color = Color(0.98, 0.75, 0.45)
## 标题颜色
@export var title_color: Color = Color(0.25, 0.2, 0.2)
## 正文颜色
@export var body_color: Color = Color(0.3, 0.28, 0.3)
## 提示消失时的淡出时间（秒）
@export var fade_time: float = 0.25

var _layer: CanvasLayer
var _toast_bar: HBoxContainer
var _toast: PanelContainer
var _toast_tween: Tween
var _victory: Control
var _current_toast_id := ""


func _ready() -> void:
	add_to_group("hud")
	_start_bgm()
	_layer = CanvasLayer.new()
	_layer.name = "HUD"
	_layer.layer = 20
	add_child(_layer)

	_build_toast()
	_build_victory()

	GameEvents.player_fell.connect(_on_player_fell)
	GameEvents.page_collected.connect(_on_page_collected)
	GameEvents.challenge_completed.connect(show_victory)
	GameEvents.checkpoint_reached.connect(_on_checkpoint_reached)

	# 玩家出生点：冒险开始
	get_tree().create_timer(0.4).timeout.connect(func() -> void: show_toast("UI01"))


## 显示一条上方提示。编号见 MESSAGES。
func show_toast(id: String) -> void:
	if not MESSAGES.has(id):
		push_warning("未知的界面提示编号: %s" % id)
		return
	var info: Dictionary = MESSAGES[id]
	_current_toast_id = id

	var small: bool = info.get("small", false)
	var width := 320.0 if small else 520.0
	_toast.custom_minimum_size = Vector2(width, 0)

	var box := _toast.get_theme_stylebox("panel") as StyleBoxFlat
	box.corner_radius_top_left = 10 if small else 12
	box.corner_radius_top_right = 10 if small else 12
	box.corner_radius_bottom_right = 10 if small else 12
	box.corner_radius_bottom_left = 10 if small else 12

	var title: Label = _toast.get_node("Margin/Content/Title")
	var body: Label = _toast.get_node("Margin/Content/Body")
	title.text = info.get("title", "")
	title.visible = not title.text.is_empty()
	title.add_theme_font_size_override("font_size", 20 if small else 22)
	body.text = info.get("body", "")
	body.add_theme_font_size_override("font_size", 20 if small else 18)

	_toast.visible = true
	_toast.modulate.a = 0.0
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "modulate:a", 1.0, fade_time)
	_toast_tween.tween_interval(float(info["seconds"]))
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, fade_time)
	_toast_tween.tween_callback(func() -> void:
		_toast.visible = false
		_current_toast_id = "")


func _start_bgm() -> void:
	if bgm == null:
		return
	var music := AudioStreamPlayer.new()
	music.name = "BGM"
	music.stream = bgm
	music.volume_db = bgm_volume_db
	if music.stream is AudioStreamMP3:
		music.stream.loop = true
	add_child(music)
	music.play()


## 立即隐藏当前提示。
func hide_toast() -> void:
	if _toast_tween:
		_toast_tween.kill()
	_toast.visible = false
	_current_toast_id = ""


## 显示通关面板（持续显示，直到调用 hide_victory 或点击重新挑战）。
func show_victory() -> void:
	_victory.visible = true
	_victory.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(_victory, "modulate:a", 1.0, 0.3)


func hide_victory() -> void:
	_victory.visible = false


func _on_restart_pressed() -> void:
	get_tree().reload_current_scene()


func _on_player_fell(_player: Node3D) -> void:
	# 低处坠落：跳跃失败。高处坠落（损失爱心）在生命值系统接入后改为 UI08。
	show_toast("UI07")


func _on_checkpoint_reached(_checkpoint: Node3D) -> void:
	show_toast("UI06")


func _on_page_collected(_page: Node3D) -> void:
	show_victory()


func _make_panel_style(radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = panel_color
	style.border_color = border_color
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.shadow_color = Color(0.2, 0.1, 0.1, 0.18)
	style.shadow_size = 10
	style.shadow_offset = Vector2(0, 4)
	return style


func _make_label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _build_toast() -> void:
	# 贴近顶部、水平居中的一条
	_toast_bar = HBoxContainer.new()
	_toast_bar.name = "ToastBar"
	_toast_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_toast_bar.offset_top = 24.0
	_toast_bar.offset_bottom = 200.0
	_toast_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_layer.add_child(_toast_bar)

	_toast = PanelContainer.new()
	_toast.name = "Toast"
	_toast.custom_minimum_size = Vector2(520, 0)
	_toast.add_theme_stylebox_override("panel", _make_panel_style(12))
	_toast.visible = false
	_toast_bar.add_child(_toast)

	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 14)
	_toast.add_child(margin)

	var content := VBoxContainer.new()
	content.name = "Content"
	content.add_theme_constant_override("separation", 6)
	margin.add_child(content)

	var title := _make_label("", 22, title_color)
	title.name = "Title"
	content.add_child(title)

	var body := _make_label("", 18, body_color)
	body.name = "Body"
	content.add_child(body)


func _build_victory() -> void:
	# 屏幕正中央的通关面板
	var center := CenterContainer.new()
	center.name = "Victory"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.visible = false
	_layer.add_child(center)
	_victory = center

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(400, 240)
	panel.add_theme_stylebox_override("panel", _make_panel_style(16))
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(content)

	content.add_child(_make_label(VICTORY_TITLE, 32, title_color))
	content.add_child(_make_label(VICTORY_BODY, 20, body_color))

	# 把按钮推到面板底部
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(spacer)

	var button_row := HBoxContainer.new()
	button_row.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(button_row)

	var button := Button.new()
	button.text = RESTART_TEXT
	button.custom_minimum_size = Vector2(180, 44)
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_stylebox_override("normal", _make_button_style(Color(1.0, 0.62, 0.35)))
	button.add_theme_stylebox_override("hover", _make_button_style(Color(1.0, 0.7, 0.45)))
	button.add_theme_stylebox_override("pressed", _make_button_style(Color(0.92, 0.5, 0.28)))
	button.pressed.connect(_on_restart_pressed)
	button_row.add_child(button)


func _make_button_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(8)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style