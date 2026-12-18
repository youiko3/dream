extends Area3D
## 存档点：玩家进入后，之后的死亡都从这里重生。挂在 Area3D 上，只检测玩家（掩码 2）。

## 激活存档点的音效（占位）
@export var activate_sound: AudioStream = preload("res://UI/音效/检查点激活/sfx_checkpoint_activate_yjy.wav")

var _activated := false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if not body is CharacterBody3D:
		return
	# 只激活一次：之后再次进入（包括从存档点重生）不再重复触发
	if _activated:
		return
	if activate_sound:
		var player := AudioStreamPlayer3D.new()
		player.stream = activate_sound
		add_child(player)
		player.play()
	_activated = true
	GameEvents.checkpoint_reached.emit(self)


func is_activated() -> bool:
	return _activated