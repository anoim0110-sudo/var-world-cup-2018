extends RefCounted
# Сценарии спорных эпизодов. Канонически атака идёт в сторону +X;
# для второй команды координаты поворачиваются на 180°.
#
# actors: id -> [[t, Vector2], ...]   путь игрока
# poses:  [id, t_начала, t_пика, t_конца, поза]
# faces:  [id, t_с, Vector2]          куда смотрит игрок начиная с t_с
# ball:   [[t, Vector3, высота_дуги], ...]

const View := preload("res://scripts/players_view.gd")

const TYPES: Array[String] = ["offside", "goal_line", "penalty", "handball", "red_card", "identity"]


static func create(type: String, team: int, rng: RandomNumberGenerator) -> Dictionary:
	var att: int = team * 11
	var def: int = (1 - team) * 11
	var data: Dictionary = {"type": type, "team": team, "actors": {}, "poses": [], "faces": [], "ball": [],
		"goal_at": -1.0, "card_to": -1, "subjective": false}
	match type:
		"offside": _offside(data, att, def, rng)
		"goal_line": _goal_line(data, att, def, rng)
		"penalty": _penalty(data, att, def, rng)
		"handball": _handball(data, att, def, rng)
		"red_card": _red_card(data, att, def, rng)
		_: _identity(data, att, def, rng)
	if team == 1:
		_mirror(data)
	return data


static func _option(text: String, extra: Dictionary = {}) -> Dictionary:
	var option: Dictionary = {"text": text, "goal_delta": 0, "card": -1, "color": ""}
	option.merge(extra, true)
	return option


static func _offside(d: Dictionary, att: int, def: int, rng: RandomNumberGenerator) -> void:
	var offside: bool = rng.randf() < 0.5
	var margin: float = rng.randf_range(0.6, 1.3) * (1.0 if offside else -1.0)
	var passer: int = att + 8
	var runner: int = att + 10
	var last: int = def + 3
	d["title"] = "ВОЗМОЖНЫЙ ОФСАЙД"
	d["note"] = "Остановите повтор в момент паса. Считается любая часть тела, кроме рук."
	d["actors"] = {
		passer: [[0.0, Vector2(17, -7)], [2.0, Vector2(21, -6)], [7.0, Vector2(30, -5)]],
		runner: [[0.0, Vector2(31 + margin, 8)], [2.0, Vector2(35 + margin, 6)], [3.3, Vector2(44.5, 3.5)], [3.9, Vector2(45.5, 3)], [7.0, Vector2(48, 9)]],
		last: [[0.0, Vector2(37, 1)], [2.0, Vector2(35, 1.5)], [3.0, Vector2(35.5, 2)], [4.5, Vector2(44, 3)], [7.0, Vector2(46, 3)]],
		def: [[0.0, Vector2(50.5, 0)], [3.3, Vector2(49.5, 0.8)], [4.4, Vector2(50.5, -2)], [7.0, Vector2(50.5, -2)]],
	}
	d["ball"] = [[0.0, Vector3(17.7, 0.11, -7), 0.0], [2.0, Vector3(21.6, 0.11, -5.8), 0.0],
		[3.3, Vector3(44.9, 0.11, 3.2), 1.6], [3.9, Vector3(46.0, 0.11, 2.6), 0.0],
		[4.45, Vector3(53.6, 0.7, -2.4), 0.5], [5.2, Vector3(54.3, 0.11, -2.6), 0.0]]
	d["poses"] = [[passer, 1.75, 2.0, 2.3, View.KICK], [runner, 3.65, 3.9, 4.2, View.KICK], [def, 3.95, 4.4, 7.0, View.DIVE]]
	d["goal_at"] = 4.45
	d["decisive"] = 2.0
	d["camera"] = 7
	d["field"] = "Гол засчитан"
	d["options"] = [_option("Подтвердить гол: офсайда нет"), _option("Отменить гол: офсайд", {"goal_delta": -1})]
	d["correct"] = 1 if offside else 0
	d["explain"] = ""
	d["pair"] = [runner, last] # по их позам в момент паса считается офсайд
	d["scorer"] = runner


static func _goal_line(d: Dictionary, att: int, def: int, rng: RandomNumberGenerator) -> void:
	var goal: bool = rng.randf() < 0.5
	var depth: float = rng.randf_range(0.3, 0.55) if goal else -rng.randf_range(0.08, 0.35)
	var shooter: int = att + 9
	d["scorer"] = shooter
	var stop := Vector3(52.5 + depth, 0.55, 2.4)
	d["title"] = "ГОЛ ИЛИ НЕ ГОЛ?"
	d["note"] = "Гол — только если мяч ПОЛНОСТЬЮ пересёк линию. Используйте камеры линии ворот."
	d["actors"] = {
		shooter: [[0.0, Vector2(36, -9)], [1.5, Vector2(40, -8)], [6.0, Vector2(45, -5)]],
		def: [[0.0, Vector2(51, -0.3)], [1.6, Vector2(51.6, 0.0)], [2.3, Vector2(52.0, 1.7)], [6.0, Vector2(51.6, 1.7)]],
		def + 2: [[0.0, Vector2(43, -3)], [2.0, Vector2(46, -2)], [6.0, Vector2(49, 3)]],
	}
	d["ball"] = [[0.0, Vector3(36.7, 0.11, -9), 0.0], [1.5, Vector3(40.6, 0.11, -7.8), 0.0],
		[2.25, stop, 0.55], [3.0, Vector3(49.5, 0.11, 6.0), 0.8], [4.2, Vector3(47, 0.11, 9), 0.0]]
	d["poses"] = [[shooter, 1.25, 1.5, 1.85, View.KICK], [def, 1.75, 2.25, 4.0, View.DIVE]]
	d["decisive"] = 2.25
	d["camera"] = 10
	d["field"] = "Гола нет"
	d["options"] = [_option("Оставить: гола нет"), _option("Засчитать гол", {"goal_delta": 1})]
	d["correct"] = 1 if goal else 0
	d["explain"] = ("Мяч целиком пересёк линию." if goal else "Часть мяча оставалась над линией.")


static func _penalty(d: Dictionary, att: int, def: int, rng: RandomNumberGenerator) -> void:
	var variant: int = rng.randi_range(0, 2) # 0 — чистый подкат, 1 — фол в штрафной, 2 — фол до неё
	var cx: float = 33.0 if variant == 2 else 40.5
	var runner: int = att + 9
	var tackler: int = def + 2
	var clean: bool = variant == 0
	d["title"] = "ПАДЕНИЕ У ШТРАФНОЙ" if variant == 2 else "ПАДЕНИЕ В ШТРАФНОЙ"
	d["note"] = "Что было раньше: касание мяча или ноги соперника? Где точка контакта?"
	var contact := Vector2(cx + 1.3, 1.15) if clean else Vector2(cx + 0.15, 1.15)
	d["actors"] = {
		runner: [[0.0, Vector2(cx - 11, 0)], [2.4, Vector2(cx, 0)], [3.0, Vector2(cx + 2.0, -0.2)], [6.0, Vector2(cx + 2.4, -0.3)]],
		tackler: [[0.0, Vector2(cx - 5, 8)], [1.9, Vector2(cx, 3.2)], [2.45, contact], [6.0, contact]],
	}
	var deflect := Vector3(cx + 4.0, 0.11, -7) if clean else Vector3(cx + 7.0, 0.11, -0.6)
	d["ball"] = [[0.0, Vector3(cx - 10.3, 0.11, 0), 0.0], [2.45, Vector3(cx + 1.3, 0.11, 0), 0.0],
		[3.8, deflect, 0.0], [6.0, deflect + Vector3(0.6, 0, -0.5 if clean else 0.0), 0.0]]
	d["poses"] = [[tackler, 1.95, 2.45, 7.0, View.TACKLE], [runner, 2.55 if clean else 2.45, 3.1, 7.0, View.FALL]]
	d["faces"] = [[tackler, 1.9, Vector2(contact.x, 0)]]
	d["decisive"] = 2.45
	d["camera"] = 6
	d["field"] = "Игра продолжается"
	d["options"] = [_option("Нарушения нет"), _option("Пенальти"), _option("Штрафной удар: фол до штрафной")]
	d["correct"] = variant
	d["explain"] = ["Защитник первым сыграл в мяч, контакта с ногами не было.",
		"Защитник не достал мяч и ударил по ногам внутри штрафной.",
		"Фол был, но до линии штрафной площади."][variant]
	d["subjective"] = true


static func _handball(d: Dictionary, att: int, def: int, rng: RandomNumberGenerator) -> void:
	var foul: bool = rng.randf() < 0.5
	var shooter: int = att + 7
	var blocker: int = def + 3
	var spot := Vector2(44, -2)
	var from := Vector2(36.5, -10)
	var forward: Vector2 = (from - spot).normalized()
	var yaw: float = atan2(-forward.x, -forward.y)
	var right := Vector2(cos(yaw), -sin(yaw))
	var hit_flat: Vector2 = spot + (right * 0.66 if foul else forward * 0.24)
	var hit := Vector3(hit_flat.x, 1.50 if foul else 1.32, hit_flat.y)
	d["title"] = "ВОЗМОЖНАЯ ИГРА РУКОЙ"
	d["note"] = "Рука отведена от корпуса или мяч попал в грудь?"
	d["actors"] = {
		shooter: [[0.0, Vector2(30, -13)], [1.5, from], [6.0, Vector2(39, -9)]],
		blocker: [[0.0, Vector2(48, 2)], [1.6, spot], [6.0, spot]],
	}
	d["ball"] = [[0.0, Vector3(30.7, 0.11, -13), 0.0], [1.5, Vector3(37.1, 0.11, -9.6), 0.0],
		[1.95, hit, 0.15], [2.7, Vector3(40.5, 0.11, 2.5), 0.5], [4.5, Vector3(38, 0.11, 6), 0.0]]
	d["poses"] = [[shooter, 1.25, 1.5, 1.85, View.KICK]]
	if foul:
		d["poses"].append([blocker, 1.55, 1.9, 2.8, View.ARM_OUT])
	d["faces"] = [[blocker, 1.0, from]]
	d["decisive"] = 1.95
	d["camera"] = 6
	d["field"] = "Игра продолжается"
	d["options"] = [_option("Нарушения нет"), _option("Пенальти: игра рукой")]
	d["correct"] = 1 if foul else 0
	d["explain"] = ("Рука была отведена в сторону и увеличила площадь тела." if foul
		else "Мяч попал в корпус, рука прижата.")
	d["subjective"] = true


static func _red_card(d: Dictionary, att: int, def: int, rng: RandomNumberGenerator) -> void:
	var red: bool = rng.randf() < 0.5
	var victim: int = att + 6
	var offender: int = def + 6
	var spot := Vector2(9, -10)
	var end := spot + Vector2(1.05, 0.25) if red else spot + Vector2(0.15, 1.1)
	d["title"] = "ПРОВЕРКА НА КРАСНУЮ КАРТОЧКУ"
	d["note"] = "На какой высоте была нога защитника в момент контакта?"
	d["actors"] = {
		victim: [[0.0, spot + Vector2(-10, 0)], [2.3, spot], [2.9, spot + Vector2(0.8, -0.2)], [6.0, spot + Vector2(0.9, -0.2)]],
		offender: [[0.0, spot + Vector2(8, 3)], [1.8, spot + Vector2(2.4, 1.0)], [2.35, end], [6.0, end]],
	}
	d["ball"] = [[0.0, Vector3(spot.x - 9.3, 0.11, spot.y), 0.0], [2.35, Vector3(spot.x + 0.9, 0.11, spot.y - 0.3), 0.0],
		[3.8, Vector3(spot.x + 6, 0.11, spot.y - 2), 0.0]]
	d["poses"] = [[offender, 1.9, 2.35, 3.6 if red else 7.0, View.HIGH_FOOT if red else View.TACKLE],
		[victim, 2.35, 2.95, 7.0, View.FALL]]
	d["faces"] = [[offender, 1.8, spot]]
	d["decisive"] = 2.35
	d["camera"] = 6
	d["field"] = "Жёлтая карточка защитнику"
	d["card_to"] = offender
	d["options"] = [_option("Оставить жёлтую карточку", {"card": offender, "color": "yellow"}),
		_option("Прямая красная карточка", {"card": offender, "color": "red"})]
	d["correct"] = 1 if red else 0
	d["explain"] = ("Удар высоко поднятой ногой — грубая игра." if red else "Обычный низкий подкат без угрозы здоровью.")
	d["subjective"] = true


static func _identity(d: Dictionary, att: int, def: int, rng: RandomNumberGenerator) -> void:
	var victim: int = att + 8
	var offender: int = def + 5
	var mate: int = def + 6
	var wrong: bool = rng.randf() < 0.65
	var booked: int = mate if wrong else offender
	var spot := Vector2(14, 8)
	d["title"] = "ОШИБКА ИДЕНТИФИКАЦИИ?"
	d["note"] = "Проверьте номер игрока, который действительно совершил фол."
	d["actors"] = {
		victim: [[0.0, spot + Vector2(-9, 0)], [2.3, spot], [2.9, spot + Vector2(0.8, -0.2)], [6.0, spot + Vector2(0.9, -0.2)]],
		offender: [[0.0, spot + Vector2(3, 8)], [1.8, spot + Vector2(0.6, 3)], [2.35, spot + Vector2(0.15, 1.1)], [6.0, spot + Vector2(0.15, 1.1)]],
		mate: [[0.0, spot + Vector2(9, 4)], [2.3, spot + Vector2(3.0, 1.6)], [6.0, spot + Vector2(2.2, 1.4)]],
	}
	d["ball"] = [[0.0, Vector3(spot.x - 8.3, 0.11, spot.y), 0.0], [2.35, Vector3(spot.x + 0.9, 0.11, spot.y), 0.0],
		[3.8, Vector3(spot.x + 5, 0.11, spot.y - 1), 0.0]]
	d["poses"] = [[offender, 1.9, 2.35, 7.0, View.TACKLE], [victim, 2.35, 2.95, 7.0, View.FALL]]
	d["faces"] = [[offender, 1.8, spot]]
	d["decisive"] = 2.35
	d["camera"] = 6
	d["card_to"] = booked
	d["options"] = []
	var order: Array = [mate, offender] if rng.randf() < 0.5 else [offender, mate]
	d["number_options"] = order
	d["correct"] = order.find(offender)
	d["explain_index"] = offender
	d["field"] = "BOOKED" # подпись формируется в var_system с номером игрока
	d["explain"] = "Фол совершил другой игрок." if wrong else "Арбитр наказал именно того, кто нарушил."


static func _mirror(d: Dictionary) -> void:
	for id: int in d["actors"]:
		for key: Array in d["actors"][id]:
			key[1] = -key[1]
	for key: Array in d["ball"]:
		var p: Vector3 = key[1]
		key[1] = Vector3(-p.x, p.y, -p.z)
	for face: Array in d["faces"]:
		face[2] = -face[2]


# Удалённый игрок не участвует в эпизодах: его роль получает партнёр.
static func replace_actor(d: Dictionary, old: int, new: int) -> void:
	var actors: Dictionary = d["actors"]
	actors[new] = actors[old]
	actors.erase(old)
	for item: Array in d["poses"] + d["faces"]:
		if item[0] == old:
			item[0] = new
	for option: Dictionary in d["options"]:
		if option["card"] == old:
			option["card"] = new
	for key in ["pair"]:
		if d.has(key) and d[key].has(old):
			d[key][d[key].find(old)] = new
	for key in ["card_to", "explain_index", "scorer"]:
		if d.get(key, -1) == old:
			d[key] = new
	if d.has("number_options"):
		var numbers: Array = d["number_options"]
		if numbers.has(old):
			numbers[numbers.find(old)] = new
