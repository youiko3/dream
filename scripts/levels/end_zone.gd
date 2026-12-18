extends Area3D
## 终点区域：玩家进入后判定挑战完成。
## 挂在一个 Area3D 上，碰撞层留空、碰撞掩码设为 2（只检测玩家）。

## 是否只触发一次
@export var trigger_once: bool = true
## 到达终点时的音效（占位：正式音效到了直接拖到这里）
@export var arrive_sound: AudioStream = preload("res://UI/音效/通关/sfx_level_clear_yjy.mp3")

var _triggered := false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if _triggered and trigger_once:
		return
	if not body is CharacterBody3D:
		return
	_triggered = true
	if arrive_sound:
		var player := AudioStreamPlayer3D.new()
		player.stream = arrive_sound
		add_child(player)
		player.play()
	GameEvents.challenge_completed.emit()