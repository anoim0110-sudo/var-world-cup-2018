extends "res://scripts/room_controller.gd"
# Малая VAR: тесная будка на одного оператора. Угловой стол, звукопоглощающая
# плитка, узкое горизонтальное окно на поле.


func build() -> void:
	spawn = Vector3(0.9, 0.02, 1.4)
	spawn_yaw = 0.4
	create_materials()
	materials["foam_a"] = surface("#4a4f57", 1.0, "carpet", 2.5)
	materials["foam_b"] = surface("#343941", 1.0, "carpet", 2.5)
	materials["oak"] = surface("#b08a58", 0.45, "wood", 0.9)
	materials["paint"] = surface("#8e958c", 0.85, "plaster", 0.9)
	materials["carpet"] = surface("#4b5560", 0.95, "carpet", 1.0)
	colliders = StaticBody3D.new()
	add_child(colliders)
	_shell()
	_desk()
	_window()
	_extras()
	build_door(Vector3(1.6, 0, 2.66), PI, materials["oak"])
	batch_static_meshes()


func _shell() -> void:
	add_box(Vector3(0, -0.15, 0), Vector3(6.4, 0.3, 5.6), materials["carpet"])
	add_box(Vector3(0, 3.0, 0), Vector3(6.6, 0.2, 5.8), materials["foam_b"])
	add_box(Vector3(0, 1.45, -2.85), Vector3(6.6, 2.9, 0.2), materials["paint"])
	add_box(Vector3(0, 1.45, 2.8), Vector3(6.6, 2.9, 0.2), materials["paint"])
	add_box(Vector3(-3.25, 1.45, 0), Vector3(0.2, 2.9, 5.6), materials["paint"])
	# Акустическая плитка «шахматкой» с чередованием направления.
	for i in range(12):
		for j in range(3):
			var x: float = -2.9 + i * 0.52
			var y: float = 1.85 + j * 0.42
			var mat: Material = materials["foam_a"] if (i + j) % 2 == 0 else materials["foam_b"]
			for k in range(4):
				var vertical: bool = (i + j) % 2 == 0
				var shift: float = -0.18 + k * 0.12
				add_box(Vector3(x + (shift if vertical else 0.0), y + (0.0 if vertical else shift * 0.8), -2.71),
					Vector3(0.07, 0.38, 0.09) if vertical else Vector3(0.46, 0.055, 0.09), mat)
	for z: float in [-2.73, 2.68]:
		add_box(Vector3(0, 0.05, z), Vector3(6.4, 0.1, 0.04), materials["oak"])
	add_box(Vector3(0, 2.86, 0), Vector3(2.4, 0.05, 0.3), make_glow("#fff1d8", 1.5))
	add_box(Vector3(0, 2.86, 1.5), Vector3(1.2, 0.05, 0.2), make_glow("#fff1d8", 1.2))
	add_collider(Vector3(0, -0.15, 0), Vector3(6.4, 0.3, 5.6))
	add_collider(Vector3(0, 1.45, -2.85), Vector3(6.4, 2.9, 0.2))
	add_collider(Vector3(0, 1.45, 2.82), Vector3(6.4, 2.9, 0.2))
	add_collider(Vector3(-3.25, 1.45, 0), Vector3(0.2, 2.9, 5.6))
	add_light(Vector3(0, 2.4, 0), Color("#ffedd2"), 0.65, 6.0)
	add_light(Vector3(1.6, 2.4, 1.6), Color("#ffedd2"), 0.3, 4.0)
	add_light(Vector3(-1.0, 1.6, -1.9), Color("#66b7ee"), 0.3, 3.0)


func _desk() -> void:
	# Г-образный дубовый стол.
	add_box(Vector3(-0.85, 0.75, -2.3), Vector3(4.2, 0.06, 0.9), materials["oak"])
	add_box(Vector3(-2.7, 0.75, -0.85), Vector3(0.9, 0.06, 2.0), materials["oak"])
	for p: Vector3 in [Vector3(1.15, 0.36, -2.3), Vector3(-2.7, 0.36, 0.1), Vector3(-3.05, 0.36, -2.6)]:
		add_box(p, Vector3(0.07, 0.72, 0.07), materials["black"])
	add_collider(Vector3(-0.85, 0.55, -2.3), Vector3(4.2, 1.1, 0.9))
	add_collider(Vector3(-2.7, 0.55, -0.85), Vector3(0.9, 1.1, 2.0))
	soft_shadow(Vector3(-0.85, 0, -2.3), Vector2(5.0, 1.5))
	for i in range(3):
		var x: float = -1.45 + i * 1.02
		var yaw: float = (1 - i) * 0.2
		framed_screen(Vector3(x, 1.17, -2.48 + absi(i - 1) * 0.1), Vector2(0.92, 0.52), [2, 0, 3][i], yaw)
		framed_screen(Vector3(x, 1.77, -2.55 + absi(i - 1) * 0.1), Vector2(0.92, 0.52), [4, 7, 5][i], yaw)
	add_box(Vector3(-0.43, 1.2, -2.66), Vector3(0.08, 0.95, 0.06), materials["black"])
	for i in range(2):
		framed_screen(Vector3(-2.9, 1.17, -1.3 + i * 0.85), Vector2(0.72, 0.42), [8, 10][i], PI * 0.5)
		add_box(Vector3(-2.94, 0.88, -1.3 + i * 0.85), Vector3(0.05, 0.2, 0.1), materials["black"])
	console_kit(Vector3(-0.43, 0.782, -2.2), 0.0)
	add_cylinder(Vector3(0.55, 0.84, -2.15), 0.05, 0.12, materials["red"])
	add_box(Vector3(-2.6, 0.79, -0.35), Vector3(0.3, 0.008, 0.4), materials["white"])
	# Настольная лампа.
	add_cylinder(Vector3(-2.85, 0.8, 0.0), 0.11, 0.03, materials["black"])
	add_cylinder(Vector3(-2.85, 1.02, 0.0), 0.012, 0.45, materials["metal"])
	add_box(Vector3(-2.75, 1.25, 0.0), Vector3(0.24, 0.07, 0.12), materials["yellow"])
	office_chair(Vector3(-0.43, 0, -1.3), 0.0, materials["foam_a"])
	add_station(Vector3(-0.43, 0, -1.3), Vector3(-0.43, 1.4, -1.5), Vector3(0, -0.1, -1), "VAR")


func _window() -> void:
	add_box(Vector3(3.25, 0.45, 0), Vector3(0.2, 0.9, 5.6), materials["paint"])
	add_box(Vector3(3.25, 2.6, 0), Vector3(0.2, 0.6, 5.6), materials["paint"])
	add_box(Vector3(3.25, 1.6, -2.45), Vector3(0.2, 1.4, 0.7), materials["paint"])
	add_box(Vector3(3.25, 1.6, 2.45), Vector3(0.2, 1.4, 0.7), materials["paint"])
	var glass := make_mat("#bfe0f0", 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color.a = 0.07
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	add_box(Vector3(3.25, 1.6, 0), Vector3(0.02, 1.4, 4.2), glass)
	for z: float in [-2.1, 0.0, 2.1]:
		add_box(Vector3(3.17, 1.6, z), Vector3(0.08, 1.4, 0.06), materials["black"])
	for y: float in [0.92, 2.28]:
		add_box(Vector3(3.17, y, 0), Vector3(0.08, 0.06, 4.26), materials["black"])
	add_box(Vector3(3.05, 0.9, 0), Vector3(0.28, 0.04, 4.3), materials["oak"])
	add_collider(Vector3(3.25, 1.45, 0), Vector3(0.25, 2.9, 5.6))


func _extras() -> void:
	# Полка с папками протоколов.
	for level in range(2):
		var y: float = 1.35 + level * 0.5
		add_box(Vector3(-3.0, y, 1.45), Vector3(0.3, 0.04, 1.6), materials["oak"])
		for i in range(11):
			var mat: Material = [materials["blue"], materials["red"], materials["green"], materials["white"]][(i * 7 + level) % 4]
			add_box(Vector3(-3.0, y + 0.18, 0.75 + i * 0.13), Vector3(0.24, 0.3, 0.09), mat)
	# Тумба с кофемашиной и кулер.
	add_box(Vector3(-2.75, 0.4, 2.25), Vector3(0.8, 0.8, 0.7), materials["oak"])
	add_box(Vector3(-2.8, 1.0, 2.3), Vector3(0.36, 0.4, 0.34), materials["black"])
	add_box(Vector3(-2.6, 1.02, 2.3), Vector3(0.05, 0.1, 0.1), materials["metal"])
	add_cylinder(Vector3(-2.55, 0.85, 2.05), 0.045, 0.09, materials["white"])
	add_collider(Vector3(-2.75, 0.55, 2.25), Vector3(0.8, 1.1, 0.7))
	soft_shadow(Vector3(-2.75, 0, 2.25), Vector2(1.3, 1.2))
	# Маркерная доска с расстановкой.
	add_box(Vector3(-0.8, 1.6, 2.68), Vector3(1.9, 1.15, 0.04), materials["metal"])
	add_box(Vector3(-0.8, 1.6, 2.65), Vector3(1.8, 1.05, 0.02), materials["white"])
	add_box(Vector3(-0.8, 1.6, 2.635), Vector3(0.012, 0.95, 0.005), materials["black"])
	for i in range(11):
		var p := Vector2(0.12 + (i % 4) * 0.2, -0.36 + (i % 3) * 0.33)
		add_sphere(Vector3(-0.8 + p.x, 1.6 + p.y, 2.63), 0.028, materials["blue"])
		add_sphere(Vector3(-0.8 - p.x, 1.6 - p.y, 2.63), 0.028, materials["red"])
	add_label(Vector3(-0.8, 2.3, 2.66), "МАЛАЯ VAR · КАБИНА 2", 36, Color("#10202c"), null, Vector3(0, PI, 0))
