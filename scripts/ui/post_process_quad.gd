extends MeshInstance3D
## 挂在 Camera3D 下的一块全屏面片，用来运行后期 Shader。
## 每帧按摄像机视野和画面宽高比调整大小，保证刚好铺满屏幕。

@export var distance_from_camera: float = 1.0

@onready var _camera: Camera3D = get_parent() as Camera3D


func _process(_delta: float) -> void:
	if _camera == null:
		return
	var height := 2.0 * distance_from_camera * tan(deg_to_rad(_camera.fov) * 0.5) * 1.02
	var aspect := get_viewport().get_visible_rect().size
	var width := height * (aspect.x / maxf(aspect.y, 0.001))
	scale = Vector3(width, height, 1.0)
	position = Vector3(0.0, 0.0, -distance_from_camera)
