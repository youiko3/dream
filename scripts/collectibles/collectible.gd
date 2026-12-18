extends Area3D
## 可收集物：玩家触碰后消失。挂在 Area3D 上，碰撞层不设、只检测玩家（掩码 2）。

signal collected(item: Area3D)

## 收集音效（占位：正式音效到了直接拖到这里）
@export var collect_sound: AudioStream = preload("res://UI/音效/星星收集/sfx_collect_star_yjy.wav")
## 收集后是否连同同名的模型节点（去掉名称末尾的 _Area）一起释放
@export var free_visual: bool = true
## 拾取时的上浮动画时长（秒），0 表示直接消失
@export var pickup_animation_time: float = 0.15

var _collected := false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	body_entered.connect(_on_body_entered)


## 按名称在关卡里查找对应的模型节点（名称为去掉末尾 _Area 的名字）
func _find_visual() -> Node:
	var wanted := name.replace("_Area", "")
	var scene := get_tree().current_scene
	if scene == null:
		return null
	return _find_by_name(scene, wanted, self)


func _find_by_name(node: Node, wanted: String, exclude: Node) -> Node:
	if node != exclude and String(node.name) == wanted:
		return node
	for child in node.get_children():
		var found := _find_by_name(child, wanted, exclude)
		if found:
			return found
	return null


func _on_body_entered(body: Node3D) -> void:
	if _collected or not body is CharacterBody3D:
		return
	_collected = true
	if free_visual:
		var visual := _find_visual()
		if visual:
			visual.queue_free()
	set_deferred("monitoring", false)

	collected.emit(self)
	GameEvents.item_collected.emit(self)

	# 音效占位：没有音效时静默
	if collect_sound:
		var player := AudioStreamPlayer3D.new()
		player.stream = collect_sound
		add_child(player)
		player.play()
		get_tree().create_timer(maxf(pickup_animation_time, player.stream.get_length())).timeout.connect(queue_free)
	else:
		if pickup_animation_time > 0.0:
			var tween := create_tween()
			tween.tween_property(self, "global_position", global_position + Vector3.UP * 0.5, pickup_animation_time)
			tween.parallel().tween_property(self, "scale", Vector3.ONE * 0.1, pickup_animation_time)
			tween.tween_callback(queue_free)
		else:
			queue_free()