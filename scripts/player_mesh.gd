extends RefCounted
# Строит модель футболиста: одна сетка с весами костей поверх скелета из 19 костей.
# Рост около 1,82 м, взгляд в -Z, правая сторона в +X. Цвета формы — в вершинах.

enum { HIPS, SPINE, CHEST, NECK, HEAD, CLAV_L, UPPER_L, FORE_L, HAND_L,
	CLAV_R, UPPER_R, FORE_R, HAND_R, THIGH_L, SHIN_L, FOOT_L, THIGH_R, SHIN_R, FOOT_R }

# [родитель, положение сустава в позе покоя]
const BONES: Array = [
	[-1, Vector3(0, 0.97, 0)], [HIPS, Vector3(0, 1.09, 0)], [SPINE, Vector3(0, 1.27, 0)],
	[CHEST, Vector3(0, 1.52, 0)], [NECK, Vector3(0, 1.60, 0)],
	[CHEST, Vector3(-0.05, 1.45, 0)], [CLAV_L, Vector3(-0.19, 1.45, 0)],
	[UPPER_L, Vector3(-0.215, 1.155, 0)], [FORE_L, Vector3(-0.23, 0.895, 0)],
	[CHEST, Vector3(0.05, 1.45, 0)], [CLAV_R, Vector3(0.19, 1.45, 0)],
	[UPPER_R, Vector3(0.215, 1.155, 0)], [FORE_R, Vector3(0.23, 0.895, 0)],
	[HIPS, Vector3(-0.095, 0.93, 0)], [THIGH_L, Vector3(-0.10, 0.50, 0)], [SHIN_L, Vector3(-0.10, 0.085, 0)],
	[HIPS, Vector3(0.095, 0.93, 0)], [THIGH_R, Vector3(0.10, 0.50, 0)], [SHIN_R, Vector3(0.10, 0.085, 0)],
]

var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _bones := PackedInt32Array()
var _weights := PackedFloat32Array()


static func build_skeleton() -> Skeleton3D:
	var skeleton := Skeleton3D.new()
	for i in range(BONES.size()):
		skeleton.add_bone("bone%d" % i)
		var parent: int = BONES[i][0]
		var origin: Vector3 = BONES[i][1]
		if parent >= 0:
			skeleton.set_bone_parent(i, parent)
			origin -= BONES[parent][1]
		skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, origin))
		skeleton.set_bone_pose_position(i, origin)
	return skeleton


# Кольцо: [центр, радиус X, радиус Z, кость A, кость B, доля B, цвет полосы ДО следующего кольца]
func _ring(y: float, rx: float, rz: float, bone_a: int, bone_b: int, blend: float, color: Color,
		x: float = 0.0, z: float = 0.0) -> Array:
	return [Vector3(x, y, z), rx, rz, bone_a, bone_b, blend, color]


func _vertex(ring: Array, angle: float, color: Color, normal: Vector3) -> void:
	var centre: Vector3 = ring[0]
	_verts.append(centre + Vector3(cos(angle) * ring[1], 0, sin(angle) * ring[2]))
	_normals.append(normal)
	_colors.append(color)
	_bones.append_array(PackedInt32Array([ring[3], ring[4], 0, 0]))
	_weights.append_array(PackedFloat32Array([1.0 - ring[5], ring[5], 0.0, 0.0]))


func _normal_at(rings: Array, i: int, angle: float) -> Vector3:
	var ring: Array = rings[i]
	var low: Array = rings[maxi(i - 1, 0)]
	var high: Array = rings[mini(i + 1, rings.size() - 1)]
	var dy: float = high[0].y - low[0].y
	var slope: float = 0.0
	if absf(dy) > 0.001:
		slope = ((high[1] + high[2]) - (low[1] + low[2])) * 0.5 / dy
	var n := Vector3(cos(angle) / maxf(ring[1], 0.001), 0, sin(angle) / maxf(ring[2], 0.001)).normalized()
	n.y = -slope
	return n.normalized()


func _triangle(rings: Array, a: int, b: int, c: int, angles: Array, color: Color) -> void:
	var idx: Array = [a, b, c]
	for k in range(3):
		_vertex(rings[idx[k]], angles[k], color, _normal_at(rings, idx[k], angles[k]))


# Поверхность вращения по кольцам снизу вверх. arc — доля окружности, checker — клетки второго цвета.
func _loft(rings: Array, segments: int, from: float = 0.0, arc: float = TAU,
		checker: Color = Color(0, 0, 0, 0), caps: bool = true) -> void:
	for i in range(rings.size() - 1):
		for s in range(segments):
			var a0: float = from + arc * s / segments
			var a1: float = from + arc * (s + 1) / segments
			var color: Color = rings[i][6]
			if checker.a > 0.0 and color.a > 0.0 and color.a < 1.0 and (i + s / 2) % 2 == 0:
				color = checker
			color.a = 1.0
			_triangle(rings, i, i, i + 1, [a0, a1, a1], color)
			_triangle(rings, i, i + 1, i + 1, [a0, a1, a0], color)
	if not caps:
		return
	for end in [0, rings.size() - 1]:
		var ring: Array = rings[end]
		var normal: Vector3 = Vector3.DOWN if end == 0 else Vector3.UP
		var color: Color = rings[maxi(end - 1, 0)][6]
		color.a = 1.0
		for s in range(segments):
			var a0: float = from + arc * s / segments
			var a1: float = from + arc * (s + 1) / segments
			var pair: Array = [a1, a0] if end == 0 else [a0, a1]
			_vertex([ring[0], 0.0, 0.0, ring[3], ring[4], ring[5]], 0.0, color, normal)
			_vertex(ring, pair[0], color, normal)
			_vertex(ring, pair[1], color, normal)


# Маленький брусок (нос, глаза, уши, большой палец).
func _block(centre: Vector3, size: Vector3, bone: int, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var arrays: Array = box.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		_verts.append(centre + verts[i])
		_normals.append(normals[i])
		_colors.append(color)
		_bones.append_array(PackedInt32Array([bone, 0, 0, 0]))
		_weights.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))


func build(look: Dictionary) -> ArrayMesh:
	var skin: Color = look["skin"]
	var shirt: Color = look["shirt"]
	var shorts: Color = look["shorts"]
	var socks: Color = look["socks"]
	var trim: Color = look.get("number_color", Color.WHITE)
	var boots: Color = look.get("boots", Color("#15171b"))
	var checker: Color = look.get("checker", Color(0, 0, 0, 0))
	var cloth: Color = Color(shirt, 0.99) # альфа < 1 помечает ткань, где возможны клетки
	_torso(cloth, shorts, trim, checker)
	_head(skin, look["hair"], look.get("hair_style", 0))
	for side in [-1.0, 1.0]:
		var left: bool = side < 0.0
		_arm(side, CLAV_L if left else CLAV_R, UPPER_L if left else UPPER_R, FORE_L if left else FORE_R,
			HAND_L if left else HAND_R, look, skin, shirt, trim)
		_leg(side, THIGH_L if left else THIGH_R, SHIN_L if left else SHIN_R, FOOT_L if left else FOOT_R,
			skin, shorts, socks, trim, boots)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_BONES] = _bones
	arrays[Mesh.ARRAY_WEIGHTS] = _weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _torso(cloth: Color, shorts: Color, trim: Color, checker: Color) -> void:
	var solid := Color(shorts, 1.0)
	_loft([
		_ring(0.86, 0.105, 0.085, HIPS, HIPS, 0.0, solid),
		_ring(0.93, 0.158, 0.112, HIPS, HIPS, 0.0, solid),
		_ring(0.99, 0.162, 0.118, HIPS, SPINE, 0.0, solid),
		_ring(1.035, 0.147, 0.104, HIPS, SPINE, 0.5, Color(trim, 1.0)),
		_ring(1.05, 0.148, 0.103, HIPS, SPINE, 0.55, cloth),
		_ring(1.12, 0.138, 0.096, SPINE, SPINE, 0.0, cloth),
		_ring(1.19, 0.146, 0.102, SPINE, CHEST, 0.3, cloth),
		_ring(1.26, 0.163, 0.113, SPINE, CHEST, 0.7, cloth),
		_ring(1.33, 0.178, 0.124, CHEST, CHEST, 0.0, cloth),
		_ring(1.40, 0.188, 0.124, CHEST, CHEST, 0.0, cloth),
		_ring(1.46, 0.188, 0.108, CHEST, CHEST, 0.0, cloth),
		_ring(1.505, 0.135, 0.083, CHEST, CHEST, 0.0, cloth),
		_ring(1.53, 0.075, 0.066, CHEST, NECK, 0.3, Color(trim, 1.0)),
		_ring(1.545, 0.062, 0.060, CHEST, NECK, 0.5, Color(trim, 1.0)),
	], 16, 0.0, TAU, checker)


func _head(skin: Color, hair: Color, style: int) -> void:
	_loft([
		_ring(1.50, 0.055, 0.055, NECK, NECK, 0.0, skin),
		_ring(1.58, 0.050, 0.050, NECK, HEAD, 0.3, skin),
		_ring(1.615, 0.046, 0.050, NECK, HEAD, 0.8, skin),
	], 10, 0.0, TAU, Color(0, 0, 0, 0), false)
	_loft([
		_ring(1.585, 0.032, 0.038, HEAD, HEAD, 0.0, skin, 0.0, -0.028),
		_ring(1.615, 0.066, 0.076, HEAD, HEAD, 0.0, skin, 0.0, -0.012),
		_ring(1.655, 0.083, 0.094, HEAD, HEAD, 0.0, skin, 0.0, -0.004),
		_ring(1.70, 0.091, 0.102, HEAD, HEAD, 0.0, skin),
		_ring(1.745, 0.092, 0.103, HEAD, HEAD, 0.0, skin),
		_ring(1.785, 0.079, 0.090, HEAD, HEAD, 0.0, skin),
		_ring(1.812, 0.050, 0.058, HEAD, HEAD, 0.0, skin),
		_ring(1.822, 0.015, 0.018, HEAD, HEAD, 0.0, skin),
	], 14)
	# Волосы: макушка целиком, затылок и виски — дугой.
	var lift: float = [0.0, 0.012, 0.028][style % 3]
	_loft([
		_ring(1.748, 0.097, 0.108, HEAD, HEAD, 0.0, hair),
		_ring(1.788, 0.086, 0.097, HEAD, HEAD, 0.0, hair),
		_ring(1.818 + lift * 0.5, 0.060, 0.070, HEAD, HEAD, 0.0, hair),
		_ring(1.832 + lift, 0.018, 0.022, HEAD, HEAD, 0.0, hair),
	], 14)
	# Угол PI/2 — это +Z, то есть затылок.
	_loft([
		_ring(1.655, 0.087, 0.099, HEAD, HEAD, 0.0, hair),
		_ring(1.70, 0.096, 0.108, HEAD, HEAD, 0.0, hair),
		_ring(1.75, 0.098, 0.109, HEAD, HEAD, 0.0, hair),
	], 8, -0.12, PI + 0.24, Color(0, 0, 0, 0), false)
	for side in [-1.0, 1.0]:
		_block(Vector3(side * 0.033, 1.708, -0.100), Vector3(0.022, 0.011, 0.008), HEAD, Color("#1b1512"))
		_block(Vector3(side * 0.033, 1.727, -0.101), Vector3(0.034, 0.008, 0.008), HEAD, hair)
		_block(Vector3(side * 0.094, 1.69, 0.005), Vector3(0.012, 0.045, 0.028), HEAD, skin.darkened(0.08))
	_block(Vector3(0, 1.682, -0.107), Vector3(0.022, 0.038, 0.022), HEAD, skin.darkened(0.05))
	_block(Vector3(0, 1.642, -0.096), Vector3(0.038, 0.008, 0.008), HEAD, skin.darkened(0.35))


func _arm(side: float, clav: int, upper: int, fore: int, hand: int, look: Dictionary,
		skin: Color, shirt: Color, trim: Color) -> void:
	var long: bool = look.get("long_sleeves", false)
	var sleeve := Color(shirt, 1.0)
	var lower: Color = sleeve if long else skin
	var x: float = side * 0.19
	_loft([
		_ring(1.155, 0.040, 0.040, upper, fore, 0.5, lower, side * 0.215),
		_ring(1.20, 0.043, 0.044, upper, upper, 0.0, lower, side * 0.212),
		_ring(1.27, 0.046, 0.047, upper, upper, 0.0, Color(trim, 1.0), side * 0.207),
		_ring(1.285, 0.055, 0.056, upper, upper, 0.0, sleeve, side * 0.206),
		_ring(1.36, 0.058, 0.060, upper, upper, 0.0, sleeve, side * 0.20),
		_ring(1.43, 0.068, 0.070, clav, upper, 0.7, sleeve, x),
		_ring(1.47, 0.062, 0.064, clav, upper, 0.45, sleeve, side * 0.18),
		_ring(1.495, 0.035, 0.040, clav, clav, 0.0, sleeve, side * 0.165),
	], 10)
	_loft([
		_ring(0.895, 0.026, 0.030, fore, hand, 0.5, lower, side * 0.23),
		_ring(0.96, 0.030, 0.032, fore, fore, 0.0, lower, side * 0.228),
		_ring(1.06, 0.040, 0.042, fore, fore, 0.0, lower, side * 0.222),
		_ring(1.12, 0.042, 0.043, fore, fore, 0.0, lower, side * 0.218),
		_ring(1.155, 0.040, 0.040, upper, fore, 0.5, lower, side * 0.215),
	], 10, 0.0, TAU, Color(0, 0, 0, 0), false)
	# Кисть: ладонь, пальцы и большой палец.
	var glove: Color = look.get("gloves", skin)
	var k: float = 1.45 if look.has("gloves") else 1.0
	_loft([
		_ring(0.775, 0.010 * k, 0.018 * k, hand, hand, 0.0, glove, side * 0.232),
		_ring(0.815, 0.017 * k, 0.034 * k, hand, hand, 0.0, glove, side * 0.232),
		_ring(0.865, 0.020 * k, 0.040 * k, hand, hand, 0.0, glove, side * 0.232),
		_ring(0.90, 0.022 * k, 0.028 * k, fore, hand, 0.6, glove, side * 0.23),
	], 8)
	_block(Vector3(side * 0.232, 0.855, -0.046 * k), Vector3(0.018 * k, 0.052 * k, 0.020), hand, glove)


func _leg(side: float, thigh: int, shin: int, foot: int, skin: Color, shorts: Color,
		socks: Color, trim: Color, boots: Color) -> void:
	var x: float = side * 0.095
	var pant := Color(shorts, 1.0)
	_loft([
		_ring(0.50, 0.052, 0.056, thigh, shin, 0.5, skin, side * 0.10),
		_ring(0.55, 0.056, 0.060, thigh, thigh, 0.0, skin, side * 0.10),
		_ring(0.64, 0.066, 0.072, thigh, thigh, 0.0, skin, side * 0.099),
		_ring(0.66, 0.084, 0.090, thigh, thigh, 0.0, pant, side * 0.099),
		_ring(0.78, 0.090, 0.098, thigh, thigh, 0.0, pant, side * 0.097),
		_ring(0.90, 0.088, 0.104, HIPS, thigh, 0.7, pant, x),
		_ring(0.96, 0.070, 0.090, HIPS, thigh, 0.25, pant, x),
	], 12)
	_loft([
		_ring(0.085, 0.037, 0.043, shin, foot, 0.5, socks, side * 0.10),
		_ring(0.16, 0.038, 0.042, shin, shin, 0.0, socks, side * 0.10),
		_ring(0.28, 0.052, 0.058, shin, shin, 0.0, socks, side * 0.10, 0.008),
		_ring(0.37, 0.058, 0.067, shin, shin, 0.0, socks, side * 0.10, 0.012),
		_ring(0.425, 0.056, 0.062, shin, shin, 0.0, trim, side * 0.10, 0.008),
		_ring(0.445, 0.050, 0.054, shin, shin, 0.0, skin, side * 0.10),
		_ring(0.50, 0.052, 0.056, thigh, shin, 0.5, skin, side * 0.10),
	], 12)
	# Бутса: вытянута вперёд (-Z), с тёмной подошвой.
	_loft([
		_ring(0.0, 0.048, 0.118, foot, foot, 0.0, Color("#101114"), side * 0.10, -0.055),
		_ring(0.022, 0.054, 0.130, foot, foot, 0.0, boots, side * 0.10, -0.058),
		_ring(0.060, 0.050, 0.112, foot, foot, 0.0, boots, side * 0.10, -0.042),
		_ring(0.095, 0.040, 0.056, foot, foot, 0.0, boots, side * 0.10, 0.004),
	], 12)
