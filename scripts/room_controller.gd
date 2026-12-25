
extends Node3D

# ============================================================
# VAR WORLD CUP 2018 - DETAILED ROOM
# Godot 4.8 | Compatibility Renderer
# ============================================================

var materials: Dictionary = {}
var active_parent: Node3D = null
# Экраны мониторов: им CameraManager назначает живые изображения камер.
var live_feed_screens: Array[MeshInstance3D] = []
var screen_cameras: Array[int] = []
var colliders: StaticBody3D = null

const ROOM_W := 16.0
const ROOM_D := 12.0
const ROOM_H := 5.5
const ROOM_LAYER := 2
const MeshBatch := preload("res://scripts/mesh_batch.gd")

# Общий интерфейс комнат: другие комнаты наследуют этот скрипт и переопределяют build().
var stations: Array[Dictionary] = [] # {seat, eye, look, role}
var spawn := Vector3(1.9, 0.02, 3.9)
var spawn_yaw: float = -0.95
var door_point := Vector3(6.7, 0.0, 5.2)
var has_window: bool = true
var _textures: Dictionary = {}
var _shadow_material: StandardMaterial3D = null


func build() -> void:
	create_materials()
	create_room()
	create_window()
	create_ceiling()
	create_video_wall()
	create_workstations()
	create_server_racks()
	create_posters()
	create_details()
	create_desk_props()
	create_technician()
	create_lighting()
	create_colliders()
	for x: float in [-4.3, 0.0, 4.3]:
		add_station(Vector3(x, 0, 1.85), Vector3(x, 1.98, 1.15), Vector3(0, -0.02, -1), "")
		soft_shadow(Vector3(x, 0, 0.1), Vector2(4.6, 2.6))
		soft_shadow(Vector3(x, 0, 1.85), Vector2(1.6, 1.6))
	soft_shadow(Vector3(-5.15, 0, 5.1), Vector2(4.6, 1.8))
	soft_shadow(Vector3(-7.4, 0, 2.3), Vector2(1.6, 2.4))
	apply_texture(materials["floor"], "tiles", 0.5)
	apply_texture(materials["wall"], "plaster", 0.7)
	apply_texture(materials["desk"], "brushed", 1.2)
	apply_texture(materials["seat"], "fabric", 2.5)
	batch_static_meshes()


# ============================================================
# SHARED ROOM HELPERS
# ============================================================

# Мониторы с живыми камерами, рабочие места и связь с матчем.
func bind(_match_sim: Node3D) -> void:
	pass


func add_station(seat: Vector3, eye: Vector3, look: Vector3, role: String) -> void:
	stations.append({"seat": seat, "eye": eye, "look": look.normalized(), "role": role})


# Бесшовная процедурная текстура: яркость около белого, цвет задаёт материал.
func _texture(kind: String) -> Texture2D:
	if _textures.has(kind):
		return _textures[kind]
	var size := 256
	var image := Image.create(size, size, true, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = kind.hash()
	noise.frequency = {"plaster": 0.04, "carpet": 0.35, "wood": 0.02, "fabric": 0.3,
		"brushed": 0.08, "tiles": 0.015, "concrete": 0.025, "metal": 0.05}.get(kind, 0.05)
	noise.fractal_octaves = 4
	var source: Image = noise.get_seamless_image(size, size)
	var rng := RandomNumberGenerator.new()
	rng.seed = kind.hash()
	for y in range(size):
		for x in range(size):
			var n: float = source.get_pixel(x, y).r
			var v: float = 1.0
			match kind:
				"plaster": v = 0.94 + n * 0.11
				"carpet": v = 0.72 + n * 0.35 + rng.randf() * 0.16
				"fabric": v = 0.82 + n * 0.14 + (0.08 if (x % 4 < 2) == (y % 4 < 2) else -0.04)
				"wood":
					var grain: float = source.get_pixel(int(x / 8), y).r
					v = 0.72 + 0.34 * absf(sin(grain * 38.0 + x * 0.02)) + rng.randf() * 0.05
				"brushed": v = 0.9 + source.get_pixel(int(x / 24), y).r * 0.14 + rng.randf() * 0.05
				"metal": v = 0.86 + n * 0.2
				"tiles": v = 0.9 + n * 0.14 + rng.randf() * 0.04
				"concrete": v = 0.82 + n * 0.28 + rng.randf() * 0.08
			v = minf(v, 1.0)
			image.set_pixel(x, y, Color(v, v, v))
	image.generate_mipmaps()
	_textures[kind] = ImageTexture.create_from_image(image)
	return _textures[kind]


# Трёхпроекционное наложение: масштаб одинаков на коробках любого размера.
func apply_texture(mat: StandardMaterial3D, kind: String, scale_value: float) -> StandardMaterial3D:
	mat.albedo_texture = _texture(kind)
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * scale_value
	return mat


func surface(color: String, rough: float, kind: String = "", scale_value: float = 1.0,
		metallic: float = 0.0) -> StandardMaterial3D:
	var mat := make_mat(color, rough)
	mat.metallic = metallic
	if kind != "":
		apply_texture(mat, kind, scale_value)
	return mat


# Мягкая контактная тень под мебелью: почти бесплатна и заменяет тени от ламп.
func soft_shadow(pos: Vector3, size: Vector2, yaw: float = 0.0) -> void:
	if _shadow_material == null:
		var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in range(64):
			for x in range(64):
				var d := Vector2(absf(x - 31.5), absf(y - 31.5)) / 32.0
				var k: float = clampf(1.0 - Vector2(maxf(0.0, d.x - 0.35), maxf(0.0, d.y - 0.35)).length() / 0.62, 0.0, 1.0)
				image.set_pixel(x, y, Color(0, 0, 0, k * k * 0.55))
		_shadow_material = StandardMaterial3D.new()
		_shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shadow_material.albedo_texture = ImageTexture.create_from_image(image)
	var plane := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = size
	plane.mesh = mesh
	plane.material_override = _shadow_material
	plane.position = pos + Vector3(0, 0.014, 0)
	plane.rotation.y = yaw
	plane.layers = ROOM_LAYER
	plane.set_meta("keep", true)
	add_child(plane)


# Коробка с поворотом вокруг вертикали.
func box_at(pos: Vector3, size: Vector3, mat: Material, yaw: float = 0.0) -> MeshInstance3D:
	var obj := add_box(pos, size, mat)
	obj.rotation.y = yaw
	return obj


# Монитор в рамке; face — направление, куда смотрит экран.
func framed_screen(pos: Vector3, size: Vector2, camera_index: int, yaw: float = 0.0) -> void:
	var normal := Vector3(sin(yaw), 0, cos(yaw))
	box_at(pos, Vector3(size.x + 0.08, size.y + 0.08, 0.06), materials["black"], yaw)
	add_screen(pos + normal * 0.033, size, camera_index, yaw)


# Дверь на стене: yaw — куда смотрит лицевая сторона (внутрь комнаты).
func build_door(pos: Vector3, yaw: float, leaf: Material) -> void:
	var n := Vector3(sin(yaw), 0, cos(yaw))
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	box_at(pos + Vector3(0, 1.2, 0) + n * 0.02, Vector3(1.4, 2.4, 0.08), materials["black"], yaw)
	box_at(pos + Vector3(0, 1.17, 0) + n * 0.07, Vector3(1.18, 2.24, 0.05), leaf, yaw)
	box_at(pos + Vector3(0, 1.05, 0) + side * 0.42 + n * 0.12, Vector3(0.05, 0.24, 0.05), materials["metal"], yaw)
	box_at(pos + Vector3(0, 2.56, 0) + n * 0.06, Vector3(0.9, 0.24, 0.05), make_glow("#176c48", 0.8), yaw)
	add_label(pos + Vector3(0, 2.56, 0) + n * 0.1, "ДРУГИЕ КОМНАТЫ", 26, Color.WHITE, null, Vector3(0, yaw, 0))
	door_point = pos + n * 0.6


# Кресло на газлифте, спинкой против направления взгляда face.
func office_chair(pos: Vector3, face: float, upholstery: Material, high_back: bool = true) -> void:
	var f := Vector3(-sin(face), 0, -cos(face))
	box_at(pos + Vector3(0, 0.52, 0), Vector3(0.56, 0.11, 0.54), upholstery, face)
	var h: float = 0.78 if high_back else 0.5
	box_at(pos - f * 0.3 + Vector3(0, 0.62 + h * 0.5, 0), Vector3(0.52, h, 0.11), upholstery, face)
	var side := Vector3(cos(face), 0, -sin(face))
	for s in [-1.0, 1.0]:
		box_at(pos + side * s * 0.34 + Vector3(0, 0.74, 0), Vector3(0.08, 0.06, 0.42), materials["black"], face)
		box_at(pos + side * s * 0.34 + Vector3(0, 0.63, 0), Vector3(0.05, 0.2, 0.06), materials["metal"], face)
	add_cylinder(pos + Vector3(0, 0.29, 0), 0.04, 0.4, materials["metal"])
	for i in range(5):
		var angle := i * TAU / 5.0
		var out := Vector3(cos(angle), 0, sin(angle))
		box_at(pos + Vector3(0, 0.09, 0) + out * 0.18, Vector3(0.36, 0.045, 0.06), materials["black"], -angle)
		add_sphere(pos + Vector3(0, 0.045, 0) + out * 0.34, 0.045, materials["rubber"])
	soft_shadow(pos, Vector2(1.1, 1.1))


# Клавиатура, мышь и панель управления на столе; centre — точка на столешнице.
func console_kit(centre: Vector3, yaw: float) -> void:
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	var back := Vector3(sin(yaw), 0, cos(yaw))
	box_at(centre + back * 0.1 + Vector3(0, 0.015, 0), Vector3(0.52, 0.03, 0.18), materials["black"], yaw)
	for row in range(3):
		for col in range(9):
			box_at(centre + back * (0.055 + row * 0.045) + side * (-0.2 + col * 0.05) + Vector3(0, 0.035, 0),
				Vector3(0.035, 0.01, 0.03), materials["metal"], yaw)
	box_at(centre + side * 0.37 + back * 0.1 + Vector3(0, 0.02, 0), Vector3(0.07, 0.04, 0.11), materials["black"], yaw)
	box_at(centre - side * 0.45 + back * 0.08 + Vector3(0, 0.035, 0), Vector3(0.26, 0.07, 0.22), materials["panel"], yaw)
	var lamps: Array[String] = ["#e0443a", "#e6b83f", "#32d17b", "#2da6e8"]
	for i in range(4):
		add_cylinder(centre - side * (0.54 - i * 0.06) + back * 0.05 + Vector3(0, 0.08, 0), 0.02, 0.025,
			make_glow(lamps[i], 1.3))
	add_cylinder(centre - side * 0.45 + back * 0.14 + Vector3(0, 0.12, 0), 0.028, 0.1, materials["metal"])


# ============================================================
# MATERIALS
# ============================================================

func create_materials() -> void:
	materials["floor"] = make_mat("#747e88", 0.42)
	materials["wall"] = make_mat("#cbd2d9", 0.78)
	materials["wall_dark"] = make_mat("#263441", 0.65)
	materials["panel"] = make_mat("#3c4b5a", 0.48)
	materials["metal"] = make_mat("#8996a2", 0.3)
	materials["black"] = make_mat("#101820", 0.25)
	materials["desk"] = make_mat("#303b47", 0.32)
	materials["white"] = make_mat("#e9edf0", 0.5)
	materials["blue"] = make_mat("#176da2", 0.4)
	materials["blue_dark"] = make_mat("#153b55", 0.5)
	materials["glass"] = make_mat("#9ac8df", 0.15)
	materials["grass"] = make_mat("#247b3d", 0.9)
	materials["line"] = make_mat("#edf4e9", 0.8)
	materials["seat"] = make_mat("#263b52", 0.8)
	materials["rubber"] = make_mat("#171b20", 0.9)
	materials["red"] = make_mat("#a83232", 0.5)
	materials["green"] = make_mat("#26834b", 0.5)
	materials["yellow"] = make_mat("#d5a52b", 0.5)


func make_mat(color: String, rough: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.roughness = rough
	return mat


func make_glow(color: String, power: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.emission_enabled = true
	mat.emission = Color(color)
	mat.emission_energy_multiplier = power
	return mat


# ============================================================
# BASIC OBJECTS
# ============================================================

func add_box(pos: Vector3, size: Vector3, mat: Material,
		parent: Node3D = null) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	obj.mesh = mesh
	obj.position = pos
	obj.material_override = mat
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	if parent != null:
		parent.add_child(obj)
	elif active_parent != null:
		active_parent.add_child(obj)
	else:
		add_child(obj)

	return obj


func add_cylinder(pos: Vector3, radius: float, height: float,
		mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	obj.mesh = mesh
	obj.position = pos
	obj.material_override = mat

	if parent != null:
		parent.add_child(obj)
	elif active_parent != null:
		active_parent.add_child(obj)
	else:
		add_child(obj)

	return obj


func add_sphere(pos: Vector3, radius: float, mat: Material,
		parent: Node3D = null) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	obj.mesh = mesh
	obj.position = pos
	obj.material_override = mat

	if parent != null:
		parent.add_child(obj)
	elif active_parent != null:
		active_parent.add_child(obj)
	else:
		add_child(obj)

	return obj


func add_label(pos: Vector3, value: String, size: int,
		color: Color, parent: Node3D = null,
		rot: Vector3 = Vector3.ZERO) -> Label3D:

	var label := Label3D.new()
	label.text = value
	label.font_size = size
	label.modulate = color
	label.outline_size = 5
	label.outline_modulate = Color("#101820")
	label.pixel_size = 0.003
	label.position = pos
	label.rotation = rot

	if parent != null:
		parent.add_child(label)
	elif active_parent != null:
		active_parent.add_child(label)
	else:
		add_child(label)

	return label


# ============================================================
# ROOM STRUCTURE
# ============================================================

func create_room() -> void:
	# Floor
	add_box(Vector3(0, -0.15, 0), Vector3(16, 0.3, 12),
		materials["floor"])

	# Main walls
	add_box(Vector3(0, 2.75, -6), Vector3(16, 5.5, 0.25),
		materials["wall"])
	add_box(Vector3(0, 2.75, 6), Vector3(16, 5.5, 0.25),
		materials["wall"])
	add_box(Vector3(-8, 2.75, 0), Vector3(0.25, 5.5, 12),
		materials["wall"])

	# Правая стена: панорамное окно почти во всю ширину комнаты
	add_box(Vector3(8, 0.36, 0), Vector3(0.25, 0.72, 12),
		materials["wall"])
	add_box(Vector3(8, 5.05, 0), Vector3(0.25, 0.9, 12),
		materials["wall"])
	add_box(Vector3(8, 2.66, -5.75), Vector3(0.25, 3.9, 0.5),
		materials["wall"])
	add_box(Vector3(8, 2.66, 5.75), Vector3(0.25, 3.9, 0.5),
		materials["wall"])

	# Wall skirting
	for z in [-5.7, 5.7]:
		add_box(Vector3(0, 0.12, z), Vector3(15.7, 0.24, 0.12),
			materials["wall_dark"])

	add_box(Vector3(-7.82, 0.12, 0), Vector3(0.12, 0.24, 11.6),
		materials["wall_dark"])
	add_box(Vector3(7.82, 0.12, 0), Vector3(0.12, 0.24, 11.6),
		materials["wall_dark"])

	# Floor trim
	for x in [-7.7, 7.7]:
		add_box(Vector3(x, 0.035, 0), Vector3(0.08, 0.07, 11.5),
			materials["metal"])

	for z in [-5.7, 5.7]:
		add_box(Vector3(0, 0.035, z), Vector3(15.5, 0.07, 0.08),
			materials["metal"])

	# Floor tile seams
	for x in range(-7, 8, 2):
		add_box(Vector3(float(x), 0.006, 0), Vector3(0.012, 0.008, 11.5),
			materials["metal"])

	for z in range(-5, 6, 2):
		add_box(Vector3(0, 0.007, float(z)), Vector3(15.5, 0.008, 0.012),
			materials["metal"])

	# Wall vertical decorative sections
	for x in [-7.2, -5.0, 5.0, 7.2]:
		add_box(Vector3(x, 2.8, 5.82), Vector3(0.055, 5.1, 0.035),
			materials["metal"])


# ============================================================
# PANORAMIC WINDOW
# ============================================================

func create_window() -> void:
	var glass := make_mat("#bfe0f0", 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color.a = 0.06
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Стекло одним листом
	add_box(Vector3(7.93, 2.66, 0), Vector3(0.02, 3.9, 11.0), glass)

	# Тонкая рама, чтобы не закрывать поле
	for y in [0.74, 4.58]:
		add_box(Vector3(7.9, y, 0), Vector3(0.14, 0.09, 11.1),
			materials["metal"])
	for z in [-5.5, -1.85, 1.85, 5.5]:
		add_box(Vector3(7.9, 2.66, z), Vector3(0.1, 3.85, 0.06),
			materials["metal"])

	# Подоконник
	add_box(Vector3(7.72, 0.69, 0), Vector3(0.42, 0.07, 11.1),
		materials["white"])


# ============================================================
# CEILING AND VENTILATION
# ============================================================

func create_ceiling() -> void:
	add_box(Vector3(0, 5.55, 0), Vector3(16, 0.25, 12),
		materials["wall_dark"])

	# Ceiling acoustic panels
	for x in [-6.0, -3.0, 0.0, 3.0, 6.0]:
		for z in [-4.0, -1.3, 1.3, 4.0]:
			add_box(Vector3(x, 5.38, z), Vector3(2.3, 0.07, 1.15),
				materials["panel"])

	# LED ceiling panels
	for x in [-5.5, -2.0, 2.0, 5.5]:
		for z in [-3.5, 0, 3.5]:
			add_box(Vector3(x, 5.32, z), Vector3(2.35, 0.04, 1.25),
				materials["white"])
			add_box(Vector3(x, 5.285, z), Vector3(2.15, 0.018, 1.05),
				make_glow("#fff5df", 2.0))

	# Ventilation units
	for x in [-6.5, 6.5]:
		add_box(Vector3(x, 5.35, 0), Vector3(0.8, 0.08, 3.5),
			materials["metal"])

		for i in range(8):
			add_box(Vector3(x, 5.29, -1.45 + i * 0.4),
				Vector3(0.72, 0.025, 0.035), materials["black"])

	# Structural beams
	for z in [-5.0, -2.5, 0, 2.5, 5.0]:
		add_box(Vector3(0, 5.2, z), Vector3(15.5, 0.12, 0.08),
			materials["metal"])

	# Ceiling cable trays
	for x in [-7.0, 7.0]:
		add_box(Vector3(x, 5.08, 0), Vector3(0.18, 0.08, 10.5),
			materials["metal"])


# ============================================================
# MAIN VIDEO WALL
# ============================================================

func create_video_wall() -> void:
	# Main mounting structure
	add_box(Vector3(0, 3.0, -5.72), Vector3(12.5, 3.6, 0.3),
		materials["black"])

	# Side borders
	for x in [-6.2, 6.2]:
		add_box(Vector3(x, 3.0, -5.48), Vector3(0.12, 3.5, 0.12),
			materials["metal"])

	# Ten screens
	for row in range(2):
		for col in range(5):
			var x := -4.7 + col * 2.35
			var y := 2.55 + row * 1.35

			add_box(Vector3(x, y, -5.53), Vector3(2.2, 1.25, 0.09),
				materials["black"])

			add_screen(Vector3(x, y, -5.48), Vector2(2.08, 1.13), row * 5 + col)

			# Small status light
			add_sphere(Vector3(x + 0.9, y - 0.48, -5.40),
				0.035, make_glow("#32d17b", 2.0))

	# Header
	add_box(Vector3(0, 4.85, -5.42), Vector3(12.2, 0.32, 0.15),
		materials["blue"])
	add_label(Vector3(0.0, 4.79, -5.30),
		"FIFA WORLD CUP RUSSIA 2018  |  VAR",
		26, Color.WHITE)

	# Lower control strip
	add_box(Vector3(0, 1.15, -5.5), Vector3(12.0, 0.3, 0.2),
		materials["panel"])
	add_label(Vector3(0.0, 1.08, -5.35),
		"VIDEO ASSISTANT REFEREE SYSTEM",
		20, Color("#e6f4ff"))

	# Wall-mounted status lamps
	for x in [-5.5, -3.5, 3.5, 5.5]:
		add_sphere(Vector3(x, 4.55, -5.25), 0.055,
			make_glow("#2da6e8", 1.5))


# ============================================================
# WORKSTATIONS
# ============================================================

func create_workstations() -> void:
	create_workstation(-4.3, "VAR")
	create_workstation(0.0, "AVAR 1")
	create_workstation(4.3, "AVAR 2")


func create_workstation(x: float, role: String) -> void:
	var z := 0.0

	# Desk structure
	add_box(Vector3(x, 1.05, z), Vector3(3.8, 0.16, 1.65),
		materials["desk"])
	add_box(Vector3(x, 0.65, z + 0.72), Vector3(3.6, 0.65, 0.12),
		materials["panel"])

	# Desk side supports
	for side in [-1, 1]:
		add_box(Vector3(x + side * 1.65, 0.52, z),
			Vector3(0.12, 1.0, 1.35), materials["metal"])

	# Desk edge and trim
	add_box(Vector3(x, 1.16, z + 0.82), Vector3(3.7, 0.06, 0.05),
		materials["blue"])
	add_box(Vector3(x, 0.35, z + 0.79), Vector3(3.3, 0.045, 0.04),
		materials["black"])

	# Общий металлический кронштейн удерживает все три основных монитора.
	create_monitor_arm(Vector3(x, 1.12, z - 0.72), 3.05)

	# Three main monitors
	for i in range(3):
		var mx := x - 1.1 + i * 1.1

		add_box(Vector3(mx, 1.95, z - 0.45),
			Vector3(0.95, 0.7, 0.09), materials["black"])

		var desk_feeds: Array = {"VAR": [2, 0, 3], "AVAR 1": [4, 7, 5], "AVAR 2": [8, 10, 9]}[role]
		add_screen(Vector3(mx, 1.95, z - 0.4), Vector2(0.88, 0.62), desk_feeds[i])


	# Small auxiliary monitor
	add_box(Vector3(x - 1.35, 1.65, z + 0.1),
		Vector3(0.55, 0.42, 0.07), materials["black"])
	add_box(Vector3(x - 1.35, 1.3, z + 0.1), Vector3(0.07, 0.3, 0.05), materials["metal"])
	add_box(Vector3(x - 1.35, 1.145, z + 0.1), Vector3(0.3, 0.025, 0.2), materials["black"])
	add_screen(Vector3(x - 1.35, 1.65, z + 0.14), Vector2(0.49, 0.35), 6)

	# Keyboard
	add_box(Vector3(x, 1.17, z + 0.35),
		Vector3(1.05, 0.045, 0.3), materials["black"])

	# Keyboard keys
	for row in range(3):
		for col in range(12):
			add_box(Vector3(x - 0.46 + col * 0.083,
				1.197, z + 0.25 + row * 0.075),
				Vector3(0.055, 0.012, 0.045), materials["metal"])

	# Mouse
	add_box(Vector3(x - 0.85, 1.19, z + 0.35),
		Vector3(0.13, 0.07, 0.19), materials["black"])

	# VAR control panel
	add_box(Vector3(x + 1.15, 1.18, z + 0.32),
		Vector3(0.65, 0.12, 0.48), materials["black"])

	for i in range(4):
		var button_mat: Material = make_glow("#1b85c2", 1.2)
		add_cylinder(Vector3(x + 0.92 + i * 0.15,
			1.27, z + 0.32), 0.045, 0.045, button_mat)

	# Status indicators
	add_sphere(Vector3(x + 1.32, 1.28, z + 0.05),
		0.035, make_glow("#32d17b", 2.0))
	add_sphere(Vector3(x + 1.42, 1.28, z + 0.05),
		0.035, make_glow("#e6b83f", 2.0))

	# Headset and microphone
	add_torus_headset(x - 0.9, z + 0.72)

	# Desk role plate
	add_box(Vector3(x, 1.22, z + 0.82),
		Vector3(1.0, 0.18, 0.04), materials["blue"])
	add_label(Vector3(x, 1.22, z + 0.85),
		role, 22, Color.WHITE)

	# Cable grommets
	for offset in [-1.4, 1.4]:
		add_cylinder(Vector3(x + offset, 1.14, z - 0.1),
			0.07, 0.025, materials["black"])

	# Chair
	create_chair(x, z + 1.75)


func add_torus_headset(x: float, z: float) -> void:
	# Headset resting on desk
	add_cylinder(Vector3(x, 1.24, z), 0.13, 0.035,
		materials["black"])
	add_box(Vector3(x - 0.12, 1.30, z),
		Vector3(0.045, 0.15, 0.05), materials["black"])
	add_box(Vector3(x + 0.12, 1.30, z),
		Vector3(0.045, 0.15, 0.05), materials["black"])
	add_box(Vector3(x + 0.18, 1.25, z + 0.05),
		Vector3(0.18, 0.025, 0.025), materials["metal"])


func create_chair(x: float, z: float) -> void:
	# Seat cushion
	add_cylinder(Vector3(x, 0.55, z), 0.48, 0.13,
		materials["black"])

	# Backrest
	add_box(Vector3(x, 1.05, z + 0.35),
		Vector3(0.8, 0.95, 0.2), materials["seat"])
	add_box(Vector3(x, 1.48, z + 0.4),
		Vector3(0.8, 0.16, 0.22), materials["black"])

	# Armrests
	for side in [-1, 1]:
		add_box(Vector3(x + side * 0.48, 1.15, z),
			Vector3(0.12, 0.12, 0.65), materials["black"])
		add_box(Vector3(x + side * 0.48, 0.45, z),
			Vector3(0.08, 0.55, 0.08), materials["metal"])

	# Central column
	add_cylinder(Vector3(x, 0.27, z), 0.12, 0.35,
		materials["metal"])

	# Пятилучевая крестовина с колёсиками на полу
	for i in range(5):
		var angle := i * TAU / 5.0
		var out := Vector3(cos(angle), 0, sin(angle))
		var leg := add_box(Vector3(x, 0.12, z) + out * 0.24,
			Vector3(0.5, 0.07, 0.08), materials["metal"])
		leg.rotation.y = -angle
		add_sphere(Vector3(x, 0.05, z) + out * 0.46, 0.05, materials["rubber"])


# ============================================================
# SERVER RACKS AND TECHNICAL EQUIPMENT
# ============================================================

func create_server_racks() -> void:
	for i in range(3):
		var x := -6.4 + i * 1.25
		var z := 5.35

		# Rack cabinet
		add_box(Vector3(x, 1.65, z),
			Vector3(1.15, 3.2, 0.85), materials["black"])

		# Front panel
		add_box(Vector3(x, 1.65, z - 0.44),
			Vector3(1.02, 3.05, 0.035), materials["panel"])

		# Equipment modules
		for row in range(8):
			var y := 0.35 + row * 0.36

			add_box(Vector3(x, y, z - 0.48),
				Vector3(0.88, 0.25, 0.035), materials["black"])

			# Ventilation slots
			for slot in range(5):
				add_box(Vector3(x - 0.32 + slot * 0.14,
					y, z - 0.505),
					Vector3(0.075, 0.08, 0.015), materials["metal"])

			# Status lights
			add_sphere(Vector3(x + 0.38, y, z - 0.52),
				0.025, make_glow("#35d17b", 2.0))

		# Rack top label
		add_box(Vector3(x, 3.35, z - 0.49),
			Vector3(0.9, 0.2, 0.04), materials["blue"])
		add_label(Vector3(x, 3.35, z - 0.53),
			"VIDEO SERVER", 12, Color.WHITE,
			null, Vector3(0, PI, 0))


# ============================================================
# POSTERS AND WALL GRAPHICS
# ============================================================

func create_posters() -> void:
	create_poster(Vector3(-7.82, 3.4, -3.8),
		"FIFA WORLD CUP\nRUSSIA 2018", "#17699b")
	create_poster(Vector3(-7.82, 3.4, 0.0),
		"VIDEO ASSISTANT\nREFEREE", "#253d59")
	create_poster(Vector3(-7.82, 3.4, 3.8),
		"FAIR PLAY\nRESPECT", "#1a755d")


func create_poster(pos: Vector3, title: String, color: String) -> void:
	add_box(pos, Vector3(0.12, 1.75, 1.3), materials["black"])
	add_box(pos + Vector3(0.08, 0, 0),
		Vector3(0.04, 1.62, 1.17), make_mat(color, 0.8))

	add_label(pos + Vector3(0.12, 0.0, 0.0),
		title, 34, Color.WHITE, null, Vector3(0, PI * 0.5, 0))


# ============================================================
# SMALL ROOM DETAILS
# ============================================================

func create_details() -> void:
	create_clock()
	create_information_panels()
	create_door()
	create_wall_panels()
	create_floor_cables()
	create_power_outlets()
	create_wall_lights()
	create_warning_signs()


func create_clock() -> void:
	# Wall clock
	var rim := add_cylinder(Vector3(-7.84, 4.7, -4.9),
		0.42, 0.08, materials["black"])
	rim.rotation.z = PI * 0.5
	var face := add_cylinder(Vector3(-7.79, 4.7, -4.9),
		0.34, 0.03, materials["white"])
	face.rotation.z = PI * 0.5

	# Clock hands
	add_box(Vector3(-7.76, 4.82, -4.9),
		Vector3(0.015, 0.24, 0.025), materials["black"])
	add_box(Vector3(-7.76, 4.7, -4.82),
		Vector3(0.015, 0.025, 0.17), materials["black"])


func create_information_panels() -> void:
	for x in [-4.5, 0.0, 4.5]:
		add_box(Vector3(x, 4.85, 5.78),
			Vector3(2.5, 0.45, 0.1), materials["panel"])
		add_label(Vector3(x, 4.85, 5.70),
			"VAR CONTROL", 16, Color("#e7f2fa"),
			null, Vector3(0, PI, 0))


func create_door() -> void:
	# Door frame
	add_box(Vector3(6.7, 1.45, 5.83),
		Vector3(1.65, 3.0, 0.15), materials["black"])

	# Door leaf
	add_box(Vector3(6.7, 1.45, 5.72),
		Vector3(1.42, 2.8, 0.055), materials["panel"])

	# Door inset panel
	add_box(Vector3(6.7, 1.55, 5.68),
		Vector3(1.1, 2.2, 0.025), materials["wall_dark"])

	# Handle
	add_box(Vector3(7.18, 1.4, 5.62),
		Vector3(0.07, 0.12, 0.08), materials["metal"])

	# Access card reader
	add_box(Vector3(7.65, 1.5, 5.68),
		Vector3(0.16, 0.28, 0.08), materials["black"])
	add_sphere(Vector3(7.65, 1.58, 5.62),
		0.035, make_glow("#32d17b", 2.0))

	# Door labels
	add_label(Vector3(6.7, 2.55, 5.62),
		"STAFF ONLY", 15, Color.WHITE,
		null, Vector3(0, PI, 0))
	add_label(Vector3(6.7, 3.6, 5.62),
		"VAR ROOM", 18, Color("#e9edf0"),
		null, Vector3(0, PI, 0))

	# Exit sign
	add_box(Vector3(6.7, 3.25, 5.55),
		Vector3(1.0, 0.28, 0.08), make_glow("#176c48", 0.8))
	add_label(Vector3(6.7, 3.25, 5.49),
		"EXIT", 15, Color.WHITE,
		null, Vector3(0, PI, 0))


func create_wall_panels() -> void:
	# Acoustic wall panels
	for z in [-5.1, -2.0, 2.0, 5.1]:
		add_box(Vector3(-7.82, 2.5, z),
			Vector3(0.08, 1.6, 1.0), materials["panel"])

		# Panel grooves
		for i in range(5):
			add_box(Vector3(-7.76, 2.0 + i * 0.22, z),
				Vector3(0.025, 0.025, 0.78), materials["metal"])

	# Front wall trim
	for x in [-5.5, -3.5, 0.0, 3.5, 5.5]:
		add_box(Vector3(x, 4.35, 5.82),
			Vector3(0.045, 1.4, 0.04), materials["metal"])


func create_floor_cables() -> void:
	# Cable channels
	for x in [-5.9, -2.0, 2.0, 5.9]:
		add_box(Vector3(x, 0.035, 0),
			Vector3(0.08, 0.06, 4.5), materials["black"])

	# Cable bundles behind desks
	for x in [-4.3, 0.0, 4.3]:
		add_box(Vector3(x, 0.22, -1.15),
			Vector3(0.12, 0.12, 2.5), materials["black"])

	# Cable trunking along the rear wall
	add_box(Vector3(0, 0.35, -5.72),
		Vector3(13.5, 0.16, 0.14), materials["metal"])


func create_power_outlets() -> void:
	for x in [-6.5, -3.0, 3.0, 6.5]:
		add_box(Vector3(x, 0.65, 5.82),
			Vector3(0.32, 0.24, 0.05), materials["white"])
		add_box(Vector3(x - 0.06, 0.65, 5.78),
			Vector3(0.035, 0.08, 0.025), materials["black"])
		add_box(Vector3(x + 0.06, 0.65, 5.78),
			Vector3(0.035, 0.08, 0.025), materials["black"])


func create_wall_lights() -> void:
	for z in [-4.5, 0.0, 4.5]:
		add_box(Vector3(-7.75, 2.2, z),
			Vector3(0.06, 0.05, 0.9),
			make_glow("#dceeff", 1.0))


func create_warning_signs() -> void:
	add_box(Vector3(-7.78, 4.6, 2.0),
		Vector3(0.08, 0.45, 0.9), materials["blue"])
	add_label(Vector3(-7.72, 4.6, 2.0),
		"AUTHORIZED\nPERSONNEL", 26, Color.WHITE, null, Vector3(0, PI * 0.5, 0))


# ============================================================
# LIGHTING AND ENVIRONMENT
# ============================================================

func create_lighting() -> void:
	# Окружение общее для комнаты и стадиона (см. main.gd).
	# Омни-свет действует только на слой комнаты и без теней: дёшево для Iris Xe.
	for x in [-4.0, 4.0]:
		for z in [-2.8, 2.8]:
			var ceiling_light := add_light(Vector3(x, 4.7, z),
				Color("#fff4e5"), 0.55, 8.5)
			ceiling_light.omni_attenuation = 1.2

	var window_light := add_light(Vector3(6.8, 3.2, 0.0),
		Color("#c8e5ff"), 0.35, 8.0)
	window_light.omni_attenuation = 1.45

	var video_light := add_light(Vector3(0.0, 3.6, -4.2),
		Color("#4da9e8"), 0.25, 6.0)
	video_light.omni_attenuation = 1.6


func create_monitor_arm(pos: Vector3, screen_width: float = 3.05) -> void:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("#252d35")
	metal.metallic = 0.82
	metal.roughness = 0.28

	var dark_metal := StandardMaterial3D.new()
	dark_metal.albedo_color = Color("#111820")
	dark_metal.metallic = 0.55
	dark_metal.roughness = 0.38

	# Зажим к задней кромке стола.
	add_box(pos + Vector3(0, -0.035, 0.12),
		Vector3(0.28, 0.09, 0.22), dark_metal)
	add_box(pos + Vector3(0, -0.13, 0.12),
		Vector3(0.12, 0.18, 0.12), metal)

	# Вертикальная опора за экранами.
	add_cylinder(pos + Vector3(0, 0.42, 0), 0.045, 0.84, metal)
	add_cylinder(pos + Vector3(0, 0.84, 0), 0.075, 0.07, dark_metal)

	# Несущая перекладина и три регулируемых крепления.
	add_box(pos + Vector3(0, 0.82, 0),
		Vector3(screen_width, 0.065, 0.065), metal)

	for side in [-1.0, 0.0, 1.0]:
		var mount_x: float = side * screen_width * 0.34
		add_box(pos + Vector3(mount_x, 0.82, -0.045),
			Vector3(0.07, 0.18, 0.045), dark_metal)
		add_box(pos + Vector3(mount_x, 0.82, -0.09),
			Vector3(0.18, 0.14, 0.025), metal)
		add_cylinder(pos + Vector3(mount_x, 0.82, -0.12),
			0.035, 0.045, dark_metal)

	# Кабельный канал вдоль перекладины.
	add_box(pos + Vector3(0, 0.91, 0.015),
		Vector3(screen_width * 0.82, 0.035, 0.045), dark_metal)


func add_light(pos: Vector3, color: Color, energy: float,
		range_value: float = 8.0) -> OmniLight3D:

	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_value
	light.shadow_enabled = false
	light.light_cull_mask = ROOM_LAYER

	add_child(light)
	return light


# ============================================================
# DESK PROPS: телефоны, рации, кружки, протоколы
# ============================================================

func create_desk_props() -> void:
	var paper := make_mat("#f4f2e8", 0.9)
	var mug: Array[StandardMaterial3D] = [make_mat("#b3202a", 0.35), make_mat("#e9edf0", 0.35), make_mat("#1d4ed8", 0.35)]
	var xs: Array[float] = [-4.3, 0.0, 4.3]
	for i in range(3):
		var x: float = xs[i]
		# Проводной телефон связи с полем.
		add_box(Vector3(x + 1.62, 1.16, 0.55), Vector3(0.3, 0.07, 0.36), materials["black"])
		add_box(Vector3(x + 1.54, 1.22, 0.55), Vector3(0.08, 0.06, 0.34), materials["panel"])
		for row in range(3):
			for col in range(3):
				add_box(Vector3(x + 1.64 + col * 0.045, 1.2, 0.5 + row * 0.055),
					Vector3(0.03, 0.012, 0.035), materials["white"])
		# Рация с антенной.
		add_box(Vector3(x - 1.7, 1.25, 0.5), Vector3(0.11, 0.24, 0.07), materials["rubber"])
		add_cylinder(Vector3(x - 1.73, 1.45, 0.5), 0.012, 0.17, materials["black"])
		add_box(Vector3(x - 1.7, 1.3, 0.54), Vector3(0.07, 0.05, 0.008), materials["green"])
		# Кружка и протокол матча.
		add_cylinder(Vector3(x + 0.68, 1.2, 0.56), 0.055, 0.14, mug[i])
		add_box(Vector3(x + 0.45, 1.134, 0.42), Vector3(0.26, 0.006, 0.34), paper)
		for line in range(5):
			add_box(Vector3(x + 0.45, 1.139, 0.31 + line * 0.055), Vector3(0.19, 0.002, 0.012), materials["metal"])
	# Огнетушитель у двери.
	add_cylinder(Vector3(5.5, 0.42, 5.7), 0.13, 0.75, materials["red"])
	add_box(Vector3(5.5, 0.86, 5.7), Vector3(0.1, 0.12, 0.08), materials["black"])


# Техник повторов за боковым пультом: комната не пустая.
func create_technician() -> void:
	var shirt := make_mat("#24384f", 0.85)
	var skin := make_mat("#c68e6a", 0.8)
	var hair := make_mat("#2a1c12", 0.9)
	add_box(Vector3(-7.4, 0.98, 2.3), Vector3(0.8, 0.08, 1.7), materials["desk"])
	for z in [1.55, 3.05]:
		add_box(Vector3(-7.4, 0.47, z), Vector3(0.7, 0.94, 0.07), materials["metal"])
	add_box(Vector3(-7.7, 1.45, 2.3), Vector3(0.06, 0.6, 0.95), materials["black"])
	add_box(Vector3(-7.7, 1.1, 2.3), Vector3(0.05, 0.16, 0.12), materials["metal"])
	add_screen(Vector3(-7.66, 1.45, 2.3), Vector2(0.88, 0.52), 1, PI * 0.5)
	add_box(Vector3(-7.2, 1.04, 2.3), Vector3(0.22, 0.035, 0.7), materials["black"])
	create_side_chair(-6.55, 2.3)
	add_box(Vector3(-6.58, 1.08, 2.3), Vector3(0.3, 0.72, 0.5), shirt)
	add_sphere(Vector3(-6.62, 1.63, 2.3), 0.16, skin)
	add_sphere(Vector3(-6.59, 1.71, 2.3), 0.14, hair)
	# Гарнитура.
	for z in [2.13, 2.47]:
		add_box(Vector3(-6.62, 1.64, z), Vector3(0.09, 0.12, 0.04), materials["black"])
	add_box(Vector3(-6.62, 1.81, 2.3), Vector3(0.04, 0.03, 0.34), materials["black"])
	for z in [2.0, 2.6]:
		add_box(Vector3(-6.78, 1.14, z), Vector3(0.5, 0.1, 0.11), shirt)
		add_box(Vector3(-7.07, 1.08, z), Vector3(0.14, 0.06, 0.09), skin)
	for z in [2.17, 2.43]:
		add_box(Vector3(-6.82, 0.66, z), Vector3(0.52, 0.17, 0.18), materials["rubber"])
		add_box(Vector3(-7.05, 0.33, z), Vector3(0.15, 0.6, 0.16), materials["rubber"])
		add_box(Vector3(-7.12, 0.05, z), Vector3(0.26, 0.09, 0.17), materials["black"])


func create_side_chair(x: float, z: float) -> void:
	add_box(Vector3(x, 0.55, z), Vector3(0.55, 0.1, 0.55), materials["black"])
	add_box(Vector3(x + 0.27, 1.0, z), Vector3(0.1, 0.8, 0.52), materials["seat"])
	add_cylinder(Vector3(x, 0.3, z), 0.06, 0.45, materials["metal"])
	for i in range(5):
		var angle := i * TAU / 5.0
		var out := Vector3(cos(angle), 0, sin(angle))
		var leg := add_box(Vector3(x, 0.09, z) + out * 0.17, Vector3(0.36, 0.05, 0.06), materials["metal"])
		leg.rotation.y = -angle


# ============================================================
# SCREENS, COLLISIONS, BATCHING
# ============================================================

func add_screen(pos: Vector3, size: Vector2, camera_index: int, yaw: float = 0.0) -> void:
	var screen := MeshInstance3D.new()
	screen.rotation.y = yaw
	var quad := QuadMesh.new()
	quad.size = size
	screen.mesh = quad
	screen.position = pos
	screen.layers = ROOM_LAYER
	screen.set_meta("keep", true)
	add_child(screen)
	live_feed_screens.append(screen)
	screen_cameras.append(camera_index)


func add_collider(pos: Vector3, size: Vector3, yaw: float = 0.0) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = pos
	shape.rotation.y = yaw
	colliders.add_child(shape)


func create_colliders() -> void:
	colliders = StaticBody3D.new()
	add_child(colliders)
	add_collider(Vector3(0, -0.15, 0), Vector3(16, 0.3, 12))
	add_collider(Vector3(0, 2.0, -5.65), Vector3(16, 4.0, 0.5))
	add_collider(Vector3(0, 2.0, 6.05), Vector3(16, 4.0, 0.3))
	add_collider(Vector3(-8.05, 2.0, 0), Vector3(0.4, 4.0, 12))
	add_collider(Vector3(7.75, 2.0, 0), Vector3(0.45, 4.0, 12))
	add_collider(Vector3(-5.15, 1.6, 5.35), Vector3(3.8, 3.2, 1.0))
	add_collider(Vector3(-7.25, 0.7, 2.3), Vector3(1.4, 1.4, 1.8))
	for x in [-4.3, 0.0, 4.3]:
		add_collider(Vector3(x, 0.7, -0.05), Vector3(3.8, 1.4, 1.8))
		add_collider(Vector3(x, 0.7, 1.85), Vector3(1.0, 1.4, 0.85))


# Тысячи мелких деталей комнаты сливаются в несколько мешей по материалам.
func batch_static_meshes() -> void:
	var batch := MeshBatch.new()
	var merged: Dictionary = {}
	for child in get_children():
		if child is MeshInstance3D and not child.has_meta("keep"):
			var instance: MeshInstance3D = child
			var source: StandardMaterial3D = instance.material_override
			var key: String = str([source.albedo_color, source.roughness, source.metallic,
				source.emission_enabled, source.emission_energy_multiplier, source.transparency,
				source.albedo_texture, source.uv1_scale])
			if not merged.has(key):
				merged[key] = source
			batch.add(instance.mesh, instance.transform, merged[key])
			remove_child(instance)
			instance.free()
		elif child is Label3D:
			child.layers = ROOM_LAYER
	batch.commit(self, ROOM_LAYER)
