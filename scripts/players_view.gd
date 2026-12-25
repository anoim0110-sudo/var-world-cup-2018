extends Node3D
# Отображает людей на поле: у каждого свой Skeleton3D и модель из player_mesh.gd.
# Анимации процедурные и зависят только от кадра состояния, поэтому повтор
# в точности повторяет живую игру при любой скорости и перемотке.

const Model := preload("res://scripts/player_mesh.gd")

# Позы
const RUN := 0
const KICK := 1
const TACKLE := 2
const FALL := 3
const ARM_OUT := 4
const HIGH_FOOT := 5
const DIVE := 6
const CARD := 7
const THROW := 8
const CELEBRATE := 9
const SIT := 10 # сотрудники студии: AMOUNT двигает кисти при наборе

# Поля состояния одного человека (и формат кадра повтора)
const X := 0
const Z := 1
const YAW := 2
const PHASE := 3
const SPEED := 4
const POSE := 5
const AMOUNT := 6
const STRIDE := 7

const THIGH := 0.43
const SHIN := 0.415
const ANKLE := 0.085

var count: int = 0
var looks: Array[Dictionary] = []
var numbers: Array[Label3D] = []
var board_holder: int = -1
var _bodies: Array[Node3D] = []
var _skeletons: Array[Skeleton3D] = []
var _shadows: MultiMeshInstance3D = null
var _flags: Dictionary = {} # индекс человека → флажок ассистента
var _board: Node3D = null
var _board_label: Label3D = null


func build(new_looks: Array[Dictionary]) -> void:
	looks = new_looks
	count = looks.size()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.72
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.rim_enabled = true
	material.rim = 0.25
	for i in range(count):
		var body := Node3D.new()
		add_child(body)
		var skeleton := Model.build_skeleton()
		body.add_child(skeleton)
		var instance := MeshInstance3D.new()
		instance.mesh = Model.new().build(looks[i])
		instance.material_override = material
		# Поза может выносить тело далеко от позы покоя (падения, броски).
		instance.custom_aabb = AABB(Vector3(-2.2, -0.5, -2.2), Vector3(4.4, 3.2, 4.4))
		skeleton.add_child(instance)
		instance.skin = skeleton.create_skin_from_rest_transforms()
		instance.skeleton = NodePath("..")
		_bodies.append(body)
		_skeletons.append(skeleton)
		var label := Label3D.new()
		label.text = str(looks[i].get("number", ""))
		label.font_size = 72
		label.pixel_size = 0.0034
		label.outline_size = 10
		label.modulate = looks[i].get("number_color", Color.WHITE)
		label.outline_modulate = Color(0, 0, 0, 0.55)
		label.double_sided = false
		add_child(label)
		numbers.append(label)
		if looks[i].get("flag", false):
			_flags[i] = _make_flag()
	_build_shadows()
	_build_board()


func _solid(size: Vector3, color: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color)
	node.material_override = material
	return node


func _make_flag() -> Node3D:
	var flag := Node3D.new()
	var stick := _solid(Vector3(0.025, 0.55, 0.025), "#d8d8d8")
	stick.position = Vector3(0, -0.3, 0)
	var cloth := _solid(Vector3(0.3, 0.22, 0.012), "#ffdf1f")
	cloth.position = Vector3(0.16, -0.46, 0)
	flag.add_child(stick)
	flag.add_child(cloth)
	add_child(flag)
	return flag


func _build_board() -> void:
	_board = Node3D.new()
	_board.add_child(_solid(Vector3(0.7, 0.45, 0.05), "#0c1015"))
	_board_label = Label3D.new()
	_board_label.font_size = 56
	_board_label.pixel_size = 0.004
	_board_label.position.z = -0.03
	_board_label.rotation.y = PI
	_board.add_child(_board_label)
	_board.visible = false
	add_child(_board)


func show_board(holder: int, text: String) -> void:
	board_holder = holder
	_board_label.text = text
	_board.visible = holder >= 0


func _build_shadows() -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.36
	mesh.bottom_radius = 0.36
	mesh.height = 0.004
	mesh.radial_segments = 14
	mesh.rings = 0
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0, 0, 0, 0.28)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = count
	multi.custom_aabb = AABB(Vector3(-70, -1, -50), Vector3(140, 2, 100))
	_shadows = MultiMeshInstance3D.new()
	_shadows.multimesh = multi
	_shadows.material_override = material
	_shadows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadows)


# Крутим кость: pitch — вперёд для висящих конечностей, roll — вправо (+X).
func _turn(skeleton: Skeleton3D, bone: int, pitch: float, yaw: float = 0.0, roll: float = 0.0) -> void:
	skeleton.set_bone_pose_rotation(bone, Quaternion.from_euler(Vector3(pitch, yaw, roll)))


# Насколько стопа ниже таза при данных углах ноги.
static func _leg_height(leg: Vector2) -> float:
	return THIGH * cos(leg.x) + SHIN * cos(leg.x + leg.y) + ANKLE + 0.04


func _pose(i: int, state: PackedFloat32Array) -> void:
	var o: int = i * STRIDE
	var speed: float = state[o + SPEED]
	var pose: int = int(state[o + POSE])
	var k: float = state[o + AMOUNT]
	var phase: float = state[o + PHASE]
	var sk: Skeleton3D = _skeletons[i]
	var move: float = clampf(speed / 1.6, 0.0, 1.0)
	var run: float = smoothstep(2.0, 5.2, speed)
	var s: float = sin(phase)
	var c: float = cos(phase)
	# Ноги: x — бедро (абсолютный угол вперёд), y — сгиб колена.
	var swing: float = lerpf(0.42, 0.85, run) * move
	var knee: float = lerpf(0.9, 1.75, run) * move
	var leg_l := Vector2(s * swing + 0.12 * run, -(0.06 + 0.12 * move + maxf(0.0, c) * knee))
	var leg_r := Vector2(-s * swing + 0.12 * run, -(0.06 + 0.12 * move + maxf(0.0, -c) * knee))
	# Руки работают в противофазе ногам: x — мах вперёд, y — отведение, z — сгиб локтя.
	var arm_swing: float = lerpf(0.35, 0.95, run) * move
	var elbow: float = lerpf(0.22, 1.6, run)
	var arm_l := Vector3(-s * arm_swing, -0.07 - 0.08 * run, elbow + maxf(0.0, -s) * 0.3 * run)
	var arm_r := Vector3(s * arm_swing, 0.07 + 0.08 * run, elbow + maxf(0.0, s) * 0.3 * run)
	var lean: float = -0.05 - 0.2 * run # отрицательный — вперёд
	var roll: float = 0.0
	var twist: float = s * 0.16 * move
	var head_pitch: float = -lean * 0.6
	var hip_y: float = maxf(_leg_height(leg_l), _leg_height(leg_r)) + absf(c) * 0.035 * run
	var keeper: bool = looks[i].get("keeper", false)
	if keeper and pose == RUN and speed < 1.5:
		# Стойка вратаря: присед, руки в стороны и вперёд.
		leg_l = Vector2(0.38, -0.7)
		leg_r = Vector2(0.38, -0.7)
		arm_l = Vector3(0.45, -0.55, 0.9)
		arm_r = Vector3(0.45, 0.55, 0.9)
		lean = -0.24
		head_pitch = 0.2
		hip_y = _leg_height(leg_l)
	match pose:
		KICK:
			# Замах назад, затем хлёст голенью; противоположная рука — для равновесия.
			leg_r = Vector2(lerpf(-0.75, 1.15, k), lerpf(-1.7, -0.1, k))
			leg_l = Vector2(0.18, -0.3)
			arm_l = Vector3(lerpf(0.9, 0.2, k), -1.15, 0.35)
			arm_r = Vector3(lerpf(0.3, -0.8, k), 0.5, 0.4)
			lean = lerpf(-0.2, 0.12, k)
			twist = lerpf(-0.45, 0.35, k)
			hip_y = _leg_height(leg_l)
		TACKLE:
			hip_y = lerpf(hip_y, 0.30, k)
			lean = lerpf(lean, 0.85, k)
			leg_r = leg_r.lerp(Vector2(1.45, -0.05), k)
			leg_l = leg_l.lerp(Vector2(0.95, -1.9), k)
			arm_l = arm_l.lerp(Vector3(-1.1, -0.7, 0.25), k)
			arm_r = arm_r.lerp(Vector3(0.2, 1.2, 0.5), k)
			head_pitch = -0.6 * k
		FALL:
			hip_y = lerpf(hip_y, 0.20, k)
			lean = lerpf(lean, -1.42, k)
			leg_l = leg_l.lerp(Vector2(-1.25, -0.8), k)
			leg_r = leg_r.lerp(Vector2(-1.55, -0.25), k)
			arm_l = arm_l.lerp(Vector3(2.3, -0.45, 0.5), k)
			arm_r = arm_r.lerp(Vector3(2.5, 0.45, 0.35), k)
			head_pitch = 0.7 * k
			twist = 0.0
		ARM_OUT:
			arm_r = arm_r.lerp(Vector3(0.0, 1.55, 0.04), k)
			arm_l = arm_l.lerp(Vector3(0.1, -0.45, 0.4), k)
			twist = 0.0
		HIGH_FOOT:
			leg_r = leg_r.lerp(Vector2(1.75, -0.12), k)
			leg_l = leg_l.lerp(Vector2(-0.12, -0.25), k)
			lean = lerpf(lean, 0.34, k)
			arm_l = arm_l.lerp(Vector3(0.5, -1.1, 0.4), k)
			arm_r = arm_r.lerp(Vector3(-0.9, 0.7, 0.3), k)
			hip_y = lerpf(hip_y, 1.03, k)
		DIVE:
			roll = 1.35 * k * signf(phase)
			hip_y = lerpf(0.95, 0.72, absf(k))
			arm_l = Vector3(2.9 * absf(k), -0.2, 0.1)
			arm_r = Vector3(2.9 * absf(k), 0.2, 0.1)
			lean = 0.0
			leg_l = Vector2(0.1, -0.35)
			leg_r = Vector2(-0.05, -0.15)
			twist = 0.0
			head_pitch = 0.0
		CARD:
			arm_r = arm_r.lerp(Vector3(2.95, 0.12, 0.0), k)
		THROW:
			# k: 0 — мяч за головой, 1 — бросок вперёд.
			arm_l = Vector3(lerpf(3.35, 1.5, k), -0.12, lerpf(1.3, 0.1, k))
			arm_r = Vector3(lerpf(3.35, 1.5, k), 0.12, lerpf(1.3, 0.1, k))
			lean = lerpf(0.22, -0.3, k)
			leg_l = Vector2(0.3, -0.35)
			leg_r = Vector2(-0.2, -0.2)
			twist = 0.0
			hip_y = _leg_height(leg_l)
		SIT:
			leg_l = Vector2(1.5, -1.45)
			leg_r = Vector2(1.5, -1.45)
			arm_l = Vector3(0.45 + k * 0.08, -0.12, 1.15 - k * 0.12)
			arm_r = Vector3(0.53 - k * 0.08, 0.12, 1.03 + k * 0.12)
			lean = -0.08
			head_pitch = -0.05
			twist = 0.0
			hip_y = 0.66
		CELEBRATE:
			arm_l = Vector3(2.75, -0.55, 0.3)
			arm_r = Vector3(2.75, 0.55, 0.3)
			head_pitch = 0.25
	sk.set_bone_pose_position(Model.HIPS, Vector3(0, hip_y, 0))
	_turn(sk, Model.HIPS, lean * 0.6, twist * 0.5, roll)
	_turn(sk, Model.SPINE, lean * 0.25, -twist * 0.6)
	_turn(sk, Model.CHEST, lean * 0.15, -twist * 0.7)
	_turn(sk, Model.NECK, head_pitch * 0.5, twist * 0.3)
	_turn(sk, Model.HEAD, head_pitch * 0.5, twist * 0.3)
	var legs: Array = [[Model.THIGH_L, Model.SHIN_L, Model.FOOT_L, leg_l], [Model.THIGH_R, Model.SHIN_R, Model.FOOT_R, leg_r]]
	var hips_pitch: float = lean * 0.6
	for leg: Array in legs:
		var angles: Vector2 = leg[3]
		_turn(sk, leg[0], angles.x - hips_pitch, 0.0, -roll * 0.1)
		_turn(sk, leg[1], angles.y)
		# Стопа старается оставаться параллельной газону.
		var ankle: float = -(angles.x + angles.y) * (0.85 if pose == RUN else 0.3)
		_turn(sk, leg[2], clampf(ankle, -0.7, 0.7))
	var arms: Array = [[Model.CLAV_L, Model.UPPER_L, Model.FORE_L, Model.HAND_L, arm_l],
		[Model.CLAV_R, Model.UPPER_R, Model.FORE_R, Model.HAND_R, arm_r]]
	for arm: Array in arms:
		var angles: Vector3 = arm[4]
		var side: float = signf(angles.y)
		# Высоко поднятая рука приподнимает и плечо.
		var raise: float = clampf((maxf(absf(angles.y), angles.x) - 1.0) / 2.0, 0.0, 1.0)
		_turn(sk, arm[0], 0.0, 0.0, side * raise * 0.28)
		_turn(sk, arm[1], angles.x, 0.0, angles.y - side * raise * 0.28)
		_turn(sk, arm[2], angles.z)
		_turn(sk, arm[3], 0.1 * angles.z, 0.0, 0.0)
	_bodies[i].transform = Transform3D(Basis(Vector3.UP, state[o + YAW]), Vector3(state[o + X], 0, state[o + Z]))


func joint(i: int, bone: int) -> Transform3D:
	return _bodies[i].transform * _skeletons[i].get_bone_global_pose(bone)


func apply(state: PackedFloat32Array) -> void:
	for i in range(count):
		_pose(i, state)
		_shadows.multimesh.set_instance_transform(i,
			Transform3D(Basis.IDENTITY, Vector3(state[i * STRIDE + X], 0.012, state[i * STRIDE + Z])))
		# Номер на спине (лицо смотрит в -Z).
		numbers[i].transform = joint(i, Model.CHEST) * Transform3D(Basis.IDENTITY, Vector3(0, 0.07, 0.133))
		if _flags.has(i):
			_flags[i].transform = joint(i, Model.HAND_R)
		if i == board_holder:
			_board.transform = _bodies[i].transform * Transform3D(Basis.IDENTITY, Vector3(0, 2.2, -0.15))


# Самая близкая к воротам часть тела, которой можно забить (руки и кисти не считаются).
func offside_point(state: PackedFloat32Array, i: int, dir: float) -> float:
	_pose(i, state)
	var best: float = -INF
	var parts: Array = [[Model.HEAD, Vector3(0, 0.1, 0), 0.10], [Model.CHEST, Vector3(0, 0.1, 0), 0.12],
		[Model.HIPS, Vector3.ZERO, 0.11], [Model.SHIN_L, Vector3.ZERO, 0.055], [Model.SHIN_R, Vector3.ZERO, 0.055],
		[Model.FOOT_L, Vector3(0, -0.05, -0.17), 0.02], [Model.FOOT_R, Vector3(0, -0.05, -0.17), 0.02],
		[Model.FOOT_L, Vector3(0, -0.05, 0.06), 0.03], [Model.FOOT_R, Vector3(0, -0.05, 0.06), 0.03]]
	for part: Array in parts:
		var point: Vector3 = joint(i, part[0]) * part[1]
		best = maxf(best, point.x * dir + part[2])
	return best


func set_layer(mask: int) -> void:
	for node in find_children("*", "VisualInstance3D", true, false):
		node.layers = mask


func set_person_visible(i: int, on: bool) -> void:
	_bodies[i].visible = on
	numbers[i].visible = on


func position_of(i: int) -> Vector3:
	return _bodies[i].position
