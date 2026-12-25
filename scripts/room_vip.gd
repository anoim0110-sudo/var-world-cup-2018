extends "res://scripts/room_controller.gd"
# VIP VAR: ложа на трибуне. Эркерное остекление, дерево, кожа, тёплый свет.


func build() -> void:
	spawn = Vector3(0.0, 0.02, 2.2)
	spawn_yaw = -0.55
	create_materials()
	apply_texture(materials["seat"], "fabric", 2.5)
	materials["wood"] = surface("#6b4429", 0.35, "wood", 0.6)
	materials["wood_dark"] = surface("#3a2417", 0.4, "wood", 0.8)
	materials["carpet"] = surface("#1d2b4f", 0.95, "carpet", 0.8)
	materials["leather"] = surface("#8a5a36", 0.45, "fabric", 3.0)
	materials["cream"] = surface("#e8dfcf", 0.8, "plaster", 0.7)
	materials["gold"] = surface("#c9a24b", 0.3, "brushed", 1.5, 0.6)
	materials["marble"] = surface("#d9d6d1", 0.15, "concrete", 0.5)
	materials["plant"] = surface("#2f6b38", 0.8, "carpet", 3.0)
	colliders = StaticBody3D.new()
	add_child(colliders)
	_shell()
	_glass_front()
	_video_wall()
	for x: float in [-2.7, 2.7]:
		_console(x, "VIP VAR" if x < 0 else "VIP AVAR")
	_bar()
	_lounge()
	_ceiling()
	build_door(Vector3(4.4, 0, 5.37), PI, materials["wood_dark"])
	batch_static_meshes()


func _shell() -> void:
	# Паркет «палубой» с чередованием досок.
	for i in range(22):
		add_box(Vector3(-0.25, -0.1, -5.25 + i * 0.5), Vector3(13.5, 0.2, 0.495),
			materials["wood"] if i % 2 == 0 else materials["wood_dark"])
	add_box(Vector3(6.75, -0.11, 0), Vector3(0.5, 0.2, 11.0), materials["marble"])
	add_box(Vector3(-0.3, 0.004, -0.4), Vector3(9.4, 0.012, 5.6), materials["carpet"])
	for z: float in [-3.25, 2.45]:
		add_box(Vector3(-0.3, 0.012, z), Vector3(9.4, 0.01, 0.07), materials["gold"])
	add_box(Vector3(-0.25, 2.1, -5.6), Vector3(13.8, 4.2, 0.2), materials["wood_dark"])
	add_box(Vector3(-0.25, 2.1, 5.5), Vector3(13.8, 4.2, 0.2), materials["cream"])
	add_box(Vector3(-7.1, 2.1, 0), Vector3(0.2, 4.2, 11.0), materials["cream"])
	# Деревянные панели по низу светлых стен.
	add_box(Vector3(-6.97, 0.55, 0), Vector3(0.06, 1.1, 11.0), materials["wood"])
	add_box(Vector3(-0.25, 0.55, 5.37), Vector3(13.6, 1.1, 0.06), materials["wood"])
	add_box(Vector3(-6.93, 1.12, 0), Vector3(0.08, 0.05, 11.0), materials["gold"])
	add_collider(Vector3(0, -0.15, 0), Vector3(14, 0.3, 11))
	add_collider(Vector3(0, 2.0, -5.45), Vector3(14, 4.0, 0.3))
	add_collider(Vector3(0, 2.0, 5.55), Vector3(14, 4.0, 0.3))
	add_collider(Vector3(-7.1, 2.0, 0), Vector3(0.3, 4.0, 11))


# Панорамный эркер из трёх плоскостей, стекло почти от пола.
func _glass_front() -> void:
	var glass := make_mat("#bfe0f0", 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color.a = 0.05
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var points: Array[Vector2] = [Vector2(5.0, -5.5), Vector2(6.8, -2.6), Vector2(6.8, 2.6), Vector2(5.0, 5.5)]
	for i in range(3):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var mid: Vector2 = (a + b) * 0.5
		var length: float = a.distance_to(b)
		var yaw: float = atan2(b.x - a.x, b.y - a.y)
		box_at(Vector3(mid.x, 0.14, mid.y), Vector3(0.2, 0.28, length), materials["wood"], yaw)
		box_at(Vector3(mid.x, 4.0, mid.y), Vector3(0.24, 0.5, length), materials["wood_dark"], yaw)
		box_at(Vector3(mid.x, 2.0, mid.y), Vector3(0.02, 3.5, length), glass, yaw)
		box_at(Vector3(mid.x, 1.05, mid.y), Vector3(0.09, 0.05, length), materials["gold"], yaw)
		add_collider(Vector3(mid.x, 2.0, mid.y), Vector3(0.3, 4.0, length + 0.1), yaw)
	for p: Vector2 in points:
		add_box(Vector3(p.x, 2.1, p.y), Vector3(0.09, 4.2, 0.09), materials["gold"])
	# Глухие боковины за эркером.
	for s: float in [-1.0, 1.0]:
		add_box(Vector3(5.85, 2.1, s * 5.58), Vector3(1.9, 4.2, 0.2), materials["wood_dark"])


func _video_wall() -> void:
	# Вертикальные деревянные рейки с золотыми вставками.
	for i in range(44):
		add_box(Vector3(-6.7 + i * 0.3, 2.1, -5.46), Vector3(0.11, 4.1, 0.08), materials["wood"])
	add_box(Vector3(-0.3, 2.35, -5.37), Vector3(9.2, 2.9, 0.08), materials["black"])
	for y: float in [0.86, 3.84]:
		add_box(Vector3(-0.3, y, -5.34), Vector3(9.3, 0.06, 0.1), materials["gold"])
	framed_screen(Vector3(-0.3, 2.35, -5.28), Vector2(4.3, 2.42), 0)
	for side: float in [-1.0, 1.0]:
		for row in range(3):
			framed_screen(Vector3(-0.3 + side * 3.3, 1.45 + row * 0.9, -5.28), Vector2(1.45, 0.82),
				(row + 1) if side < 0.0 else (row + 6))
	add_label(Vector3(-0.3, 4.02, -5.3), "VIP  ·  VIDEO ASSISTANT REFEREE", 44, Color("#f0d48a"))
	add_box(Vector3(-0.3, 0.3, -5.2), Vector3(9.0, 0.6, 0.45), materials["wood_dark"])
	add_box(Vector3(-0.3, 0.62, -5.2), Vector3(9.1, 0.04, 0.5), materials["marble"])
	add_collider(Vector3(-0.3, 0.6, -5.2), Vector3(9.1, 1.2, 0.5))


# Изогнутый пульт из трёх секций.
func _console(x: float, role: String) -> void:
	var z := -1.4
	for i in range(-1, 2):
		var yaw: float = -i * 0.38
		var pos := Vector3(x + i * 0.98, 0, z + absi(i) * 0.19)
		box_at(pos + Vector3(0, 0.76, 0), Vector3(1.04, 0.07, 0.8), materials["wood"], yaw)
		box_at(pos + Vector3(0, 0.8, 0) + Vector3(sin(yaw), 0, cos(yaw)) * 0.4, Vector3(1.04, 0.035, 0.05), materials["gold"], yaw)
		box_at(pos + Vector3(0, 0.38, 0) - Vector3(sin(yaw), 0, cos(yaw)) * 0.25, Vector3(0.98, 0.7, 0.08), materials["wood_dark"], yaw)
		var screen := pos + Vector3(0, 1.17, 0) - Vector3(sin(yaw), 0, cos(yaw)) * 0.2
		framed_screen(screen, Vector2(0.8, 0.46), [[2, 7, 3], [4, 10, 5]][0 if x < 0 else 1][i + 1], yaw)
		add_box(screen + Vector3(0, -0.3, -0.04), Vector3(0.08, 0.2, 0.05), materials["gold"])
	console_kit(Vector3(x, 0.795, z + 0.1), 0.0)
	add_box(Vector3(x, 0.55, z + 0.39), Vector3(0.7, 0.14, 0.03), materials["gold"])
	add_label(Vector3(x, 0.55, z + 0.42), role, 30, Color("#1a1208"))
	office_chair(Vector3(x, 0, z + 1.05), 0.0, materials["leather"])
	soft_shadow(Vector3(x, 0, z), Vector2(3.6, 1.6))
	add_collider(Vector3(x, 0.55, z), Vector3(3.0, 1.1, 0.95))
	add_station(Vector3(x, 0, z + 1.05), Vector3(x, 1.5, z + 0.75), Vector3(0, -0.14, -1), role)


func _bar() -> void:
	add_box(Vector3(-5.6, 0.55, -1.6), Vector3(0.7, 1.1, 3.6), materials["wood_dark"])
	add_box(Vector3(-5.55, 1.13, -1.6), Vector3(0.9, 0.06, 3.8), materials["marble"])
	add_box(Vector3(-5.23, 0.22, -1.6), Vector3(0.05, 0.05, 3.5), materials["gold"])
	for i in range(3):
		var z: float = -2.8 + i * 1.2
		add_cylinder(Vector3(-4.8, 0.4, z), 0.035, 0.8, materials["metal"])
		add_cylinder(Vector3(-4.8, 0.84, z), 0.22, 0.09, materials["leather"])
		add_cylinder(Vector3(-4.8, 0.03, z), 0.24, 0.05, materials["metal"])
	for shelf in range(3):
		var y: float = 1.55 + shelf * 0.55
		add_box(Vector3(-6.85, y, -1.6), Vector3(0.3, 0.04, 3.4), materials["marble"])
		add_box(Vector3(-6.98, y + 0.24, -1.6), Vector3(0.02, 0.4, 3.4), make_glow("#ffcf87", 0.7))
		for i in range(12):
			var z: float = -3.1 + i * 0.27
			var bottle: Material = [materials["green"], materials["red"], materials["gold"], materials["glass"]][(i + shelf) % 4]
			add_cylinder(Vector3(-6.82, y + 0.17, z), 0.055, 0.28, bottle)
			add_cylinder(Vector3(-6.82, y + 0.36, z), 0.02, 0.1, bottle)
	add_collider(Vector3(-5.6, 0.6, -1.6), Vector3(0.9, 1.2, 3.8))
	soft_shadow(Vector3(-5.6, 0, -1.6), Vector2(1.4, 4.4))
	# Витрина с кубком.
	add_box(Vector3(-6.5, 0.5, 2.4), Vector3(0.7, 1.0, 0.7), materials["wood_dark"])
	add_cylinder(Vector3(-6.5, 1.06, 2.4), 0.16, 0.12, materials["green"])
	add_cylinder(Vector3(-6.5, 1.3, 2.4), 0.06, 0.38, materials["gold"])
	add_cylinder(Vector3(-6.5, 1.47, 2.4), 0.11, 0.12, materials["gold"])
	add_sphere(Vector3(-6.5, 1.63, 2.4), 0.14, materials["gold"])
	add_label(Vector3(-6.13, 0.7, 2.4), "RUSSIA 2018", 34, Color("#f0d48a"), null, Vector3(0, PI * 0.5, 0))
	add_collider(Vector3(-6.5, 0.6, 2.4), Vector3(0.7, 1.2, 0.7))
	soft_shadow(Vector3(-6.5, 0, 2.4), Vector2(1.3, 1.3))


func _sofa(pos: Vector3, yaw: float, width: float) -> void:
	var f := Vector3(sin(yaw), 0, cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	box_at(pos + Vector3(0, 0.25, 0), Vector3(width, 0.3, 0.9), materials["leather"], yaw)
	box_at(pos + Vector3(0, 0.62, 0) - f * 0.36, Vector3(width, 0.55, 0.22), materials["leather"], yaw)
	for side: float in [-1.0, 1.0]:
		box_at(pos + Vector3(0, 0.46, 0) + s * side * (width * 0.5 + 0.08), Vector3(0.2, 0.55, 0.92), materials["leather"], yaw)
	var cushions: int = int(width / 0.7)
	for i in range(cushions):
		var offset: float = -width * 0.5 + (i + 0.5) * width / cushions
		box_at(pos + Vector3(0, 0.45, 0) + s * offset + f * 0.08, Vector3(width / cushions - 0.04, 0.12, 0.66), materials["leather"], yaw)
	soft_shadow(pos, Vector2(width + 0.8, 1.5), yaw)
	add_collider(pos + Vector3(0, 0.45, 0), Vector3(width + 0.4, 0.9, 0.95), yaw)


func _lounge() -> void:
	_sofa(Vector3(-2.6, 0, 4.6), PI, 2.6)
	_sofa(Vector3(-5.2, 0, 3.9), PI * 0.75, 1.5)
	add_box(Vector3(-2.7, 0.38, 3.1), Vector3(1.6, 0.05, 0.75), materials["marble"])
	for x: float in [-3.4, -2.0]:
		add_box(Vector3(x, 0.18, 3.1), Vector3(0.06, 0.36, 0.6), materials["gold"])
	add_cylinder(Vector3(-2.4, 0.45, 3.0), 0.05, 0.09, materials["white"])
	add_box(Vector3(-3.0, 0.42, 3.15), Vector3(0.3, 0.025, 0.22), materials["cream"])
	add_collider(Vector3(-2.7, 0.25, 3.1), Vector3(1.6, 0.5, 0.75))
	soft_shadow(Vector3(-2.7, 0, 3.1), Vector2(2.2, 1.3))
	for p: Vector2 in [Vector2(5.0, 4.6), Vector2(5.0, -4.7), Vector2(-6.4, 4.8)]:
		add_cylinder(Vector3(p.x, 0.25, p.y), 0.24, 0.5, materials["marble"])
		add_cylinder(Vector3(p.x, 0.75, p.y), 0.03, 0.7, materials["wood_dark"])
		for i in range(7):
			var angle: float = i * 2.4
			add_sphere(Vector3(p.x + cos(angle) * 0.17, 1.1 + i * 0.07, p.y + sin(angle) * 0.17), 0.17, materials["plant"])
		add_collider(Vector3(p.x, 0.6, p.y), Vector3(0.5, 1.2, 0.5))
		soft_shadow(Vector3(p.x, 0, p.y), Vector2(1.1, 1.1))
	for z: float in [-0.5, 2.0]:
		add_box(Vector3(-6.95, 2.5, z), Vector3(0.06, 1.2, 1.6), materials["gold"])
		add_box(Vector3(-6.91, 2.5, z), Vector3(0.03, 1.05, 1.45), materials["carpet"])
		add_label(Vector3(-6.87, 2.5, z), "MOSCOW\n15·07·2018" if z > 0 else "FRANCE\nCROATIA", 40,
			Color("#f0d48a"), null, Vector3(0, PI * 0.5, 0))


func _ceiling() -> void:
	add_box(Vector3(-0.25, 4.3, 0), Vector3(14.2, 0.2, 11.4), materials["cream"])
	for z: float in [-3.6, 0.0, 3.6]:
		add_box(Vector3(-0.25, 4.14, z), Vector3(13.8, 0.14, 0.24), materials["wood"])
	for x: float in [-4.8, -0.3, 4.2]:
		add_box(Vector3(x, 4.14, 0), Vector3(0.24, 0.13, 11.0), materials["wood"])
	var cove := make_glow("#ffd9a0", 1.6)
	for x: float in [-2.55, 1.95]:
		for z: float in [-1.8, 1.8]:
			add_box(Vector3(x, 4.17, z), Vector3(1.8, 0.03, 1.1), cove)
	# Кольцевая люстра над пультами.
	for i in range(24):
		var angle: float = i * TAU / 24.0
		box_at(Vector3(-0.3 + cos(angle) * 1.5, 3.55, -0.6 + sin(angle) * 1.5), Vector3(0.07, 0.07, 0.4), cove, -angle)
	for i in range(4):
		var angle: float = i * TAU / 4.0 + PI * 0.25
		add_cylinder(Vector3(-0.3 + cos(angle) * 1.5, 3.9, -0.6 + sin(angle) * 1.5), 0.008, 0.65, materials["gold"])
	for p: Vector3 in [Vector3(-3.2, 3.6, -2.2), Vector3(2.8, 3.6, -2.2), Vector3(-3.2, 3.6, 2.6), Vector3(2.8, 3.6, 2.6)]:
		add_light(p, Color("#ffdcae"), 0.55, 7.5)
	add_light(Vector3(-6.2, 2.2, -1.6), Color("#ffb869"), 0.5, 3.5)
	add_light(Vector3(5.6, 2.8, 0), Color("#cfe4ff"), 0.3, 6.0)
