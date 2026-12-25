extends Node3D
# Новогоднее оформление (v6): гирлянды, ёлки, снег над полем, салют после гола.
# Всё дешёвое: несколько MultiMesh и пара частиц-эмиттеров. Планировка комнат не меняется.

const COLORS: Array[Color] = [Color("#ff3b30"), Color("#ffd23f"), Color("#35d17b"), Color("#2a8cff"), Color("#ff6ad5")]
const PHASES := 3

# Параметры комнат: [половина X, половина Z, высота гирлянды, позиция ёлки, высота ёлки]
const ROOM_DECOR: Array = [
	{"hx": 7.6, "hz": 5.7, "y": 5.1, "tree": Vector3(-7.1, 0, -5.1), "h": 1.9},
	{"hx": 6.6, "hz": 5.2, "y": 3.9, "tree": Vector3(-6.4, 0, -4.7), "h": 1.7, "cx": -0.25},
	{"hx": 2.2, "hz": 6.3, "y": 2.45, "tree": Vector3(-1.85, 0, -5.9), "h": 1.1},
	{"hx": 3.0, "hz": 2.6, "y": 2.75, "tree": Vector3(-2.7, 0, 2.3), "h": 1.2},
	{"hx": 8.7, "hz": 6.7, "y": 5.8, "tree": Vector3(-8.3, 0, -6.3), "h": 2.2},
	{"hx": 9.8, "hz": 6.8, "y": 4.8, "tree": Vector3(9.2, 0, -6.2), "h": 2.2},
]

var _twinkle: Array[StandardMaterial3D] = []
var _time: float = 0.0
var _fireworks: Array[CPUParticles3D] = []
var _layer: int = 1


# Гирлянда: провисающие нити лампочек вдоль ломаной.
func _garland(points: Array[Vector3], spacing: float, sag: float, size: float) -> void:
	var sets: Array = []
	for p in range(PHASES):
		sets.append([] as Array[Transform3D])
	var index: int = 0
	for i in range(points.size() - 1):
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var count: int = maxi(2, int(a.distance_to(b) / spacing))
		for k in range(count):
			var t: float = float(k) / float(count)
			var pos: Vector3 = a.lerp(b, t)
			pos.y -= sin(t * PI) * sag
			sets[index % PHASES].append(Transform3D(Basis(), pos))
			index += 1
	for p in range(PHASES):
		var mesh := SphereMesh.new()
		mesh.radius = size
		mesh.height = size * 2.0
		mesh.radial_segments = 6
		mesh.rings = 3
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = COLORS[p % COLORS.size()]
		_twinkle.append(material)
		mesh.material = material
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = sets[p].size()
		for j in range(sets[p].size()):
			multi.set_instance_transform(j, sets[p][j])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multi
		instance.layers = _layer
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)


func _tree(pos: Vector3, height: float) -> void:
	var green := StandardMaterial3D.new()
	green.albedo_color = Color("#0f5a2c")
	green.roughness = 0.9
	var trunk := StandardMaterial3D.new()
	trunk.albedo_color = Color("#4a2f1a")
	var parts: Node3D = Node3D.new()
	parts.position = pos
	add_child(parts)
	var stem := MeshInstance3D.new()
	var stem_mesh := CylinderMesh.new()
	stem_mesh.top_radius = 0.07
	stem_mesh.bottom_radius = 0.09
	stem_mesh.height = height * 0.2
	stem_mesh.material = trunk
	stem.mesh = stem_mesh
	stem.position.y = height * 0.1
	stem.layers = _layer
	parts.add_child(stem)
	for i in range(4):
		var cone := MeshInstance3D.new()
		var cone_mesh := CylinderMesh.new()
		var f: float = float(i) / 4.0
		cone_mesh.top_radius = 0.0
		cone_mesh.bottom_radius = height * (0.34 - f * 0.22)
		cone_mesh.height = height * 0.36
		cone_mesh.radial_segments = 10
		cone_mesh.rings = 1
		cone_mesh.material = green
		cone.mesh = cone_mesh
		cone.position.y = height * (0.3 + f * 0.6)
		cone.layers = _layer
		parts.add_child(cone)
	var star := MeshInstance3D.new()
	var star_mesh := SphereMesh.new()
	star_mesh.radius = height * 0.05
	star_mesh.height = height * 0.1
	var star_material := StandardMaterial3D.new()
	star_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_material.albedo_color = Color("#ffe066")
	star_mesh.material = star_material
	star.mesh = star_mesh
	star.position.y = height * 1.02
	star.layers = _layer
	parts.add_child(star)
	# Лампочки на ёлке по спирали.
	var spiral: Array[Vector3] = []
	for i in range(21):
		var f: float = float(i) / 20.0
		var radius: float = height * 0.3 * (1.0 - f) + 0.02
		var angle: float = f * TAU * 3.0
		spiral.append(pos + Vector3(cos(angle) * radius, height * (0.3 + f * 0.62), sin(angle) * radius))
	_garland(spiral, 0.2, 0.0, maxf(0.02, height * 0.016))


# Комната: гирлянда под потолком по периметру и ёлка в углу.
func decorate_room(index: int) -> void:
	_layer = 2
	var data: Dictionary = ROOM_DECOR[clampi(index, 0, ROOM_DECOR.size() - 1)]
	var cx: float = data.get("cx", 0.0)
	var hx: float = data["hx"]
	var hz: float = data["hz"]
	var y: float = data["y"]
	var ring: Array[Vector3] = [Vector3(cx - hx, y, -hz), Vector3(cx + hx, y, -hz), Vector3(cx + hx, y, hz),
		Vector3(cx - hx, y, hz), Vector3(cx - hx, y, -hz)]
	_garland(ring, 0.28, 0.35, 0.035)
	_tree(data["tree"], data["h"])


# Стадион: гирлянда над рекламными бортами, ёлки у входа на поле, снег.
func decorate_stadium(half_l: float, half_w: float) -> void:
	_layer = 1
	var z: float = half_w + 3.0
	var line: Array[Vector3] = []
	for k in range(13):
		line.append(Vector3(-48.0 + k * 8.0, 1.5, z))
	_garland(line, 0.7, 0.3, 0.07)
	var far: Array[Vector3] = []
	for k in range(13):
		far.append(Vector3(-48.0 + k * 8.0, 1.5, -z))
	_garland(far, 0.7, 0.3, 0.07)
	var back: Array[Vector3] = []
	for k in range(8):
		back.append(Vector3(half_l + 4.5, 1.5, -28.0 + k * 8.0))
	_garland(back, 0.7, 0.3, 0.07)
	var back_other: Array[Vector3] = []
	for k in range(8):
		back_other.append(Vector3(-half_l - 4.5, 1.5, -28.0 + k * 8.0))
	_garland(back_other, 0.7, 0.3, 0.07)
	for sx: float in [-1.0, 1.0]:
		_tree(Vector3(sx * (half_l + 3.0), 0.0, z - 2.0), 5.0)
	_snow(half_l, half_w)
	_make_fireworks(half_l, half_w)


func _snow(half_l: float, half_w: float) -> void:
	var snow := GPUParticles3D.new()
	snow.amount = 1400
	snow.lifetime = 9.0
	snow.preprocess = 9.0
	snow.visibility_aabb = AABB(Vector3(-70, -2, -50), Vector3(140, 40, 100))
	snow.layers = 1
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(half_l + 12.0, 0.5, half_w + 8.0)
	process.direction = Vector3(0.15, -1.0, 0.05)
	process.spread = 12.0
	process.initial_velocity_min = 1.2
	process.initial_velocity_max = 2.2
	process.gravity = Vector3(0.3, -0.2, 0.0)
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.4
	snow.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1, 1, 1, 0.85)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = material
	snow.draw_pass_1 = quad
	snow.position = Vector3(0, 22.0, 0)
	add_child(snow)


func _make_fireworks(half_l: float, _half_w: float) -> void:
	for i in range(6):
		var burst := CPUParticles3D.new()
		burst.emitting = false
		burst.one_shot = true
		burst.amount = 70
		burst.lifetime = 1.8
		burst.explosiveness = 1.0
		burst.direction = Vector3.UP
		burst.spread = 180.0
		burst.initial_velocity_min = 9.0
		burst.initial_velocity_max = 15.0
		burst.gravity = Vector3(0, -5.0, 0)
		burst.scale_amount_min = 0.5
		burst.scale_amount_max = 1.0
		var mesh := SphereMesh.new()
		mesh.radius = 0.16
		mesh.height = 0.32
		mesh.radial_segments = 6
		mesh.rings = 3
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.vertex_color_use_as_albedo = true
		mesh.material = material
		burst.mesh = mesh
		var tone: Color = COLORS[i % COLORS.size()]
		burst.color = tone
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 1))
		ramp.set_color(1, Color(tone.r, tone.g, tone.b, 0.0))
		burst.color_ramp = ramp
		burst.layers = 1
		var side: float = -1.0 if i % 2 == 0 else 1.0
		burst.position = Vector3(side * (half_l - 8.0 - float(i) * 4.0), 26.0 + float(i % 3) * 5.0, (float(i) - 2.5) * 9.0)
		add_child(burst)
		_fireworks.append(burst)


# Салют после гола: все залпы с небольшой задержкой.
func launch_fireworks() -> void:
	for i in range(_fireworks.size()):
		var burst: CPUParticles3D = _fireworks[i]
		get_tree().create_timer(0.25 * i).timeout.connect(func() -> void:
			if is_instance_valid(burst):
				burst.restart()
				burst.emitting = true)


func _process(delta: float) -> void:
	_time += delta
	for i in range(_twinkle.size()):
		var wave: float = 0.55 + 0.45 * sin(_time * 3.0 + float(i) * 2.1)
		var tone: Color = COLORS[(i % PHASES) % COLORS.size()]
		_twinkle[i].albedo_color = tone * (0.35 + 0.65 * wave)
