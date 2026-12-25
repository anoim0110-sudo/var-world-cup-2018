extends CharacterBody3D
# Оператор VAR от первого лица: WASD, мышь, E — сесть за рабочее место.

signal sat_down
signal stood_up

const EYE := 1.78
const SPEED := 2.8

var camera: Camera3D = null
var sensitivity: float = 0.0022
var enabled: bool = true
var seated: bool = false
var station: int = -1
var stations: Array[Dictionary] = [] # рабочие места текущей комнаты
var _pitch: float = -0.06
var _tween: Tween = null
var _stand_transform := Transform3D.IDENTITY


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.87
	add_child(shape)
	camera = Camera3D.new()
	camera.position.y = EYE
	camera.fov = 72.0
	camera.near = 0.08
	camera.far = 400.0
	camera.cull_mask = 1 | 2 | 8 | 32 | 64 # 32 — упрощённые зрители, 64 — люди
	add_child(camera)
	camera.current = true
	camera.rotation.x = _pitch


# Переносит оператора в другую комнату.
func enter_room(new_stations: Array[Dictionary], spawn: Vector3, yaw: float, has_window: bool) -> void:
	if _tween != null:
		_tween.kill()
	stations = new_stations
	seated = false
	station = -1
	velocity = Vector3.ZERO
	position = spawn
	rotation = Vector3(0, yaw, 0)
	_pitch = -0.06
	camera.transform = Transform3D(Basis(Vector3.RIGHT, _pitch), Vector3(0, EYE, 0))
	# В комнате без окна стадион не виден — не рисуем его.
	camera.cull_mask = (1 | 2 | 8 | 32 | 64) if has_window else 2


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or seated:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event
		rotate_y(-motion.screen_relative.x * sensitivity)
		_pitch = clampf(_pitch - motion.screen_relative.y * sensitivity, -1.1, 1.0)
		camera.rotation.x = _pitch


func _physics_process(delta: float) -> void:
	if not enabled or seated:
		return
	var input := Vector2.ZERO
	# Физические коды клавиш: работает и в русской раскладке.
	if Input.is_physical_key_pressed(KEY_W): input.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S): input.y += 1.0
	if Input.is_physical_key_pressed(KEY_A): input.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): input.x += 1.0
	var direction: Vector3 = transform.basis * Vector3(input.x, 0, input.y).limit_length(1.0)
	velocity.x = move_toward(velocity.x, direction.x * SPEED, 14.0 * delta)
	velocity.z = move_toward(velocity.z, direction.z * SPEED, 14.0 * delta)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * delta
	move_and_slide()


func nearby_station() -> int:
	var best: int = -1
	var best_distance: float = 1.65
	for i in range(stations.size()):
		var chair: Vector3 = stations[i]["seat"]
		var distance: float = Vector2(position.x - chair.x, position.z - chair.z).length()
		if distance < best_distance:
			best = i
			best_distance = distance
	return best


func sit(index: int) -> void:
	if seated or index < 0:
		return
	seated = true
	station = index
	velocity = Vector3.ZERO
	_stand_transform = camera.global_transform
	var target := Transform3D.IDENTITY.looking_at(stations[index]["look"], Vector3.UP)
	target.origin = stations[index]["eye"]
	_move_camera(target)
	_tween.finished.connect(func() -> void: sat_down.emit())


func stand() -> void:
	if not seated:
		return
	_move_camera(_stand_transform)
	_tween.finished.connect(func() -> void:
		seated = false
		station = -1
		stood_up.emit())


func _move_camera(target: Transform3D) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_tween.tween_property(camera, "global_transform", target, 0.45)
