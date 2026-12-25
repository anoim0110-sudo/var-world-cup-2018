extends MeshInstance3D
# Мяч: собственная лёгкая физика (гравитация, отскок, трение качения).
# Детерминирована и записывается в повтор, в отличие от RigidBody3D.

const RADIUS := 0.11
const GRAVITY := 9.81

signal frame_hit

const HALF_L := 52.5
const POST_Z := 3.72
const BAR_Y := 2.5

var velocity: Vector3 = Vector3.ZERO


func _init() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = RADIUS
	sphere.height = RADIUS * 2.0
	sphere.radial_segments = 14
	sphere.rings = 7
	mesh = sphere
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
varying vec3 p;
void vertex() { p = normalize(VERTEX); }
void fragment() {
	vec3 a = abs(p);
	float spot = step(0.9, max(max(dot(a, vec3(0.0, 0.53, 0.85)), dot(a, vec3(0.53, 0.85, 0.0))), dot(a, vec3(0.85, 0.0, 0.53))));
	ALBEDO = mix(vec3(0.95), vec3(0.05), spot);
	EMISSION = ALBEDO * 0.12;
	ROUGHNESS = 0.4;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material_override = material
	position = Vector3(0, RADIUS, 0)


func simulate(delta: float) -> void:
	# Подшаги: быстрый мяч не должен пролетать сквозь штангу.
	var steps: int = clampi(ceili(velocity.length() * delta / 0.1), 1, 12)
	for i in range(steps):
		_step(delta / steps)
	if velocity.length() > 0.1:
		var axis := Vector3(velocity.z, 0, -velocity.x)
		if axis.length() > 0.01:
			rotate(axis.normalized(), Vector2(velocity.x, velocity.z).length() / RADIUS * delta * 0.35)


func _step(delta: float) -> void:
	if position.y > RADIUS + 0.001 or velocity.y > 0.0:
		velocity.y -= GRAVITY * delta
	var before: Vector3 = position
	position += velocity * delta
	if position.y <= RADIUS:
		position.y = RADIUS
		velocity.y = -velocity.y * 0.55 if velocity.y < -1.0 else 0.0
		var flat := Vector3(velocity.x, 0, velocity.z)
		flat = flat.move_toward(Vector3.ZERO, 3.0 * delta)
		velocity.x = flat.x
		velocity.z = flat.z
	if absf(position.x) > HALF_L - 0.5:
		_collide_goal(before)


func _collide_goal(before: Vector3) -> void:
	var side: float = signf(position.x)
	var line_x: float = side * (HALF_L - 0.06)
	var reach: float = RADIUS + 0.06
	# Штанги (вертикальные цилиндры) и перекладина (горизонтальный).
	for z: float in [-POST_Z, POST_Z]:
		if position.y < BAR_Y + reach:
			var normal := Vector3(position.x - line_x, 0, position.z - z)
			if normal.length() < reach:
				_bounce(normal.normalized(), Vector3(line_x, position.y, z), reach)
	if absf(position.z) < POST_Z:
		var normal := Vector3(position.x - line_x, position.y - BAR_Y, 0)
		if normal.length() < reach:
			_bounce(normal.normalized(), Vector3(line_x, BAR_Y, position.z), reach)
	# Сетка: задняя стенка, боковины и верх гасят мяч.
	var depth: float = position.x * side - HALF_L
	var was_inside: bool = before.x * side > HALF_L - 0.1 and absf(before.z) < POST_Z and before.y < BAR_Y
	if depth > 0.0 and was_inside:
		if depth > 2.1 - position.y * 0.29:
			position.x = side * (HALF_L + 2.1 - position.y * 0.29)
			velocity *= 0.15
		if absf(position.z) > POST_Z - RADIUS:
			position.z = signf(position.z) * (POST_Z - RADIUS)
			velocity *= 0.3
		if position.y > 2.4 - RADIUS:
			position.y = 2.4 - RADIUS
			velocity.y = minf(velocity.y, 0.0)
	elif depth > 0.0 and depth < 2.2 and absf(position.z) < POST_Z and position.y < BAR_Y \
			and absf(before.z) >= POST_Z:
		# Мяч снаружи не проходит сквозь боковую сетку.
		position.z = signf(before.z) * (POST_Z + RADIUS)
		velocity.z = -velocity.z * 0.2


func _bounce(normal: Vector3, centre: Vector3, reach: float) -> void:
	position = centre + normal * reach
	if velocity.dot(normal) < 0.0:
		var speed: float = velocity.length()
		velocity = velocity.bounce(normal) * 0.65
		if speed > 4.0:
			frame_hit.emit()


func kick_to(target: Vector3, travel_time: float) -> void:
	var diff: Vector3 = target - position
	velocity = diff / travel_time
	velocity.y = diff.y / travel_time + 0.5 * GRAVITY * travel_time


# Пас по земле: начальная скорость с учётом трения.
func roll_to(target: Vector3, travel_time: float) -> void:
	var diff: Vector3 = target - position
	diff.y = 0.0
	var speed: float = diff.length() / travel_time + 1.5 * travel_time
	velocity = diff.normalized() * speed
