extends Node
# Камеры стадиона. Все SubViewport используют общий World3D, поэтому показывают
# ровно тех же игроков и мяч, что видны через окно.

const NAMES: Array[String] = ["Главная", "Тактическая", "Ворота левые", "Ворота правые", "Бровка",
	"Обратная сторона", "Крупный план", "Офсайдная", "Линия ворот П", "Линия ворот Л", "3D линия ворот", "Крупный план 2"]
const LIVE := 64 # люди и мяч прямой игры (у повтора трансляции свой слой)
const STADIUM_MASK := 1 | 8 | LIVE # стадион, ворота, люди
const GOAL_MODEL_MASK := 1 | LIVE # без ворот: перекладина не закрывает линию
const CROWD_DETAIL := 16
const CROWD_FAR := 32
const LINES_MASK := 4
const FEED_SIZE := Vector2i(384, 216)

var stadium: Node3D = null
var ball: Node3D = null
var feeds: Array[SubViewport] = []
var cameras: Array[Camera3D] = []
var program: SubViewport = null
var program_camera: Camera3D = null
var program_index: int = 0
var zoom: float = 1.0
var program_open: bool = false
var pan := Vector2.ZERO # смещение прицела операторской камеры, градусы
var quad_open: bool = false
var quad_views: Array[SubViewport] = []
var quad_cameras: Array[Camera3D] = []
var quad_indices: Array[int] = [0, 7, 6, 11]
var line_x: float = INF # офсайдная камера встаёт напротив построенной линии
var feeds_per_frame: int = 2
var _next: int = 0
var _focus := Vector3.ZERO


func build(stadium_node: Node3D, ball_node: Node3D) -> void:
	stadium = stadium_node
	ball = ball_node
	for i in range(NAMES.size()):
		var view := _viewport(FEED_SIZE)
		var camera := Camera3D.new()
		camera.cull_mask = (GOAL_MODEL_MASK if i == 10 else STADIUM_MASK) | CROWD_FAR
		camera.far = 400.0
		view.add_child(camera)
		camera.current = true
		feeds.append(view)
		cameras.append(camera)
		_place(camera, i, 1.0)
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
	program = _viewport(Vector2i(1280, 720))
	program.msaa_3d = Viewport.MSAA_2X
	program_camera = Camera3D.new()
	program_camera.cull_mask = STADIUM_MASK | LINES_MASK | CROWD_DETAIL
	program_camera.far = 400.0
	program.add_child(program_camera)
	program_camera.current = true
	for i in range(4):
		var view := _viewport(Vector2i(640, 360))
		var camera := Camera3D.new()
		camera.far = 400.0
		view.add_child(camera)
		camera.current = true
		quad_views.append(view)
		quad_cameras.append(camera)


func _viewport(size: Vector2i) -> SubViewport:
	var view := SubViewport.new()
	view.size = size
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	return view


func assign_screens(screens: Array[MeshInstance3D], indices: Array[int]) -> void:
	var materials: Array[StandardMaterial3D] = []
	for view in feeds:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_texture = view.get_texture()
		materials.append(material)
	for i in range(screens.size()):
		screens[i].material_override = materials[indices[i]]


func set_program(index: int) -> void:
	program_index = index
	zoom = 1.0
	pan = Vector2.ZERO


func pan_by(degrees: Vector2) -> void:
	pan = (pan + degrees).clamp(Vector2(-25, -15), Vector2(25, 15))


func set_quad(open: bool) -> void:
	quad_open = open
	for view in quad_views:
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if open else SubViewport.UPDATE_DISABLED
	program.render_target_update_mode = SubViewport.UPDATE_DISABLED if open or not program_open \
		else SubViewport.UPDATE_ALWAYS


func set_program_open(open: bool) -> void:
	program_open = open
	program.render_target_update_mode = SubViewport.UPDATE_ALWAYS if open else SubViewport.UPDATE_DISABLED
	if not open:
		set_quad(false)


func _process(delta: float) -> void:
	if stadium == null:
		return
	_focus = _focus.lerp(ball.position, minf(1.0, delta * (20.0 if program_open else 5.0)))
	if program_open:
		program_camera.cull_mask = (GOAL_MODEL_MASK if program_index == 10 else STADIUM_MASK) | LINES_MASK | CROWD_DETAIL
		_place(program_camera, program_index, zoom)
		program_camera.rotate_y(-deg_to_rad(pan.x))
		program_camera.rotate_object_local(Vector3.RIGHT, -deg_to_rad(pan.y))
	if quad_open:
		for i in range(4):
			var index: int = quad_indices[i]
			quad_cameras[i].cull_mask = (GOAL_MODEL_MASK if index == 10 else STADIUM_MASK | LINES_MASK) | CROWD_FAR
			_place(quad_cameras[i], index, 1.0)
	# Мониторы обновляются по очереди: все живые, но видеокарта не перегружена.
	var count: int = 1 if program_open else feeds_per_frame
	if quad_open:
		count = 0
	for n in range(count):
		_place(cameras[_next], _next, 1.0)
		feeds[_next].render_target_update_mode = SubViewport.UPDATE_ONCE
		_next = (_next + 1) % feeds.size()


func _place(camera: Camera3D, index: int, magnify: float, focus: Vector3 = Vector3.INF) -> void:
	var f: Vector3 = _focus if focus == Vector3.INF else focus
	var from := Vector3.ZERO
	var to := Vector3(f.x, 0.8, f.z)
	var fov: float = 35.0
	match index:
		0: from = Vector3(f.x * 0.5, 22, -55); fov = 24.0
		1: from = Vector3(0, 55, -66); to = Vector3(0, 0, -2); fov = 56.0
		2: from = Vector3(-68, 11, 0); fov = 30.0
		3: from = Vector3(68, 11, 0); fov = 30.0
		4: from = Vector3(f.x - 3.0, 2.4, -39); fov = 34.0
		5: from = Vector3(f.x * 0.6, 14, 46); fov = 24.0
		6: from = Vector3(f.x - 6.0, 5.5, f.z - 14.0); fov = 34.0
		7:
			var x: float = line_x if program_open and line_x != INF else f.x
			from = Vector3(x, 24, -52); to = Vector3(x, 0, f.z * 0.5); fov = 27.0
		8: from = Vector3(52.45, 6.5, -15); to = Vector3(52.45, 0.4, 1.0); fov = 26.0
		9: from = Vector3(-52.45, 6.5, -15); to = Vector3(-52.45, 0.4, 1.0); fov = 26.0
		10:
			var side: float = 1.0 if f.x >= 0.0 else -1.0
			from = Vector3(52.44 * side, 16, -0.3); to = Vector3(52.44 * side, 0, f.z); fov = 20.0
		11: from = Vector3(f.x + 6.0, 5.5, f.z + 14.0); fov = 34.0
	var xf: Transform3D = stadium.global_transform
	camera.fov = clampf(fov / magnify, 4.0, 80.0)
	camera.look_at_from_position(xf * from, xf * to, Vector3.UP)


# Точка клика по картинке повтора → координаты на газоне.
func ground_point(pixel: Vector2) -> Vector3:
	var origin: Vector3 = stadium.to_local(program_camera.project_ray_origin(pixel))
	var far_point: Vector3 = stadium.to_local(program_camera.project_ray_origin(pixel)
		+ program_camera.project_ray_normal(pixel) * 100.0)
	var dir: Vector3 = (far_point - origin).normalized()
	if absf(dir.y) < 0.001:
		return Vector3.INF
	return origin - dir * (origin.y / dir.y)
