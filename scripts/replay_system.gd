extends RefCounted
# Пишет состояние всех людей и мяча 30 раз в секунду и воспроизводит из записи.
# Повтор — это та же сцена, поэтому окно и все мониторы всегда согласованы.

const RATE := 30.0
const MAX_FRAMES := 450 # 15 секунд
const View := preload("res://scripts/players_view.gd")

var buffer: Array[PackedFloat32Array] = []
var clip: Array[PackedFloat32Array] = []
var time: float = 0.0
var max_frames: int = MAX_FRAMES
var playing: bool = false
var speed: float = 1.0
var loop_a: float = -1.0 # петля A–B, секунды
var loop_b: float = -1.0
var marks: Array[float] = [] # отметки оператора на шкале, секунды
var _accumulator: float = 0.0


func record(delta: float, state: PackedFloat32Array, ball: Vector3) -> void:
	_accumulator += delta
	while _accumulator >= 1.0 / RATE:
		_accumulator -= 1.0 / RATE
		var frame: PackedFloat32Array = state.duplicate()
		frame.append(ball.x)
		frame.append(ball.y)
		frame.append(ball.z)
		buffer.append(frame)
		if buffer.size() > max_frames:
			buffer.pop_front()


func clear() -> void:
	buffer.clear()
	_accumulator = 0.0


func make_clip() -> void:
	load_clip(buffer)


func load_clip(frames: Array) -> void:
	clip.assign(frames.duplicate())
	marks.clear()
	time = 0.0
	playing = false
	speed = 1.0


func duration() -> float:
	return maxf(0.0, (clip.size() - 1) / RATE)


func seek(t: float) -> void:
	time = clampf(t, 0.0, duration())


func step(frames: int) -> void:
	playing = false
	seek((roundi(time * RATE) + frames) / RATE)


func update(delta: float) -> void:
	if not playing:
		return
	time += delta * speed
	if loop_a >= 0.0 and loop_b > loop_a and time >= loop_b:
		time = loop_a
		seek(time)
		return
	if time >= duration() or time <= 0.0:
		seek(time)
		playing = false


# Интерполяция между соседними кадрами (важно для замедления).
func sample() -> PackedFloat32Array:
	var f: float = time * RATE
	var a: int = clampi(int(f), 0, clip.size() - 1)
	var b: int = mini(a + 1, clip.size() - 1)
	var k: float = f - a
	var out: PackedFloat32Array = clip[a].duplicate()
	var next: PackedFloat32Array = clip[b]
	var people: int = (out.size() - 3) / View.STRIDE
	for i in range(people):
		var o: int = i * View.STRIDE
		out[o + View.X] = lerpf(out[o + View.X], next[o + View.X], k)
		out[o + View.Z] = lerpf(out[o + View.Z], next[o + View.Z], k)
		out[o + View.YAW] = lerp_angle(out[o + View.YAW], next[o + View.YAW], k)
		if absf(next[o + View.PHASE] - out[o + View.PHASE]) < PI:
			out[o + View.PHASE] = lerpf(out[o + View.PHASE], next[o + View.PHASE], k)
		if int(out[o + View.POSE]) == int(next[o + View.POSE]):
			out[o + View.AMOUNT] = lerpf(out[o + View.AMOUNT], next[o + View.AMOUNT], k)
	for i in range(out.size() - 3, out.size()):
		out[i] = lerpf(out[i], next[i], k)
	return out


func add_mark() -> void:
	for mark in marks:
		if absf(mark - time) < 0.05:
			return
	marks.append(time)
	marks.sort()


func next_mark() -> void:
	if marks.is_empty():
		return
	playing = false
	for mark in marks:
		if mark > time + 0.02:
			seek(mark)
			return
	seek(marks[0])
