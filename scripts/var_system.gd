extends Node
# Ход VAR-проверки: свободная игра → эпизод → проверка → рекомендация → решение арбитра.

signal message(text: String)
signal alert_started
signal decision_shown(title: String, text: String, correct: bool)
signal state_changed
signal clip_shared(label: String, frames: Array)

enum State { PLAY, SETUP, ACTION, ALERT, DECIDING, RESULT }

const Incidents := preload("res://scripts/incidents.gd")
const Replay := preload("res://scripts/replay_system.gd")
const View := preload("res://scripts/players_view.gd")
const Match := preload("res://scripts/match_controller.gd")

var match_sim: Match = null
var replay := Replay.new()
var state: State = State.PLAY
var incident: Dictionary = {}
var reviewing: bool = false
var free_review: bool = false
var next_in: float = 14.0
var correct_count: int = 0
var total_count: int = 0
var review_seconds: float = 0.0
var history: Array[Dictionary] = [] # журнал проверок
var shared_clips: Array[Dictionary] = [] # материалы VAR, переданные в Broadcast
var saved: Array[Dictionary] = [] # эпизоды, зафиксированные оператором вручную
var _t: float = 0.0
var _timer: float = 0.0
var _choice: int = -1
var _queue: Array[String] = []
var _rng := RandomNumberGenerator.new()
var _goal_counted: bool = false


func setup(sim: Match) -> void:
	match_sim = sim
	_rng.randomize()


func is_live() -> bool:
	return state == State.PLAY or state == State.SETUP or state == State.ACTION


func trigger(type: String = "") -> bool:
	if state != State.PLAY or free_review or not match_sim.can_start_incident():
		return false
	if type == "":
		if _queue.is_empty():
			_queue.assign(Incidents.TYPES)
			for i in range(_queue.size() - 1, 0, -1):
				var j: int = _rng.randi_range(0, i)
				var tmp: String = _queue[i]
				_queue[i] = _queue[j]
				_queue[j] = tmp
		type = _queue.pop_back()
	incident = Incidents.create(type, _rng.randi_range(0, 1), _rng)
	_vary_offender()
	_replace_sent_off()
	_prepare_setup()
	state = State.SETUP
	_timer = 9.0
	message.emit("Арбитр: стандартное положение, команды занимают позиции.")
	state_changed.emit()
	return true


func _physics_process(delta: float) -> void:
	if match_sim == null:
		return
	if free_review or (reviewing and state == State.ALERT):
		replay.update(delta)
		_show_replay()
		if state == State.ALERT:
			review_seconds += delta
		return
	match state:
		State.PLAY:
			match_sim.play(delta)
			replay.record(delta, match_sim.state, match_sim.ball.position)
			next_in -= delta
			# Сначала доигрывается стандартное положение.
			if next_in <= 0.0 and match_sim.piece == "" and match_sim.can_start_incident():
				trigger()
		State.SETUP:
			_run_setup(delta)
		State.ACTION:
			_run_action(delta)
		State.ALERT:
			review_seconds += delta
		State.DECIDING:
			_run_deciding(delta)
		State.RESULT:
			_timer -= delta
			if _timer <= 0.0:
				_resume()
	match_sim.view.apply(match_sim.state)


# В эпизодах с карточкой нарушает случайный защитник без предупреждения.
func _vary_offender() -> void:
	if incident["type"] != "red_card" and incident["type"] != "identity":
		return
	var old: int = incident.get("explain_index", incident["card_to"])
	var first: int = Match.team_of(old) * 11
	var free: Array[int] = []
	for i in range(first + 1, first + 11):
		if not incident["actors"].has(i) and not match_sim.sent_off.has(i) and not match_sim.yellow.has(i):
			free.append(i)
	if not free.is_empty():
		Incidents.replace_actor(incident, old, free[_rng.randi_range(0, free.size() - 1)])


func _replace_sent_off() -> void:
	for id: int in incident["actors"].keys():
		if not match_sim.sent_off.has(id):
			continue
		var first: int = Match.team_of(id) * 11
		for other in range(first + 1, first + 11):
			if not match_sim.sent_off.has(other) and not incident["actors"].has(other):
				Incidents.replace_actor(incident, id, other)
				break


func _prepare_setup() -> void:
	match_sim.prepare_scripted()
	var actors: Dictionary = incident["actors"]
	var focus: Vector2 = Vector2(incident["ball"][0][1].x, incident["ball"][0][1].z)
	var dir: float = Match.attack_dir(incident["team"])
	for i in range(22):
		match_sim.set_pose(i, View.RUN, 0.0)
		match_sim.max_speed[i] = 9.0
		if match_sim.sent_off.has(i):
			continue
		if actors.has(i):
			match_sim.targets[i] = actors[i][0][1]
			continue
		# Остальные не заходят в зону эпизода, чтобы не искажать линию офсайда.
		var home: Vector2 = match_sim.home_of(i)
		var target := Vector2(home.x * 0.55 + focus.x * 0.5, home.y * 0.85)
		if i == 0 or i == 11:
			target = home
		elif target.x * dir > 23.0:
			target.x = 23.0 * dir - fposmod(float(i), 4.0) * dir
		match_sim.targets[i] = target
	match_sim.targets[Match.REFEREE] = focus + Vector2(-6.0 * dir, 11.0 if focus.y < 0 else -11.0)


func _run_setup(delta: float) -> void:
	_timer -= delta
	var ball_target: Vector3 = incident["ball"][0][1]
	match_sim.ball.velocity = Vector3.ZERO
	match_sim.ball.position = match_sim.ball.position.move_toward(ball_target, 32.0 * delta)
	for i in range(Match.TOTAL):
		match_sim.move_one(i, delta)
	var ready: bool = true
	for id: int in incident["actors"]:
		if match_sim.pos_of(id).distance_to(incident["actors"][id][0][1]) > 0.3:
			ready = false
	if ready or _timer <= 0.0:
		for id: int in incident["actors"]:
			match_sim.set_pos(id, incident["actors"][id][0][1])
		match_sim.ball.position = ball_target
		replay.clear()
		_t = 0.0
		_goal_counted = false
		state = State.ACTION
		message.emit("Эпизод: следите за игрой.")


static func _track(keys: Array, t: float) -> Vector2:
	if t <= keys[0][0]:
		return keys[0][1]
	for i in range(1, keys.size()):
		if t <= keys[i][0]:
			var k: float = (t - keys[i - 1][0]) / (keys[i][0] - keys[i - 1][0])
			return keys[i - 1][1].lerp(keys[i][1], k)
	return keys[keys.size() - 1][1]


func _ball_at(t: float) -> Vector3:
	var keys: Array = incident["ball"]
	if t <= keys[0][0]:
		return keys[0][1]
	for i in range(1, keys.size()):
		if t <= keys[i][0]:
			var k: float = (t - keys[i - 1][0]) / (keys[i][0] - keys[i - 1][0])
			var p: Vector3 = keys[i - 1][1].lerp(keys[i][1], k)
			p.y += 4.0 * keys[i][2] * k * (1.0 - k)
			return p
	return keys[keys.size() - 1][1]


func _run_action(delta: float) -> void:
	_t += delta
	var actors: Dictionary = incident["actors"]
	var new_ball: Vector3 = _ball_at(_t)
	match_sim.ball.velocity = (new_ball - match_sim.ball.position) / maxf(delta, 0.001)
	match_sim.ball.position = new_ball
	for i in range(Match.TOTAL):
		if not actors.has(i):
			match_sim.move_one(i, delta)
			continue
		var p: Vector2 = _track(actors[i], _t)
		var o: int = i * View.STRIDE
		var moved: Vector2 = p - match_sim.pos_of(i)
		var speed: float = moved.length() / maxf(delta, 0.001)
		match_sim.state[o + View.X] = p.x
		match_sim.state[o + View.Z] = p.y
		match_sim.state[o + View.SPEED] = speed
		match_sim.state[o + View.PHASE] = fmod(match_sim.state[o + View.PHASE] + speed * delta * 2.1, TAU)
		if speed > 0.6:
			match_sim.state[o + View.YAW] = lerp_angle(match_sim.state[o + View.YAW], atan2(-moved.x, -moved.y), 0.25)
	for face: Array in incident["faces"]:
		if _t >= face[1]:
			match_sim.face(face[0], face[2])
	for pose: Array in incident["poses"]:
		var id: int = pose[0]
		if _t >= pose[1] and _t <= pose[3]:
			var amount: float = clampf((_t - pose[1]) / (pose[2] - pose[1]), 0.0, 1.0)
			match_sim.set_pose(id, pose[4], amount)
			if pose[4] == View.DIVE:
				# Знак PHASE задаёт сторону броска вратаря.
				var yaw: float = match_sim.state[id * View.STRIDE + View.YAW]
				var side: Vector2 = Vector2(cos(yaw), -sin(yaw))
				var toward: float = side.dot(Vector2(new_ball.x, new_ball.z) - match_sim.pos_of(id))
				if amount < 0.3:
					match_sim.state[id * View.STRIDE + View.PHASE] = -1.0 if toward > 0.0 else 1.0
		elif _t > pose[3] and int(match_sim.state[id * View.STRIDE + View.POSE]) == pose[4]:
			match_sim.set_pose(id, View.RUN, 0.0)
	if not _goal_counted and incident["goal_at"] > 0.0 and _t >= incident["goal_at"]:
		_goal_counted = true
		match_sim.score[incident["team"]] += 1
		match_sim.goal_scored.emit(incident["team"])
	match_sim.clock += delta
	replay.record(delta, match_sim.state, match_sim.ball.position)
	if _t >= 6.0:
		_start_alert()


func _start_alert() -> void:
	replay.make_clip()
	replay.seek(maxf(0.0, incident["decisive"] - 1.5))
	state = State.ALERT
	review_seconds = 0.0
	if incident["type"] == "offside":
		_judge_offside()
	if incident["type"] == "identity":
		var booked: int = incident["card_to"]
		var numbers: Array = incident["number_options"]
		incident["field"] = "Жёлтая карточка игроку №%d" % match_sim.number_of(booked)
		incident["options"] = []
		for id: int in numbers:
			var keep: String = "Верно: " if id == booked else "Ошибка: карточку "
			incident["options"].append(Incidents._option(
				keep + ("нарушил №%d" if id == booked else "получает №%d") % match_sim.number_of(id),
				{"card": id, "color": "yellow"}))
		incident["explain"] += " Нарушитель — №%d." % match_sim.number_of(incident["explain_index"])
	var booked_now: int = incident["card_to"]
	if booked_now >= 0:
		match_sim.face(Match.REFEREE, match_sim.pos_of(booked_now))
		match_sim.set_pose(Match.REFEREE, View.CARD, 1.0)
	message.emit("Арбитр → VAR: «%s. Проверьте эпизод». Решение на поле: %s." % [
		incident["title"].capitalize(), incident["field"]])
	alert_started.emit()
	state_changed.emit()


# Правило офсайда по фактическим позам в кадре паса.
func _judge_offside() -> void:
	replay.seek(incident["decisive"])
	var frame: PackedFloat32Array = replay.sample()
	var dir: float = Match.attack_dir(incident["team"])
	var runner: float = match_sim.view.offside_point(frame, incident["pair"][0], dir)
	var defender: float = match_sim.view.offside_point(frame, incident["pair"][1], dir)
	var ball_x: float = frame[frame.size() - 3] * dir
	var margin: float = runner - maxf(defender, ball_x)
	incident["correct"] = 1 if margin > 0.02 else 0
	if margin > 0.02:
		incident["explain"] = "В момент паса нападающий был на %d см ближе к воротам, чем предпоследний защитник." % roundi(margin * 100.0)
	else:
		incident["explain"] = "В момент паса нападающий не был ближе к воротам (%d см в пользу защитника)." % roundi(-margin * 100.0)
	match_sim.view.apply(match_sim.state)
	replay.seek(maxf(0.0, incident["decisive"] - 1.5))


func _show_replay() -> void:
	if replay.clip.is_empty():
		return
	var frame: PackedFloat32Array = replay.sample()
	match_sim.view.apply(frame)
	var n: int = frame.size()
	match_sim.ball.position = Vector3(frame[n - 3], frame[n - 2], frame[n - 1])


# Повтор последних секунд во время обычной игры или зафиксированного эпизода.
func start_free_review(saved_index: int = -1) -> bool:
	if state != State.PLAY:
		return false
	if saved_index >= 0:
		replay.load_clip(saved[saved_index]["frames"])
	elif replay.buffer.size() < 30:
		return false
	else:
		replay.make_clip()
	free_review = true
	return true


# Кнопка «зафиксировать»: копия последних 15 секунд, чтобы разобрать позже.
# Передаёт текущий повтор (клип проверки) в телеэфир. Один и тот же клип не дублируется.
func share_clip(label: String) -> bool:
	var frames: Array = replay.clip.duplicate()
	if frames.size() < 30:
		return false
	for item in shared_clips:
		if item["label"] == label:
			return false
	shared_clips.append({"label": label, "frames": frames.size()})
	if shared_clips.size() > 20:
		shared_clips.pop_front()
	clip_shared.emit(label, frames)
	return true


func save_moment() -> bool:
	if state != State.PLAY or free_review or replay.buffer.size() < 30:
		return false
	var minute: int = int(match_sim.clock / 60.0) + 1
	saved.append({"label": "%d' · момент %d" % [minute, saved.size() + 1], "frames": replay.buffer.duplicate()})
	if saved.size() > 6:
		saved.pop_front()
	message.emit("VAR: эпизод зафиксирован (%d')." % minute)
	return true


func end_review() -> void:
	reviewing = false
	replay.playing = false
	if free_review:
		free_review = false
		# Возвращаем мяч и людей в живое положение.
		var last: PackedFloat32Array = replay.buffer[replay.buffer.size() - 1]
		var n: int = last.size()
		match_sim.ball.position = Vector3(last[n - 3], last[n - 2], last[n - 1])


func submit(choice: int) -> void:
	if state != State.ALERT:
		return
	_choice = choice
	reviewing = false
	replay.playing = false
	state = State.DECIDING
	_timer = 6.0 if incident["subjective"] else 3.0
	var text: String = incident["options"][choice]["text"]
	message.emit("VAR → арбитр: «Рекомендация: %s»." % text)
	# Мяч и игроки возвращаются к конечному кадру эпизода.
	replay.time = replay.duration()
	_show_replay()
	if incident["subjective"]:
		message.emit("Арбитр идёт к монитору у поля (OFR)...")
		match_sim.targets[Match.REFEREE] = Vector2(0, -36.8)
		match_sim.max_speed[Match.REFEREE] = 9.0
	state_changed.emit()


func _run_deciding(delta: float) -> void:
	_timer -= delta
	match_sim.move_one(Match.REFEREE, delta)
	if _timer > 0.0:
		return
	var option: Dictionary = incident["options"][_choice]
	var team: int = incident["team"]
	# Арбитр следует рекомендации VAR, поэтому ошибка оператора меняет результат матча.
	match_sim.score[team] = maxi(0, match_sim.score[team] + option["goal_delta"])
	var card: int = option["card"]
	if card >= 0:
		match_sim.set_pose(Match.REFEREE, View.CARD, 1.0)
		match_sim.face(Match.REFEREE, match_sim.pos_of(card))
		match_sim.give_card(card, option["color"])
	var correct: bool = _choice == incident["correct"]
	total_count += 1
	if correct:
		correct_count += 1
	state = State.RESULT
	_timer = 6.0
	history.append({"minute": int(match_sim.clock / 60.0) + 1, "title": incident["title"],
		"decision": option["text"], "correct": correct, "seconds": int(review_seconds),
		"explain": incident["explain"]})
	share_clip("VAR: %s · %s" % [incident["title"].capitalize(), option["text"]])
	# Время проверки добавляется к компенсированному.
	match_sim.added_seconds += minf(review_seconds, 180.0)
	decision_shown.emit("РЕШЕНИЕ АРБИТРА: " + option["text"],
		"%s  %s\nВремя проверки: %d с · Верных решений: %d из %d" % [
			"Верно." if correct else "Ошибка VAR.", incident["explain"],
			int(review_seconds), correct_count, total_count], correct)
	state_changed.emit()


func _resume() -> void:
	match_sim.scripted = false
	match_sim.set_pose(Match.REFEREE, View.RUN, 0.0)
	_restart_play()
	replay.clear()
	state = State.PLAY
	next_in = _rng.randf_range(25.0, 45.0)
	message.emit("Арбитр: игра возобновлена.")
	state_changed.emit()


# Как возобновляется игра, зависит от принятого решения.
func _restart_play() -> void:
	var team: int = incident["team"]
	var dir: float = Match.attack_dir(team)
	var moment: Vector3 = _ball_at(incident["decisive"])
	var spot := Vector2(moment.x, moment.z)
	var keeper_side: float = 1.0 if spot.y >= 0.0 else -1.0
	var goal_kick := Vector2(dir * 47.0, keeper_side * 4.0)
	var penalty := Vector2(dir * 41.5, 0.0)
	match incident["type"]:
		"offside":
			if _choice == 0:
				match_sim.start_piece("kickoff", 1 - team, Vector2.ZERO)
			else:
				match_sim.start_piece("free_kick", 1 - team, spot)
		"goal_line":
			if _choice == 1:
				match_sim.start_piece("kickoff", 1 - team, Vector2.ZERO)
			else:
				match_sim.start_piece("goal_kick", 1 - team, goal_kick)
		"penalty", "handball":
			if _choice == 1:
				match_sim.start_piece("penalty", team, penalty)
			elif _choice == 2:
				match_sim.start_piece("free_kick", team, spot)
			else:
				match_sim.start_piece("goal_kick", 1 - team, goal_kick)
		_:
			match_sim.start_piece("free_kick", team, spot)
