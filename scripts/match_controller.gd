extends Node3D
# Симуляция матча: владение, передачи, удары, голы, вратари.
# Всё состояние людей хранится в одном массиве state — его же пишет повтор.

signal goal_scored(team: int)
signal kick_happened
signal whistle_blown
signal announce(text: String)
signal half_time
signal full_time
# Статистика и трансляция: вид события, команда, индекс игрока.
signal event(kind: String, team: int, player: int)

const View := preload("res://scripts/players_view.gd")
const Ball := preload("res://scripts/ball_controller.gd")

const HALF_L := 52.5
const HALF_W := 34.0
const REFEREE := 22
const ASSISTANT_A := 23
const ASSISTANT_B := 24
const FOURTH := 25
const COACH_A := 26
const COACH_B := 27
const TOTAL := 28
const TEAM_NAMES: Array[String] = ["Франция", "Хорватия"]
const BENCH_NUMBERS: Array[int] = [20, 19]

# Расстановки для команды, атакующей в сторону +X (индекс 0 — вратарь).
const FORMATION_A: Array[Vector2] = [ # 4-2-3-1
	Vector2(-49, 0), Vector2(-32, -20), Vector2(-36, -7), Vector2(-36, 7), Vector2(-32, 20),
	Vector2(-20, -7), Vector2(-20, 7), Vector2(-5, -18), Vector2(-7, 0), Vector2(-5, 18), Vector2(-1.5, -2)]
const FORMATION_B: Array[Vector2] = [ # 4-3-3
	Vector2(-49, 0), Vector2(-31, -22), Vector2(-37, -8), Vector2(-37, 8), Vector2(-31, 22),
	Vector2(-21, 0), Vector2(-16, -11), Vector2(-16, 11), Vector2(-6, -21), Vector2(-9.5, 0), Vector2(-6, 21)]
const NUMBERS_A: Array[int] = [1, 2, 4, 5, 21, 6, 13, 10, 7, 14, 9]
const NUMBERS_B: Array[int] = [23, 2, 6, 21, 3, 11, 10, 7, 18, 17, 4]

var view: View = null
var ball: Ball = null
var state := PackedFloat32Array()
var targets: Array[Vector2] = []
var max_speed: PackedFloat32Array = PackedFloat32Array()
var velocity: Array[Vector2] = []
var owner_index: int = -1
var score: Array[int] = [0, 0]
var clock: float = 37.0 * 60.0
var scripted: bool = false
var sent_off: Array[int] = []
var last_player: int = -1
var shirt: Array[int] = [] # текущие номера (меняются при заменах)
var yellow: Dictionary = {}
var piece: String = "" # "", "throw", "corner", "goal_kick", "free_kick", "penalty", "kickoff"
var piece_team: int = 0
var piece_spot := Vector2.ZERO
var half: int = 1
var clock_rate: float = 3.0 # сколько секунд табло проходит за одну настоящую
var added_seconds: float = 60.0
var finished: bool = false
var _piece_time: float = 0.0
var _taker: int = -1
var _break: float = 0.0
var _save_in: float = 0.0
var _save_velocity := Vector3.ZERO
var _offside: Array[int] = []
var _pose_time: PackedFloat32Array = PackedFloat32Array()
var _pose_length: PackedFloat32Array = PackedFloat32Array()
var _sub_done: Array[bool] = [false, false]
var _sub_index: int = -1
var _sub_stage: int = 0
var _hold: float = 1.0
var _no_pick: float = 0.0
var _last_touch: int = 0
var _restart: float = 0.0
var _receiver: int = -1
var _meet := Vector2.ZERO
var _rng := RandomNumberGenerator.new()


func build() -> void:
	_rng.randomize()
	view = View.new()
	add_child(view)
	view.build(_make_looks())
	ball = Ball.new()
	add_child(ball)
	view.set_layer(64)
	ball.layers = 64
	state.resize(TOTAL * View.STRIDE)
	targets.resize(TOTAL)
	velocity.resize(TOTAL)
	max_speed.resize(TOTAL)
	_pose_time.resize(TOTAL)
	_pose_length.resize(TOTAL)
	_reset_numbers()
	for i in range(TOTAL):
		velocity[i] = Vector2.ZERO
		max_speed[i] = 6.5
	kickoff(0)


func _make_looks() -> Array[Dictionary]:
	var skins: Array[Color] = [Color("#e0b08a"), Color("#c68e6a"), Color("#8d5a3b"), Color("#6b4129"), Color("#d9a57f")]
	var hairs: Array[Color] = [Color("#17120f"), Color("#3b2516"), Color("#7a5630"), Color("#c9a45c")]
	var looks: Array[Dictionary] = []
	for i in range(TOTAL):
		var look: Dictionary = {"skin": skins[(i * 7) % 5], "hair": hairs[(i * 3) % 4]}
		var kit: Array = []
		if i == 0:
			kit = ["#f2c114", "#f2c114", "#f2c114", "#111111"]
		elif i < 11:
			kit = ["#1d3f9e", "#f2f2f2", "#c8202c", "#ffffff"]
		elif i == 11:
			kit = ["#19a35b", "#19a35b", "#19a35b", "#ffffff"]
		elif i < 22:
			kit = ["#d3202a", "#f4f4f4", "#f4f4f4", "#ffffff"]
		elif i < COACH_A:
			look["flag"] = i == ASSISTANT_A or i == ASSISTANT_B
			kit = ["#151515", "#151515", "#151515", "#ffe34d"]
		else:
			kit = ["#2b2f36", "#2b2f36", "#2b2f36", "#ffffff"]
		look["shirt"] = Color(kit[0])
		look["shorts"] = Color(kit[1])
		look["socks"] = Color(kit[2])
		look["number_color"] = Color(kit[3])
		look["hair_style"] = (i * 5) % 3
		var boots: Array[Color] = [Color("#15171b"), Color("#eceff1"), Color("#d9f22a"), Color("#e8452c")]
		look["boots"] = boots[(i * 3) % 4] if i < 22 else boots[0]
		# Хорватия играет в клетчатых футболках.
		if i > 11 and i < 22:
			look["shirt"] = Color("#d3202a")
			look["checker"] = Color("#f4f4f4")
			look["number_color"] = Color("#14215c")
		if i == 0 or i == 11:
			look["keeper"] = true
			look["long_sleeves"] = true
			look["gloves"] = Color("#f4f4f4")
		if i >= COACH_A:
			look["long_sleeves"] = true
		look["flag"] = i == ASSISTANT_A or i == ASSISTANT_B
		if i < 22:
			look["number"] = NUMBERS_A[i] if i < 11 else NUMBERS_B[i - 11]
		look["name"] = ""
		looks.append(look)
	return looks


static func team_of(i: int) -> int:
	return 0 if i < 11 else 1


static func attack_dir(team: int) -> float:
	return 1.0 if team == 0 else -1.0


func number_of(i: int) -> int:
	return shirt[i]


func _reset_numbers() -> void:
	shirt.clear()
	shirt.append_array(NUMBERS_A)
	shirt.append_array(NUMBERS_B)
	for i in range(view.numbers.size()):
		if i < 22:
			view.numbers[i].text = str(shirt[i])
			view.numbers[i].modulate = Color(view.looks[i]["number_color"])


func home_of(i: int) -> Vector2:
	if i < 11:
		return FORMATION_A[i]
	return -FORMATION_B[i - 11]


func pos_of(i: int) -> Vector2:
	return Vector2(state[i * View.STRIDE + View.X], state[i * View.STRIDE + View.Z])


func set_pos(i: int, p: Vector2) -> void:
	state[i * View.STRIDE + View.X] = p.x
	state[i * View.STRIDE + View.Z] = p.y
	targets[i] = p
	velocity[i] = Vector2.ZERO


func set_pose(i: int, pose: int, amount: float = 1.0) -> void:
	state[i * View.STRIDE + View.POSE] = pose
	state[i * View.STRIDE + View.AMOUNT] = amount


func kickoff(team: int) -> void:
	for i in range(22):
		set_pos(i, home_of(i))
		set_pose(i, View.RUN, 0.0)
		_pose_length[i] = 0.0
	set_pos(REFEREE, Vector2(4, -11))
	set_pos(ASSISTANT_A, Vector2(20, -HALF_W - 1.2))
	set_pos(ASSISTANT_B, Vector2(-20, HALF_W + 1.2))
	set_pos(FOURTH, Vector2(0, -HALF_W - 2.6))
	set_pos(COACH_A, Vector2(-9, -HALF_W - 2.0))
	set_pos(COACH_B, Vector2(9, -HALF_W - 2.0))
	ball.position = Vector3(0, Ball.RADIUS, 0)
	ball.velocity = Vector3.ZERO
	for i in sent_off:
		send_off(i)
	owner_index = 10 if team == 0 else 20
	while sent_off.has(owner_index):
		owner_index -= 1
	set_pos(owner_index, Vector2(-0.6 * attack_dir(team), 0))
	_hold = 1.5
	_restart = 0.0
	_receiver = -1
	_save_in = 0.0
	_offside.clear()
	piece = ""
	view.show_board(-1, "")


func new_match() -> void:
	score = [0, 0]
	clock = 0.0
	half = 1
	added_seconds = 60.0
	finished = false
	sent_off.clear()
	yellow.clear()
	_sub_done = [false, false]
	_break = 0.0
	_reset_numbers()
	kickoff(0)


# Прерывает всё, что происходит в свободной игре, перед сценарным эпизодом.
func prepare_scripted() -> void:
	scripted = true
	owner_index = -1
	piece = ""
	_restart = 0.0
	_receiver = -1
	_save_in = 0.0
	_offside.clear()
	_sub_stage = 0
	view.show_board(-1, "")
	for i in range(TOTAL):
		_pose_length[i] = 0.0
		set_pose(i, View.RUN, 0.0)


# Удалённый уходит к скамейке и больше не участвует в игре.
func send_off(i: int) -> void:
	if not sent_off.has(i):
		sent_off.append(i)
	set_pos(i, Vector2(-17.0 if team_of(i) == 0 else 17.0, -HALF_W - 3.0))
	set_pose(i, View.RUN, 0.0)


# Поза на время: замах, бросок, падение.
func play_pose(i: int, pose: int, seconds: float) -> void:
	set_pose(i, pose, 0.0)
	_pose_time[i] = 0.0
	_pose_length[i] = seconds


# Свободная игра.
func play(delta: float) -> void:
	if finished:
		_move_all(delta)
		return
	if _break > 0.0:
		_break -= delta
		_move_all(delta)
		if _break <= 0.0:
			half = 2
			clock = 45.0 * 60.0
			added_seconds = 90.0
			kickoff(1)
			whistle_blown.emit()
			announce.emit("Второй тайм.")
		return
	clock += delta * clock_rate
	_no_pick = maxf(0.0, _no_pick - delta)
	if _restart > 0.0:
		_restart -= delta
		ball.simulate(delta)
		_celebrate()
		_move_all(delta)
		if _restart <= 0.0:
			_begin_piece("kickoff", 1 - _last_touch, Vector2.ZERO)
		return
	if _check_period():
		return
	if piece != "":
		_run_piece(delta)
		return
	_think()
	if owner_index >= 0:
		_dribble(delta)
	else:
		if _save_in > 0.0:
			_save_in -= delta
			if _save_in <= 0.0:
				ball.velocity = _save_velocity
				_last_touch = 1 - _last_touch
		ball.simulate(delta)
		_try_pick()
	_check_bounds()
	_move_all(delta)


# Эпизод нельзя начинать в перерыве и после финального свистка.
func can_start_incident() -> bool:
	return not finished and _break <= 0.0


func _check_period() -> bool:
	var end: float = (45.0 if half == 1 else 90.0) * 60.0 + added_seconds
	# Арбитр не свистит во время опасной атаки (но не дольше 30 секунд).
	if clock < end or (absf(ball.position.x) > 25.0 and clock < end + 30.0 * clock_rate):
		return false
	whistle_blown.emit()
	piece = ""
	owner_index = -1
	ball.velocity = Vector3.ZERO
	for i in range(22):
		targets[i] = Vector2((i % 11) - 5.0 + (-8.0 if i < 11 else 8.0), -HALF_W + 3.0)
		max_speed[i] = 3.5
	if half == 1:
		_break = 10.0
		announce.emit("Перерыв. %d : %d" % [score[0], score[1]])
		half_time.emit()
	else:
		finished = true
		announce.emit("Матч окончен. %d : %d" % [score[0], score[1]])
		full_time.emit()
	return true


func _celebrate() -> void:
	if ball.position.x == 0.0:
		return
	var scorers: int = _last_touch
	var flag := Vector2(signf(ball.position.x) * (HALF_L - 4.0), -HALF_W + 5.0)
	for k in [10, 9, 8, 7]:
		var i: int = scorers * 11 + k
		if sent_off.has(i):
			continue
		targets[i] = flag + Vector2((k - 8.5) * 1.6, (k % 2) * 1.5)
		max_speed[i] = 6.0
		if _restart < 4.0:
			set_pose(i, View.CELEBRATE, 1.0)


# ---------------- Стандартные положения ----------------

func _begin_piece(kind: String, team: int, spot: Vector2) -> void:
	if kind == "corner":
		event.emit("corner", team, -1)
	piece = kind
	piece_team = team
	piece_spot = spot
	_piece_time = 0.0
	owner_index = -1
	_receiver = -1
	_offside.clear()
	_save_in = 0.0
	for i in range(22):
		if int(state[i * View.STRIDE + View.POSE]) == View.CELEBRATE:
			set_pose(i, View.RUN, 0.0)
	match kind:
		"goal_kick":
			_taker = team * 11
		"penalty":
			_taker = team * 11 + 10
		"kickoff":
			_taker = team * 11 + (10 if team == 0 else 9)
			piece_spot = Vector2.ZERO
		_:
			_taker = _nearest(spot, team, -1)
	while sent_off.has(_taker):
		_taker -= 1
	var names: Dictionary = {"throw": "Аут", "corner": "Угловой", "goal_kick": "Удар от ворот",
		"free_kick": "Штрафной", "penalty": "Пенальти!", "kickoff": "Начальный удар"}
	announce.emit("%s: %s" % [names[kind], TEAM_NAMES[team]])
	_maybe_substitute(kind)


func start_piece(kind: String, team: int, spot: Vector2) -> void:
	_restart = 0.0
	for i in range(TOTAL):
		_pose_length[i] = 0.0
		set_pose(i, View.RUN, 0.0)
	_begin_piece(kind, team, spot)


func _stand_spot() -> Vector2:
	if piece == "throw":
		return piece_spot + Vector2(0, signf(piece_spot.y) * 0.45)
	return piece_spot + Vector2(-0.55 * attack_dir(piece_team), 0.0)


func _piece_targets() -> void:
	var dir: float = attack_dir(piece_team)
	var goal := Vector2(HALF_L * dir, 0)
	var keep: float = 3.0 if piece == "throw" else 9.15
	for i in range(22):
		if sent_off.has(i):
			continue
		var team: int = team_of(i)
		var role: int = i % 11
		var home: Vector2 = home_of(i)
		var target := Vector2(home.x * 0.6 + piece_spot.x * 0.45, home.y * 0.75 + piece_spot.y * 0.25)
		if piece == "kickoff":
			target = home
		elif role == 0:
			target = Vector2(-attack_dir(team) * (HALF_L - 1.2), 0.0)
		elif piece == "corner" and role in [2, 3, 6, 8, 9, 10]:
			var order: int = [2, 3, 6, 8, 9, 10].find(role)
			var slot := Vector2(dir * (HALF_L - 6.0 - (order % 3) * 3.0), (order - 2.5) * 2.6)
			target = slot if team == piece_team else slot + Vector2(dir * 0.9, 0.5)
		elif piece == "free_kick" and team != piece_team and role >= 1 and role <= 4 \
				and goal.distance_to(piece_spot) < 32.0:
			# Стенка в 9,15 м на линии мяч — ворота.
			var to_goal: Vector2 = (goal - piece_spot).normalized()
			target = piece_spot + to_goal * 9.15 + to_goal.orthogonal() * (role - 2.5) * 0.65
		if piece == "penalty" and role != 0:
			target.x = dir * minf(target.x * dir, HALF_L - 19.0)
		elif team != piece_team and piece != "kickoff" and role != 0:
			if target.distance_to(piece_spot) < keep:
				target = piece_spot + (target - piece_spot).normalized() * keep
				if target.distance_to(piece_spot) < 1.0:
					target = piece_spot + Vector2(-attack_dir(team) * keep, 0)
			if piece == "goal_kick" and absf(target.x) > HALF_L - 17.0 and signf(target.x) == -dir:
				target.x = -dir * (HALF_L - 17.5)
		target.x = clampf(target.x, -HALF_L + 0.5, HALF_L - 0.5)
		target.y = clampf(target.y, -HALF_W + 0.5, HALF_W - 0.5)
		targets[i] = target
		max_speed[i] = 5.5
	targets[_taker] = _stand_spot()
	max_speed[_taker] = 7.0
	targets[REFEREE] = piece_spot + Vector2(-dir * 8.0, -9.0 if piece_spot.y > 0.0 else 9.0)
	targets[ASSISTANT_A] = Vector2(clampf(_offside_line(1), 0.0, HALF_L), -HALF_W - 1.2)
	targets[ASSISTANT_B] = Vector2(clampf(_offside_line(0), -HALF_L, 0.0), HALF_W + 1.2)


func _run_piece(delta: float) -> void:
	_piece_time += delta
	_piece_targets()
	_substitution_step()
	var holding: bool = piece == "throw" and pos_of(_taker).distance_to(_stand_spot()) < 0.6
	var rest := Vector3(piece_spot.x, Ball.RADIUS, piece_spot.y)
	if holding:
		set_pose(_taker, View.THROW, 0.0)
		face(_taker, Vector2(piece_spot.x, 0.0))
		rest = Vector3(pos_of(_taker).x, 2.15, pos_of(_taker).y)
	ball.velocity = Vector3.ZERO
	ball.position = ball.position.move_toward(rest, 30.0 * delta)
	_move_all(delta)
	var wait: float = {"throw": 2.0, "corner": 4.5, "goal_kick": 3.5, "free_kick": 4.5,
		"penalty": 5.0, "kickoff": 2.5}[piece]
	var arrived: bool = pos_of(_taker).distance_to(_stand_spot()) < 0.6
	if _piece_time < wait or (not arrived and _piece_time < 14.0) or _sub_stage == 1:
		return
	_execute_piece()


func _execute_piece() -> void:
	if pos_of(_taker).distance_to(_stand_spot()) > 0.6:
		set_pos(_taker, _stand_spot())
	var kind: String = piece
	piece = ""
	var dir: float = attack_dir(piece_team)
	var goal := Vector2(HALF_L * dir, 0)
	_last_touch = piece_team
	ball.position = Vector3(piece_spot.x, 2.15 if kind == "throw" else Ball.RADIUS, piece_spot.y)
	view.show_board(-1, "")
	whistle_blown.emit()
	match kind:
		"throw":
			var mate: int = _nearest(piece_spot, piece_team, _taker)
			var lead: Vector2 = pos_of(mate)
			_start_kick(_taker, View.THROW)
			ball.kick_to(Vector3(lead.x, 0.5, lead.y), maxf(0.6, piece_spot.distance_to(lead) / 13.0))
			_receiver = mate
			_meet = lead
		"corner":
			var spot := Vector2(goal.x - dir * _rng.randf_range(5.0, 11.0), _rng.randf_range(-7.0, 7.0))
			_start_kick(_taker)
			ball.kick_to(Vector3(spot.x, 0.4, spot.y), 1.35)
			_receiver = _nearest(spot, piece_team, _taker)
			_meet = spot
		"goal_kick":
			var spot := Vector2(_rng.randf_range(-12.0, 8.0) * dir, _rng.randf_range(-22.0, 22.0))
			_start_kick(_taker)
			ball.kick_to(Vector3(spot.x, Ball.RADIUS, spot.y), 2.1)
			_receiver = _nearest(spot, piece_team, -1)
			_meet = spot
		"penalty":
			var side: float = 1.0 if _rng.randf() < 0.5 else -1.0
			var aim := Vector3(goal.x + dir * 0.6, _rng.randf_range(0.3, 1.7), side * _rng.randf_range(1.6, 3.2))
			_start_kick(_taker)
			event.emit("shot", piece_team, _taker)
			event.emit("on_target", piece_team, _taker)
			ball.kick_to(aim, 0.5)
			_no_pick = 0.7 # исход пенальти решает только прыжок вратаря
			var keeper: int = (1 - piece_team) * 11
			var guess: float = side if _rng.randf() < 0.55 else -side
			targets[keeper] = Vector2(goal.x - dir * 0.3, guess * 2.6)
			max_speed[keeper] = 6.5
			state[keeper * View.STRIDE + View.PHASE] = -guess * dir
			play_pose(keeper, View.DIVE, 1.6)
			if guess == side and _rng.randf() < 0.45:
				_save_in = 0.36
				_save_velocity = Vector3(-dir * 6.0, 3.0, side * 7.0)
		"free_kick":
			if goal.distance_to(piece_spot) < 30.0:
				_start_kick(_taker)
				ball.kick_to(Vector3(goal.x + dir * 0.8, _rng.randf_range(1.2, 2.7), _rng.randf_range(-4.0, 4.0)),
					goal.distance_to(piece_spot) / 22.0)
			else:
				_pass(_taker)
		_:
			_pass(_taker)


# ---------------- Замены ----------------

func _maybe_substitute(kind: String) -> void:
	var team: int = piece_team
	if clock < 60.0 * 60.0 or _sub_done[team] or kind not in ["throw", "goal_kick", "kickoff"]:
		return
	var index: int = team * 11 + 7
	if sent_off.has(index) or index == _taker:
		return
	_sub_done[team] = true
	_sub_index = index
	_sub_stage = 1
	view.show_board(FOURTH, "%d ▼  %d ▲" % [shirt[index], BENCH_NUMBERS[team]])
	set_pose(FOURTH, View.CELEBRATE, 1.0)
	announce.emit("Замена, %s: №%d вместо №%d" % [TEAM_NAMES[team], BENCH_NUMBERS[team], shirt[index]])


func _substitution_step() -> void:
	if _sub_stage != 1:
		return
	var gate := Vector2(-2.0 if team_of(_sub_index) == 0 else 2.0, -HALF_W - 1.0)
	targets[_sub_index] = gate
	max_speed[_sub_index] = 7.0
	targets[FOURTH] = Vector2(0, -HALF_W - 1.4)
	if pos_of(_sub_index).distance_to(gate) < 0.6 or _piece_time > 12.0:
		var team: int = team_of(_sub_index)
		shirt[_sub_index] = BENCH_NUMBERS[team]
		view.numbers[_sub_index].text = str(shirt[_sub_index])
		view.numbers[_sub_index].modulate = Color(view.looks[_sub_index]["number_color"])
		yellow.erase(_sub_index)
		_sub_stage = 2
		event.emit("sub", team, _sub_index)
		set_pose(FOURTH, View.RUN, 0.0)


# ---------------- Карточки ----------------

# Возвращает итоговый цвет: вторая жёлтая превращается в красную.
func give_card(i: int, color: String) -> String:
	if color == "yellow" and yellow.has(i):
		color = "red"
		announce.emit("Вторая жёлтая у №%d — удаление." % shirt[i])
	event.emit(color, team_of(i), i)
	if color == "yellow":
		yellow[i] = true
		view.numbers[i].modulate = Color("#ffe100")
	else:
		view.numbers[i].modulate = Color("#ff2020")
		send_off(i)
	return color


func _foul(offender: int, victim: int) -> void:
	var dir: float = attack_dir(team_of(victim))
	var spot: Vector2 = pos_of(victim)
	face(offender, spot)
	event.emit("foul", team_of(offender), offender)
	play_pose(offender, View.TACKLE, 1.6)
	play_pose(victim, View.FALL, 2.2)
	ball.velocity = Vector3.ZERO
	whistle_blown.emit()
	announce.emit("Свисток: нарушение у №%d." % shirt[offender])
	# Игрока с жёлтой арбитр бережёт: вторая показывается реже.
	if _rng.randf() < (0.06 if yellow.has(offender) else 0.2):
		play_pose(REFEREE, View.CARD, 3.0)
		face(REFEREE, pos_of(offender))
		give_card(offender, "yellow")
	spot.x = clampf(spot.x, -HALF_L + 2.0, HALF_L - 2.0)
	var boxed: bool = spot.x * dir > HALF_L - 16.5 and absf(spot.y) < 20.16
	_begin_piece("penalty" if boxed else "free_kick", team_of(victim),
		Vector2(dir * (HALF_L - 11.0), 0) if boxed else spot)


func _think() -> void:
	var bp := Vector2(ball.position.x, ball.position.z)
	var chasers: Array[int] = [_nearest(bp, 0, -1), _nearest(bp, 1, -1)]
	for i in range(22):
		var team: int = team_of(i)
		var dir: float = attack_dir(team)
		var home: Vector2 = home_of(i)
		if sent_off.has(i):
			continue
		if i == 0 or i == 11:
			_keeper(i, bp)
			continue
		var has_ball: bool = owner_index >= 0 and team_of(owner_index) == team
		var push: float = 20.0 if has_ball else -3.0
		var target := Vector2(home.x + bp.x * 0.55 + push * dir, home.y * (1.0 if has_ball else 0.72) + bp.y * 0.35)
		target.x = clampf(target.x, -HALF_L + 6.0, HALF_L - 8.0)
		target.y = clampf(target.y, -HALF_W + 1.5, HALF_W - 1.5)
		max_speed[i] = 5.0
		if i == chasers[team] and i != owner_index:
			# Ближайший идёт к мячу с упреждением.
			target = bp + Vector2(ball.velocity.x, ball.velocity.z) * 0.6
			max_speed[i] = 6.6
		if i != owner_index:
			targets[i] = target
	# Получатель паса выходит в точку приёма, вблизи — прямо на мяч.
	if owner_index < 0 and _receiver >= 0:
		targets[_receiver] = bp if pos_of(_receiver).distance_to(bp) < 6.0 else _meet
		max_speed[_receiver] = 7.2
	# Арбитр держится по диагонали, ассистенты — на линии предпоследнего защитника.
	targets[REFEREE] = bp + Vector2(-7.0 if bp.x > 0 else 7.0, -9.0 if bp.y > 0 else 9.0)
	targets[ASSISTANT_A] = Vector2(clampf(_offside_line(1), 0.0, HALF_L), -HALF_W - 1.2)
	targets[ASSISTANT_B] = Vector2(clampf(_offside_line(0), -HALF_L, 0.0), HALF_W + 1.2)
	targets[COACH_A] = Vector2(-11.0 + sin(clock * 0.2) * 3.0, -HALF_W - 2.0)
	targets[COACH_B] = Vector2(11.0 + sin(clock * 0.27) * 3.0, -HALF_W - 2.0)
	for i in [COACH_A, COACH_B]:
		if _pose_length[i] <= 0.0 and _rng.randf() < 0.004:
			play_pose(i, View.ARM_OUT if _rng.randf() < 0.7 else View.CELEBRATE, _rng.randf_range(1.0, 2.5))
	for i in [REFEREE, ASSISTANT_A, ASSISTANT_B]:
		max_speed[i] = 5.5


func _offside_line(defending_team: int) -> float:
	var sign_x: float = -attack_dir(defending_team)
	var values: Array[float] = []
	var first: int = defending_team * 11
	for i in range(first, first + 11):
		values.append(pos_of(i).x * sign_x)
	values.sort()
	return values[values.size() - 2] * sign_x


func _keeper(i: int, bp: Vector2) -> void:
	if _pose_length[i] > 0.0:
		return
	var goal_x: float = -attack_dir(team_of(i)) * HALF_L
	var out: float = attack_dir(team_of(i)) * 1.4
	targets[i] = Vector2(goal_x + out, clampf(bp.y * 0.18, -3.0, 3.0))
	max_speed[i] = 4.5
	# Бросок на удар.
	var o: int = i * View.STRIDE
	var incoming: bool = owner_index < 0 and absf(ball.position.x - goal_x) < 14.0 \
		and ball.velocity.x * signf(goal_x) > 9.0
	if incoming:
		var t: float = (goal_x + out - ball.position.x) / ball.velocity.x
		if t > 0.0 and t < 0.7:
			var z: float = ball.position.z + ball.velocity.z * t
			targets[i].y = clampf(z, -3.6, 3.6)
			max_speed[i] = 4.0
			state[o + View.PHASE] = signf(z - pos_of(i).y) * (-1.0 if goal_x > 0.0 else 1.0)
			set_pose(i, View.DIVE, minf(1.0, state[o + View.AMOUNT] + 0.12))
			return
	if int(state[o + View.POSE]) == View.DIVE:
		set_pose(i, View.DIVE, state[o + View.AMOUNT] - 0.03)
		if state[o + View.AMOUNT] <= 0.05:
			set_pose(i, View.RUN, 0.0)


func _nearest(point: Vector2, team: int, exclude: int) -> int:
	var best: int = -1
	var best_d: float = INF
	for i in range(team * 11 + 1, team * 11 + 11):
		var d: float = pos_of(i).distance_squared_to(point)
		if i != exclude and not sent_off.has(i) and d < best_d:
			best_d = d
			best = i
	return best


func _dribble(delta: float) -> void:
	var i: int = owner_index
	var team: int = team_of(i)
	var dir: float = attack_dir(team)
	var p: Vector2 = pos_of(i)
	_last_touch = team
	_hold -= delta
	var goal := Vector2(HALF_L * dir, 0)
	targets[i] = p + (goal - p).normalized() * 5.0
	max_speed[i] = 5.6
	var heading: Vector2 = velocity[i].normalized() if velocity[i].length() > 0.3 else Vector2(dir, 0)
	var at: Vector2 = p + heading * 0.55
	ball.position = Vector3(at.x, Ball.RADIUS, at.y)
	ball.velocity = Vector3(velocity[i].x, 0, velocity[i].y)
	# Отбор соперником.
	var rival: int = _nearest(p, 1 - team, -1)
	if i != team * 11 and pos_of(rival).distance_to(p) < 0.9 and _rng.randf() < delta * 0.7:
		if _rng.randf() < 0.16:
			_foul(rival, i)
			return
		owner_index = rival
		last_player = rival
		_hold = 0.8
		return
	# Защитник под давлением у своих ворот выбивает мяч за лицевую.
	if i != team * 11 and p.x * dir < -HALF_L + 14.0 and pos_of(rival).distance_to(p) < 3.0 \
			and _rng.randf() < delta * 1.5:
		_start_kick(i)
		ball.kick_to(Vector3(-dir * (HALF_L + 5.0), Ball.RADIUS, signf(p.y + 0.01) * _rng.randf_range(12.0, 24.0)), 0.9)
		return
	if _hold > 0.0:
		return
	if goal.distance_to(p) < 30.0 and i != team * 11:
		_shoot(i, goal)
	else:
		_pass(i)


func _shoot(i: int, goal: Vector2) -> void:
	var z: float = _rng.randf_range(-4.2, 4.2)
	_start_kick(i)
	event.emit("shot", team_of(i), i)
	if absf(z) < 3.6:
		event.emit("on_target", team_of(i), i)
	ball.kick_to(Vector3(goal.x + signf(goal.x) * 0.8, _rng.randf_range(0.2, 2.3), z),
		goal.distance_to(pos_of(i)) / 24.0)


func _pass(i: int) -> void:
	var team: int = team_of(i)
	var dir: float = attack_dir(team)
	var p: Vector2 = pos_of(i)
	_mark_offside(i)
	var best: int = -1
	var best_score: float = -INF
	for j in range(team * 11 + 1, team * 11 + 11):
		var q: Vector2 = pos_of(j)
		var d: float = p.distance_to(q)
		if j == i or sent_off.has(j) or d < 5.0 or d > 32.0:
			continue
		var space: float = pos_of(_nearest(q, 1 - team, -1)).distance_to(q)
		var value: float = (q.x - p.x) * dir * 1.0 + minf(space, 10.0) + _rng.randf() * 9.0
		if _offside.has(j) and _rng.randf() < 0.85:
			value -= 100.0
		if value > best_score:
			best_score = value
			best = j
	if best < 0:
		best = _nearest(p, team, i)
	var lead: Vector2 = pos_of(best) + velocity[best] * 0.7
	lead = Vector2(clampf(lead.x, -HALF_L + 1.0, HALF_L - 1.0), clampf(lead.y, -HALF_W + 1.0, HALF_W - 1.0))
	_start_kick(i)
	event.emit("pass", team, i)
	_receiver = best
	_meet = lead
	var distance: float = p.distance_to(lead)
	var target := Vector3(lead.x, Ball.RADIUS, lead.y)
	if distance > 24.0:
		ball.kick_to(target, distance / 17.0)
	else:
		ball.roll_to(target, maxf(0.45, distance / 15.0))


func _start_kick(i: int, pose: int = View.KICK) -> void:
	last_player = i
	owner_index = -1
	_receiver = -1
	_no_pick = 0.35
	play_pose(i, pose, 0.3)
	kick_happened.emit()


# Кто из партнёров в офсайдном положении в момент паса.
func _mark_offside(passer: int) -> void:
	var team: int = team_of(passer)
	var dir: float = attack_dir(team)
	var line: float = _offside_line(1 - team) * dir
	_offside.clear()
	for j in range(team * 11 + 1, team * 11 + 11):
		var x: float = pos_of(j).x * dir
		if j != passer and x > 0.0 and x > ball.position.x * dir + 0.2 and x > line + 0.2:
			_offside.append(j)


func _call_offside(i: int) -> void:
	var assistant: int = ASSISTANT_A if pos_of(i).x > 0.0 else ASSISTANT_B
	event.emit("offside", team_of(i), i)
	play_pose(assistant, View.CARD, 2.5)
	whistle_blown.emit()
	announce.emit("Ассистент поднял флаг: офсайд у №%d." % shirt[i])
	_begin_piece("free_kick", 1 - team_of(i), pos_of(i))


func _try_pick() -> void:
	if _no_pick > 0.0 or ball.position.y > 2.3 or _save_in > 0.0:
		return
	for i in range(22):
		var keeper: bool = i == 0 or i == 11
		var reach: float = 1.1 if keeper else 0.9
		if sent_off.has(i) or pos_of(i).distance_to(Vector2(ball.position.x, ball.position.z)) >= reach \
				or (ball.position.y >= 1.7 and not keeper):
			continue
		var speed: float = ball.velocity.length()
		if keeper and speed > 17.0:
			# Сильный удар вратарь только отбивает, и не всегда.
			if _rng.randf() < 0.25:
				var away: float = signf(ball.position.z) if ball.position.z != 0.0 else 1.0
				ball.velocity = Vector3(ball.velocity.x * 0.25, 3.5, away * 14.0)
				_touched(team_of(i))
			continue
		if not keeper and speed > 15.0 and i != _receiver:
			# Рикошет от корпуса.
			if _rng.randf() < 0.3:
				ball.velocity = ball.velocity.rotated(Vector3.UP, _rng.randf_range(-1.2, 1.2)) * 0.45
				_touched(team_of(i))
			continue
		if _offside.has(i):
			_call_offside(i)
			return
		owner_index = i
		last_player = i
		_touched(team_of(i))
		_hold = _rng.randf_range(0.5, 1.8)
		return


func _touched(team: int) -> void:
	_receiver = -1
	_no_pick = maxf(_no_pick, 0.2)
	if team != _last_touch:
		_offside.clear()
	_last_touch = team


func _check_bounds() -> void:
	if piece != "":
		return
	var b: Vector3 = ball.position
	if absf(b.x) > HALF_L + Ball.RADIUS:
		var end: float = signf(b.x)
		if absf(b.z) < 3.66 and b.y < 2.44:
			var team: int = 0 if b.x > 0 else 1
			score[team] += 1
			_last_touch = team
			owner_index = -1
			_receiver = -1
			_offside.clear()
			_restart = 6.0
			goal_scored.emit(team)
			announce.emit("ГОЛ! %s" % TEAM_NAMES[team])
			var scorer: int = last_player if last_player >= 0 and team_of(last_player) == team else team * 11 + 10
			event.emit("goal", team, scorer)
		else:
			var defenders: int = 1 if end > 0.0 else 0
			var side: float = signf(b.z) if b.z != 0.0 else 1.0
			if _last_touch == defenders:
				_begin_piece("corner", 1 - defenders, Vector2(end * (HALF_L - 0.3), side * (HALF_W - 0.3)))
			else:
				_begin_piece("goal_kick", defenders, Vector2(end * (HALF_L - 5.5), side * 4.0))
	elif absf(b.z) > HALF_W + Ball.RADIUS:
		var spot := Vector2(clampf(b.x, -HALF_L + 1.0, HALF_L - 1.0), signf(b.z) * HALF_W)
		_begin_piece("throw", 1 - _last_touch, spot)


func _move_all(delta: float) -> void:
	for i in range(TOTAL):
		move_one(i, delta)


# Плавный разгон и торможение, разворот в сторону движения, фаза шага.
func move_one(i: int, delta: float) -> void:
	var p: Vector2 = pos_of(i)
	var to: Vector2 = targets[i] - p
	var want: Vector2 = to.limit_length(1.0) * max_speed[i] if to.length() > 0.15 else Vector2.ZERO
	var current: int = int(state[i * View.STRIDE + View.POSE])
	if _pose_length[i] > 0.0 and (current == View.FALL or current == View.TACKLE):
		want = Vector2.ZERO
	velocity[i] = velocity[i].move_toward(want, 14.0 * delta)
	# Игроки не проходят друг сквозь друга.
	if not scripted and i < 22 and not sent_off.has(i):
		for j in range(22):
			var away: Vector2 = p - pos_of(j)
			if j != i and away.length_squared() < 0.7:
				p += away.normalized() * delta * 1.2
	p += velocity[i] * delta
	var o: int = i * View.STRIDE
	state[o + View.X] = p.x
	state[o + View.Z] = p.y
	var speed: float = velocity[i].length()
	state[o + View.SPEED] = speed
	var look: Vector2 = velocity[i] if speed > 0.6 else Vector2(ball.position.x, ball.position.z) - p
	if look.length() > 0.05:
		state[o + View.YAW] = lerp_angle(state[o + View.YAW], atan2(-look.x, -look.y), minf(1.0, delta * 9.0))
	var pose: int = int(state[o + View.POSE])
	if pose != View.DIVE:
		state[o + View.PHASE] = fmod(state[o + View.PHASE] + speed * delta * 2.1, TAU)
	if _pose_length[i] > 0.0 and not scripted:
		_pose_time[i] += delta
		# Замах и бросок идут всю длину позы, падения — быстро и потом держатся.
		var rise: float = _pose_length[i] if pose == View.KICK or pose == View.THROW else 0.35
		state[o + View.AMOUNT] = minf(1.0, _pose_time[i] / rise)
		if _pose_time[i] >= _pose_length[i]:
			_pose_length[i] = 0.0
			set_pose(i, View.RUN, 0.0)


func face(i: int, point: Vector2) -> void:
	var look: Vector2 = point - pos_of(i)
	state[i * View.STRIDE + View.YAW] = atan2(-look.x, -look.y)
