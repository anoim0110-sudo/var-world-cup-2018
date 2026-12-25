extends Node
# Производство телетрансляции: источники и микшер, повторы, графика, статистика,
# технические сбои и оценка качества. Пульт и сотрудники вызывают эти методы.

signal notified(text: String)

const View := preload("res://scripts/players_view.gd")
const Replay := preload("res://scripts/replay_system.gd")
const Cameras := preload("res://scripts/camera_manager.gd")
const Match := preload("res://scripts/match_controller.gd")
const VarSystem := preload("res://scripts/var_system.gd")
const Graphics := preload("res://scripts/broadcast_graphics.gd")
const Staff := preload("res://scripts/broadcast_staff.gd")
const Economy := preload("res://scripts/broadcast_economy.gd")
const Equipment := preload("res://scripts/broadcast_equipment.gd")

const REPLAY_LAYER := 128
const SOURCE_SIZE := Vector2i(960, 540)
const AIR_SIZE := Vector2i(1280, 720)
const NAMES: Array = [
	{1: "Льорис", 2: "Павар", 4: "Варан", 5: "Умтити", 21: "Эрнандес", 6: "Погба", 13: "Канте",
		10: "Мбаппе", 7: "Гризманн", 14: "Матюиди", 9: "Жиру", 20: "Товен"},
	{23: "Субашич", 2: "Врсалько", 6: "Ловрен", 21: "Вида", 3: "Стринич", 11: "Брозович", 10: "Модрич",
		7: "Ракитич", 18: "Ребич", 17: "Манджукич", 4: "Перишич", 19: "Бадель"},
]
const STAT_NAMES: Array = [["shot", "Удары"], ["on_target", "В створ"], ["corner", "Угловые"], ["foul", "Фолы"],
	["offside", "Офсайды"], ["yellow", "Жёлтые"], ["red", "Красные"], ["sub", "Замены"], ["goal", "Голы"]]
const MOMENT_NAMES: Dictionary = {"goal": "ГОЛ", "on_target": "Удар", "foul": "Фол", "offside": "Офсайд",
	"yellow": "Жёлтая", "red": "Красная", "var": "VAR", "manual": "Момент"}

var match_sim: Match = null
var cameras: Cameras = null
var var_system: VarSystem = null
var audio: Node = null
var staff := Staff.new()
var active: bool = false

var views: Array[SubViewport] = []
var view_cameras: Array[Camera3D] = []
var composite: SubViewport = null
var graphics: Control = null
var air_slot: int = 0
var air: Dictionary = {}
var preview: Dictionary = {}
var transition: Dictionary = {} # {kind, t, duration, swapped}

var ghost: View = null
var ghost_ball: MeshInstance3D = null
var buffer := Replay.new() # запись прямого эфира
var player_replay := Replay.new() # проигрываемый клип
var moments: Array[Dictionary] = []
var loaded_moment: int = -1
var auto_return: bool = true

var show_score: bool = true
var overlay: String = "" # "", "lineups", "stats"
var overlay_time: float = 0.0
var lower: Dictionary = {} # нижняя плашка {title, text, color, time}
var goals: Array[Dictionary] = []
var recent: Array[Dictionary] = [] # события, для которых можно вывести плашку

var pending_stats: Array[Dictionary] = []
var stats: Array[Dictionary] = [{}, {}]
var possession: Array[float] = [1.0, 1.0]
var stat_total: int = 0
var stat_right: int = 0

var faults: Array[Dictionary] = []
var manual_hold: float = 0.0
var shot_time: float = 0.0
var version: int = 0 # растёт, когда меняются списки на пульте
var log_lines: Array[String] = []

var direction_score: float = 80.0
var tech_score: float = 100.0
var replay_marks: Array[float] = []
var graphic_marks: Array[float] = []
var _due_replays: Array[Dictionary] = []
var _due_graphics: Array[Dictionary] = []
var _captures: Array[Dictionary] = []
var _fault_timer: float = 45.0
var _next_id: int = 1
var _lineups_shown_half: int = 0
var _stats_timer: float = 90.0
var _var_timer: float = 0.0
var _frame: int = 0
var _score_off: float = 0.0
var _on_air_seconds: float = 1.0
var _rng := RandomNumberGenerator.new()

# ---- Экономика, оборудование, планирование (v5) ----
const EQUIP_NAMES: Array[String] = ["Камеры", "Сервер повторов", "Генератор графики", "Аудиотракт", "Сеть и спутник",
	"Студийный свет", "LED-экраны", "Сценическое оборудование"]
const FAULT_EQUIP: Dictionary = {"camera": 0, "server": 1, "graphics": 2, "audio": 3, "uplink": 4, "light": 5, "led": 6, "stage": 7}
const SAVE_PATH := "user://broadcast.cfg"
const PHASE_NAMES: Array[String] = ["До матча", "Матч", "Перерыв", "После матча"]
var eco: Economy = Economy.new()
var gear: Equipment = Equipment.new()
var budget: float:
	get: return eco.budget
	set(value): eco.budget = value
var equipment: Array[Dictionary] = []
var income_total: float:
	get: return eco.total_income()
var expense_total: float:
	get: return eco.total_expense()
var crowd_level: int = 2
var audio_boost: float = 0.0
var phase: int = 0
var plan_flags: Dictionary = {}
var plan_history: Array[String] = []
var air_history: Array[String] = []
var _fault_seconds: float = 0.0
var _money_timer: float = 0.0
var _save_timer: float = 20.0
var _loaded: bool = false


func setup(sim: Match, camera_manager: Cameras, var_node: VarSystem, audio_node: Node, pitch: Node3D) -> void:
	_rng.randomize()
	match_sim = sim
	cameras = camera_manager
	eco.setup(self)
	var_system = var_node
	audio = audio_node
	buffer.max_frames = 600 # 20 секунд
	for team in stats:
		for entry: Array in STAT_NAMES:
			team[entry[0]] = 0
	for i in range(2):
		var view := SubViewport.new()
		view.size = SOURCE_SIZE
		view.msaa_3d = Viewport.MSAA_2X
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(view)
		var camera := Camera3D.new()
		camera.far = 400.0
		view.add_child(camera)
		camera.current = true
		views.append(view)
		view_cameras.append(camera)
	air = _source(0)
	preview = _source(6)
	composite = SubViewport.new()
	composite.size = AIR_SIZE
	composite.disable_3d = true
	composite.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(composite)
	graphics = Graphics.new()
	graphics.director = self
	graphics.size = Vector2(AIR_SIZE)
	composite.add_child(graphics)
	# Отдельный комплект фигур для повтора: прямая игра при этом не останавливается.
	ghost = View.new()
	pitch.add_child(ghost)
	ghost.build(match_sim.view.looks)
	ghost.set_layer(REPLAY_LAYER)
	ghost.visible = false
	ghost_ball = MeshInstance3D.new()
	ghost_ball.mesh = match_sim.ball.mesh
	ghost_ball.material_override = match_sim.ball.material_override
	ghost_ball.layers = REPLAY_LAYER
	ghost_ball.visible = false
	pitch.add_child(ghost_ball)
	staff.setup(self)
	_init_equipment()
	gear.setup(self, null, audio)
	load_progress()
	match_sim.event.connect(_on_match_event)
	# Голы в сценарных эпизодах матч не регистрирует сам.
	match_sim.goal_scored.connect(func(team: int) -> void:
		if var_system.state != VarSystem.State.PLAY:
			_on_match_event("goal", team, var_system.incident.get("scorer", team * 11 + 9)))
	var_system.alert_started.connect(_on_var_alert)
	var_system.clip_shared.connect(_on_var_clip_shared)
	var_system.decision_shown.connect(_on_var_decision)


func _source(cam: int, is_replay: bool = false) -> Dictionary:
	return {"cam": cam, "replay": is_replay, "zoom": 1.0, "pan": Vector2.ZERO, "hold": false,
		"focus": match_sim.ball.position}


func set_active(on: bool) -> void:
	active = on
	if not on:
		audio.gain = 1.0
		gear.set_active(false)
		if _loaded:
			save_progress()
		for view in views:
			view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		composite.render_target_update_mode = SubViewport.UPDATE_DISABLED
		ghost.visible = false
		ghost_ball.visible = false
		staff.proposals.clear()
	else:
		composite.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		buffer.clear()
		_apply_equipment()
		_apply_audio()
		_reset_plan()
		gear.set_active(true)


func air_texture() -> Texture2D:
	return composite.get_texture()


func preview_texture() -> Texture2D:
	return views[1 - air_slot].get_texture()


func notify(text: String) -> void:
	var clock: int = int(match_sim.clock)
	log_lines.append("%02d:%02d  %s" % [clock / 60, clock % 60, text])
	if log_lines.size() > 30:
		log_lines.pop_front()
	version += 1
	notified.emit(text)


# ---------------- Микшер и камеры ----------------

func _manual(by: String) -> void:
	if by == "player":
		manual_hold = 10.0


func set_preview(cam: int, by: String = "player") -> void:
	_manual(by)
	if not transition.is_empty():
		return
	preview = _source(cam)


func take(kind: String = "cut", by: String = "player") -> void:
	_manual(by)
	if not transition.is_empty():
		return
	if kind == "cut":
		_swap()
		return
	transition = {"kind": kind, "t": 0.0, "duration": 0.8 if kind == "mix" else 1.0, "swapped": false}


func _swap() -> void:
	var was_replay: bool = air["replay"]
	air_slot = 1 - air_slot
	var old: Dictionary = air
	air = preview
	preview = old
	# После повтора в превью остаётся прежняя прямая камера, а не сам повтор.
	if preview["replay"]:
		preview = _source(0)
	shot_time = 0.0
	var clock: int = int(match_sim.clock)
	air_history.append("%02d:%02d  %s%s" % [clock / 60, clock % 60, "ПОВТОР · " if air["replay"] else "",
		Cameras.NAMES[air["cam"]]])
	if air_history.size() > 30:
		air_history.pop_front()
	if air["replay"]:
		player_replay.seek(0.0)
		player_replay.playing = true
		_replay_aired()
	elif was_replay:
		player_replay.playing = false
	version += 1


func go_live(kind: String = "stinger", by: String = "player") -> void:
	_manual(by)
	if not air["replay"] or not transition.is_empty():
		return
	if preview["replay"]:
		preview = _source(best_live_camera())
	take(kind, by)


func adjust(on_air: bool, pan: Vector2, zoom_factor: float) -> void:
	_manual("player")
	var source: Dictionary = air if on_air else preview
	source["pan"] = (source["pan"] + pan).clamp(Vector2(-25, -15), Vector2(25, 15))
	source["zoom"] = clampf(source["zoom"] * zoom_factor, 0.7, 4.0)


func reset_camera(on_air: bool) -> void:
	var source: Dictionary = air if on_air else preview
	source["pan"] = Vector2.ZERO
	source["zoom"] = 1.0
	source["hold"] = false


func toggle_hold(on_air: bool) -> void:
	_manual("player")
	var source: Dictionary = air if on_air else preview
	source["hold"] = not source["hold"]


# Оператор камер: крупнее на остановках, шире в быстрой игре.
func frame_cameras(skill: float) -> void:
	for source: Dictionary in [air, preview]:
		if source["replay"] or (source == air and manual_hold > 0.0):
			continue
		var slow: bool = match_sim.ball.velocity.length() < 4.0 or match_sim.piece != ""
		var want: float = 1.45 if slow and source["cam"] not in [1, 10] else 1.0
		source["zoom"] = lerpf(source["zoom"], want, minf(1.0, 0.2 * skill))
		source["hold"] = false


func best_live_camera() -> int:
	var cam: int = _best_live_camera()
	var bad: Dictionary = fault_of("camera")
	if not bad.is_empty() and bad["cam"] == cam:
		cam = 0 if bad["cam"] != 0 else 6
	return cam


func _best_live_camera() -> int:
	var b: Vector3 = match_sim.ball.position
	if match_sim.piece == "penalty":
		return 2 if b.x < 0.0 else 3
	if match_sim.piece == "corner":
		return 3 if b.x > 0.0 else 2
	if match_sim.piece in ["free_kick", "kickoff"]:
		return 6
	if absf(b.x) > 34.0:
		return 0 if _rng.randf() < 0.55 else (3 if b.x > 0.0 else 2)
	if b.z < -18.0:
		return 4 if _rng.randf() < 0.4 else 0
	return [0, 0, 0, 5, 11][_rng.randi_range(0, 4)]


func ball_on_air() -> bool:
	if air["replay"]:
		return true
	var camera: Camera3D = view_cameras[air_slot]
	var point: Vector3 = match_sim.ball.global_position
	return camera.is_position_in_frustum(point) and camera.global_position.distance_to(point) < 150.0


# ---------------- Повторы ----------------

func save_moment(kind: String = "manual", by: String = "player") -> void:
	_manual(by)
	_captures.append({"kind": kind, "label": "%s %d'" % [MOMENT_NAMES[kind], _minute()], "time": 0.0})


func _minute() -> int:
	return int(match_sim.clock / 60.0) + 1


func _add_moment(kind: String, label: String, frames: Array) -> void:
	if frames.size() < 30:
		return
	var moment: Dictionary = {"id": _next_id, "kind": kind, "label": label, "frames": frames, "born": 0.0}
	_next_id += 1
	moments.append(moment)
	if moments.size() > 10:
		moments.pop_front()
	notify("Готов момент для повтора: " + label)
	if kind in ["goal", "var", "red"]:
		_due_replays.append({"id": moment["id"], "age": 0.0})
	if active:
		staff.on_moment(moment)


func _moment(id: int) -> Dictionary:
	for moment in moments:
		if moment["id"] == id:
			return moment
	return {}


func best_replay_angle(moment: Dictionary) -> int:
	var frame: PackedFloat32Array = moment["frames"][moment["frames"].size() / 2]
	var x: float = frame[frame.size() - 3]
	match moment["kind"]:
		"goal":
			return 3 if x > 0.0 else 2
		"var", "offside":
			return 7
		"yellow", "red", "foul":
			return 6
	return 11


func server_ok() -> bool:
	return not faults.any(func(f: Dictionary) -> bool: return f["type"] == "server")


# Загружает момент в превью с выбранного ракурса.
func cue_replay(id: int, angle: int = -1, by: String = "player") -> bool:
	_manual(by)
	var moment: Dictionary = _moment(id)
	if moment.is_empty() or not transition.is_empty() or air["replay"]:
		return false
	if not server_ok():
		notify("Сервер повторов недоступен.")
		return false
	player_replay.load_clip(moment["frames"])
	loaded_moment = id
	preview = _source(best_replay_angle(moment) if angle < 0 else angle, true)
	preview["focus"] = _ghost_ball_at_start()
	version += 1
	return true


func air_replay(id: int, angle: int = -1, by: String = "player") -> bool:
	if air["replay"]:
		# Уже идёт повтор: меняем ракурс того же момента.
		if id == loaded_moment and angle >= 0:
			set_angle(angle, by)
			return true
		return false
	if not cue_replay(id, angle, by):
		return false
	take("stinger", by)
	return true


func _ghost_ball_at_start() -> Vector3:
	var frame: PackedFloat32Array = player_replay.sample()
	var n: int = frame.size()
	return Vector3(frame[n - 3], frame[n - 2], frame[n - 1])


func set_angle(cam: int, by: String = "player") -> void:
	_manual(by)
	for source: Dictionary in [air, preview]:
		if source["replay"]:
			source["cam"] = cam


func set_speed(value: float) -> void:
	_manual("player")
	player_replay.speed = value


func toggle_pause() -> void:
	_manual("player")
	if not player_replay.playing and replay_finished():
		player_replay.seek(0.0)
	player_replay.playing = not player_replay.playing


func replay_finished() -> bool:
	return player_replay.time >= player_replay.duration() - 0.02


func _replay_aired() -> void:
	plan_flags["replay"] = true
	for moment in moments:
		if moment["id"] == loaded_moment:
			var from_var: bool = moment.get("from_var", false)
			if not moment.get("sold", false):
				moment["sold"] = true
				eco.add_income("highlights", 10.0 if from_var else 6.0, "Повтор в эфире: " + moment["label"])
	for due in _due_replays.duplicate():
		if due["id"] == loaded_moment:
			replay_marks.append(clampf(100.0 - maxf(0.0, due["age"] - 14.0) * 3.0, 30.0, 100.0))
			_due_replays.erase(due)


# ---------------- Графика ----------------

func player_name(team: int, number: int) -> String:
	return NAMES[team].get(number, "Игрок")


func random_number(team: int) -> int:
	return match_sim.shirt[team * 11 + _rng.randi_range(1, 10)]


func set_score_bug(on: bool, by: String = "player") -> void:
	_manual(by)
	show_score = on
	version += 1


func show_lineups(by: String = "player") -> void:
	_manual(by)
	overlay = "lineups"
	plan_flags["lineups"] = true
	overlay_time = 9.0
	_lineups_shown_half = match_sim.half


func show_stats(by: String = "player") -> void:
	_manual(by)
	overlay = "stats"
	plan_flags["stats"] = true
	overlay_time = 8.0
	_stats_timer = 100.0


func hide_graphics(by: String = "player") -> void:
	_manual(by)
	overlay = ""
	lower = {}


func lineups_due() -> bool:
	return _lineups_shown_half != match_sim.half and match_sim.piece == "kickoff" and overlay == ""


func stats_due() -> bool:
	return _stats_timer <= 0.0 and overlay == "" and match_sim.piece != ""


func show_event_graphic(kind: String, team: int, number: int, by: String = "player") -> void:
	_manual(by)
	var titles: Dictionary = {"goal": "ГОЛ", "yellow": "ЖЁЛТАЯ КАРТОЧКА", "red": "УДАЛЕНИЕ", "sub": "ЗАМЕНА"}
	var colors: Dictionary = {"goal": Color("#35d17b"), "yellow": Color("#ffd400"), "red": Color("#ff3b30"),
		"sub": Color("#54c2ff")}
	var text: String = "№%d  %s · %s" % [number, player_name(team, number), Match.TEAM_NAMES[team]]
	if kind == "sub":
		var bench: int = Match.BENCH_NUMBERS[team]
		text = "▲ %d %s  ▼ %d %s" % [bench, player_name(team, bench), number, player_name(team, number)]
	lower = {"title": titles[kind], "text": text, "color": colors[kind], "time": 7.0}
	for due in _due_graphics.duplicate():
		if due["kind"] == kind:
			var right: bool = due["team"] == team and due["number"] == number
			graphic_marks.append(100.0 if right else 25.0)
			if not right:
				notify("Ошибка в титрах: в плашке не тот игрок.")
			_due_graphics.erase(due)


# Последнее событие данного вида — для кнопки «показать».
func last_event(kind: String) -> Dictionary:
	for i in range(recent.size() - 1, -1, -1):
		if recent[i]["kind"] == kind:
			return recent[i]
	return {}


# ---------------- События матча и статистика ----------------

func _on_match_event(kind: String, team: int, player: int) -> void:
	if kind == "pass":
		return
	var number: int = match_sim.shirt[player] if player >= 0 else 0
	pending_stats.append({"kind": kind, "team": team})
	stat_total += 1
	if not active:
		return
	if kind in ["goal", "yellow", "red", "sub"]:
		var entry: Dictionary = {"kind": kind, "team": team, "number": number, "age": 0.0, "minute": _minute()}
		recent.append(entry)
		_due_graphics.append(entry.duplicate())
		if kind == "goal":
			goals.append(entry)
		notify("%s: %s, №%d %s" % [{"goal": "ГОЛ", "yellow": "Жёлтая карточка", "red": "Удаление",
			"sub": "Замена"}[kind], Match.TEAM_NAMES[team], number, player_name(team, number)])
		staff.on_graphic_event(kind, team, number)
		if kind == "goal":
			eco.on_goal()
	if kind in ["goal", "on_target", "foul", "offside", "red"]:
		# Ждём, пока эпизод доиграется, и вырезаем последние секунды.
		if not _captures.any(func(c: Dictionary) -> bool: return c["kind"] == kind):
			_captures.append({"kind": kind, "label": "%s %d'" % [MOMENT_NAMES[kind], _minute()], "time": 2.2})


func enter_stat(mistake: bool = false) -> void:
	if pending_stats.is_empty():
		return
	var event: Dictionary = pending_stats.pop_front()
	var team: int = event["team"]
	if mistake:
		team = 1 - team
	else:
		stat_right += 1
	stats[team][event["kind"]] += 1
	version += 1


func enter_all_stats() -> void:
	while not pending_stats.is_empty():
		enter_stat()


# ---------------- VAR в режиме трансляции ----------------

func _on_var_alert() -> void:
	if not active:
		return
	_var_timer = 9.0
	notify("Идёт проверка VAR: " + var_system.incident["title"].capitalize())
	_add_moment("var", "VAR %d'" % _minute(), var_system.replay.clip.duplicate())


func _on_var_clip_shared(label: String, frames: Array) -> void:
	if not active:
		return
	_add_moment("var", label, frames)
	var moment: Dictionary = moments[moments.size() - 1]
	moment["from_var"] = true
	notify("VAR передал материал в эфир: " + label)


func _on_var_decision(title: String, _text: String, _correct: bool) -> void:
	if not active:
		return
	var option: String = title.trim_prefix("РЕШЕНИЕ АРБИТРА: ")
	lower = {"title": "РЕШЕНИЕ VAR", "text": option, "color": Color("#ffd23f"), "time": 7.0}
	var scorer: int = var_system.incident.get("scorer", -1)
	var team: int = var_system.incident["team"]
	if var_system.incident["type"] == "goal_line" and option.begins_with("Засчитать") and scorer >= 0:
		goals.append({"kind": "goal", "team": team, "number": match_sim.shirt[scorer], "minute": _minute()})
	elif option.begins_with("Отменить гол"):
		for i in range(goals.size() - 1, -1, -1):
			if goals[i]["team"] == team:
				goals.remove_at(i)
				break
	notify("Решение VAR: " + option)


# ---------------- Технические сбои ----------------

func add_fault(type: String = "") -> void:
	if faults.size() >= 2:
		return
	if type == "":
		type = _weighted_fault_type()
	if faults.any(func(f: Dictionary) -> bool: return f["type"] == type):
		return
	var cam: int = -1
	if type == "camera":
		cam = [0, 2, 3, 4, 6, 7, 11][_rng.randi_range(0, 6)]
	var titles: Dictionary = {"camera": "нет сигнала камеры «%s»" % (Cameras.NAMES[cam] if cam >= 0 else ""),
		"audio": "пропал звук стадиона", "server": "перегрев сервера повторов",
		"graphics": "завис генератор графики", "uplink": "помехи на спутниковом канале",
		"light": "мерцает студийный свет", "led": "завис LED-экран студии и табло", "stage": "отказал сценический прожектор и привод логотипа"}
	var fault: Dictionary = {"id": _next_id, "type": type, "cam": cam, "title": titles[type],
		"progress": 0.0, "duration": 0.0}
	_next_id += 1
	faults.append(fault)
	_apply_audio()
	gear.apply_all()
	notify("СБОЙ: " + fault["title"])
	staff.on_fault(fault)


func has_fault(id: int) -> bool:
	return faults.any(func(f: Dictionary) -> bool: return f["id"] == id)


func fault_of(type: String) -> Dictionary:
	for fault in faults:
		if fault["type"] == type:
			return fault
	return {}


func signal_lost(source: Dictionary) -> bool:
	var fault: Dictionary = fault_of("camera")
	return not fault.is_empty() and fault["cam"] == source["cam"] and not source["replay"]


func start_fix(id: int, seconds: float = 4.0, by: String = "player") -> void:
	for fault in faults:
		if fault["id"] == id and (fault["duration"] == 0.0 or by == "player"):
			# Запчасть из запаса ускоряет ремонт вдвое.
			if fault["duration"] == 0.0 and eco.spares > 0:
				eco.spares -= 1
				seconds *= 0.5
				notify("Использована запчасть, осталось %d." % eco.spares)
			fault["duration"] = seconds
			version += 1


func _apply_audio() -> void:
	var fault_factor: float = 0.12 if not fault_of("audio").is_empty() else 1.0
	var level: float = [0.35, 0.65, 1.0, 1.4][crowd_level]
	var boost: float = 1.0 + (0.35 if audio_boost > 0.0 else 0.0)
	audio.gain = fault_factor * level * boost


func _update_faults(delta: float) -> void:
	_fault_timer -= delta
	if _fault_timer <= 0.0:
		var careful: bool = staff.working(Staff.TECH, "check")
		_fault_timer = _rng.randf_range(50.0, 95.0) * (1.7 if careful else 1.0) * (0.5 + average_condition() / 100.0)
		add_fault()
	for fault in faults.duplicate():
		if fault["duration"] > 0.0:
			fault["progress"] += delta / fault["duration"]
			if fault["progress"] >= 1.0:
				faults.erase(fault)
				var unit: Dictionary = equipment[FAULT_EQUIP[fault["type"]]]
				unit["condition"] = minf(100.0, unit["condition"] + 25.0)
				_apply_audio()
				gear.apply_all()
				notify("Сбой устранён: " + fault["title"])


# ---------------- Оценка качества ----------------

func _average(values: Array[float]) -> float:
	if values.is_empty():
		return 100.0
	var recent_values: Array = values.slice(-8)
	var total: float = 0.0
	for v: float in recent_values:
		total += v
	return total / recent_values.size()


func metrics() -> Dictionary:
	var graphics_score: float = _average(graphic_marks) * (1.0 - clampf(_score_off / _on_air_seconds, 0.0, 0.5))
	var completeness: float = 100.0 if stat_total == 0 else 100.0 * stat_right / stat_total
	var result: Dictionary = {"Режиссура": direction_score, "Повторы": _average(replay_marks),
		"Графика": graphics_score, "Статистика": completeness, "Техника": tech_score}
	return result


func rating() -> float:
	var total: float = 0.0
	for value: float in metrics().values():
		total += value
	return total / 5.0


func _update_quality(delta: float) -> void:
	_on_air_seconds += delta
	if not show_score:
		_score_off += delta
	var target: float = 100.0
	if signal_lost(air):
		target = 0.0
	elif not ball_on_air():
		target = 25.0
	elif not air["replay"] and shot_time > 35.0:
		target = 60.0
	direction_score = move_toward(direction_score, target, delta * 2.5)
	tech_score = move_toward(tech_score, 100.0 if faults.is_empty() else 20.0, delta * (0.6 if faults.is_empty() else 1.8))
	for due in _due_replays.duplicate():
		due["age"] += delta
		if due["age"] > 35.0:
			replay_marks.append(0.0)
			_due_replays.erase(due)
	for due in _due_graphics.duplicate():
		due["age"] += delta
		if due["age"] > 28.0:
			graphic_marks.append(0.0)
			_due_graphics.erase(due)


# ---------------- Кадр ----------------

func _physics_process(delta: float) -> void:
	if not active:
		return
	# Пока мир стоит на проверке VAR, в запись не добавляются одинаковые кадры.
	if var_system.state != VarSystem.State.ALERT and not var_system.free_review:
		buffer.record(delta, match_sim.state, match_sim.ball.position)
		var owner: int = match_sim.owner_index
		if owner >= 0 and var_system.state == VarSystem.State.PLAY:
			possession[Match.team_of(owner)] += delta
	if var_system.state == VarSystem.State.ALERT:
		_var_timer -= delta
		if _var_timer <= 0.0:
			# Решение принимает дежурная VAR-бригада.
			var right: int = var_system.incident["correct"]
			var count: int = var_system.incident["options"].size()
			var_system.submit(right if _rng.randf() < 0.85 else (right + 1) % count)
	for capture in _captures.duplicate():
		capture["time"] -= delta
		if capture["time"] <= 0.0:
			_captures.erase(capture)
			_add_moment(capture["kind"], capture["label"], buffer.buffer.slice(-clip_frames()))
	manual_hold = maxf(0.0, manual_hold - delta)
	shot_time += delta
	_stats_timer -= delta
	overlay_time -= delta
	if overlay_time <= 0.0:
		overlay = ""
	if not lower.is_empty():
		lower["time"] -= delta
		lower["age"] = lower.get("age", 0.0) + delta
		if lower["time"] <= 0.0:
			lower = {}
	for entry in recent:
		entry["age"] += delta
	if audio_boost > 0.0:
		audio_boost = maxf(0.0, audio_boost - delta)
		if audio_boost == 0.0:
			_apply_audio()
	_update_faults(delta)
	_update_economy(delta)
	gear.update(delta)
	_update_plan(delta)
	staff.update(delta)
	_update_replay(delta)
	_update_transition(delta)
	_update_cameras(delta)
	_update_quality(delta)


func _update_replay(delta: float) -> void:
	var needed: bool = air["replay"] or preview["replay"]
	ghost.visible = needed
	ghost_ball.visible = needed
	if not needed or player_replay.clip.is_empty():
		return
	if air["replay"] and server_ok():
		player_replay.update(delta)
		if auto_return and replay_finished() and transition.is_empty() and not staff.working(Staff.DIRECTOR):
			go_live("stinger", "auto")
	var frame: PackedFloat32Array = player_replay.sample()
	ghost.apply(frame)
	var n: int = frame.size()
	ghost_ball.position = Vector3(frame[n - 3], frame[n - 2], frame[n - 1])
	for i in range(match_sim.view.numbers.size()):
		ghost.numbers[i].text = match_sim.view.numbers[i].text


func _update_transition(delta: float) -> void:
	if transition.is_empty():
		return
	transition["t"] += delta / transition["duration"]
	if transition["kind"] == "stinger" and not transition["swapped"] and transition["t"] >= 0.5:
		transition["swapped"] = true
		_swap()
	if transition["t"] >= 1.0:
		var mix: bool = transition["kind"] == "mix"
		transition = {}
		if mix:
			_swap()


func _update_cameras(delta: float) -> void:
	_frame += 1
	for slot in range(2):
		var source: Dictionary = air if slot == air_slot else preview
		var camera: Camera3D = view_cameras[slot]
		var target: Vector3 = ghost_ball.position if source["replay"] else match_sim.ball.position
		if not source["hold"]:
			source["focus"] = source["focus"].lerp(target, minf(1.0, delta * 6.0))
		var people: int = REPLAY_LAYER if source["replay"] else Cameras.LIVE
		var goal_layer: int = 0 if source["cam"] == 10 else 8
		camera.cull_mask = 1 | goal_layer | people | Cameras.CROWD_DETAIL
		cameras._place(camera, source["cam"], source["zoom"], source["focus"])
		camera.rotate_y(-deg_to_rad(source["pan"].x))
		camera.rotate_object_local(Vector3.RIGHT, -deg_to_rad(source["pan"].y))
		# Превью обновляется через кадр — экономия для встроенной графики.
		if slot == air_slot or not transition.is_empty():
			views[slot].render_target_update_mode = SubViewport.UPDATE_ALWAYS
		elif _frame % 3 == 0:
			views[slot].render_target_update_mode = SubViewport.UPDATE_ONCE
	graphics.queue_redraw()


# ---------------- Оборудование ----------------

func _init_equipment() -> void:
	equipment.clear()
	var start: Array[int] = [2, 2, 1, 1, 1, 1, 1, 1]
	for i in range(EQUIP_NAMES.size()):
		equipment.append({"level": start[i], "condition": 100.0})


func average_condition() -> float:
	var total: float = 0.0
	for unit in equipment:
		total += unit["condition"]
	return total / equipment.size()


func average_equipment_level() -> float:
	var total: float = 0.0
	for unit in equipment:
		total += unit["level"]
	return total / equipment.size()


func _weighted_fault_type() -> String:
	var types: Array = ["camera", "server", "graphics", "audio", "uplink", "light", "led", "stage"]
	var weights: Array[float] = []
	var sum: float = 0.0
	for t: String in types:
		var w: float = 110.0 - equipment[FAULT_EQUIP[t]]["condition"]
		weights.append(w)
		sum += w
	var pick: float = _rng.randf() * sum
	for i in range(types.size()):
		pick -= weights[i]
		if pick <= 0.0:
			return types[i]
	return types[0]


# Время починки зависит от уровня оборудования.
func repair_time(base: float) -> float:
	return base * (1.0 - 0.12 * (average_equipment_level() - 1.0))


func clip_frames() -> int:
	return 120 + 60 * equipment[1]["level"]


func _apply_equipment() -> void:
	var modes: Array = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
	for view in views:
		view.msaa_3d = modes[clampi(equipment[0]["level"] - 1, 0, 2)]
	buffer.max_frames = 360 + 120 * equipment[1]["level"]


func upgrade_cost(index: int) -> float:
	return 120.0 * equipment[index]["level"]


func upgrade(index: int) -> bool:
	var unit: Dictionary = equipment[index]
	if unit["level"] >= 3:
		return false
	if not eco.add_expense("equipment", upgrade_cost(index), "Улучшение: " + EQUIP_NAMES[index]):
		return false
	unit["level"] += 1
	unit["condition"] = 100.0
	_apply_equipment()
	gear.apply_all()
	notify("%s улучшены до уровня %d." % [EQUIP_NAMES[index], unit["level"]])
	version += 1
	return true


func maintain(index: int) -> bool:
	index = clampi(index, 0, equipment.size() - 1)
	if not eco.add_expense("service", 25.0, "Обслуживание: " + EQUIP_NAMES[index]):
		return false
	equipment[index]["condition"] = 100.0
	plan_flags["maintained"] = true
	version += 1
	return true


func buy_spares(count: int = 1) -> bool:
	if not eco.add_expense("spares", 15.0 * count, "Запчасти ×%d" % count):
		return false
	eco.spares += count
	version += 1
	return true


# Совместимый интерфейс: списание по причине (найм, обучение и т.д.).
func spend(amount: float, reason: String, part: String = "") -> bool:
	if part == "":
		part = "hire" if reason.begins_with("найм") else ("training" if reason.begins_with("обуч") else "service")
	return eco.add_expense(part, amount, reason)


func income_per_minute() -> float:
	return eco.income_per_minute()


func maintenance_per_minute() -> float:
	var total: float = 0.0
	for unit in equipment:
		total += 0.45 * unit["level"]
	return total


func expense_per_minute() -> float:
	return eco.expense_per_minute()


func _update_economy(delta: float) -> void:
	for unit in equipment:
		unit["condition"] = maxf(5.0, unit["condition"] - 0.35 * delta / 60.0 * 3.0 / unit["level"])
	if not faults.is_empty():
		_fault_seconds += delta
	eco.update(delta)
	if budget < -100.0:
		_bankrupt()
	_save_timer -= delta
	if _save_timer <= 0.0:
		_save_timer = 30.0
		save_progress()


func _bankrupt() -> void:
	var worst: int = -1
	var cost: float = 0.0
	for i in range(staff.members.size()):
		var m: Dictionary = staff.members[i]
		if m["hired"] and Staff.SALARY[i] * m["level"] > cost:
			cost = Staff.SALARY[i] * m["level"]
			worst = i
	if worst >= 0:
		notify("Бюджет исчерпан: уволен сотрудник «%s» (%s)." % [staff.members[worst]["name"], Staff.ROLES[worst]])
		staff.dismiss(worst)
	budget = -50.0


func set_crowd(level: int) -> void:
	crowd_level = clampi(level, 0, 3)
	_apply_audio()
	version += 1


func set_zoom(on_air: bool, zoom: float) -> void:
	var source: Dictionary = air if on_air else preview
	if source["replay"]:
		return
	source["zoom"] = clampf(zoom, 0.7, 4.0)


func latest_moment() -> Dictionary:
	if moments.is_empty():
		return {}
	return moments[moments.size() - 1]


# ---------------- Планирование производства ----------------

func current_phase() -> int:
	if match_sim.finished:
		return 3
	if match_sim._break > 0.0:
		return 2
	if match_sim.half == 1 and match_sim.clock < 180.0:
		return 0
	return 1


func _reset_plan() -> void:
	plan_flags = {"lineups": false, "maintained": false, "stats": false, "replay": false, "aired_goal_replays": 0}
	plan_history.clear()
	phase = current_phase()
	_fault_seconds = 0.0


# Пункты чек-листа: [ключ, подпись, выполнено].
func plan_items(for_phase: int = -1) -> Array:
	if for_phase < 0:
		for_phase = phase
	var hired: int = 0
	for m in staff.members:
		if m["hired"]:
			hired += 1
	match for_phase:
		0:
			return [["lineups", "Составы показаны в эфире", plan_flags.get("lineups", false)],
				["staff", "На смене не меньше 4 сотрудников", hired >= 4],
				["gear", "Всё оборудование в состоянии не ниже 50%", equipment.all(func(g: Dictionary) -> bool: return g["condition"] >= 50.0)]]
		1:
			return [["replay", "Выдан хотя бы один повтор", plan_flags.get("replay", false)],
				["stats", "Статистика почти не отстаёт (до 3 событий)", pending_stats.size() <= 3],
				["faults", "Сбои длились меньше 60 секунд суммарно", _fault_seconds < 60.0]]
		2:
			return [["stats", "Статистика показана в эфире", plan_flags.get("stats", false)],
				["maintained", "Оборудование обслужено", plan_flags.get("maintained", false)],
				["replay", "Показан повтор лучшего момента", plan_flags.get("replay", false)]]
	return [["stats", "Итоговая статистика показана", plan_flags.get("stats", false)],
		["rating", "Оценка трансляции не ниже 60", rating() >= 60.0],
		["budget", "Бюджет не отрицательный", budget >= 0.0]]


func _update_plan(_delta: float) -> void:
	var now: int = current_phase()
	if now == phase:
		return
	var items: Array = plan_items(phase)
	var done: int = 0
	for item: Array in items:
		if item[2]:
			done += 1
	var reward: float = 15.0 * done
	eco.add_income("bonus", reward, "Премия за план: " + PHASE_NAMES[phase])
	plan_history.append("%s: %d из %d, премия %.0f тыс. $" % [PHASE_NAMES[phase], done, items.size(), reward])
	notify("План «%s» выполнен на %d из %d, премия %.0f тыс. $." % [PHASE_NAMES[phase], done, items.size(), reward])
	phase = now
	for key in ["stats", "replay", "maintained"]:
		plan_flags[key] = false
	_fault_seconds = 0.0


# ---------------- Сохранение прогресса ----------------

func save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("broadcast", "version", 6)
	cfg.set_value("broadcast", "economy", eco.to_save())
	cfg.set_value("broadcast", "gear", gear.to_save())
	cfg.set_value("broadcast", "equipment", equipment)
	cfg.set_value("broadcast", "staff", staff.to_save())
	cfg.set_value("broadcast", "crowd", crowd_level)
	cfg.save(SAVE_PATH)


func load_progress() -> void:
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	# Сохранения версии 5 содержали другую экономику: бюджет начинается заново.
	var saved_version: int = int(cfg.get_value("broadcast", "version", 5))
	if saved_version >= 6:
		var economy: Variant = cfg.get_value("broadcast", "economy", {})
		if economy is Dictionary:
			eco.from_save(economy)
		var saved_gear: Variant = cfg.get_value("broadcast", "gear", {})
		if saved_gear is Dictionary:
			gear.from_save(saved_gear)
	var saved_units: Variant = cfg.get_value("broadcast", "equipment", [])
	if saved_units is Array:
		for i in range(mini(saved_units.size(), equipment.size())):
			equipment[i]["level"] = int(saved_units[i]["level"])
			equipment[i]["condition"] = float(saved_units[i]["condition"])
	var saved_staff: Variant = cfg.get_value("broadcast", "staff", [])
	if saved_staff is Array:
		staff.from_save(saved_staff)
	crowd_level = int(cfg.get_value("broadcast", "crowd", 2))
	_apply_equipment()


func reset_progress() -> void:
	eco.reset()
	gear.reset_defaults()
	_init_equipment()
	for i in range(staff.members.size()):
		staff.dismiss(i)
	crowd_level = 2
	_apply_equipment()
	_apply_audio()
	gear.sync_sponsor_ads()
	gear.apply_all()
	save_progress()
	notify("Прогресс телецентра сброшен.")
