extends "res://scripts/room_controller.gd"
# Original VAR: аппаратная в телевизионном фургоне. Узкая, без окон, стена мониторов
# вдоль борта и длинный режиссёрский пульт на три места.


func build() -> void:
	has_window = false
	spawn = Vector3(0.8, 0.02, 4.3)
	spawn_yaw = 0.45
	create_materials()
	materials["hull"] = surface("#3b4046", 0.55, "metal", 0.8, 0.3)
	materials["rib"] = surface("#20242a", 0.45, "brushed", 1.0, 0.5)
	materials["mat"] = surface("#1b1d20", 0.95, "carpet", 1.2)
	materials["alu"] = surface("#aab1b8", 0.3, "brushed", 2.0, 0.7)
	materials["foam"] = surface("#2b2f36", 1.0, "carpet", 2.5)
	apply_texture(materials["desk"], "brushed", 1.2)
	colliders = StaticBody3D.new()
	add_child(colliders)
	_hull()
	_monitor_wall()
	_desk()
	_racks()
	_ceiling()
	build_door(Vector3(0.5, 0, 6.38), PI, materials["alu"])
	batch_static_meshes()


func _hull() -> void:
	add_box(Vector3(0, -0.15, 0), Vector3(4.8, 0.3, 13.2), materials["mat"])
	for x: float in [-0.35, 1.45]:
		add_box(Vector3(x, 0.006, 0), Vector3(0.05, 0.012, 12.8), materials["alu"])
	for i in range(26):
		add_box(Vector3(0.55, 0.004, -6.1 + i * 0.49), Vector3(1.7, 0.008, 0.03), materials["rib"])
	for s: float in [-1.0, 1.0]:
		add_box(Vector3(s * 2.4, 1.35, 0), Vector3(0.2, 2.7, 13.2), materials["hull"])
		add_box(Vector3(0, 1.35, s * 6.5), Vector3(4.8, 2.7, 0.2), materials["hull"])
	# Шпангоуты кузова и скошенные углы потолка.
	for i in range(9):
		var z: float = -6.0 + i * 1.5
		add_box(Vector3(2.28, 1.3, z), Vector3(0.07, 2.6, 0.12), materials["rib"])
		var corner := add_box(Vector3(1.98, 2.43, z), Vector3(0.7, 0.08, 0.14), materials["rib"])
		corner.rotation.z = -PI * 0.25
		var other := add_box(Vector3(-1.98, 2.43, z), Vector3(0.7, 0.08, 0.14), materials["rib"])
		other.rotation.z = PI * 0.25
	for s: float in [-1.0, 1.0]:
		var panel := add_box(Vector3(s * 2.1, 2.52, 0), Vector3(0.62, 0.05, 13.0), materials["hull"])
		panel.rotation.z = -s * PI * 0.25
		add_box(Vector3(s * 2.27, 0.06, 0), Vector3(0.04, 0.05, 12.8), make_glow("#e0362c", 1.4))
	add_box(Vector3(0, 2.75, 0), Vector3(4.8, 0.15, 13.2), materials["rib"])
	add_collider(Vector3(0, -0.15, 0), Vector3(4.8, 0.3, 13))
	for s: float in [-1.0, 1.0]:
		add_collider(Vector3(s * 2.4, 1.4, 0), Vector3(0.25, 2.8, 13))
		add_collider(Vector3(0, 1.4, s * 6.5), Vector3(4.8, 2.8, 0.25))


func _monitor_wall() -> void:
	add_box(Vector3(-2.27, 1.72, -0.4), Vector3(0.06, 1.6, 10.2), materials["black"])
	for i in range(12):
		var z: float = -5.05 + i * 0.845
		framed_screen(Vector3(-2.2, 1.34, z), Vector2(0.72, 0.405), i, PI * 0.5)
		framed_screen(Vector3(-2.2, 1.8, z), Vector2(0.72, 0.405), (i + 6) % 12, PI * 0.5)
		add_box(Vector3(-2.16, 2.07, z), Vector3(0.02, 0.07, 0.5), make_mat("#d9dde0", 0.6))
		add_label(Vector3(-2.14, 2.07, z), "CAM %02d" % (i + 1), 18, Color("#101820"), null, Vector3(0, PI * 0.5, 0))
	for i in range(3):
		framed_screen(Vector3(-2.18, 2.34, -3.6 + i * 3.2), Vector2(0.82, 0.38), [0, 7, 10][i], PI * 0.5)
	# Часы матчевого времени и табличка эфира.
	add_box(Vector3(0, 2.3, -6.34), Vector3(1.3, 0.34, 0.1), make_glow("#8f1712", 1.2))
	add_label(Vector3(0, 2.3, -6.27), "ON AIR", 70, Color.WHITE)
	add_box(Vector3(0, 1.45, -6.34), Vector3(2.2, 1.1, 0.06), materials["black"])
	framed_screen(Vector3(0, 1.45, -6.28), Vector2(1.7, 0.95), 0)


func _desk() -> void:
	add_box(Vector3(-1.72, 0.74, -0.4), Vector3(1.0, 0.07, 10.4), materials["desk"])
	add_box(Vector3(-1.21, 0.76, -0.4), Vector3(0.08, 0.09, 10.4), materials["rubber"])
	for i in range(6):
		add_box(Vector3(-2.0, 0.36, -5.4 + i * 2.0), Vector3(0.3, 0.72, 0.08), materials["rib"])
	add_collider(Vector3(-1.75, 0.55, -0.4), Vector3(1.1, 1.1, 10.4))
	var roles: Array[String] = ["VAR", "AVAR 1", "RO"]
	for n in range(3):
		var z: float = -3.6 + n * 3.0
		console_kit(Vector3(-1.62, 0.775, z), PI * 0.5)
		# Микшерная секция с рядами кнопок и фейдером.
		add_box(Vector3(-1.62, 0.8, z + 0.95), Vector3(0.5, 0.05, 0.75), materials["rib"])
		var colours: Array[String] = ["#e0443a", "#e6b83f", "#32d17b", "#e9edf0"]
		for row in range(4):
			for col in range(10):
				add_box(Vector3(-1.82 + row * 0.085, 0.835, z + 0.64 + col * 0.055), Vector3(0.05, 0.025, 0.038),
					make_glow(colours[row], 0.9) if (col * 3 + row + n) % 4 == 0 else materials["white"])
		add_cylinder(Vector3(-1.45, 0.9, z + 1.22), 0.014, 0.14, materials["alu"])
		add_box(Vector3(-1.45, 0.97, z + 1.22), Vector3(0.04, 0.035, 0.12), materials["black"])
		# Гусиный микрофон и гарнитура.
		add_cylinder(Vector3(-1.95, 0.95, z - 0.55), 0.01, 0.36, materials["alu"])
		add_sphere(Vector3(-1.93, 1.14, z - 0.55), 0.03, materials["black"])
		add_cylinder(Vector3(-1.5, 0.8, z - 0.75), 0.1, 0.03, materials["black"])
		add_box(Vector3(-1.36, 0.79, z - 0.2 - 0.6), Vector3(0.2, 0.006, 0.28), materials["white"])
		add_box(Vector3(-1.19, 0.68, z), Vector3(0.02, 0.11, 0.55), materials["blue"])
		add_label(Vector3(-1.17, 0.68, z), roles[n], 28, Color.WHITE, null, Vector3(0, PI * 0.5, 0))
		office_chair(Vector3(-0.72, 0, z), PI * 0.5, materials["foam"])
		add_station(Vector3(-0.72, 0, z), Vector3(-0.95, 1.42, z), Vector3(-1, -0.12, 0), roles[n])


func _racks() -> void:
	for n in range(6):
		var z: float = -5.3 + n * 1.3
		add_box(Vector3(2.02, 1.1, z), Vector3(0.55, 2.2, 1.18), materials["black"])
		for row in range(11):
			var y: float = 0.2 + row * 0.185
			add_box(Vector3(1.73, y, z), Vector3(0.03, 0.15, 1.05), materials["rib"] if row % 3 else materials["alu"])
			for k in range(3):
				add_box(Vector3(1.71, y, z - 0.42 + k * 0.08), Vector3(0.01, 0.025, 0.035),
					make_glow("#35d17b" if (row + k + n) % 5 else "#e6b83f", 1.8))
			if row % 3 == 1:
				for k in range(8):
					add_cylinder(Vector3(1.7, y, z - 0.1 + k * 0.075), 0.018, 0.02, materials["rubber"])
		add_box(Vector3(2.0, 2.24, z), Vector3(0.5, 0.06, 1.1), materials["alu"])
	add_collider(Vector3(2.02, 1.1, -2.05), Vector3(0.6, 2.2, 7.8))
	soft_shadow(Vector3(1.95, 0, -2.05), Vector2(1.0, 8.4))
	# Жгуты кабелей над стойками.
	for i in range(4):
		add_box(Vector3(1.86 + i * 0.09, 2.34, -1.5), Vector3(0.045, 0.045, 9.4),
			[materials["black"], materials["blue"], materials["yellow"], materials["rubber"]][i])
	# Задний угол: огнетушитель, кофр и куртки на крючках.
	add_cylinder(Vector3(2.1, 0.4, 3.0), 0.11, 0.7, materials["red"])
	add_box(Vector3(1.9, 0.3, 4.2), Vector3(0.7, 0.6, 1.1), materials["rib"])
	for x: float in [1.6, 2.2]:
		add_box(Vector3(x, 0.3, 4.2), Vector3(0.03, 0.62, 1.12), materials["alu"])
	add_collider(Vector3(1.9, 0.4, 4.2), Vector3(0.75, 0.8, 1.15))
	for z: float in [5.2, 5.7]:
		add_box(Vector3(2.2, 1.45, z), Vector3(0.2, 0.85, 0.36), materials["blue_dark"])
		add_box(Vector3(2.28, 1.95, z), Vector3(0.08, 0.05, 0.05), materials["alu"])


func _ceiling() -> void:
	# Кондиционер и линейные светильники.
	for i in range(5):
		var z: float = -4.8 + i * 2.4
		add_box(Vector3(0.45, 2.66, z), Vector3(0.22, 0.04, 1.5), make_glow("#dce8ff", 1.2))
		add_box(Vector3(-0.55, 2.64, z), Vector3(0.6, 0.08, 0.6), materials["hull"])
		for k in range(5):
			add_box(Vector3(-0.55, 2.59, z - 0.2 + k * 0.1), Vector3(0.52, 0.02, 0.025), materials["black"])
	for z: float in [-4.2, -1.0, 2.2, 5.0]:
		add_light(Vector3(0.5, 2.3, z), Color("#cddcff"), 0.45, 4.2)
	add_light(Vector3(-1.6, 1.9, -2.0), Color("#4da9e8"), 0.35, 3.5)
	add_light(Vector3(-1.6, 1.9, 2.0), Color("#4da9e8"), 0.35, 3.5)
	add_light(Vector3(0, 1.9, -5.6), Color("#ff5a48"), 0.5, 3.0)
