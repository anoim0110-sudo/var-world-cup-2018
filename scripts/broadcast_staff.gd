extends RefCounted
# Виртуальные сотрудники телецентра: найм, поручения, режимы, очередь на утверждение
# и логика работы. Все действия идут через те же методы, что и кнопки игрока.

const DIRECTOR := 0
const CAMERA := 1
const REPLAY := 2
const GRAPHICS := 3
const STATS := 4
const TECH := 5
const AUDIO := 6
const LIGHT := 7

const ROLES: Array[String] = ["Режиссёр", "Оператор камер", "Оператор повторов", "Оператор графики", "Статистик", "Техник", "Звукорежиссёр", "Светооператор"]
const PEOPLE: Array[String] = ["Анна Орлова", "Марк Лебедев", "Игорь Ким", "Лейла Сафина", "Пётр Соколов", "Дарья Волкова", "Тимур Назаров", "Ева Миронова"]
const BASE_LEVEL: Array[int] = [3, 2, 2, 2, 1, 2, 2, 2]
const SALARY: Array[float] = [14.0, 9.0, 9.0, 8.0, 6.0, 9.0, 8.0, 8.0] # тыс. $ за игровую минуту × уровень × 0.1
const POOL: Array = [
	["Виктор Рыбаков", "Елена Март", "Олег Бражников", "Нина Гросс"],
	["Сергей Дымов", "Алина Рейс", "Глеб Томилин", "Юлия Фокс"],
	["Руслан Камаев", "Ольга Верес", "Иван Лисов", "Мария Кудрина"],
	["Артём Неклюдов", "Вера Лунина", "Денис Ильин", "Кира Моро"],
	["Павел Ершов", "Софья Бек", "Лев Абрамов", "Таисия Нор"],
	["Константин Рай", "Яна Мельникова", "Фёдор Гусев", "Алиса Корн"],
	["Георгий Лазарев", "Милена Шац", "Роман Тихий", "Диана Вос"],
	["Вадим Орлов", "Лиза Грин", "Макс Берг", "Ирина Кай"],
]
# Виды приказов по отделам: [вид, подпись, тип аргумента]. Аргумент: none/cam/angle/level.
const ORDER_KINDS: Array = [
	[["take_cam", "Выдать камеру в эфир", "cam"], ["take_best", "Лучшая камера в эфир", "none"], ["go_live", "Вернуть прямой эфир", "none"]],
	[["preview_cam", "Подготовить камеру в превью", "cam"], ["zoom_close", "Крупный план на превью", "none"], ["zoom_wide", "Общий план на превью", "none"],
		["recall_preset", "Вызвать пресет камеры в превью", "preset"]],
	[["cue_replay", "Подготовить повтор последнего", "angle"], ["air_replay", "Повтор последнего в эфир", "angle"], ["save_moment", "Сохранить момент", "none"]],
	[["lineups", "Составы", "none"], ["score_on", "Счёт в эфир", "none"], ["score_off", "Убрать счёт", "none"], ["hide", "Убрать графику", "none"],
		["last_goal", "Плашка последнего гола", "none"], ["last_yellow", "Плашка жёлтой", "none"], ["last_red", "Плашка удаления", "none"],
		["last_sub", "Плашка замены", "none"], ["show_stats", "Статистика в эфир", "none"]],
	[["enter_stats", "Внести все события в статистику", "none"], ["show_stats", "Показать статистику в эфире", "none"]],
	[["fix", "Устранить сбой", "none"], ["maintain", "Обслужить оборудование", "equip"]],
	[["crowd", "Уровень шума стадиона", "level"], ["fix_audio", "Устранить сбой звука", "none"], ["mix_boost", "Усилить звук на момент", "none"]],
	[["scene", "Световой сценарий", "scene"], ["led_air", "Источник LED «Эфир»", "lsrc"], ["led_preview", "Источник LED «Превью»", "lsrc"],
		["ads", "Рекламные борта стадиона", "adm"], ["flood", "Прожекторы стадиона", "flood"],
		["score_msg", "Сообщение на табло", "msg"], ["spot_aim", "Навести прожекторы сцены", "aim"], ["logo", "Логотип на сцене", "logo"]],
]
const PRIORITY_NAMES: Array[String] = ["Низкий", "Обычный", "Срочный"]
const DEADLINES: Array[float] = [90.0, 45.0, 25.0]
const BASE_TIME: Dictionary = {"take_cam": 2.0, "take_best": 2.0, "go_live": 2.5, "preview_cam": 2.0, "zoom_close": 1.5,
	"zoom_wide": 1.5, "cue_replay": 4.0, "air_replay": 5.0, "save_moment": 2.0, "lineups": 3.0, "score_on": 1.5,
	"score_off": 1.5, "hide": 1.0, "last_goal": 3.0, "last_yellow": 3.0, "last_red": 3.0, "last_sub": 3.0,
	"show_stats": 3.0, "enter_stats": 3.5, "fix": 5.0, "maintain": 8.0, "crowd": 1.5, "fix_audio": 5.0, "mix_boost": 2.0, "recall_preset": 2.0, "scene": 2.0, "led_air": 1.5, "led_preview": 1.5, "ads": 2.0,
	"flood": 2.0, "score_msg": 1.5, "spot_aim": 2.0, "logo": 1.5}
const TASKS: Array = [
	[["direct", "Вести эфир: выбирать камеры и переключать"], ["replays", "Только возвращать эфир после повторов"]],
	[["frame", "Кадрировать камеры (зум за мячом)"], ["switch", "Выбирать ракурсы и переключать камеры"]],
	[["events", "Повторы голов и спорных эпизодов"], ["goals", "Только голы и проверки VAR"]],
	[["events", "Плашки: голы, карточки, замены"], ["full", "Всё: плашки, счёт и составы"]],
	[["collect", "Собирать статистику"], ["report", "Собирать и показывать в эфире"]],
	[["fix", "Реагировать на сбои"], ["check", "Плановые проверки и сбои"]],
	[["mix", "Держать звук и поднимать шум на голах"], ["watch", "Только следить за сбоями звука"]],
	[["scenes", "Световые сценарии под события матча"], ["stadium", "Табло и стадион под ход матча"]],
]

var members: Array[Dictionary] = []
var proposals: Array[Dictionary] = [] # {id, role, text, action, ttl}
var orders: Array[Dictionary] = [] # все приказы (последние 60)
var candidates: Array = [[], [], [], [], [], [], [], []]
var stats_orders_done: int = 0
var stats_orders_failed: int = 0
var _order_id: int = 1
var version: int = 0
var director: Node = null
var _next_id: int = 1
var _rng := RandomNumberGenerator.new()


func setup(owner_node: Node) -> void:
	director = owner_node
	_rng.randomize()
	for i in range(ROLES.size()):
		members.append({"hired": false, "level": BASE_LEVEL[i], "xp": 0, "task": "", "mode": "approve",
			"status": "Не нанят", "cooldown": 0.0, "jobs": [], "done": 0, "name": PEOPLE[i], "fatigue": 0.0,
			"load": 0.0, "pay": 1.0, "history": [], "rest": false, "training": 0.0, "running": 0, "errors": 0})
		_new_candidates(i)


func _new_candidates(role: int) -> void:
	var list: Array = []
	var names: Array = POOL[role].duplicate()
	names.shuffle()
	for i in range(3):
		var level: int = clampi(BASE_LEVEL[role] + _rng.randi_range(-1, 1) + (1 if i == 2 else 0), 1, 5)
		list.append({"name": names[i], "level": level, "cost": hire_cost(level)})
	candidates[role] = list


static func hire_cost(level: int) -> float:
	return 20.0 * level


# cand < 0 — штатный сотрудник; иначе кандидат из списка отдела.
func hire(role: int, cand: int = -1) -> bool:
	var m: Dictionary = members[role]
	var person: String = PEOPLE[role]
	var level: int = BASE_LEVEL[role]
	if cand >= 0 and cand < candidates[role].size():
		person = candidates[role][cand]["name"]
		level = candidates[role][cand]["level"]
	if not director.spend(hire_cost(level), "найм: " + ROLES[role]):
		return false
	var was: bool = m["hired"]
	if was:
		log_history(role, "Заменён: %s" % m["name"])
	m["hired"] = true
	m["name"] = person
	m["level"] = level
	m["xp"] = 0
	m["fatigue"] = 0.0
	m["rest"] = false
	m["training"] = 0.0
	m["status"] = "Ждёт поручения"
	m["history"] = []
	cancel(role)
	log_history(role, "Принят на работу (уровень %d)" % level)
	_new_candidates(role)
	version += 1
	director.notify("%s: %s (уровень %d)." % [ROLES[role], person, level])
	return true


func dismiss(role: int) -> void:
	cancel(role)
	members[role]["hired"] = false
	members[role]["status"] = "Не нанят"
	members[role]["training"] = 0.0
	version += 1


func log_history(role: int, text: String) -> void:
	var clock: int = int(director.match_sim.clock)
	var h: Array = members[role]["history"]
	h.append("%02d:%02d  %s" % [clock / 60, clock % 60, text])
	if h.size() > 20:
		h.pop_front()


# Обучение: сотрудник занят, затем получает опыт.
func train(role: int) -> bool:
	var m: Dictionary = members[role]
	if not m["hired"] or m["training"] > 0.0 or m["level"] >= 5:
		return false
	if not director.spend(50.0, "обучение: " + ROLES[role]):
		return false
	m["training"] = 20.0
	m["status"] = "Проходит обучение"
	log_history(role, "Отправлен на обучение")
	version += 1
	return true


# Ставка сотрудника: 0.8–1.5 от базовой. Выше ставка — выше скорость работы.
func set_pay(role: int, value: float) -> void:
	var m: Dictionary = members[role]
	m["pay"] = clampf(snappedf(value, 0.1), 0.8, 1.5)
	log_history(role, "Ставка изменена: ×%.1f" % m["pay"])
	version += 1


# Разовая премия: бодрит сотрудника (снимает часть усталости).
func bonus(role: int) -> bool:
	var m: Dictionary = members[role]
	if not m["hired"] or not director.eco.add_expense("bonus", 25.0, "Премия: " + m["name"]):
		return false
	m["fatigue"] = maxf(0.0, m["fatigue"] - 25.0)
	log_history(role, "Получил премию, усталость снижена")
	version += 1
	return true


func rested(role: int) -> bool:
	var m: Dictionary = members[role]
	return m["hired"] and not m["rest"] and m["training"] <= 0.0


func assign(role: int, task: String, mode: String = "") -> void:
	if not members[role]["hired"]:
		return
	cancel(role)
	var m: Dictionary = members[role]
	m["task"] = task
	if mode != "":
		m["mode"] = mode
	m["status"] = "Выполняет поручение" if task != "" else "Ждёт поручения"
	version += 1


func set_mode(role: int, mode: String) -> void:
	members[role]["mode"] = mode
	_drop_proposals(role)
	version += 1


# Забрать поручение обратно.
func cancel(role: int) -> void:
	var m: Dictionary = members[role]
	m["task"] = ""
	m["jobs"].clear()
	cancel_orders(role)
	if m["hired"]:
		m["status"] = "Ждёт поручения" if not m["rest"] else "Отдыхает"
	_drop_proposals(role)
	version += 1


func cancel_all() -> void:
	for i in range(members.size()):
		cancel(i)


func _drop_proposals(role: int) -> void:
	proposals.assign(proposals.filter(func(p: Dictionary) -> bool: return p["role"] != role))


func working(role: int, task: String = "") -> bool:
	var m: Dictionary = members[role]
	return m["hired"] and not m["rest"] and m["training"] <= 0.0 and m["task"] != "" \
		and (task == "" or m["task"] == task)


func speed(role: int) -> float:
	var m: Dictionary = members[role]
	return (1.0 + 0.25 * (m["level"] - 1)) * (1.0 - m["fatigue"] / 250.0) * (1.0 + (m["pay"] - 1.0) * 0.2)


func mistake_chance(role: int) -> float:
	var m: Dictionary = members[role]
	return maxf(0.01, 0.18 - 0.04 * m["level"]) + maxf(0.0, m["fatigue"] - 60.0) * 0.002


func accuracy(role: int) -> float:
	return 1.0 - mistake_chance(role)


func salary_per_minute() -> float:
	var total: float = 0.0
	for i in range(members.size()):
		if members[i]["hired"]:
			total += SALARY[i] * members[i]["level"] * 0.1 * members[i]["pay"]
	return total


func _credit(role: int) -> void:
	var m: Dictionary = members[role]
	m["done"] += 1
	_xp(role, 1)


func _xp(role: int, amount: int) -> void:
	var m: Dictionary = members[role]
	m["xp"] += amount
	if m["xp"] >= 10 and m["level"] < 5:
		m["xp"] -= 10
		m["level"] += 1
		log_history(role, "Повышение квалификации: %d" % m["level"])
		director.notify("%s повысил квалификацию до %d." % [ROLES[role], m["level"]])


# Действие, влияющее на эфир: в режиме «утверждаю» ждёт игрока.
func _perform(role: int, text: String, action: Callable, ttl: float = 20.0) -> void:
	if members[role]["mode"] == "auto":
		action.call()
		_credit(role)
		return
	for p in proposals:
		if p["text"] == text:
			return
	proposals.append({"id": _next_id, "role": role, "text": text, "action": action, "ttl": ttl})
	_next_id += 1
	version += 1
	director.notify("%s предлагает: %s" % [ROLES[role], text])


func approve(id: int) -> void:
	for p in proposals:
		if p["id"] == id:
			proposals.erase(p)
			p["action"].call()
			_credit(p["role"])
			version += 1
			return


func reject(id: int) -> void:
	for p in proposals:
		if p["id"] == id:
			proposals.erase(p)
			version += 1
			return


# Отложенная работа: выполняется после времени реакции.
func _schedule(role: int, seconds: float, action: Callable) -> void:
	members[role]["jobs"].append({"time": seconds / speed(role), "action": action})


# ---------------- Реакция на события ----------------

func on_moment(moment: Dictionary) -> void:
	if not working(REPLAY):
		return
	var kind: String = moment["kind"]
	if working(REPLAY, "goals") and kind != "goal" and kind != "var":
		return
	members[REPLAY]["status"] = "Готовит повтор: " + moment["label"]
	_schedule(REPLAY, 4.0, func() -> void: _offer_replay(moment))


func _offer_replay(moment: Dictionary) -> void:
	var angle: int = director.best_replay_angle(moment)
	if _rng.randf() < mistake_chance(REPLAY):
		angle = _rng.randi_range(0, 11)
	members[REPLAY]["status"] = "Повтор готов: " + moment["label"]
	_perform(REPLAY, "повтор «%s» (%s)" % [moment["label"], director.cameras.NAMES[angle]],
		func() -> void: director.air_replay(moment["id"], angle, "staff"), 30.0)
	# Для спорных эпизодов — второй ракурс на выбор.
	if moment["kind"] in ["var", "foul", "red"] and members[REPLAY]["mode"] == "approve":
		var other: int = 0 if angle != 0 else 6
		_perform(REPLAY, "повтор «%s» (%s)" % [moment["label"], director.cameras.NAMES[other]],
			func() -> void: director.air_replay(moment["id"], other, "staff"), 30.0)


func on_graphic_event(kind: String, team: int, number: int) -> void:
	if kind == "goal" and working(LIGHT, "scenes"):
		_schedule(LIGHT, 0.8, func() -> void:
			director.gear.flash_scene("Гол", 6.0)
			members[LIGHT]["status"] = "Включил световой сценарий «Гол»"
			log_history(LIGHT, "Сценарий «Гол» на 6 с"))
	if kind == "goal" and working(AUDIO, "mix"):
		_schedule(AUDIO, 1.0, func() -> void:
			director.audio_boost = 6.0
			members[AUDIO]["status"] = "Усилил звук на гол"
			log_history(AUDIO, "Усилил звук на гол"))
	if not working(GRAPHICS):
		return
	var titles: Dictionary = {"goal": "плашка гола №%d" % number, "yellow": "жёлтая карточка №%d" % number,
		"red": "красная карточка №%d" % number, "sub": "замена №%d" % number}
	members[GRAPHICS]["status"] = "Готовит: " + titles[kind]
	_schedule(GRAPHICS, 3.5, func() -> void:
		var shown: int = number
		if _rng.randf() < mistake_chance(GRAPHICS) * 0.5:
			shown = director.random_number(team)
		_perform(GRAPHICS, titles[kind], func() -> void: director.show_event_graphic(kind, team, shown, "staff")))


func on_fault(fault: Dictionary) -> void:
	# Сбой звука — дело звукорежиссёра, остальное — техника.
	var role: int = TECH
	if fault["type"] == "audio" and working(AUDIO):
		role = AUDIO
	if not working(role):
		return
	fault["claimed"] = true
	members[role]["status"] = "Обнаружен сбой: " + fault["title"]
	log_history(role, "Обнаружил: " + fault["title"])
	_schedule(role, 6.0, func() -> void:
		if director.has_fault(fault["id"]):
			_perform(role, "устранить: " + fault["title"],
				func() -> void: director.start_fix(fault["id"], director.repair_time(11.0) / speed(role), "staff"), 60.0))
	# Упала камера в эфире — оператор камер и режиссёр реагируют сами.
	if fault["type"] == "camera" and director.signal_lost(director.air):
		for r in [DIRECTOR, CAMERA]:
			if working(r):
				members[r]["cooldown"] = 0.0


# ---------------- Постоянная работа ----------------

func update(delta: float) -> void:
	for p in proposals.duplicate():
		p["ttl"] -= delta
		if p["ttl"] <= 0.0:
			proposals.erase(p)
			version += 1
	_update_orders(delta)
	for role in range(members.size()):
		var m: Dictionary = members[role]
		if not m["hired"]:
			continue
		_update_condition(role, delta)
		for job in m["jobs"].duplicate():
			job["time"] -= delta
			if job["time"] <= 0.0:
				m["jobs"].erase(job)
				job["action"].call()
		if not working(role) or m["running"] != 0:
			continue
		m["cooldown"] -= delta
		if m["cooldown"] > 0.0:
			continue
		match role:
			DIRECTOR: _direct(m)
			CAMERA: _camera(m)
			GRAPHICS: _graphics(m)
			STATS: _statistics(m)
			TECH: _tech(m)
			AUDIO: _audio(m)
			LIGHT: _light(m)


func _update_condition(role: int, delta: float) -> void:
	var m: Dictionary = members[role]
	# Приказы, обучение и подготовка работ утомляют быстро, постоянное дежурство — медленно.
	var hard: bool = m["running"] != 0 or m["training"] > 0.0 or not m["jobs"].is_empty()
	var soft: bool = working(role) and not String(m["status"]).begins_with("Ждёт") \
		and not String(m["status"]).begins_with("Наблюдает")
	var busy: bool = hard or soft
	if m["training"] > 0.0:
		m["training"] -= delta
		if m["training"] <= 0.0:
			m["training"] = 0.0
			m["status"] = "Ждёт поручения"
			_xp(role, 6)
			log_history(role, "Обучение завершено")
			director.notify("%s завершил обучение." % m["name"])
			version += 1
	var was_rest: bool = m["rest"]
	if hard:
		m["fatigue"] = minf(100.0, m["fatigue"] + 0.9 * delta)
	elif soft:
		m["fatigue"] = minf(100.0, m["fatigue"] + 0.12 * delta)
	else:
		m["fatigue"] = maxf(0.0, m["fatigue"] - 0.6 * delta)
	if m["fatigue"] >= 95.0 and not m["rest"]:
		m["rest"] = true
		m["status"] = "Отдыхает (усталость)"
		log_history(role, "Ушёл на отдых: усталость")
		director.notify("%s: усталость, смена на отдыхе." % m["name"])
	elif m["rest"] and m["fatigue"] < 40.0:
		m["rest"] = false
		m["status"] = "Ждёт поручения"
		log_history(role, "Вернулся с отдыха")
	if was_rest != m["rest"]:
		version += 1
	m["load"] = lerpf(m["load"], 100.0 if busy else 0.0, minf(1.0, delta * 0.05))


# ---------------- Приказы ----------------

static func kind_info(role: int, kind: String) -> Array:
	for k: Array in ORDER_KINDS[role]:
		if k[0] == kind:
			return k
	return []


func can_order(role: int, kind: String) -> bool:
	return not kind_info(role, kind).is_empty()


func queue_of(role: int) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for o in orders:
		if o["role"] == role and o["status"] in ["queued", "running"]:
			list.append(o)
	return list


# Выдаёт приказ сотруднику. Возвращает id или -1 с сообщением.
func submit(role: int, kind: String, arg: int = 0, priority: int = 1, by: String = "player") -> int:
	var info: Array = kind_info(role, kind)
	if info.is_empty():
		return -1
	var m: Dictionary = members[role]
	if not m["hired"]:
		director.notify("Приказ невозможен: должность «%s» не занята." % ROLES[role])
		return -1
	if queue_of(role).size() >= 8:
		director.notify("%s: очередь приказов заполнена." % m["name"])
		return -1
	var text: String = info[1]
	match info[2]:
		"cam": text += ": " + director.cameras.NAMES[arg]
		"angle": text += ": " + ("авто-ракурс" if arg < 0 else director.cameras.NAMES[arg])
		"level": text += ": " + ["тихо", "умеренно", "громко", "максимум"][clampi(arg, 0, 3)]
		"equip": text += ": " + director.EQUIP_NAMES[clampi(arg, 0, director.EQUIP_NAMES.size() - 1)]
		"scene", "lsrc", "adm", "lit", "flood", "msg", "aim", "preset", "logo":
			var names: Array[String] = director.gear.arg_list(info[2])
			text += ": " + names[clampi(arg, 0, names.size() - 1)]
	var order: Dictionary = {"id": _order_id, "role": role, "kind": kind, "arg": arg, "priority": priority,
		"text": text, "deadline": DEADLINES[priority], "status": "queued", "result": "", "time": 0.0,
		"total": 0.0, "by": by}
	_order_id += 1
	orders.append(order)
	while orders.size() > 60:
		orders.pop_front()
	log_history(role, "Приказ: " + text)
	version += 1
	return order["id"]


func get_order(id: int) -> Dictionary:
	for o in orders:
		if o["id"] == id:
			return o
	return {}


func orders_of(role: int, count: int = 6) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for i in range(orders.size() - 1, -1, -1):
		if orders[i]["role"] == role:
			list.append(orders[i])
			if list.size() >= count:
				break
	return list


func cancel_orders(role: int) -> void:
	for o in orders:
		if o["role"] == role and o["status"] in ["queued", "running"]:
			o["status"] = "cancelled"
			o["result"] = "Отменён"
	members[role]["running"] = 0


func cancel_order(id: int) -> void:
	for o in orders:
		if o["id"] == id and o["status"] in ["queued", "running"]:
			o["status"] = "cancelled"
			o["result"] = "Отменён"
			if members[o["role"]]["running"] == id:
				members[o["role"]]["running"] = 0
				members[o["role"]]["status"] = "Ждёт поручения"
			version += 1


# Перекладывает невыполненный приказ на другого сотрудника, если вид приказа ему доступен.
func reassign(id: int, role: int) -> bool:
	for o in orders:
		if o["id"] == id and o["status"] == "queued":
			if not can_order(role, o["kind"]) or not members[role]["hired"]:
				return false
			var from: int = o["role"]
			o["role"] = role
			log_history(from, "Приказ передан: " + members[role]["name"])
			log_history(role, "Принят переданный приказ: " + o["text"])
			version += 1
			return true
	return false


# Автораспределение: приказ получает ближайший свободный подходящий отдел.
func dispatch(kind: String, arg: int = 0, priority: int = 1) -> int:
	var best: int = -1
	var best_load: float = 1e9
	for role in range(members.size()):
		if can_order(role, kind) and members[role]["hired"]:
			var load_now: float = queue_of(role).size() * 10.0 + members[role]["fatigue"] + (500.0 if members[role]["rest"] else 0.0)
			if load_now < best_load:
				best_load = load_now
				best = role
	if best < 0:
		director.notify("Некому выполнить приказ: нет подходящего сотрудника.")
		return -1
	return submit(best, kind, arg, priority, "auto")


func _update_orders(delta: float) -> void:
	for o in orders:
		var role: int = o["role"]
		var m: Dictionary = members[role]
		if o["status"] == "queued":
			o["deadline"] -= delta
			if o["deadline"] <= 0.0:
				o["status"] = "expired"
				o["result"] = "Не успел: срок вышел"
				stats_orders_failed += 1
				log_history(role, "Приказ просрочен")
				director.notify("Приказ просрочен: " + o["text"])
				version += 1
		elif o["status"] == "running":
			if not m["hired"] or m["rest"]:
				o["status"] = "failed"
				o["result"] = "Сотрудник недоступен"
				m["running"] = 0
				stats_orders_failed += 1
				version += 1
				continue
			o["time"] -= delta
			if o["time"] <= 0.0:
				m["running"] = 0
				_finish(o)
	# Назначение новых приказов свободным сотрудникам.
	for role in range(members.size()):
		var m2: Dictionary = members[role]
		if not rested(role) or m2["running"] != 0:
			continue
		var pick: Dictionary = {}
		for o in orders:
			if o["role"] == role and o["status"] == "queued":
				if pick.is_empty() or o["priority"] > pick["priority"]:
					pick = o
		if pick.is_empty():
			continue
		pick["status"] = "running"
		pick["total"] = BASE_TIME.get(pick["kind"], 2.0) / speed(role)
		pick["time"] = pick["total"]
		m2["running"] = pick["id"]
		m2["status"] = "Приказ: " + pick["text"]
		version += 1


func _finish(o: Dictionary) -> void:
	var role: int = o["role"]
	var m: Dictionary = members[role]
	var wrong: bool = _rng.randf() < mistake_chance(role)
	var res: Array = _execute(o, wrong)
	o["result"] = res[1]
	if res[0]:
		o["status"] = "done"
		stats_orders_done += 1
		m["done"] += 1
		if wrong and res[2]:
			m["errors"] += 1
			o["result"] += " (ошибка исполнителя)"
		_xp(role, 1)
	else:
		o["status"] = "error"
		stats_orders_failed += 1
	m["status"] = "Ждёт поручения"
	log_history(role, "%s: %s — %s" % ["Выполнено" if res[0] else "Не выполнено", o["text"], o["result"]])
	director.notify("%s: %s — %s" % [m["name"], o["text"], o["result"]])
	version += 1


func _other(value: int, count: int) -> int:
	return (value + _rng.randi_range(1, count - 1)) % count


# Возвращает [успех, результат, может_ошибиться].
func _execute(o: Dictionary, wrong: bool) -> Array:
	var arg: int = o["arg"]
	var cam_names: Array = director.cameras.NAMES
	match o["kind"]:
		"take_cam":
			if director.air["replay"]:
				return [false, "Идёт повтор: сначала вернуть эфир", false]
			if wrong:
				arg = _other(arg, 12)
			director.set_preview(arg, "staff")
			director.take("cut", "staff")
			return [true, "В эфире «%s»" % cam_names[arg], true]
		"take_best":
			if director.air["replay"]:
				return [false, "Идёт повтор: сначала вернуть эфир", false]
			var cam: int = director.best_live_camera()
			if wrong:
				cam = _other(cam, 12)
			director.set_preview(cam, "staff")
			director.take("cut", "staff")
			return [true, "В эфире «%s»" % cam_names[cam], true]
		"go_live":
			if not director.air["replay"]:
				return [false, "Эфир уже прямой", false]
			director.go_live("stinger", "staff")
			return [true, "Возврат в прямой эфир", false]
		"preview_cam":
			if wrong:
				arg = _other(arg, 12)
			director.set_preview(arg, "staff")
			return [true, "В превью «%s»" % cam_names[arg], true]
		"zoom_close", "zoom_wide":
			var close: bool = o["kind"] == "zoom_close"
			director.set_zoom(false, (1.8 if close else 1.0) * (0.75 if wrong else 1.0))
			return [true, "Превью: %s" % ("крупный план" if close else "общий план"), true]
		"cue_replay", "air_replay":
			var moment: Dictionary = director.latest_moment()
			if moment.is_empty():
				return [false, "Нет сохранённых моментов", false]
			var angle: int = arg
			if angle < 0:
				angle = director.best_replay_angle(moment)
			if wrong:
				angle = _other(angle, 12)
			var ok: bool = director.air_replay(moment["id"], angle, "staff") if o["kind"] == "air_replay" \
				else director.cue_replay(moment["id"], angle, "staff")
			if not ok:
				return [false, "Повтор недоступен (сервер или эфир заняты)", false]
			return [true, "%s «%s», ракурс «%s»" % ["В эфире" if o["kind"] == "air_replay" else "Готов",
				moment["label"], cam_names[angle]], true]
		"save_moment":
			director.save_moment("manual", "staff")
			return [true, "Момент будет сохранён через 2 с", false]
		"lineups":
			director.show_lineups("staff")
			return [true, "Составы в эфире", false]
		"score_on", "score_off":
			director.set_score_bug(o["kind"] == "score_on", "staff")
			return [true, "Счёт %s" % ("в эфире" if o["kind"] == "score_on" else "убран"), false]
		"hide":
			director.hide_graphics("staff")
			return [true, "Графика убрана", false]
		"last_goal", "last_yellow", "last_red", "last_sub":
			var kind: String = String(o["kind"]).trim_prefix("last_")
			var event: Dictionary = director.last_event(kind)
			if event.is_empty():
				return [false, "Такого события ещё не было", false]
			var number: int = event["number"]
			if wrong:
				number = director.random_number(event["team"])
			director.show_event_graphic(kind, event["team"], number, "staff")
			return [true, "Плашка: №%d" % number, true]
		"show_stats":
			director.show_stats("staff")
			return [true, "Статистика в эфире", false]
		"enter_stats":
			var count: int = director.pending_stats.size()
			if count == 0:
				return [false, "Нет несохранённых событий", false]
			while not director.pending_stats.is_empty():
				director.enter_stat(wrong and _rng.randf() < 0.3)
			return [true, "Внесено событий: %d" % count, true]
		"fix":
			for fault: Dictionary in director.faults:
				if fault["type"] != "audio" or not working(AUDIO):
					director.start_fix(fault["id"], director.repair_time(11.0) / speed(role_of(o)), "staff")
					return [true, "Починка: " + fault["title"], false]
			return [false, "Сбоев нет", false]
		"maintain":
			var name: String = director.EQUIP_NAMES[clampi(arg, 0, director.EQUIP_NAMES.size() - 1)]
			if not director.maintain(arg):
				return [false, "Недостаточно средств на обслуживание", false]
			return [true, "Обслужено: " + name, false]
		"crowd":
			var level: int = arg
			if wrong:
				level = clampi(level + (1 if _rng.randf() < 0.5 else -1), 0, 3)
			director.set_crowd(level)
			return [true, "Шум стадиона: %s" % ["тихо", "умеренно", "громко", "максимум"][level], true]
		"fix_audio":
			var f: Dictionary = director.fault_of("audio")
			if f.is_empty():
				return [false, "Сбоя звука нет", false]
			director.start_fix(f["id"], director.repair_time(9.0) / speed(role_of(o)), "staff")
			return [true, "Починка: " + f["title"], false]
		"mix_boost":
			director.audio_boost = 6.0
			return [true, "Звук стадиона усилен на 6 с", false]
		"recall_preset":
			var slot: int = _other(arg, 6) if wrong else arg
			if not director.gear.recall_preset(slot, false):
				return [false, "Пресет %d пуст" % (slot + 1), false]
			return [true, "В превью пресет %d" % (slot + 1), true]
		"scene":
			var scenes: Array[String] = director.gear.arg_list("scene")
			var pick: int = _other(arg, scenes.size()) if wrong else arg
			if not director.gear.set_scene(scenes[pick]):
				return [false, "Сценарий «%s» недоступен (уровень света)" % scenes[pick], false]
			return [true, "Свет: «%s»" % scenes[pick], true]
		"led_air", "led_preview":
			var sources: Array[String] = director.gear.arg_list("lsrc")
			var src: int = _other(arg, sources.size()) if wrong else arg
			if not director.gear.set_led_source("air" if o["kind"] == "led_air" else "preview", src):
				return [false, "Источник недоступен (уровень LED-экранов)", false]
			return [true, "LED: %s" % sources[src], true]
		"ads":
			var modes: Array[String] = director.gear.arg_list("adm")
			var mode: int = _other(arg, modes.size()) if wrong else arg
			if not director.gear.set_ads(mode):
				return [false, "Режим бортов недоступен", false]
			return [true, "Борта: %s" % modes[mode], true]
		"flood":
			var flood: int = clampi(arg + (1 if wrong else 0), 0, 3)
			director.gear.set_flood(flood)
			return [true, "Прожекторы: %s" % director.gear.FLOOD_NAMES[flood], true]
		"score_msg":
			var msg: int = _other(arg, director.gear.MESSAGES.size()) if wrong else arg
			if not director.gear.set_message(msg):
				return [false, "Сообщения на табло недоступны (уровень LED-экранов)", false]
			return [true, "Табло: «%s»" % director.gear.MESSAGES[msg], true]
		"spot_aim":
			var aim: int = _other(arg, 4) if wrong else arg
			if not director.gear.aim_all(aim):
				return [false, "Наведение недоступно (уровень сцены)", false]
			return [true, "Прожекторы на: %s" % director.gear.AIM_NAMES[aim], true]
		"logo":
			if not director.gear.set_logo(arg):
				return [false, "Вращение недоступно (уровень сцены)", false]
			return [true, "Логотип: %s" % director.gear.LOGO_NAMES[arg], false]
	return [false, "Неизвестный приказ", false]


func role_of(o: Dictionary) -> int:
	return o["role"]


# ---------------- Сохранение ----------------

func to_save() -> Array:
	var out: Array = []
	for m in members:
		out.append({"hired": m["hired"], "level": m["level"], "xp": m["xp"], "task": m["task"], "mode": m["mode"],
			"done": m["done"], "name": m["name"], "fatigue": m["fatigue"], "errors": m["errors"], "pay": m["pay"]})
	return out


func from_save(data: Array) -> void:
	for i in range(mini(data.size(), members.size())):
		var d: Dictionary = data[i]
		var m: Dictionary = members[i]
		for key: String in d:
			m[key] = d[key]
		m["status"] = "Ждёт поручения" if m["hired"] else "Не нанят"
		m["rest"] = m["fatigue"] >= 95.0
	version += 1


func _direct(m: Dictionary) -> void:
	m["cooldown"] = 1.0
	if director.air["replay"]:
		if director.replay_finished():
			m["status"] = "Возвращает прямой эфир"
			_perform(DIRECTOR, "вернуть прямой эфир", func() -> void: director.go_live("stinger", "staff"), 8.0)
			m["cooldown"] = 4.0
		return
	if m["task"] != "direct" or director.manual_hold > 0.0:
		m["status"] = "Наблюдает: управляет игрок" if director.manual_hold > 0.0 else "Ждёт конца повтора"
		return
	_switch(DIRECTOR, m)


func _switch(role: int, m: Dictionary) -> void:
	var want: int = director.best_live_camera()
	if _rng.randf() < mistake_chance(role):
		want = _rng.randi_range(0, 11)
	var lost: bool = not director.ball_on_air() or director.signal_lost(director.air)
	if want == director.air["cam"] or (director.shot_time < 7.0 and not lost):
		m["status"] = "Держит план: " + director.cameras.NAMES[director.air["cam"]]
		return
	m["status"] = "Переключает на: " + director.cameras.NAMES[want]
	_perform(role, "в эфир: " + director.cameras.NAMES[want], func() -> void:
		director.set_preview(want, "staff")
		director.take("cut", "staff"), 6.0)
	m["cooldown"] = 4.0 / speed(role)


func _camera(m: Dictionary) -> void:
	m["cooldown"] = 0.5
	director.frame_cameras(speed(CAMERA))
	m["status"] = "Ведёт мяч камерами"
	if m["task"] == "switch" and not working(DIRECTOR, "direct") and not director.air["replay"] \
			and director.manual_hold <= 0.0:
		_switch(CAMERA, m)


func _graphics(m: Dictionary) -> void:
	m["cooldown"] = 3.0
	if m["task"] != "full":
		return
	if not director.show_score:
		_perform(GRAPHICS, "вернуть счёт в эфир", func() -> void: director.set_score_bug(true, "staff"))
	if director.lineups_due():
		_perform(GRAPHICS, "показать составы", func() -> void: director.show_lineups("staff"))


func _statistics(m: Dictionary) -> void:
	m["cooldown"] = 4.0 / speed(STATS)
	if director.pending_stats.size() > 0:
		director.enter_stat(_rng.randf() < mistake_chance(STATS) * 0.4)
		m["status"] = "Вносит события (%d в очереди)" % director.pending_stats.size()
		_credit_quiet(STATS)
	else:
		m["status"] = "Следит за матчем"
	if m["task"] == "report" and director.stats_due():
		# Готовые цифры статистик передаёт оператору графики, если он на месте.
		if working(GRAPHICS):
			if not queue_of(GRAPHICS).any(func(o: Dictionary) -> bool: return o["kind"] == "show_stats"):
				submit(GRAPHICS, "show_stats", 0, 1, "staff")
				log_history(STATS, "Передал оператору графики: статистика в эфир")
		else:
			_perform(STATS, "статистика в эфир", func() -> void: director.show_stats("staff"))


func _credit_quiet(role: int) -> void:
	members[role]["done"] += 1
	if members[role]["done"] % 4 == 0:
		_credit(role)


func _audio(m: Dictionary) -> void:
	m["cooldown"] = 1.0
	if not director.fault_of("audio").is_empty():
		m["status"] = "Сбой звука: ждёт починки"
		return
	if m["task"] == "mix":
		var want: int = 2
		if director.match_sim.piece in ["penalty", "corner", "free_kick"]:
			want = 3
		elif director.air["replay"]:
			want = 1
		if want != director.crowd_level and _rng.randf() > mistake_chance(AUDIO):
			director.set_crowd(want)
		m["status"] = "Ведёт микс: шум %s" % ["тихо", "умеренно", "громко", "максимум"][director.crowd_level]
	else:
		m["status"] = "Следит за звуком"


func _light(m: Dictionary) -> void:
	m["cooldown"] = 1.0
	var sim: Node = director.match_sim
	var gear: RefCounted = director.gear
	if m["task"] == "scenes":
		# Перерыв — сценарий «Перерыв», игра — «Эфир»; ошибка оператора влияет на шанс не сразу заметить смену.
		var want: String = "Эфир"
		if sim.finished or sim._break > 0.0:
			want = "Перерыв"
		if gear._scene_return == "" and gear.scene != want and _rng.randf() > mistake_chance(LIGHT):
			if gear.set_scene(want, true):
				log_history(LIGHT, "Свет: «%s»" % want)
		m["status"] = "Свет: «%s»" % gear.scene
	elif m["task"] == "stadium":
		var message: int = 0
		if director.var_system.state in [3, 4]:
			message = 3
		elif sim.finished:
			message = 1
		elif sim._break > 0.0:
			message = 2
		if message != gear.stadium_state["message"] and (message == 0 or gear.can_use_stadium_extras()):
			if _rng.randf() > mistake_chance(LIGHT):
				gear.set_message(message)
				log_history(LIGHT, "Табло: «%s»" % gear.MESSAGES[message])
		# Прожекторы включаются, когда становится темно.
		var dark: bool = true  # матчи только ночью
		if dark and gear.stadium_state["flood"] < 3:
			gear.set_flood(3)
			log_history(LIGHT, "Включил прожекторы стадиона")
		m["status"] = "Табло: «%s»" % gear.MESSAGES[gear.stadium_state["message"]] if gear.stadium_state["message"] > 0 else "Следит за стадионом"
	else:
		m["status"] = "Ждёт поручения"


# Техник подхватывает сбои, возникшие до его назначения или оставшиеся без внимания.
func _tech(m: Dictionary) -> void:
	m["cooldown"] = 2.0
	for fault: Dictionary in director.faults:
		if not fault.get("claimed", false) and fault["duration"] == 0.0:
			if fault["type"] == "audio" and working(AUDIO):
				continue
			on_fault(fault)
			return
