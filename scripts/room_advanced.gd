extends "res://scripts/room_controller.gd"
# Продвинутая VAR: восьмиугольный зал, дуга мониторов, пять рабочих мест и
# тактический стол с живой трёхмерной картой матча.

const CENTRE := Vector3(0, 0, 1.5)
const TABLE := Vector3(0, 0, 3.6)
const MAP := 0.028 # метр поля в метрах стола

var _match: Node3D = null
var _dots: MultiMeshInstance3D = null
var _ball_dot: MeshInstance3D = null


func build() -> void:
	spawn = Vector3(3.6, 0.02, 4.6)
	spawn_yaw = 0.75
	create_materials()
	materials["deck"] = surface("#161c25", 0.18, "tiles", 0.45, 0.2)
	materials["shell"] = surface("#222b37", 0.7, "brushed", 0.5)
	materials["trim"] = surface("#57687c", 0.3, "brushed", 1.5, 0.6)
	materials["pod"] = surface("#e4e9ef", 0.3, "plaster", 1.0)
	materials["mesh"] = surface("#20252d", 0.9, "fabric", 3.0)
	materials["turf"] = surface("#1d6b39", 0.9, "carpet", 3.0)
	materials["cyan"] = make_glow("#22c7e8", 1.5)
	colliders = StaticBody3D.new()
	add_child(colliders)
	_shell()
	_video_wall()
	_pods()
	_table()
	_side_equipment()
	_ceiling()
	build_door(Vector3(-4.2, 0, 6.87), PI, materials["trim"])
	batch_static_meshes()


func _wall(a: Vector2, b: Vector2) -> void:
	var mid: Vector2 = (a + b) * 0.5
	var yaw: float = atan2(b.x - a.x, b.y - a.y)
	var length: float = a.distance_to(b)
	var inward: Vector2 = -mid.normalized()
	box_at(Vector3(mid.x, 3.0, mid.y), Vector3(0.24, 6.0, length + 0.1), materials["shell"], yaw)
	for y: float in [0.12, 4.6]:
		box_at(Vector3(mid.x + inward.x * 0.14, y, mid.y + inward.y * 0.14), Vector3(0.04, 0.06, length - 0.2), materials["cyan"], yaw)
	add_collider(Vector3(mid.x, 2.0, mid.y), Vector3(0.35, 4.0, length + 0.1), yaw)


func _shell() -> void:
	add_box(Vector3(0, -0.15, 0), Vector3(18, 0.3, 14), materials["deck"])
	add_collider(Vector3(0, -0.15, 0), Vector3(18, 0.3, 14))
	var corners: Array[Vector2] = [Vector2(-6, -7), Vector2(6, -7), Vector2(9, -4), Vector2(9, 4),
		Vector2(6, 7), Vector2(-6, 7), Vector2(-9, 4), Vector2(-9, -4)]
	for i in range(8):
		if i != 2: # эту грань занимает окно
			_wall(corners[i], corners[(i + 1) % 8])
	# Окно на поле.
	var glass := make_mat("#bfe0f0", 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color.a = 0.06
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	add_box(Vector3(9, 0.3, 0), Vector3(0.24, 0.6, 8.0), materials["shell"])
	add_box(Vector3(9, 5.25, 0), Vector3(0.24, 1.5, 8.0), materials["shell"])
	add_box(Vector3(9, 2.55, 0), Vector3(0.02, 3.9, 8.0), glass)
	for i in range(5):
		add_box(Vector3(8.92, 2.55, -4.0 + i * 2.0), Vector3(0.12, 3.9, 0.07), materials["trim"])
	for y: float in [0.62, 4.5]:
		add_box(Vector3(8.9, y, 0), Vector3(0.2, 0.08, 8.0), materials["trim"])
	add_collider(Vector3(9, 2.0, 0), Vector3(0.35, 4.0, 8.0))
	# Световая разметка пола: дуга вокруг мест и рамка стола.
	for i in range(36):
		var a: float = -PI * 0.5 + i * PI / 35.0
		box_at(CENTRE + Vector3(sin(a) * 4.5, 0.008, -cos(a) * 4.5), Vector3(0.3, 0.012, 0.05), materials["cyan"], -a)


# Два яруса экранов по дуге, повёрнутых к центру зала.
func _video_wall() -> void:
	for i in range(-3, 4):
		var a: float = i * deg_to_rad(17.5)
		var dir := Vector3(sin(a), 0, -cos(a))
		var base: Vector3 = CENTRE + dir * 7.0
		box_at(base + dir * 0.12 + Vector3(0, 2.45, 0), Vector3(2.14, 2.85, 0.14), materials["black"], -a)
		framed_screen(base + Vector3(0, 1.8, 0), Vector2(1.96, 1.1), [8, 4, 2, 0, 3, 5, 9][i + 3], -a)
		framed_screen(base + Vector3(0, 3.06, 0), Vector2(1.96, 1.1), [10, 1, 6, 7, 11, 1, 10][i + 3], -a)
		box_at(base + Vector3(0, 0.55, 0), Vector3(2.12, 1.1, 0.3), materials["shell"], -a)
		box_at(base - dir * 0.16 + Vector3(0, 1.08, 0), Vector3(2.0, 0.03, 0.02), materials["cyan"], -a)
	add_label(CENTRE + Vector3(0, 4.15, -6.85), "VAR OPERATION CENTRE  ·  RUSSIA 2018", 54, Color("#8fe8ff"))


func _pods() -> void:
	var roles: Array[String] = ["AVAR 3", "AVAR 1", "VAR", "AVAR 2", "RO"]
	for i in range(5):
		var a: float = (i - 2) * deg_to_rad(31.0)
		var dir := Vector3(sin(a), 0, -cos(a))
		var side := Vector3(cos(a), 0, sin(a))
		var desk: Vector3 = CENTRE + dir * 3.75
		box_at(desk + Vector3(0, 0.76, 0), Vector3(1.7, 0.06, 0.75), materials["pod"], -a)
		box_at(desk + dir * 0.33 + Vector3(0, 0.45, 0), Vector3(1.7, 0.62, 0.07), materials["shell"], -a)
		box_at(desk + dir * 0.37 + Vector3(0, 0.45, 0), Vector3(1.5, 0.04, 0.02), materials["cyan"], -a)
		for s: float in [-1.0, 1.0]:
			box_at(desk + side * s * 0.8 + Vector3(0, 0.38, 0), Vector3(0.09, 0.76, 0.7), materials["pod"], -a)
		# Изогнутый сверхширокий монитор из двух половин и сенсорная панель.
		for s: float in [-1.0, 1.0]:
			var yaw: float = -a - s * 0.2
			framed_screen(desk + dir * 0.14 + side * s * 0.38 + Vector3(0, 1.16, 0), Vector2(0.72, 0.42), (i * 2 + (0 if s < 0 else 1)) % 12, yaw)
		box_at(desk + dir * 0.18 + Vector3(0, 0.88, 0), Vector3(0.1, 0.2, 0.06), materials["trim"], -a)
		console_kit(desk - dir * 0.08 + Vector3(0, 0.79, 0), -a)
		box_at(desk + side * 0.55 - dir * 0.08 + Vector3(0, 0.8, 0), Vector3(0.34, 0.02, 0.24), materials["cyan"], -a)
		add_label(desk + dir * 0.38 + Vector3(0, 0.62, 0), roles[i], 34, Color.WHITE, null, Vector3(0, PI - a, 0))
		var seat: Vector3 = CENTRE + dir * 2.85
		office_chair(seat, -a, materials["mesh"])
		soft_shadow(desk, Vector2(2.3, 1.3), -a)
		add_collider(desk + Vector3(0, 0.55, 0), Vector3(1.75, 1.1, 0.8), -a)
		add_station(seat, CENTRE + dir * 3.1 + Vector3(0, 1.45, 0), dir + Vector3(0, -0.12, 0), roles[i])


# Тактический стол: фишки повторяют положение людей на поле в реальном времени.
func _table() -> void:
	var size := Vector2(68 * MAP + 0.2, 105 * MAP + 0.2)
	add_box(TABLE + Vector3(0, 0.45, 0), Vector3(size.x - 0.5, 0.9, size.y - 0.7), materials["shell"])
	add_box(TABLE + Vector3(0, 0.92, 0), Vector3(size.x, 0.08, size.y), materials["black"])
	add_box(TABLE + Vector3(0, 0.965, 0), Vector3(68 * MAP, 0.012, 105 * MAP), materials["turf"])
	var line := make_glow("#e9fff0", 0.8)
	for x: float in [-34.0, 34.0]:
		add_box(TABLE + Vector3(x * MAP, 0.975, 0), Vector3(0.012, 0.004, 105 * MAP), line)
	for z: float in [-52.5, -36.0, 0.0, 36.0, 52.5]:
		var width: float = 68.0 if absf(z) != 36.0 else 40.3
		add_box(TABLE + Vector3(0, 0.975, z * MAP), Vector3(width * MAP, 0.004, 0.012), line)
	for s: float in [-1.0, 1.0]:
		for x: float in [-20.15, 20.15]:
			add_box(TABLE + Vector3(x * MAP, 0.975, s * 44.25 * MAP), Vector3(0.012, 0.004, 16.5 * MAP), line)
		add_box(TABLE + Vector3(0, 1.01, s * 53.0 * MAP), Vector3(7.3 * MAP, 0.07, 0.015), materials["white"])
		add_box(TABLE + Vector3(s * (size.x * 0.5 + 0.005), 0.92, 0), Vector3(0.015, 0.03, size.y - 0.1), materials["cyan"])
	for i in range(24):
		var a: float = i * TAU / 24.0
		box_at(TABLE + Vector3(cos(a) * 9.15 * MAP, 0.975, sin(a) * 9.15 * MAP), Vector3(0.012, 0.004, 0.07), line, -a)
	add_collider(TABLE + Vector3(0, 0.55, 0), Vector3(size.x, 1.1, size.y))
	soft_shadow(TABLE, size + Vector2(0.8, 0.8))
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.022
	mesh.bottom_radius = 0.03
	mesh.height = 0.07
	mesh.radial_segments = 10
	mesh.rings = 0
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = 23
	multi.custom_aabb = AABB(Vector3(-2, 0, -2), Vector3(4, 2, 4))
	_dots = MultiMeshInstance3D.new()
	_dots.multimesh = multi
	_dots.material_override = material
	_dots.layers = ROOM_LAYER
	_dots.position = TABLE
	add_child(_dots)
	_ball_dot = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.018
	sphere.height = 0.036
	_ball_dot.mesh = sphere
	_ball_dot.material_override = make_glow("#ffe14d", 1.5)
	_ball_dot.layers = ROOM_LAYER
	_ball_dot.set_meta("keep", true)
	add_child(_ball_dot)


func bind(match_sim: Node3D) -> void:
	_match = match_sim
	for i in range(23):
		var color: Color = _match.view.looks[i]["shirt"]
		_dots.multimesh.set_instance_color(i, color.lightened(0.15))
	_update_table()


func _process(_delta: float) -> void:
	if _match != null:
		_update_table()


func _on_table(x: float, z: float, y: float) -> Vector3:
	return Vector3(clampf(z, -35.0, 35.0) * MAP, y, clampf(-x, -54.0, 54.0) * MAP)


func _update_table() -> void:
	for i in range(23):
		var p: Vector3 = _match.view.position_of(i)
		_dots.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, _on_table(p.x, p.z, 1.005)))
	var ball: Vector3 = _match.ball.position
	_ball_dot.position = TABLE + _on_table(ball.x, ball.z, 1.0 + ball.y * MAP)


func _side_equipment() -> void:
	# Стеклянная серверная у левой стены.
	for n in range(5):
		var z: float = -2.8 + n * 1.3
		add_box(Vector3(-8.35, 1.35, z), Vector3(0.8, 2.7, 1.1), materials["black"])
		for row in range(14):
			var y: float = 0.2 + row * 0.175
			add_box(Vector3(-7.93, y, z), Vector3(0.02, 0.12, 0.96), materials["shell"])
			for k in range(4):
				add_box(Vector3(-7.9, y, z - 0.38 + k * 0.09), Vector3(0.01, 0.022, 0.035),
					make_glow(["#35d17b", "#2da6e8", "#35d17b", "#e6b83f"][(row * 3 + k + n) % 4], 1.8))
	var glass := make_mat("#8fd6ee", 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color.a = 0.1
	add_box(Vector3(-7.45, 1.55, -0.2), Vector3(0.03, 3.1, 6.6), glass)
	for i in range(6):
		add_box(Vector3(-7.45, 1.55, -3.5 + i * 1.32), Vector3(0.07, 3.1, 0.07), materials["trim"])
	add_box(Vector3(-7.45, 3.12, -0.2), Vector3(0.12, 0.08, 6.7), materials["trim"])
	add_collider(Vector3(-8.0, 1.5, -0.2), Vector3(1.2, 3.0, 6.6))
	# Станция калибровки офсайдных камер: штативы с камерами.
	for p: Vector2 in [Vector2(7.6, -3.6), Vector2(7.6, 3.9)]:
		for i in range(3):
			var a: float = i * TAU / 3.0
			var leg := add_box(Vector3(p.x + cos(a) * 0.18, 0.55, p.y + sin(a) * 0.18), Vector3(0.035, 1.15, 0.035), materials["black"])
			leg.rotation = Vector3(sin(a) * 0.3, 0, -cos(a) * 0.3)
		add_box(Vector3(p.x, 1.22, p.y), Vector3(0.42, 0.24, 0.22), materials["shell"])
		add_cylinder(Vector3(p.x + 0.28, 1.22, p.y), 0.09, 0.2, materials["black"]).rotation.z = PI * 0.5
		add_sphere(Vector3(p.x - 0.1, 1.37, p.y), 0.025, make_glow("#ff3b30", 2.0))
		add_collider(Vector3(p.x, 0.7, p.y), Vector3(0.6, 1.4, 0.6))
	# Диагностический пульт у задней стены.
	add_box(Vector3(3.2, 0.76, 6.4), Vector3(3.2, 0.06, 0.8), materials["pod"])
	for x: float in [1.75, 4.65]:
		add_box(Vector3(x, 0.38, 6.4), Vector3(0.09, 0.76, 0.7), materials["shell"])
	for i in range(3):
		framed_screen(Vector3(2.2 + i * 1.0, 1.35, 6.6), Vector2(0.9, 0.52), [1, 7, 10][i], PI)
		add_box(Vector3(2.2 + i * 1.0, 0.95, 6.66), Vector3(0.07, 0.32, 0.05), materials["trim"])
	console_kit(Vector3(3.2, 0.79, 6.25), PI)
	add_collider(Vector3(3.2, 0.6, 6.4), Vector3(3.2, 1.2, 0.8))
	soft_shadow(Vector3(3.2, 0, 6.4), Vector2(4.0, 1.4))


func _ceiling() -> void:
	add_box(Vector3(0, 6.1, 0), Vector3(18.4, 0.2, 14.4), materials["shell"])
	# Световые кольца над столом и дугой мест.
	for ring: Array in [[TABLE, 2.2, 4.9, 28], [CENTRE, 3.6, 5.4, 44]]:
		for i in range(ring[3]):
			var a: float = i * TAU / ring[3]
			box_at(ring[0] + Vector3(cos(a) * ring[1], ring[2], sin(a) * ring[1]), Vector3(0.09, 0.07, TAU * ring[1] / ring[3] * 0.9),
				make_glow("#cfefff", 1.4), -a)
	for x: float in [-6.0, -2.0, 2.0, 6.0]:
		add_box(Vector3(x, 5.9, 0), Vector3(0.14, 0.18, 13.6), materials["trim"])
	for x: float in [-4.5, 4.5]:
		for z: float in [-2.5, 3.0]:
			add_light(Vector3(x, 4.8, z), Color("#dcecff"), 0.6, 9.5)
	add_light(TABLE + Vector3(0, 3.0, 0), Color("#e8f6ff"), 0.4, 5.0)
	add_light(Vector3(0, 3.4, -3.6), Color("#35b8e8"), 0.35, 6.0)
	add_light(Vector3(-7.0, 2.4, -0.2), Color("#35d1c8"), 0.3, 4.5)
