extends "res://scripts/room_controller.gd"
# Broadcast Center: аппаратная телетрансляции. Стена мониторов, два ряда рабочих мест,
# серверная за стеклом и шесть сотрудников, которые ходят и работают.

const View := preload("res://scripts/players_view.gd")
const Staff := preload("res://scripts/broadcast_staff.gd")

# Порядок мест совпадает с ролями сотрудников.
const SEATS: Array[Vector3] = [Vector3(0, 0, -1.35), Vector3(-4.4, 0, -1.35), Vector3(4.4, 0, -1.35),
	Vector3(-4.4, 0, 2.55), Vector3(0, 0, 2.55), Vector3(4.4, 0, 2.55), Vector3(-8.0, 0, 0.6), Vector3(-8.0, 0, 3.0)]
const DOOR := Vector3(-7.4, 0, 6.2)
const SERVER_SPOT := Vector3(8.3, 0, 0.0)
const TAB_OF_ROLE: Array[int] = [0, 1, 2, 3, 9, 11, 4, 5]

var director: Node = null
var people: View = null
var _state := PackedFloat32Array()
var _walk: Array[Dictionary] = []
var _air_screens: Array[MeshInstance3D] = []
var _preview_screens: Array[MeshInstance3D] = []
var _air_material: StandardMaterial3D = null
var _preview_material: StandardMaterial3D = null
var _time: float = 0.0
var _alarm: OmniLight3D = null
var _key_lights: Array[OmniLight3D] = []
var _accent_light: OmniLight3D = null
var _strip_material: StandardMaterial3D = null
var _server_lamps: StandardMaterial3D = null


func build() -> void:
	has_window = false
	spawn = Vector3(-6.6, 0.02, 4.6)
	spawn_yaw = -0.75
	create_materials()
	materials["floor_dark"] = surface("#3a3e48", 0.85, "carpet", 0.9)
	materials["slate"] = surface("#1c2027", 0.75, "plaster", 0.8)
	materials["timber"] = surface("#7a4f2c", 0.5, "wood", 0.7)
	materials["steel"] = surface("#8d959e", 0.35, "brushed", 1.5, 0.7)
	materials["counter"] = surface("#15181d", 0.25, "brushed", 1.0, 0.2)
	materials["chair"] = surface("#2a2f38", 0.9, "fabric", 3.0)
	materials["amber"] = make_glow("#ffab2e", 1.6)
	colliders = StaticBody3D.new()
	add_child(colliders)
	_shell()
	_monitor_wall()
	for i in range(SEATS.size()):
		_desk(i)
	_server_room()
	_truss()
	_corner()
	build_door(Vector3(-7.4, 0, 6.87), PI, materials["timber"])
	batch_static_meshes()


func _shell() -> void:
	add_box(Vector3(0, -0.15, 0), Vector3(20, 0.3, 14), materials["floor_dark"])
	add_box(Vector3(0, 5.1, 0), Vector3(20.4, 0.2, 14.4), materials["slate"])
	add_box(Vector3(0, 2.5, -7.1), Vector3(20.4, 5.0, 0.2), materials["slate"])
	add_box(Vector3(0, 2.5, 7.1), Vector3(20.4, 5.0, 0.2), materials["slate"])
	add_box(Vector3(-10.1, 2.5, 0), Vector3(0.2, 5.0, 14), materials["slate"])
	add_box(Vector3(10.1, 2.5, 0), Vector3(0.2, 5.0, 14), materials["slate"])
	# Деревянные диффузоры разной глубины на левой и задней стенах.
	for i in range(34):
		var depth: float = 0.08 + 0.07 * ((i * 5) % 3)
		add_box(Vector3(-9.95 + depth * 0.5, 2.3, -5.6 + i * 0.34), Vector3(depth, 2.8, 0.2), materials["timber"])
	for i in range(30):
		var depth: float = 0.08 + 0.07 * ((i * 7) % 3)
		add_box(Vector3(-4.0 + i * 0.42, 2.3, 6.98 - depth * 0.5), Vector3(0.25, 2.8, depth), materials["timber"])
	# Жёлтые кабельные каналы в полу.
	for x: float in [-2.2, 2.2]:
		add_box(Vector3(x, 0.012, 0.5), Vector3(0.14, 0.024, 9.0), materials["rubber"])
		add_box(Vector3(x, 0.027, 0.5), Vector3(0.03, 0.006, 9.0), materials["yellow"])
	add_box(Vector3(0, 0.012, -4.0), Vector3(16.0, 0.024, 0.16), materials["rubber"])
	add_collider(Vector3(0, -0.15, 0), Vector3(20, 0.3, 14))
	add_collider(Vector3(0, 2.0, -7.0), Vector3(20, 4.0, 0.3))
	add_collider(Vector3(0, 2.0, 7.1), Vector3(20, 4.0, 0.3))
	add_collider(Vector3(-10.0, 2.0, 0), Vector3(0.3, 4.0, 14))
	add_collider(Vector3(10.1, 2.0, 0), Vector3(0.3, 4.0, 14))


func _big_screen(pos: Vector3, size: Vector2, title: String, color: String, list: Array[MeshInstance3D]) -> void:
	box_at(pos, Vector3(size.x + 0.16, size.y + 0.16, 0.1), materials["black"])
	var screen := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = size
	screen.mesh = quad
	screen.position = pos + Vector3(0, 0, 0.056)
	screen.layers = ROOM_LAYER
	screen.set_meta("keep", true)
	add_child(screen)
	list.append(screen)
	add_box(pos + Vector3(0, size.y * 0.5 + 0.25, 0), Vector3(1.5, 0.28, 0.08), make_glow(color, 1.0))
	add_label(pos + Vector3(0, size.y * 0.5 + 0.25, 0.05), title, 46, Color.WHITE)


func _monitor_wall() -> void:
	add_box(Vector3(0, 2.55, -6.94), Vector3(19.2, 3.9, 0.1), materials["counter"])
	_big_screen(Vector3(-2.45, 2.75, -6.84), Vector2(4.5, 2.53), "ПРЕВЬЮ", "#1f8f52", _preview_screens)
	_big_screen(Vector3(2.45, 2.75, -6.84), Vector2(4.5, 2.53), "В ЭФИРЕ", "#c2332b", _air_screens)
	for side: float in [-1.0, 1.0]:
		for row in range(3):
			for col in range(2):
				var index: int = (0 if side < 0.0 else 6) + row * 2 + col
				var x: float = side * (6.0 + col * 1.85) if side < 0.0 else side * (7.85 - col * 1.85)
				framed_screen(Vector3(x, 3.55 - row * 1.05, -6.84), Vector2(1.66, 0.93), index)
	add_box(Vector3(0, 0.45, -6.7), Vector3(19.2, 0.9, 0.5), materials["timber"])
	add_box(Vector3(0, 0.92, -6.7), Vector3(19.2, 0.05, 0.55), materials["steel"])
	add_collider(Vector3(0, 0.6, -6.7), Vector3(19.2, 1.2, 0.55))


func _desk(role: int) -> void:
	var seat: Vector3 = SEATS[role]
	var z: float = seat.z - 0.95
	var x: float = seat.x
	add_box(Vector3(x, 0.76, z), Vector3(2.6, 0.07, 0.85), materials["counter"])
	add_box(Vector3(x, 0.8, z + 0.43), Vector3(2.6, 0.05, 0.08), materials["rubber"])
	add_box(Vector3(x, 0.45, z - 0.36), Vector3(2.5, 0.62, 0.06), materials["timber"])
	for s: float in [-1.0, 1.0]:
		add_box(Vector3(x + s * 1.24, 0.37, z), Vector3(0.1, 0.74, 0.8), materials["steel"])
	add_collider(Vector3(x, 0.55, z), Vector3(2.6, 1.1, 0.85))
	soft_shadow(Vector3(x, 0, z), Vector2(3.3, 1.5))
	office_chair(seat, 0.0, materials["chair"])
	var title: String = Staff.ROLES[role].to_upper()
	add_box(Vector3(x, 0.5, z - 0.4), Vector3(1.5, 0.2, 0.02), materials["blue_dark"])
	add_label(Vector3(x, 0.5, z - 0.42), title, 30, Color.WHITE, null, Vector3(0, PI, 0))
	add_box(Vector3(x, 0.6, z + 0.44), Vector3(1.3, 0.18, 0.02), materials["blue_dark"])
	add_label(Vector3(x, 0.6, z + 0.455), title, 28, Color.WHITE)
	match role:
		0: _mixer(x, z)
		1: _camera_desk(x, z)
		2: _replay_desk(x, z)
		3: _graphics_desk(x, z)
		4: _stats_desk(x, z)
		5: _tech_desk(x, z)
		6: _audio_desk(x, z)
		7: _light_desk(x, z)
	add_station(seat, seat + Vector3(0, 1.7, 0.75), Vector3(0, -0.45, -1), Staff.ROLES[role])


func _monitor(x: float, z: float, width: float, camera: int, yaw: float = 0.0, height: float = 1.12) -> void:
	framed_screen(Vector3(x, height, z - 0.26), Vector2(width, width * 0.5625), camera, yaw)
	add_box(Vector3(x, 0.88, z - 0.3), Vector3(0.06, 0.18, 0.04), materials["steel"])
	add_box(Vector3(x, 0.8, z - 0.28), Vector3(0.24, 0.015, 0.14), materials["black"])


# Видеомикшер: ряды кнопок программы и превью, T-рычаг.
func _mixer(x: float, z: float) -> void:
	add_box(Vector3(x, 0.84, z + 0.06), Vector3(1.55, 0.09, 0.55), materials["steel"])
	add_box(Vector3(x, 0.89, z + 0.06), Vector3(1.49, 0.02, 0.5), materials["black"])
	var rows: Array[String] = ["#ff4136", "#2ecc71", "#e9edf0"]
	for row in range(3):
		for col in range(14):
			var lit: bool = (row == 0 and col == 0) or (row == 1 and col == 6) or (row == 2 and col % 5 == 4)
			add_box(Vector3(x - 0.68 + col * 0.078, 0.915, z - 0.09 + row * 0.12), Vector3(0.055, 0.025, 0.065),
				make_glow(rows[row], 1.5) if lit else materials["white"])
	var bar := add_box(Vector3(x + 0.54, 1.0, z + 0.1), Vector3(0.03, 0.18, 0.03), materials["steel"])
	bar.rotation.x = -0.4
	add_box(Vector3(x + 0.54, 1.09, z + 0.065), Vector3(0.17, 0.04, 0.04), materials["rubber"])
	_monitor(x - 0.62, z - 0.06, 0.55, 0, 0.18, 1.18)
	_monitor(x + 0.62, z - 0.06, 0.55, 6, -0.18, 1.18)


func _camera_desk(x: float, z: float) -> void:
	for i in range(3):
		_monitor(x - 0.82 + i * 0.82, z, 0.72, [2, 0, 3][i])
	console_kit(Vector3(x - 0.2, 0.8, z + 0.05), 0.0)
	# Джойстики телеуправляемых камер.
	for s: float in [-1.0, 1.0]:
		var px: float = x + s * 0.85
		add_box(Vector3(px, 0.84, z + 0.12), Vector3(0.34, 0.08, 0.3), materials["panel"])
		add_cylinder(Vector3(px, 0.95, z + 0.12), 0.018, 0.16, materials["steel"])
		add_sphere(Vector3(px, 1.04, z + 0.12), 0.04, materials["red"])


func _replay_desk(x: float, z: float) -> void:
	for i in range(4):
		_monitor(x - 0.9 + i * 0.6, z, 0.54, [6, 7, 10, 11][i])
	console_kit(Vector3(x + 0.3, 0.8, z + 0.08), 0.0)
	# Контроллер повторов с колесом прокрутки.
	add_box(Vector3(x - 0.55, 0.84, z + 0.1), Vector3(0.55, 0.08, 0.42), materials["black"])
	add_cylinder(Vector3(x - 0.45, 0.9, z + 0.14), 0.11, 0.045, materials["steel"])
	add_cylinder(Vector3(x - 0.45, 0.93, z + 0.14), 0.035, 0.03, materials["rubber"])
	for i in range(SEATS.size()):
		add_box(Vector3(x - 0.76 + i * 0.075, 0.89, z - 0.03), Vector3(0.05, 0.02, 0.05), materials["amber"] if i == 2 else materials["white"])


func _graphics_desk(x: float, z: float) -> void:
	_monitor(x - 0.55, z, 1.0, 1, 0.1, 1.2)
	_monitor(x + 0.55, z, 1.0, 5, -0.1, 1.2)
	console_kit(Vector3(x - 0.25, 0.8, z + 0.06), 0.0)
	add_box(Vector3(x + 0.7, 0.81, z + 0.14), Vector3(0.45, 0.02, 0.32), materials["panel"])
	add_cylinder(Vector3(x + 0.98, 0.83, z + 0.1), 0.008, 0.18, materials["black"]).rotation.x = PI * 0.5


func _stats_desk(x: float, z: float) -> void:
	_monitor(x - 0.45, z, 0.82, 1)
	# Монитор с таблицей и диаграммой.
	add_box(Vector3(x + 0.5, 1.12, z - 0.28), Vector3(0.9, 0.54, 0.05), materials["black"])
	add_box(Vector3(x + 0.5, 1.12, z - 0.25), Vector3(0.82, 0.46, 0.005), materials["blue_dark"])
	for i in range(7):
		var h: float = 0.08 + ((i * 3) % 7) * 0.035
		add_box(Vector3(x + 0.18 + i * 0.105, 0.93 + h * 0.5, z - 0.243), Vector3(0.06, h, 0.004), make_glow("#54c2ff", 1.0))
	add_box(Vector3(x + 0.5, 0.88, z - 0.3), Vector3(0.06, 0.18, 0.04), materials["steel"])
	console_kit(Vector3(x - 0.15, 0.8, z + 0.06), 0.0)
	add_box(Vector3(x + 0.75, 0.805, z + 0.15), Vector3(0.28, 0.008, 0.36), materials["white"])


func _light_desk(x: float, z: float) -> void:
	_monitor(x - 0.65, z, 0.62, 4)
	_monitor(x + 0.65, z, 0.62, 8)
	add_box(Vector3(x, 0.84, z + 0.1), Vector3(1.3, 0.06, 0.5), materials["black"])
	for i in range(8):
		add_box(Vector3(x - 0.48 + i * 0.14, 0.875, z + 0.12), Vector3(0.1, 0.012, 0.3), materials["steel"])
		add_box(Vector3(x - 0.48 + i * 0.14, 0.89, z + 0.04 + (i * 3 % 5) * 0.045), Vector3(0.06, 0.02, 0.05), materials["white"])
		add_box(Vector3(x - 0.48 + i * 0.14, 0.9, z - 0.1), Vector3(0.05, 0.01, 0.04), make_glow(["#ff3b30", "#35d17b", "#2a8cff", "#ffd23f"][i % 4], 1.2))


func _audio_desk(x: float, z: float) -> void:
	_monitor(x - 0.65, z, 0.62, 2)
	_monitor(x + 0.65, z, 0.62, 10)
	# Микшерный пульт: ряды фейдеров и индикаторы уровня.
	add_box(Vector3(x, 0.84, z + 0.1), Vector3(1.3, 0.06, 0.5), materials["black"])
	for i in range(12):
		add_box(Vector3(x - 0.55 + i * 0.1, 0.875, z + 0.12), Vector3(0.012, 0.01, 0.3), materials["steel"])
		add_box(Vector3(x - 0.55 + i * 0.1, 0.885, z + 0.05 + (i * 5 % 7) * 0.03), Vector3(0.04, 0.02, 0.05), materials["white"])
		add_box(Vector3(x - 0.55 + i * 0.1, 0.9, z - 0.08), Vector3(0.03, 0.01, 0.03), make_glow("#35d17b" if i % 4 else "#ffd23f", 1.2))
	add_box(Vector3(x, 1.0, z - 0.3), Vector3(0.9, 0.3, 0.05), materials["panel"])
	for i in range(8):
		add_cylinder(Vector3(x - 0.3 + i * 0.085, 1.0, z - 0.26), 0.025, 0.02, materials["steel"]).rotation.x = PI * 0.5


func _tech_desk(x: float, z: float) -> void:
	_monitor(x - 0.65, z, 0.62, 4)
	_monitor(x + 0.65, z, 0.62, 9)
	# Патч-панель с кабелями и измеритель сигнала.
	add_box(Vector3(x, 1.02, z - 0.27), Vector3(0.55, 0.42, 0.12), materials["panel"])
	for row in range(3):
		for col in range(SEATS.size()):
			add_cylinder(Vector3(x - 0.2 + col * 0.08, 0.91 + row * 0.11, z - 0.2), 0.018, 0.02, materials["black"]).rotation.x = PI * 0.5
	for i in range(4):
		var cable: Material = [materials["yellow"], materials["blue"], materials["red"], materials["green"]][i]
		add_box(Vector3(x - 0.16 + i * 0.11, 0.84, z - 0.14 + i * 0.015), Vector3(0.015, 0.015, 0.16), cable)
	console_kit(Vector3(x, 0.8, z + 0.1), 0.0)


func _server_room() -> void:
	var glass := make_mat("#9fdcf0", 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color.a = 0.09
	for segment: Array in [[-2.65, 3.9], [2.65, 3.9]]:
		add_box(Vector3(7.3, 1.5, segment[0]), Vector3(0.04, 3.0, segment[1]), glass)
		add_collider(Vector3(7.3, 1.5, segment[0]), Vector3(0.15, 3.0, segment[1]))
	for z: float in [-4.6, -2.65, -0.7, 0.7, 2.65, 4.6]:
		add_box(Vector3(7.3, 1.5, z), Vector3(0.09, 3.0, 0.09), materials["steel"])
	add_box(Vector3(7.3, 3.04, 0), Vector3(0.16, 0.1, 9.3), materials["steel"])
	for z: float in [-4.6, 4.6]:
		add_box(Vector3(8.65, 1.5, z), Vector3(2.7, 3.0, 0.1), materials["slate"])
		add_collider(Vector3(8.65, 1.5, z), Vector3(2.7, 3.0, 0.15))
	add_label(Vector3(7.22, 2.7, 0), "АППАРАТНАЯ СЕРВЕРОВ", 40, Color("#bfe8ff"), null, Vector3(0, -PI * 0.5, 0))
	_server_lamps = make_glow("#35d17b", 2.0)
	for n in range(7):
		var z: float = -3.9 + n * 1.3
		add_box(Vector3(9.55, 1.3, z), Vector3(0.75, 2.6, 1.1), materials["black"])
		for row in range(13):
			var y: float = 0.18 + row * 0.18
			add_box(Vector3(9.16, y, z), Vector3(0.03, 0.14, 0.96), materials["panel"])
			for k in range(3):
				add_box(Vector3(9.14, y, z - 0.38 + k * 0.1), Vector3(0.01, 0.025, 0.04),
					_server_lamps if (row + k + n) % 4 else materials["amber"])
	add_collider(Vector3(9.55, 1.3, 0), Vector3(0.8, 2.6, 9.0))
	_alarm = add_light(Vector3(8.4, 3.2, 0), Color("#ff3b30"), 0.0, 6.0)


func _truss() -> void:
	# Открытая ферма со студийными приборами.
	for z: float in [-4.5, -0.5, 3.5]:
		for dy: float in [0.0, 0.3]:
			add_box(Vector3(0, 4.45 + dy, z), Vector3(19.6, 0.05, 0.05), materials["steel"])
		for i in range(32):
			var brace := add_box(Vector3(-9.45 + i * 0.61, 4.6, z), Vector3(0.03, 0.42, 0.03), materials["steel"])
			brace.rotation.z = 0.75 if i % 2 == 0 else -0.75
		for x: float in [-6.6, -2.2, 2.2, 6.6]:
			add_cylinder(Vector3(x, 4.3, z), 0.16, 0.26, materials["black"])
			add_cylinder(Vector3(x, 4.16, z), 0.12, 0.02, make_glow("#fff1d0", 2.2))
	_strip_material = make_glow("#2a8cff", 1.6)
	add_box(Vector3(0, 4.95, -6.2), Vector3(17.0, 0.05, 0.12), _strip_material)
	for p: Vector3 in [Vector3(-5.0, 4.0, -2.0), Vector3(0, 4.0, -2.0), Vector3(5.0, 4.0, -2.0),
			Vector3(-5.0, 4.0, 3.0), Vector3(0, 4.0, 3.0), Vector3(5.0, 4.0, 3.0)]:
		_key_lights.append(add_light(p, Color("#ffe9c8"), 0.42, 7.0))
	_accent_light = add_light(Vector3(0, 3.0, -5.4), Color("#3d8ce8"), 0.45, 7.0)


# Кофейный уголок и стойка с гарнитурами.
func _corner() -> void:
	add_box(Vector3(-9.3, 0.5, 4.9), Vector3(0.7, 1.0, 2.2), materials["timber"])
	add_box(Vector3(-9.3, 1.03, 4.9), Vector3(0.8, 0.05, 2.3), materials["steel"])
	add_box(Vector3(-9.35, 1.27, 4.4), Vector3(0.4, 0.42, 0.34), materials["black"])
	for i in range(4):
		add_cylinder(Vector3(-9.15, 1.11, 5.0 + i * 0.18), 0.045, 0.1, materials["white"])
	add_collider(Vector3(-9.3, 0.6, 4.9), Vector3(0.75, 1.2, 2.2))
	soft_shadow(Vector3(-9.3, 0, 4.9), Vector2(1.3, 2.8))
	for i in range(5):
		var z: float = 1.2 + i * 0.32
		add_box(Vector3(-9.72, 1.6, z), Vector3(0.14, 0.05, 0.05), materials["steel"])
		add_box(Vector3(-9.66, 1.5, z), Vector3(0.05, 0.18, 0.22), materials["black"])


# ---------------- Выходы эфира и сотрудники ----------------

func bind_broadcast(broadcast_director: Node) -> void:
	director = broadcast_director
	director.set_meta("seat_names", ["режиссёрский пульт, центр", "пульт камер, слева", "стол повторов, справа",
		"графический пост, у окна", "стол статистики, центр", "техпост, у серверной", "звуковой пульт, у двери", "пост света и экранов, слева"])
	_air_material = StandardMaterial3D.new()
	_air_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_air_material.albedo_texture = director.air_texture()
	_preview_material = _air_material.duplicate()
	for screen in _air_screens:
		screen.material_override = _air_material
	for screen in _preview_screens:
		screen.material_override = _preview_material
	people = View.new()
	add_child(people)
	var looks: Array[Dictionary] = []
	var shirts: Array[String] = ["#2d3a55", "#6b2f3a", "#1f5b57", "#7a4a9e", "#8a8f98", "#c9701f", "#3f6b2f", "#8a3b6b"]
	var skins: Array[String] = ["#e0b08a", "#d9a57f", "#c68e6a", "#e0b08a", "#8d5a3b", "#c68e6a", "#d9a57f", "#e0b08a"]
	var hairs: Array[String] = ["#7a5630", "#17120f", "#17120f", "#3b2516", "#c9a45c", "#3b2516", "#17120f", "#5a3a1f"]
	for i in range(SEATS.size()):
		var trousers := Color("#23262d")
		looks.append({"skin": Color(skins[i]), "hair": Color(hairs[i]), "hair_style": (i + 1) % 3,
			"shirt": Color(shirts[i]), "shorts": trousers, "socks": trousers, "number_color": Color(shirts[i]).darkened(0.3),
			"boots": Color("#111216"), "long_sleeves": true})
	people.build(looks)
	people.set_layer(ROOM_LAYER)
	_state.resize(SEATS.size() * View.STRIDE)
	for i in range(SEATS.size()):
		_walk.append({"pos": DOOR, "path": [], "goal": DOOR, "shown": false, "yaw": 0.0, "phase": 0.0})
		# Уже нанятые сразу сидят на местах.
		if director.staff.members[i]["hired"]:
			_walk[i]["pos"] = SEATS[i]
			_walk[i]["goal"] = SEATS[i]
			_walk[i]["shown"] = true
	_update_people(0.0)
	director.gear.bind_room(self)


func _route(from: Vector3, to: Vector3) -> Array:
	# Проход между столами: выйти за спинку, дойти по боковому коридору, свернуть к цели.
	var aisle: float = 2.2 if to.x + from.x >= 0.0 else -2.2
	if absf(to.x) > 7.0 or absf(from.x) > 7.5:
		aisle = 6.4 if maxf(to.x, from.x) > 7.0 else -6.4
	var out: Array = []
	if absf(from.x - 8.3) < 1.2:
		out.append(Vector3(6.4, 0, 0))
	elif from != DOOR:
		out.append(Vector3(from.x, 0, from.z + 0.85))
		out.append(Vector3(aisle, 0, from.z + 0.85))
	else:
		out.append(Vector3(aisle, 0, 4.6))
	if absf(to.x - 8.3) < 1.2:
		out.append_array([Vector3(6.4, 0, 0), to])
	else:
		out.append_array([Vector3(aisle, 0, to.z + 0.85), Vector3(to.x, 0, to.z + 0.85), to])
	return out


func _update_people(delta: float) -> void:
	var server_fault: bool = not director.fault_of("server").is_empty() or not director.fault_of("uplink").is_empty()
	for i in range(SEATS.size()):
		var w: Dictionary = _walk[i]
		var hired: bool = director.staff.members[i]["hired"]
		var want: Vector3 = SEATS[i] if hired else DOOR
		if hired and i == Staff.TECH and server_fault and director.staff.working(Staff.TECH):
			want = SERVER_SPOT
		if hired:
			w["shown"] = true
		if w["goal"] != want:
			w["path"] = _route(w["goal"], want)
			w["goal"] = want
		var speed: float = 0.0
		var path: Array = w["path"]
		if not path.is_empty():
			speed = 1.5
			var step: float = speed * delta
			var to: Vector3 = path[0] - w["pos"]
			if to.length() <= step:
				w["pos"] = path.pop_front()
			else:
				w["pos"] += to.normalized() * step
				w["yaw"] = atan2(-to.x, -to.z)
			w["phase"] = fmod(w["phase"] + speed * delta * 2.6, TAU)
		elif not hired:
			w["shown"] = false
		var seated: bool = path.is_empty() and w["goal"] == SEATS[i]
		if seated:
			w["yaw"] = 0.0
		elif path.is_empty() and w["goal"] == SERVER_SPOT:
			w["yaw"] = -PI * 0.5
		var o: int = i * View.STRIDE
		_state[o + View.X] = w["pos"].x
		_state[o + View.Z] = w["pos"].z
		_state[o + View.YAW] = w["yaw"]
		_state[o + View.PHASE] = w["phase"]
		_state[o + View.SPEED] = speed
		_state[o + View.POSE] = View.SIT if seated else View.RUN
		var busy: bool = director.staff.working(i)
		_state[o + View.AMOUNT] = sin(_time * (9.0 if busy else 1.0) + i * 1.7) * (1.0 if busy else 0.2) if seated else 0.0
		people.set_person_visible(i, w["shown"])
	people.apply(_state)


func _process(delta: float) -> void:
	if director == null:
		return
	_time += delta
	# Текстура превью меняется вместе с переключением микшера.
	_preview_material.albedo_texture = director.preview_texture()
	_update_people(delta)
	var alarm: bool = not director.faults.is_empty()
	_alarm.light_energy = (0.6 + 0.6 * sin(_time * 8.0)) if alarm else 0.0


# Персональная вкладка пульта для рабочего места.
func tab_for_station(index: int) -> int:
	return TAB_OF_ROLE[index]
