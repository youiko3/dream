extends MeshInstance3D
## 跳跃拖尾：玩家在空中移动时，沿走过的路径生成一条面向镜头的半透明飘带。
## 落地后飘带会逐渐缩短消失。

@export var max_points: int = 24
## 两个记录点之间的最小距离（米）
@export var min_point_distance: float = 0.08
## 飘带宽度（米）
@export var trail_width: float = 0.5
## 只有速度大于这个值才记录
@export var min_speed: float = 1.0
## 记录点相对玩家脚底的高度
@export var height_offset: float = 0.5

@onready var _player: CharacterBody3D = get_parent() as CharacterBody3D

var _points: Array[Vector3] = []
var _mesh := ImmediateMesh.new()


func _ready() -> void:
	mesh = _mesh
	# 顶点直接使用世界坐标，不受玩家节点变换影响
	top_level = true
	global_transform = Transform3D.IDENTITY
	# 网格每帧重建，包围盒来不及更新时会被误认为在画面外而不绘制，这里手动给一个足够大的范围
	custom_aabb = AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))
	# 画在全屏效果之后，避免被它盖住
	if material_override:
		material_override.render_priority = 10


func _physics_process(_delta: float) -> void:
	if _player == null:
		return

	var airborne := not _player.is_on_floor()
	var fast := _player.velocity.length() > min_speed
	var head := _player.global_position + Vector3.UP * height_offset

	if airborne and fast:
		# 移动足够距离才记录一个新点，避免原地抖动产生碎片
		if _points.is_empty() or head.distance_to(_points[0]) > min_point_distance:
			_points.push_front(head)
			while _points.size() > max_points:
				_points.pop_back()
	elif not _points.is_empty():
		# 不在空中时，从尾巴开始逐帧缩短
		_points.pop_back()

	if _points.size() < 2:
		if _mesh.get_surface_count() > 0:
			_mesh.clear_surfaces()
		return

	var camera: Camera3D = get_viewport().get_camera_3d()
	var camera_pos: Vector3 = camera.global_position if camera else head + Vector3.UP * 10.0
	var count := _points.size()

	# 先算出每个记录点左右两侧的顶点位置
	var left: Array[Vector3] = []
	var right: Array[Vector3] = []
	for i in count:
		var p := _points[i]
		var prev := _points[maxi(i - 1, 0)]
		var next := _points[mini(i + 1, count - 1)]
		var along := prev - next
		if along.length_squared() < 0.000001:
			along = Vector3.UP
		var to_camera := camera_pos - p
		# 飘带宽度方向：垂直于运动方向，并尽量朝向镜头
		var side := along.cross(to_camera)
		if side.length_squared() < 0.000001:
			side = along.cross(Vector3.UP)
		side = side.normalized() * trail_width * 0.5 * (1.0 - float(i) / float(count))
		left.append(p + side)
		right.append(p - side)

	# 每一节用两个三角形拼成，直接写入顶点，不使用索引
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material_override)
	for i in count - 1:
		var t0 := float(i) / float(count - 1)
		var t1 := float(i + 1) / float(count - 1)
		_mesh.surface_set_uv(Vector2(t0, 0.0))
		_mesh.surface_add_vertex(left[i])
		_mesh.surface_set_uv(Vector2(t0, 1.0))
		_mesh.surface_add_vertex(right[i])
		_mesh.surface_set_uv(Vector2(t1, 0.0))
		_mesh.surface_add_vertex(left[i + 1])

		_mesh.surface_set_uv(Vector2(t0, 1.0))
		_mesh.surface_add_vertex(right[i])
		_mesh.surface_set_uv(Vector2(t1, 1.0))
		_mesh.surface_add_vertex(right[i + 1])
		_mesh.surface_set_uv(Vector2(t1, 0.0))
		_mesh.surface_add_vertex(left[i + 1])
	_mesh.surface_end()
