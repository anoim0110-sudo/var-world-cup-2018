extends Node3D
# Стадион в реальном масштабе (метры). Локальные оси: X — длина поля, Z — ширина.
# Сторона -Z обращена к VAR-комнате.

const MeshBatch := preload("res://scripts/mesh_batch.gd")

const HALF_L := 52.5
const HALF_W := 34.0
const LINE := 0.12
# Слои видимости: подробные зрители (пульт повтора) и упрощённые (окно, настенные мониторы).
const CROWD_DETAIL_LAYER := 16
const CROWD_FAR_LAYER := 32
const AD_TEXTS: Array[String] = [
	"FIFA WORLD CUP RUSSIA 2018", "FAIR PLAY", "RESPECT", "МОСКВА 2018",
	"SAY NO TO RACISM", "FOOTBALL FOR ALL", "VAR · VIDEO ASSISTANT REFEREE",
	"С НОВЫМ ГОДОМ!", "HAPPY NEW YEAR",
]

var _batch := MeshBatch.new()
var _mats: Dictionary = {}
var _crowds: Array[MultiMeshInstance3D] = []
var _ad_textures: Array[Texture2D] = []
var _ad_materials: Array[StandardMaterial3D] = []
var _ad_time: float = 0.0
var _ad_offset: int = 0
var _score_view: SubViewport = null
var _score_label: Label = null
var _clock_label: Label = null
var _rng := RandomNumberGenerator.new()

# ---- Управление стадионом (v6): табло, LED-борта, свет, трибуны ----
const LIGHTING: Dictionary = {"day": [0.75, 0.55, 1.0], "evening": [0.4, 0.38, 0.55], "night": [0.06, 0.2, 0.1]}
var sun: DirectionalLight3D = null
var environment: Environment = null
var ad_mode: String = "rotate" # rotate / single / off
var ad_single: int = 0
var ad_brightness: float = 1.0
var ad_names: Array[String] = []
var score_on: bool = true
var score_brightness: float = 1.0
var score_message: String = ""
var flood_level: float = 1.0
var lighting_preset: String = "night"
var crowd_scale: float = 1.0
var crowd_base: float = 1.0
var _lamp_material: StandardMaterial3D = null
var _flood_light: DirectionalLight3D = null
var _score_material: StandardMaterial3D = null
var _ad_colors: Array[String] = ["#0b3d91", "#0f7a4a", "#1b1f6b", "#a3122a", "#111111", "#6d1b7b", "#006d8f", "#b01f2e", "#0f6a3a"]


func build() -> void:
	_rng.seed = 2018
	_build_pitch()
	_build_goals()
	_build_stands()
	_build_roof_and_masts()
	_build_technical_area()
	_build_ads()
	_build_scoreboard()
	_flood_light = DirectionalLight3D.new()
	_flood_light.rotation_degrees = Vector3(-78.0, 20.0, 0.0)
	_flood_light.light_color = Color("#fff4dd")
	_flood_light.light_energy = 0.0
	_flood_light.shadow_enabled = false
	_flood_light.light_cull_mask = 1 | 64 | 128
	add_child(_flood_light)
	_apply_flood()
	_batch.commit(self)


func _mat(color: String, rough: float = 0.85, unshaded: bool = false) -> StandardMaterial3D:
	var key: String = color + str(rough) + str(unshaded)
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(color)
		m.roughness = rough
		if unshaded:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mats[key] = m
	return _mats[key]


# ---------------- Поле ----------------

func _build_pitch() -> void:
	_batch.box(Vector3(0, -0.3, 0), Vector3(150, 0.5, 116), _mat("#4b535a"))
	_batch.box(Vector3(0, -0.06, 0), Vector3(117, 0.1, 80), _mat("#2c6e36", 0.95))
	_batch.box(Vector3(0, -0.03, 0), Vector3(HALF_L * 2.0, 0.06, HALF_W * 2.0), _grass_material())
	# Внешняя граница линий совпадает с размерами поля (как по правилам).
	for side in [-1.0, 1.0]:
		_line(Vector2(0, side * (HALF_W - LINE * 0.5)), Vector2(HALF_L * 2.0, LINE))
		_line(Vector2(side * (HALF_L - LINE * 0.5), 0), Vector2(LINE, HALF_W * 2.0))
		# Штрафная 16,5 м и вратарская 5,5 м.
		for area: Vector2 in [Vector2(16.5, 20.16), Vector2(5.5, 9.16)]:
			_line(Vector2(side * (HALF_L - area.x), 0), Vector2(LINE, area.y * 2.0))
			for w in [-1.0, 1.0]:
				_line(Vector2(side * (HALF_L - area.x * 0.5), w * area.y), Vector2(area.x, LINE))
		_disc(Vector2(side * (HALF_L - 11.0), 0), 0.14)
		# Дуга штрафной: только часть круга за пределами площади.
		var half_angle: float = acos(5.5 / 9.15)
		var centre_angle: float = PI if side > 0.0 else 0.0
		_arc(Vector2(side * (HALF_L - 11.0), 0), 9.15,
			centre_angle - half_angle, centre_angle + half_angle, 24)
		for w in [-1.0, 1.0]:
			var corner := Vector2(side * HALF_L, w * HALF_W)
			var start: float = atan2(-w, -side) - PI * 0.25
			_arc(corner, 1.0, start, start + PI * 0.5, 8)
			_batch.box(Vector3(corner.x, 0.75, corner.y), Vector3(0.05, 1.5, 0.05), _mat("#f2f2f2"))
			_batch.box(Vector3(corner.x - side * 0.2, 1.35, corner.y), Vector3(0.4, 0.28, 0.02), _mat("#f2c318"))
	_line(Vector2.ZERO, Vector2(LINE, HALF_W * 2.0))
	_arc(Vector2.ZERO, 9.15, 0.0, TAU, 72)
	_disc(Vector2.ZERO, 0.16)


# Газон: полосы стрижки и мелкая неоднородность из маленькой шумовой текстуры.
func _grass_material() -> ShaderMaterial:
	var noise := FastNoiseLite.new()
	noise.seed = 18
	noise.frequency = 0.09
	noise.fractal_octaves = 4
	var image: Image = noise.get_seamless_image(256, 256)
	image.generate_mipmaps()
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode specular_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying vec3 field;
void vertex() { field = VERTEX; }
void fragment() {
	float stripe = mod(floor((field.x + 52.5) / (105.0 / 18.0)), 2.0);
	vec3 base = mix(vec3(0.15, 0.45, 0.19), vec3(0.19, 0.53, 0.23), stripe);
	float fine = texture(grain, field.xz / 7.0).r;
	float broad = texture(grain, field.xz / 43.0).r;
	ALBEDO = base * (0.82 + fine * 0.22 + broad * 0.14);
	ROUGHNESS = 0.95;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("grain", ImageTexture.create_from_image(image))
	return material


func _line(centre: Vector2, size: Vector2) -> void:
	_batch.box(Vector3(centre.x, 0.004, centre.y), Vector3(size.x, 0.012, size.y), _mat("#f4f6ee", 0.9))


func _disc(centre: Vector2, radius: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.016
	_batch.add(mesh, Transform3D(Basis.IDENTITY, Vector3(centre.x, 0.005, centre.y)), _mat("#f4f6ee", 0.9))


func _arc(centre: Vector2, radius: float, from: float, to: float, steps: int) -> void:
	for i in range(steps):
		var a: float = lerpf(from, to, float(i) / steps)
		var b: float = lerpf(from, to, float(i + 1) / steps)
		var p: Vector2 = centre + Vector2(cos(a), sin(a)) * radius
		var q: Vector2 = centre + Vector2(cos(b), sin(b)) * radius
		_batch.box(Vector3((p.x + q.x) * 0.5, 0.004, (p.y + q.y) * 0.5),
			Vector3(p.distance_to(q) + 0.03, 0.012, LINE), _mat("#f4f6ee", 0.9),
			Vector3(0, -(q - p).angle(), 0))


# ---------------- Ворота 7,32 × 2,44 м ----------------

func _build_goals() -> void:
	# Ворота на отдельном слое: 3D-модель линии ворот умеет их скрывать.
	var goals := MeshBatch.new()
	var post := _mat("#ffffff", 0.3)
	var net := _mat("#d8dee3", 0.9, true)
	for side in [-1.0, 1.0]:
		var x: float = side * (HALF_L - LINE * 0.5)
		var back: float = x + side * 2.2
		for z in [-3.72, 3.72]:
			goals.beam(Vector3(x, 0, z), Vector3(x, 2.5, z), 0.12, post)
			goals.beam(Vector3(x, 2.5, z), Vector3(back - side * 0.7, 2.4, z), 0.05, post)
			goals.beam(Vector3(back - side * 0.7, 2.4, z), Vector3(back, 0, z), 0.05, post)
		goals.beam(Vector3(x, 2.5, -3.78), Vector3(x, 2.5, 3.78), 0.12, post)
		# Сетка из тонких нитей.
		for i in range(30):
			var z: float = -3.72 + 7.44 * i / 29.0
			goals.beam(Vector3(x, 2.46, z), Vector3(back - side * 0.7, 2.4, z), 0.012, net)
			goals.beam(Vector3(back - side * 0.7, 2.4, z), Vector3(back, 0.02, z), 0.012, net)
		for j in range(9):
			var t: float = j / 8.0
			var nx: float = lerpf(back, back - side * 0.7, t)
			goals.beam(Vector3(nx, 2.4 * t, -3.72), Vector3(nx, 2.4 * t, 3.72), 0.012, net)
		for z in [-3.72, 3.72]:
			for j in range(1, 8):
				var y: float = 2.4 * j / 8.0
				goals.beam(Vector3(x, y, z), Vector3(lerpf(back, back - side * 0.7, j / 8.0), y, z), 0.012, net)
			for j in range(1, 5):
				var px: float = x + side * 0.3 * j
				goals.beam(Vector3(px, 0.02, z), Vector3(px, 2.42, z), 0.012, net)
	goals.commit(self, 8)


# ---------------- Трибуны и зрители ----------------

func _build_stands() -> void:
	# [центр переднего края, поворот, длина, есть ли верхний ярус]
	_stand(Vector3(0, 0, HALF_W + 8.0), 0.0, 112.0, true)
	_stand(Vector3(HALF_L + 9.0, 0, 0), PI * 0.5, 80.0, true)
	_stand(Vector3(-HALF_L - 9.0, 0, 0), -PI * 0.5, 80.0, true)
	# Ближняя трибуна низкая: над ней расположена VAR-комната.
	_stand(Vector3(0, 0, -HALF_W - 8.0), PI, 112.0, false)


func _stand(origin: Vector3, yaw: float, length: float, upper: bool) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), origin)
	var concrete := _mat("#8b949b")
	var dark := _mat("#27313b")
	var rail := _mat("#c3ccd3", 0.4)
	var people: Array[Transform3D] = []
	var seats: Array[Transform3D] = []
	var tiers: Array = [[0.0, 1.1, 12]]
	if upper:
		tiers.append([11.8, 9.2, 13])
	var sector: float = length / 8.0
	for tier: Array in tiers:
		var z0: float = tier[0]
		var y0: float = tier[1]
		var rows: int = tier[2]
		var rise: float = 0.5 if z0 == 0.0 else 0.66
		for row in range(rows):
			var y: float = y0 + row * rise
			var z: float = z0 + row * 0.9
			_batch.add(_box_mesh(Vector3(length, rise + 0.08, 0.92)),
				xf * Transform3D(Basis.IDENTITY, Vector3(0, y - rise * 0.5, z)), concrete)
			var col: float = -length * 0.5 + 0.5
			while col < length * 0.5 - 0.5:
				var in_sector: float = fposmod(col + length * 0.5, sector)
				if in_sector > 0.75 and in_sector < sector - 0.75:
					var p := Vector3(col, y, z)
					var occupied: bool = _rng.randf() < 0.9
					if not occupied:
						# Кресло рисуем только там, где его видно.
						seats.append(xf * Transform3D(Basis.IDENTITY, p + Vector3(0, 0.3, 0.22)))
					else:
						var s: float = _rng.randf_range(0.9, 1.08)
						people.append(xf * Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)),
							p + Vector3(_rng.randf_range(-0.06, 0.06), 0.02, 0.0)))
				col += 0.62
			# Ступени лестниц в проходах.
			for k in range(9):
				var sx: float = -length * 0.5 + k * sector
				sx = clampf(sx, -length * 0.5 + 0.6, length * 0.5 - 0.6)
				_batch.add(_box_mesh(Vector3(1.2, 0.04, 0.45)),
					xf * Transform3D(Basis.IDENTITY, Vector3(sx, y + 0.02, z - 0.2)), rail)
		# Ограждение перед ярусом.
		_batch.add(_box_mesh(Vector3(length, 0.08, 0.08)),
			xf * Transform3D(Basis.IDENTITY, Vector3(0, y0 + 1.0, z0 - 0.5)), rail)
		for k in range(int(length / 2.5) + 1):
			_batch.add(_box_mesh(Vector3(0.06, 1.0, 0.06)),
				xf * Transform3D(Basis.IDENTITY, Vector3(-length * 0.5 + k * 2.5, y0 + 0.5, z0 - 0.5)), rail)
		# Фасад под ярусом.
		_batch.add(_box_mesh(Vector3(length, y0, 0.4)),
			xf * Transform3D(Basis.IDENTITY, Vector3(0, y0 * 0.5, z0 - 0.5)), dark)
	# Туннели (выходы).
	for k in [-2, 0, 2]:
		_batch.add(_box_mesh(Vector3(3.4, 2.1, 0.1)),
			xf * Transform3D(Basis.IDENTITY, Vector3(k * sector * 0.95, 1.05, -0.75)), _mat("#07090c", 1.0, true))
		_batch.add(_box_mesh(Vector3(3.9, 0.25, 0.3)),
			xf * Transform3D(Basis.IDENTITY, Vector3(k * sector * 0.95, 2.2, -0.8)), _mat("#1a9bd7", 0.5, true))
	if upper:
		# Задняя стена.
		_batch.add(_box_mesh(Vector3(length + 2.0, 19.0, 0.6)),
			xf * Transform3D(Basis.IDENTITY, Vector3(0, 9.5, 24.0)), dark)
	_multimesh(seats, _box_mesh(Vector3(0.46, 0.5, 0.1)), _mat("#1c5585", 0.7), [], false)
	var palette: Array = [Color("#1d4ed8"), Color("#2563eb"), Color("#dc2626"), Color("#e5e7eb"),
		Color("#dc2626"), Color("#f59e0b"), Color("#16a34a"), Color("#374151")]
	_multimesh(people, _person_mesh(), _crowd_material(), palette, true)
	_flags(xf, length)


func _box_mesh(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


# Зритель из двух объёмов без невидимых граней; голова помечена альфой 0 (цвет кожи в шейдере).
# Упрощённый вариант — две плоскости лицом к полю (4 треугольника).
func _person_mesh(far: bool = false) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in [[Vector3(0, 0.45, 0), Vector3(0.44, 0.7, 0.28), 1.0],
			[Vector3(0, 0.95, 0), Vector3(0.24, 0.27, 0.22), 0.0]]:
		var arrays: Array = _box_mesh(part[1]).get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in indices:
			var n: Vector3 = normals[i]
			# Трибуны растут в +Z, значит поле со стороны -Z.
			var visible_face: bool = n.z < -0.5 if far else (n.z < 0.5 and n.y > -0.5)
			if not visible_face:
				continue
			tool.set_color(Color(1, 1, 1, part[2]))
			tool.set_normal(n)
			tool.add_vertex(verts[i] + part[0])
	return tool.commit()


func _crowd_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded;
uniform float excitement = 0.0;
varying vec3 tint;
void vertex() {
	float phase = INSTANCE_CUSTOM.x * 6.283;
	float wave = max(0.0, sin(TIME * (2.0 + INSTANCE_CUSTOM.y * 2.0) + phase));
	VERTEX.y += wave * (0.04 + excitement * 0.35);
	float shade = 0.62 + 0.38 * max(0.0, dot(NORMAL, normalize(vec3(0.3, 0.8, -0.5))));
	tint = mix(vec3(0.72, 0.52, 0.4), INSTANCE_CUSTOM.rgb, 0.0);
	tint = mix(tint, COLOR.rgb, COLOR.a) * shade;
}
void fragment() {
	ALBEDO = tint;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


func _multimesh(transforms: Array[Transform3D], mesh: Mesh, material: Material,
		palette: Array, is_crowd: bool) -> void:
	if is_crowd:
		# Перемешиваем, чтобы visible_instance_count прореживал трибуну равномерно.
		for i in range(transforms.size() - 1, 0, -1):
			var j: int = _rng.randi_range(0, i)
			var tmp: Transform3D = transforms[i]
			transforms[i] = transforms[j]
			transforms[j] = tmp
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = is_crowd
	multi.use_custom_data = is_crowd
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	var colors := PackedColorArray()
	var custom := PackedColorArray()
	for i in range(transforms.size()):
		multi.set_instance_transform(i, transforms[i])
		if is_crowd:
			var color: Color = palette[_rng.randi_range(0, palette.size() - 1)]
			colors.append(color.darkened(_rng.randf() * 0.25))
			custom.append(Color(_rng.randf(), _rng.randf(), 0, 0))
			multi.set_instance_color(i, colors[i])
			multi.set_instance_custom_data(i, custom[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	add_child(node)
	if is_crowd:
		node.layers = CROWD_DETAIL_LAYER
		_crowds.append(node)
		var light := MultiMeshInstance3D.new()
		# Тот же набор зрителей, но с упрощённым мешем (порядок свойств важен).
		var copy := MultiMesh.new()
		copy.transform_format = MultiMesh.TRANSFORM_3D
		copy.use_colors = true
		copy.use_custom_data = true
		copy.mesh = _person_mesh(true)
		copy.instance_count = multi.instance_count
		for i in range(transforms.size()):
			copy.set_instance_transform(i, transforms[i])
			copy.set_instance_color(i, colors[i])
			copy.set_instance_custom_data(i, custom[i])
		light.multimesh = copy
		light.material_override = material
		light.layers = CROWD_FAR_LAYER
		add_child(light)
		_crowds.append(light)


func _flags(xf: Transform3D, length: float) -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec3 tint;
void vertex() {
	float k = VERTEX.x + 0.8;
	VERTEX.z += sin(TIME * 4.0 + k * 3.0 + MODEL_MATRIX[3].x + INSTANCE_CUSTOM.x * 6.0) * 0.16 * k;
	bool croatia = INSTANCE_CUSTOM.y > 0.5;
	if (croatia) {
		tint = UV.y < 0.34 ? vec3(0.8, 0.05, 0.08) : (UV.y < 0.67 ? vec3(0.95) : vec3(0.02, 0.1, 0.45));
	} else {
		tint = UV.x < 0.34 ? vec3(0.0, 0.14, 0.55) : (UV.x < 0.67 ? vec3(0.95) : vec3(0.85, 0.08, 0.1));
	}
}
void fragment() {
	ALBEDO = tint;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	var mesh := QuadMesh.new()
	mesh.size = Vector2(1.6, 1.0)
	mesh.subdivide_width = 8
	mesh.subdivide_depth = 8
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = 14
	for i in range(14):
		var row: int = _rng.randi_range(1, 10)
		var pos := Vector3(_rng.randf_range(-length * 0.45, length * 0.45), 1.1 + row * 0.5 + 1.6, row * 0.9)
		multi.set_instance_transform(i, xf * Transform3D(Basis.IDENTITY, pos))
		multi.set_instance_custom_data(i, Color(_rng.randf(), i % 2, 0, 0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	add_child(node)


# ---------------- Крыша и мачты ----------------

func _build_roof_and_masts() -> void:
	var roof := _mat("#cfd6dc", 0.5)
	var steel := _mat("#6d7882", 0.35)
	var lamp := _mat("#fff6dc", 0.3, true)
	_lamp_material = lamp
	_batch.box(Vector3(0, 21.5, HALF_W + 24.0), Vector3(128, 0.4, 20), roof)
	for side in [-1.0, 1.0]:
		_batch.box(Vector3(side * (HALF_L + 25.0), 21.5, 0), Vector3(20, 0.4, 96), roof)
		for k in range(9):
			var z: float = -40.0 + k * 10.0
			var front := Vector3(side * (HALF_L + 15.5), 21.2, z)
			var back := Vector3(side * (HALF_L + 33.0), 19.0, z)
			_batch.beam(back, front, 0.3, steel)
			_batch.beam(back, back + Vector3(0, 5.0, 0), 0.3, steel)
			_batch.beam(back + Vector3(0, 5.0, 0), front, 0.12, steel)
			_batch.box(Vector3(front.x, 21.0, z), Vector3(0.5, 0.3, 2.2), lamp)
	for k in range(13):
		var x: float = -60.0 + k * 10.0
		var front := Vector3(x, 21.2, HALF_W + 14.5)
		var back := Vector3(x, 19.0, HALF_W + 32.0)
		_batch.beam(back, front, 0.3, steel)
		_batch.beam(back, back + Vector3(0, 5.0, 0), 0.3, steel)
		_batch.beam(back + Vector3(0, 5.0, 0), front, 0.12, steel)
		_batch.box(Vector3(x, 21.0, front.z), Vector3(2.2, 0.3, 0.5), lamp)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var base := Vector3(sx * 70.0, 0, sz * 52.0)
			var top: Vector3 = base + Vector3(0, 34.0, 0)
			_batch.beam(base, top, 0.9, steel)
			var head := Basis.looking_at(-top, Vector3.UP)
			for i in range(5):
				for j in range(3):
					_batch.box(top + head * Vector3((i - 2) * 1.3, j * 0.9, 0), Vector3(1.0, 0.65, 0.3), lamp,
						head.get_euler())


# ---------------- Технические зоны ----------------

func _build_technical_area() -> void:
	var frame := _mat("#2a3440", 0.5)
	var glass := _mat("#9fc3d8", 0.2)
	for side in [-1.0, 1.0]:
		var cx: float = side * 13.0
		var z: float = -HALF_W - 5.2
		_batch.box(Vector3(cx, 2.0, z - 0.2), Vector3(8.4, 0.12, 1.6), glass)
		_batch.box(Vector3(cx, 1.0, z - 0.9), Vector3(8.4, 2.0, 0.1), frame)
		_batch.box(Vector3(cx, 0.45, z - 0.4), Vector3(8.0, 0.12, 0.55), frame)
		var kit: StandardMaterial3D = _mat("#2443a8") if side < 0.0 else _mat("#c92a2a")
		for i in range(10):
			var x: float = cx - 3.6 + i * 0.8
			var shirt: StandardMaterial3D = kit if i < 7 else _mat("#20242a")
			_batch.box(Vector3(x, 0.85, z - 0.45), Vector3(0.45, 0.65, 0.28), shirt)
			_batch.box(Vector3(x, 1.33, z - 0.45), Vector3(0.24, 0.27, 0.24), _mat("#bd8b68"))
			_batch.box(Vector3(x, 0.55, z - 0.12), Vector3(0.38, 0.16, 0.5), _mat("#161a20"))
			_batch.box(Vector3(x, 0.25, z + 0.1), Vector3(0.34, 0.5, 0.16), _mat("#e8e8e8"))
		# Разметка технической зоны.
		for i in range(12):
			_line(Vector2(cx - 5.0 + i * 0.9, -HALF_W - 1.0), Vector2(0.5, 0.08))
	# Монитор арбитра у поля (OFR).
	_batch.box(Vector3(0, 0.55, -HALF_W - 4.2), Vector3(0.12, 1.1, 0.12), frame)
	_batch.box(Vector3(0, 1.35, -HALF_W - 4.2), Vector3(1.2, 0.75, 0.18), frame)
	_batch.box(Vector3(0, 1.35, -HALF_W - 4.09), Vector3(1.08, 0.63, 0.02), _mat("#1d6fa5", 0.3, true))


# ---------------- Реклама и табло ----------------

func _text_viewport(size: Vector2i, bg: Color) -> SubViewport:
	var view := SubViewport.new()
	view.size = size
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var rect := ColorRect.new()
	rect.color = bg
	rect.size = Vector2(size)
	view.add_child(rect)
	add_child(view)
	return view


func _label(parent: Node, text: String, rect: Rect2, font_size: int, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _screen_material(texture: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = texture
	return m


func _quad(pos: Vector3, size: Vector2, yaw: float, material: Material) -> void:
	var node := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = pos
	node.rotation.y = yaw
	node.material_override = material
	add_child(node)


func _build_ads() -> void:
	var colors: Array[String] = ["#0b3d91", "#0f7a4a", "#1b1f6b", "#a3122a", "#111111", "#6d1b7b", "#006d8f", "#b01f2e", "#0f6a3a"]
	for i in range(AD_TEXTS.size()):
		var view := _text_viewport(Vector2i(768, 96), Color(colors[i]))
		_label(view, AD_TEXTS[i], Rect2(0, 0, 768, 96), 40)
		_ad_textures.append(view.get_texture())
		ad_names.append(AD_TEXTS[i])
	for i in range(AD_TEXTS.size()):
		_ad_materials.append(_screen_material(_ad_textures[i]))
	var back := _mat("#10151b")
	var index: int = 0
	# Дальняя и ближняя боковые.
	for side in [-1.0, 1.0]:
		for k in range(12):
			var x: float = -44.0 + k * 8.0
			var z: float = side * (HALF_W + 3.0)
			if side < 0.0 and absf(x) < 20.0:
				continue
			_quad(Vector3(x, 0.55, z - side * 0.08), Vector2(7.9, 0.95), PI if side > 0.0 else 0.0,
				_ad_materials[index % AD_TEXTS.size()])
			_batch.box(Vector3(x, 0.55, z), Vector3(7.95, 1.05, 0.12), back)
			index += 1
		# За воротами.
		for k in range(8):
			var z: float = -28.0 + k * 8.0
			var x: float = side * (HALF_L + 4.5)
			_quad(Vector3(x - side * 0.08, 0.55, z), Vector2(7.9, 0.95), -side * PI * 0.5,
				_ad_materials[index % AD_TEXTS.size()])
			_batch.box(Vector3(x, 0.55, z), Vector3(0.12, 1.05, 7.95), back)
			index += 1


func _build_scoreboard() -> void:
	_score_view = _text_viewport(Vector2i(640, 256), Color("#081426"))
	_label(_score_view, "FIFA WORLD CUP RUSSIA 2018", Rect2(0, 8, 640, 40), 28, Color("#ffd35a"))
	# Флаги Франции и Хорватии.
	var flags: Array = [
		[Rect2(30, 70, 30, 60), "#0b2a8a"], [Rect2(60, 70, 30, 60), "#ffffff"], [Rect2(90, 70, 30, 60), "#d5202a"],
		[Rect2(520, 70, 90, 20), "#d5202a"], [Rect2(520, 90, 90, 20), "#ffffff"], [Rect2(520, 110, 90, 20), "#0b2a8a"],
	]
	for y in range(3):
		for x in range(3):
			flags.append([Rect2(550 + x * 10, 82 + y * 10, 10, 10), "#d5202a" if (x + y) % 2 == 0 else "#ffffff"])
	for f: Array in flags:
		var rect := ColorRect.new()
		rect.position = f[0].position
		rect.size = f[0].size
		rect.color = Color(f[1])
		_score_view.add_child(rect)
	_score_label = _label(_score_view, "0 : 0", Rect2(150, 60, 340, 80), 72)
	_label(_score_view, "ФРАНЦИЯ", Rect2(0, 140, 220, 50), 32)
	_label(_score_view, "ХОРВАТИЯ", Rect2(420, 140, 220, 50), 32)
	_clock_label = _label(_score_view, "00:00", Rect2(0, 190, 640, 60), 48, Color("#8ee6a8"))
	var material := _screen_material(_score_view.get_texture())
	_score_material = material
	_quad(Vector3(0, 17.5, HALF_W + 18.0), Vector2(16, 6.4), PI, material)
	_batch.box(Vector3(0, 17.5, HALF_W + 18.2), Vector3(16.5, 6.9, 0.3), _mat("#10151b"))


func set_scoreboard(home: int, away: int, clock: String) -> void:
	if score_message != "":
		clock = score_message
	var score: String = "%d : %d" % [home, away]
	if _score_label.text != score or _clock_label.text != clock:
		_score_label.text = score
		_clock_label.text = clock
		_score_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func set_excitement(value: float) -> void:
	for crowd in _crowds:
		var material: ShaderMaterial = crowd.material_override
		material.set_shader_parameter("excitement", value)


func set_crowd_density(value: float) -> void:
	crowd_base = value
	value = clampf(value * crowd_scale, 0.0, 1.0)
	for crowd in _crowds:
		crowd.multimesh.visible_instance_count = int(crowd.multimesh.instance_count * value)


# ---------------- Управление (используется центром телепроизводства) ----------------

# Добавляет рекламные плашки спонсоров в ротацию бортов.
func set_sponsor_ads(names: Array, colors: Array) -> void:
	while _ad_textures.size() > AD_TEXTS.size():
		_ad_textures.pop_back()
		ad_names.pop_back()
	for i in range(names.size()):
		var view := _text_viewport(Vector2i(768, 96), Color(colors[i]))
		_label(view, String(names[i]).to_upper(), Rect2(0, 0, 768, 96), 40)
		_ad_textures.append(view.get_texture())
		ad_names.append(names[i])
	ad_single = mini(ad_single, _ad_textures.size() - 1)
	_apply_ads()


func set_ad_mode(mode: String, single: int = 0) -> void:
	ad_mode = mode
	ad_single = clampi(single, 0, _ad_textures.size() - 1)
	_apply_ads()


func set_ad_brightness(value: float) -> void:
	ad_brightness = clampf(value, 0.0, 1.0)
	_apply_ads()


func _apply_ads() -> void:
	var count: int = _ad_materials.size()
	for i in range(count):
		var material: StandardMaterial3D = _ad_materials[i]
		var texture_index: int = ad_single if ad_mode == "single" else (i + _ad_offset) % _ad_textures.size()
		material.albedo_texture = _ad_textures[texture_index]
		var level: float = 0.0 if ad_mode == "off" else ad_brightness
		material.albedo_color = Color(level, level, level)


# Доля рекламных бортов, на которых сейчас показан каждый текст: {имя: доля}.
func ad_shares() -> Dictionary:
	var shares: Dictionary = {}
	if ad_mode == "off" or ad_brightness < 0.15 or _ad_materials.is_empty():
		return shares
	for i in range(_ad_materials.size()):
		var texture_index: int = ad_single if ad_mode == "single" else (i + _ad_offset) % _ad_textures.size()
		var name: String = ad_names[texture_index]
		shares[name] = shares.get(name, 0.0) + 1.0 / _ad_materials.size() * ad_brightness
	return shares


func set_score_state(on: bool, brightness: float, message: String) -> void:
	score_on = on
	score_brightness = clampf(brightness, 0.0, 1.0)
	score_message = message
	var level: float = score_brightness if on else 0.0
	_score_material.albedo_color = Color(level, level, level)
	_score_label.text = ""
	_score_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func set_flood(level: float) -> void:
	flood_level = clampf(level, 0.0, 1.0)
	_apply_flood()


func _apply_flood() -> void:
	if _flood_light == null:
		return
	var night: float = 1.0 - LIGHTING[lighting_preset][2]
	_flood_light.light_energy = flood_level * (0.25 + 0.75 * night) * 0.9
	var lamp: float = 0.12 + 0.88 * flood_level
	_lamp_material.albedo_color = Color(lamp, lamp * 0.97, lamp * 0.86)


func set_lighting(preset: String) -> void:
	if not LIGHTING.has(preset):
		return
	lighting_preset = preset
	var data: Array = LIGHTING[preset]
	if sun != null:
		sun.light_energy = data[0]
	if environment != null:
		environment.ambient_light_energy = data[1]
		environment.background_energy_multiplier = maxf(0.15, data[2])
	_apply_flood()


func set_crowd_scale(value: float) -> void:
	crowd_scale = clampf(value, 0.0, 1.0)
	set_crowd_density(crowd_base)


func _process(delta: float) -> void:
	_ad_time += delta
	if _ad_time > 7.0:
		_ad_time = 0.0
		_ad_offset += 1
		_apply_ads()
