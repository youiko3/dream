class_name Stapler
extends Node3D
## 订书机蓄力弹射机关。
## 玩家站上订书机后长按 E 蓄力，松开 E 朝终点平台抛物线弹射。
##
## 使用：把本场景放进关卡，在检查器里把 Target 指向终点平台中心的 Marker3D。

signal charge_started(player: CharacterBody3D)
signal charge_changed(ratio: float)
signal launched(player: CharacterBody3D, power: float)

## 终点平台中心（弹射方向的依据）。在编辑器里把终点标记拖到这里
@export var target_path: NodePath
## 终点平台中心（运行时由 target_path 解析，也可以用代码直接赋值）
var target: Node3D
## 最大蓄力时间（秒），超过后保持最大力度，不会自动弹射
@export var max_charge_time: float = 1.5
## 最低弹射力度（最大力度的百分比）
@export_range(0.0, 1.0) var min_power: float = 0.35
## 满蓄力时的飞行时间基数，距离越远飞行时间越长
@export var flight_time_per_meter: float = 0.1
@export var flight_time_min: float = 0.6
@export var flight_time_max: float = 1.5
## 上盖张开的角度（度）
@export var lid_open_angle_deg: float = 25.0
## 上盖弹射后回弹的角度（度）
@export var lid_rebound_angle_deg: float = 30.0
## 弹射方向反转 180 度（开启后，落点在起点的另一侧，与终点标记对称）
@export var reverse_launch: bool = true
## 弹射瞬间把玩家向上抬起的距离，避免和正在回弹的上盖重叠
@export var launch_clearance: float = 0.35
## 弹射的最小向上速度，保证能越过订书机本身
@export var min_up_speed: float = 4.0
## 是否在首次站上时显示教学提示
## 弹射音效
@export var launch_sound: AudioStream = preload("res://UI/音效/订书机弹跳/sfx_stapler_bounce.wav")
## 是否在首次站上时显示教学提示
@export var show_tutorial: bool = true

enum State { IDLE, CHARGING }

var _state := State.IDLE
var _charge: float = 0.0
var _charging_player: CharacterBody3D
var _inside: Array[CharacterBody3D] = []
var _tutorial_shown := false

@onready var _trigger: Area3D = $TriggerArea
@onready var _lid_pivot: Node3D = $LidPivot
var _lid_tween: Tween


func _ready() -> void:
	if target == null and not target_path.is_empty():
		target = get_node_or_null(target_path) as Node3D
	_trigger.body_entered.connect(_on_body_entered)
	_trigger.body_exited.connect(_on_body_exited)
	_set_lid_angle(deg_to_rad(lid_open_angle_deg))


func _physics_process(delta: float) -> void:
	match _state:
		State.IDLE:
			var player := _player_on_top()
			if player and Input.is_action_just_pressed("interact"):
				_start_charge(player)
		State.CHARGING:
			if not is_instance_valid(_charging_player) or not _inside.has(_charging_player):
				_cancel()
				return
			# 超过最大蓄力时间后保持满力，等待玩家松开
			_charge = minf(_charge + delta, max_charge_time)
			var ratio := _charge / max_charge_time
			_set_lid_angle(lerp_angle(deg_to_rad(lid_open_angle_deg), 0.0, ratio))
			charge_changed.emit(ratio)
			if Input.is_action_just_released("interact"):
				_launch()


## 当前站在订书机上、可以操作的玩家
func _player_on_top() -> CharacterBody3D:
	for body in _inside:
		if is_instance_valid(body) and body.is_on_floor():
			return body
	return null


func _start_charge(player: CharacterBody3D) -> void:
	_state = State.CHARGING
	_charge = 0.0
	_charging_player = player
	charge_started.emit(player)


func _cancel() -> void:
	_state = State.IDLE
	_charge = 0.0
	_charging_player = null
	_set_lid_angle(deg_to_rad(lid_open_angle_deg))


## 按当前蓄力弹射。弹射角度由起点与终点的高差和水平距离算出，轨迹为抛物线。
func _launch() -> void:
	if _state != State.CHARGING or target == null:
		_cancel()
		return

	var player := _charging_player
	var power := lerpf(min_power, 1.0, _charge / max_charge_time)

	var gravity: float = player.get("gravity") if player.get("gravity") != null else 18.0
	var start := player.global_position
	var goal := target.global_position
	var flat := goal - start
	flat.y = 0.0
	# 力度越小，落点越近；方向始终朝向终点
	var land := start + flat * power
	land.y = goal.y

	if reverse_launch:
		land = start - (land - start)
	var travel := land - start
	var flight_time := clampf(travel.length() * flight_time_per_meter, flight_time_min, flight_time_max)
	var velocity := Vector3(
		travel.x / flight_time,
		(travel.y + 0.5 * gravity * flight_time * flight_time) / flight_time,
		travel.z / flight_time)

	_state = State.IDLE
	_charge = 0.0
	_charging_player = null

	velocity.y = maxf(velocity.y, min_up_speed)
	# 先抬离上盖，再施加弹射速度
	player.global_position.y += launch_clearance
	player.launch_toward(velocity)
	launched.emit(player, power)
	_play_sound(launch_sound)

	# 上盖回弹
	if _lid_tween:
		_lid_tween.kill()
	# 回弹期间暂时关闭上盖碰撞，否则刚弹起的玩家会被向上翻的上盖挡住
	var lid := _lid_pivot.get_node_or_null("Lid") as StaticBody3D
	if lid:
		lid.collision_layer = 0
		get_tree().create_timer(0.6).timeout.connect(func() -> void:
			if is_instance_valid(lid):
				lid.collision_layer = 1)
	_lid_tween = create_tween()
	_lid_tween.tween_property(_lid_pivot, "rotation:x", deg_to_rad(lid_rebound_angle_deg), 0.08)
	_lid_tween.tween_property(_lid_pivot, "rotation:x", deg_to_rad(lid_open_angle_deg), 0.25) \
			.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

	if _tutorial_shown:
		var hud := get_tree().get_first_node_in_group("hud")
		if hud and hud.has_method("hide_toast"):
			hud.hide_toast()
		_tutorial_shown = false


## 预留给动画侧：如果提供了 AnimationPlayer，可在这里改为播放对应的动画。
func play_trigger_animation() -> void:
	pass


func _set_lid_angle(angle: float) -> void:
	if _lid_pivot:
		_lid_pivot.rotation.x = angle


func _on_body_entered(body: Node3D) -> void:
	if body is CharacterBody3D:
		_inside.append(body)
		if not _tutorial_shown and show_tutorial:
			_tutorial_shown = true
			var hud := get_tree().get_first_node_in_group("hud")
			if hud and hud.has_method("show_toast"):
				hud.show_toast("UI05")


func _on_body_exited(body: Node3D) -> void:
	_inside.erase(body)


func _play_sound(stream: AudioStream) -> void:
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	add_child(player)
	player.play()
	get_tree().create_timer(stream.get_length() + 0.1).timeout.connect(player.queue_free)