class_name Player
extends CharacterBody3D
## 第三人称平台跳跃角色控制器。根节点原点位于脚底。
##
## 对外接口：
##   launch(speed)        由机关调用，给予向上的弹射速度
##   respawn()            立即回到出生点并清空速度
##   set_spawn(marker)    指定出生点（默认使用场景中的初始位置）

signal launched(up_speed: float)
signal landed(impact_speed: float)
signal fell

## 水平移动速度
@export var move_speed: float = 5.0
## 地面加速能力（越大起步越快）
@export var acceleration: float = 12.0
## 空中操控比例（0~1）
@export var air_control: float = 0.6
## 跳跃初速度
@export var jump_speed: float = 7.0
## 重力加速度
@export var gravity: float = 18.0
## 鼠标灵敏度（弧度/像素）
@export var mouse_sensitivity: float = 0.003
## 镜头俯仰下限（度）
@export var pitch_min_deg: float = -40.0
## 镜头俯仰上限（度）
@export var pitch_max_deg: float = 30.0
## 低于此高度视为掉出地图（世界坐标 Y）
@export var kill_height: float = -5.0
## 落地后再次可操作的延迟（秒）
@export var respawn_delay: float = 0.3
## 弹射过程中的空中操控比例（越小落点越稳）
@export_range(0.0, 1.0) var launch_air_control: float = 0.1
## 跳跃音效
@export var jump_sound: AudioStream = preload("res://UI/音效/跳跃/sfx_jump_yjy.mp3")
## 死亡（掉落或踩到致命物体）音效
@export var death_sound: AudioStream = preload("res://UI/音效/游戏失败/sfx_game_over_yjy.mp3")
## 跳跃容错：落地前多久内按下的跳跃仍然有效（秒）
@export var jump_buffer_time: float = 0.3
## 离地后多久内仍可起跳（秒）
@export var coyote_time: float = 0.1
## 碰到这些名字的物体视为死亡并重生（例如桌面 land）
@export var deadly_node_names: PackedStringArray = PackedStringArray(["land"])
## 模型朝向转身速度
@export var turn_speed: float = 12.0
## 防卡脚：可自动迈上的最大台阶高度（米），小于等于 0 关闭
@export var step_height: float = 0.3
## 是否在运行时捕获鼠标
@export var capture_mouse_on_start: bool = true
## 玩家专属描边宽度（米），0 关闭
@export var outline_width: float = 0.04
## 是否启用跳跃拖尾
@export var enable_jump_trail: bool = true
## 是否启用落地溅射粒子
@export var enable_landing_dust: bool = true
## 落地粒子数量
@export var landing_dust_amount: int = 24
## 触发落地粒子所需的最小下落速度
@export var landing_dust_min_speed: float = 3.0
## 粒子持续时间（秒）
@export_range(0.1, 2.0) var landing_dust_lifetime: float = 0.45
## 粒子大小（米）
@export_range(0.02, 0.5) var landing_dust_size: float = 0.12
## 粒子初速度（米/秒），实际会在上下限之间随机
@export_range(0.0, 10.0) var landing_dust_speed_min: float = 1.5
@export_range(0.0, 10.0) var landing_dust_speed_max: float = 3.0
## 溅射范围角度（度），越大越向四周散开
@export_range(0.0, 180.0) var landing_dust_spread: float = 85.0
## 溅射起始范围半径（米）
@export_range(0.0, 1.0) var landing_dust_radius: float = 0.25
## 粒子颜色
@export var landing_dust_color: Color = Color(1.0, 1.0, 1.0)

@onready var _camera_pivot: Node3D = $CameraPivot
@onready var _visual: Node3D = $Visual

var _spawn_position: Vector3
var _spawn_yaw: float = 0.0
var _respawning: bool = false
var _yaw: float = 0.0
var _pitch: float = 0.0
var _was_on_floor: bool = true
var _initial_spawn_position: Vector3
var _initial_spawn_yaw: float = 0.0
var _jump_buffer: float = 0.0
var _coyote_timer: float = 0.0
var _initial_spawn: Node3D
var _launching: bool = false
var _fall_speed: float = 0.0


func _ready() -> void:
	_initial_spawn_position = global_position
	_initial_spawn_yaw = _camera_pivot.rotation.y
	_spawn_position = global_position
	_yaw = rotation.y
	_yaw = _camera_pivot.rotation.y
	_pitch = _camera_pivot.rotation.x
	_visual.rotation = Vector3.ZERO
	if capture_mouse_on_start:
		_capture_mouse()
	_setup_effects()
	GameEvents.checkpoint_reached.connect(_on_checkpoint_reached)
	GameEvents.challenge_completed.connect(_clear_checkpoint)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * mouse_sensitivity
		_pitch = clampf(_pitch - event.relative.y * mouse_sensitivity,
				deg_to_rad(pitch_min_deg), deg_to_rad(pitch_max_deg))
		_camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_capture_mouse()


func _capture_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if _respawning:
		return

	# 重力
	if not is_on_floor():
		velocity.y -= gravity * delta

	# 以镜头水平朝向为基准的移动方向
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var forward := -_camera_pivot.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := _camera_pivot.global_basis.x
	right.y = 0.0
	right = right.normalized()
	var wish := (right * input_dir.x - forward * input_dir.y)
	if wish.length_squared() > 1.0:
		wish = wish.normalized()

	var control := 1.0 if is_on_floor() else (launch_air_control if _launching else air_control)
	var target := wish * move_speed * control
	var accel := acceleration if is_on_floor() else acceleration * control
	# 弹射过程中如果没有方向输入，保持弹射的水平速度，不做减速（否则会飞不到终点）
	if _launching and wish.length_squared() < 0.001:
		pass
	else:
		velocity.x = move_toward(velocity.x, target.x, accel * move_speed * delta)
		velocity.z = move_toward(velocity.z, target.z, accel * move_speed * delta)

	# 跳跃容错：提前按下的跳跃会记住一小段时间；刚离开地面的一小段时间内也仍可起跳
	if is_on_floor():
		_coyote_timer = coyote_time
	else:
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)
	if Input.is_action_just_pressed("jump"):
		_jump_buffer = jump_buffer_time
	else:
		_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	if _jump_buffer > 0.0 and _coyote_timer > 0.0:
		velocity.y = jump_speed
		_play_sound(jump_sound)
		_jump_buffer = 0.0
		_coyote_timer = 0.0

	# 防卡脚：被矮台阶挡住时尝试抬脚迈上去
	if step_height > 0.0 and is_on_floor() and is_on_wall():
		_try_step_up()

	var fall_speed := -velocity.y
	move_and_slide()

	# 落地判定：上一帧还在空中，这一帧落到地面
	if is_on_floor() and not _was_on_floor and fall_speed > 0.5:
		_on_landed(fall_speed)
	if is_on_floor():
		if _launching:
			# 弹射落地后立刻收住大部分水平速度，避免冲过终点平台
			velocity.x *= 0.15
			velocity.z *= 0.15
		_launching = false
	_was_on_floor = is_on_floor()

	# 模型朝向移动方向
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if horizontal.length_squared() > 0.01:
		var target_yaw := atan2(-horizontal.x, -horizontal.z)
		_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, turn_speed * delta)

	# 踩到致命物体（例如桌面）或掉出地图，都视为死亡
	if _touching_deadly() or global_position.y < kill_height:
		_on_fell()


## 被矮台阶挡住时：逐级抬高（0.05m 一步，最高到 step_height），
## 找到刚好能越过台阶沿口的高度，再水平前进并落回台阶面。
## 逐级抬高是为了兼容倾斜的薄板：一次抬满可能会顶到板底而误判为“头顶有障碍”。
func _try_step_up() -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if horizontal.length_squared() < 0.01:
		return
	# 只处理正前方挡路的墙，避免蹭墙时被抬起来
	if get_wall_normal().dot(horizontal.normalized()) > -0.1:
		return

	# 向前探测的距离：至少要越过胶囊半径，否则中心还悬在台阶外，向下找不到台阶面
	var radius: float = 0.35
	var col := get_node_or_null("CollisionShape3D")
	if col and col.shape is CapsuleShape3D:
		radius = col.shape.radius
	var motion := horizontal.normalized() * maxf(horizontal.length() * get_physics_process_delta_time() * 1.5, radius + 0.1)
	var probe := 0.05
	var height := probe
	while height <= step_height + 0.0001:
		height = minf(height, step_height)
		var up := Vector3.UP * height
		var raised := global_transform
		raised.origin += up
		# 从当前位置整体抬高：头顶有障碍则不再继续抬。
		# 例外：撞到的正是脚下这块台阶（斜板的端面会探出头来盖住脚边），这不算是头顶障碍。
		var up_hit := KinematicCollision3D.new()
		if test_move(global_transform, up, up_hit):
			var wall_col: Object = null
			if get_last_slide_collision():
				wall_col = get_last_slide_collision().get_collider()
			if up_hit.get_collider() != wall_col:
				return
		if not test_move(raised, motion):
			var ahead := raised
			ahead.origin += motion
			var hit := KinematicCollision3D.new()
			# 不能把前进和下落合成斜向移动，否则会再次撞上台阶的竖直面
			if test_move(ahead, -up, hit) and hit.get_normal().angle_to(Vector3.UP) <= floor_max_angle:
				# 只抬高到台阶面，水平方向仍按本帧正常速度前进，避免“往前冲”一下
				var step_y := (ahead.origin + hit.get_travel()).y
				global_position += horizontal * get_physics_process_delta_time()
				global_position.y = step_y
				velocity.y = 0.0
				return
		height += probe


## 由机关调用：给予向上的弹射速度。水平移动逻辑不会覆盖纵向速度。
func launch(up_speed: float) -> void:
	if _respawning:
		return
	velocity.y = up_speed
	launched.emit(up_speed)


## 由机关调用：按给定的速度向量弹射（水平 + 垂直），弹射期间空中操控降低以保证落点稳定。
func launch_toward(launch_velocity: Vector3) -> void:
	if _respawning:
		return
	velocity = launch_velocity
	_launching = true
	launched.emit(launch_velocity.y)


## 立即回到出生点，清空速度。
func respawn() -> void:
	velocity = Vector3.ZERO
	global_position = _spawn_position
	# 重生时保留玩家当前的镜头方向，避免画面突然转动
	_visual.rotation = Vector3.ZERO
	_respawning = false
	GameEvents.player_respawned.emit(self)


## 指定出生点。
func set_spawn(marker: Node3D) -> void:
	_spawn_position = marker.global_position
	_spawn_yaw = marker.rotation.y


func _on_fell() -> void:
	if _respawning:
		return
	_respawning = true
	velocity = Vector3.ZERO
	_play_sound(death_sound)
	fell.emit()
	GameEvents.player_fell.emit(self)
	get_tree().create_timer(respawn_delay).timeout.connect(respawn)


## 玩家的专属描边和跳跃拖尾都在这里用代码创建，
## 不依赖场景文件里的节点，避免场景被编辑器覆盖后丢失。
func _setup_effects() -> void:
	# 专属描边：用放大一圈、只渲染背面的模型包住角色
	if outline_width > 0.0:
		var body := _visual.get_node_or_null("MeshInstance3D") as MeshInstance3D
		if body:
			# 占位模型给一个醒目的颜色，方便和灰白场景区分
			if body.get_surface_override_material(0) == null and body.mesh and body.get_active_material(0) == null:
				var body_mat := StandardMaterial3D.new()
				body_mat.albedo_color = Color(1.0, 0.72, 0.25)
				body_mat.roughness = 0.6
				body.set_surface_override_material(0, body_mat)

			var outline := MeshInstance3D.new()
			outline.name = "Outline"
			outline.transform = body.transform
			outline.mesh = body.mesh
			outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var outline_mat := ShaderMaterial.new()
			outline_mat.shader = load("res://assets/shaders/character_outline.gdshader")
			outline_mat.set_shader_parameter("outline_width", outline_width)
			outline_mat.set_shader_parameter("outline_color", Color(0.05, 0.05, 0.1))
			outline.material_override = outline_mat
			_visual.add_child(outline)

	if enable_landing_dust:
		_create_landing_dust()

	# 跳跃拖尾
	if enable_jump_trail:
		var trail := MeshInstance3D.new()
		trail.name = "JumpTrail"
		var trail_mat := ShaderMaterial.new()
		trail_mat.shader = load("res://assets/shaders/jump_trail.gdshader")
		trail.material_override = trail_mat
		trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		trail.set_script(load("res://scripts/player/jump_trail.gd"))
		add_child(trail)


func _on_landed(impact_speed: float) -> void:
	landed.emit(impact_speed)
	if enable_landing_dust and impact_speed >= landing_dust_min_speed and _landing_dust:
		# 下落越重，溅得越开
		var strength := clampf(impact_speed / 12.0, 0.6, 1.5)
		_landing_dust.initial_velocity_min = landing_dust_speed_min * strength
		_landing_dust.initial_velocity_max = landing_dust_speed_max * strength
		_landing_dust.restart()


var _landing_dust: CPUParticles3D


func _create_landing_dust() -> void:
	_landing_dust = CPUParticles3D.new()
	_landing_dust.name = "LandingDust"
	_landing_dust.emitting = false
	_landing_dust.one_shot = true
	_landing_dust.explosiveness = 1.0
	_landing_dust.amount = landing_dust_amount
	_landing_dust.lifetime = landing_dust_lifetime
	_landing_dust.position = Vector3(0.0, 0.05, 0.0)
	# 从脚底一圈向四周、略向上溅射
	_landing_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_landing_dust.emission_sphere_radius = landing_dust_radius
	_landing_dust.direction = Vector3.UP
	_landing_dust.spread = landing_dust_spread
	_landing_dust.gravity = Vector3(0.0, -9.0, 0.0)
	_landing_dust.damping_min = 1.0
	_landing_dust.damping_max = 2.0
	_landing_dust.scale_amount_min = 0.6
	_landing_dust.scale_amount_max = 1.2

	# 小白点，朝向镜头，随时间淡出
	var quad := QuadMesh.new()
	quad.size = Vector2(landing_dust_size, landing_dust_size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = landing_dust_color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	# 和拖尾一样：排在全屏效果之后绘制，否则会被它盖住
	mat.render_priority = 10
	quad.material = mat
	_landing_dust.mesh = quad

	var gradient := Gradient.new()
	gradient.set_color(0, landing_dust_color)
	gradient.set_color(1, Color(landing_dust_color.r, landing_dust_color.g, landing_dust_color.b, 0.0))
	_landing_dust.color_ramp = gradient
	add_child(_landing_dust)


func _touching_deadly() -> bool:
	if deadly_node_names.is_empty():
		return false
	for i in get_slide_collision_count():
		var collider := get_slide_collision(i).get_collider()
		if collider and deadly_node_names.has(String(collider.name)):
			return true
	return false


func _on_checkpoint_reached(checkpoint: Node3D) -> void:
	set_spawn(checkpoint)


func _clear_checkpoint() -> void:
	# 通关后清空存档状态，重新挑战时从出生点开始
	_spawn_position = _initial_spawn_position
	_spawn_yaw = _initial_spawn_yaw

func _play_sound(stream: AudioStream, volume_db: float = 0.0) -> void:
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	add_child(player)
	player.play()
	get_tree().create_timer(stream.get_length() + 0.1).timeout.connect(player.queue_free)