extends RefCounted
# Экономика телекомпании: бюджет, источники дохода, спонсоры, журнал операций и статистика.
# Бюджет и расходы по-прежнему доступны через director (budget, spend), здесь — вся бухгалтерия.

const START_BUDGET := 1500.0
const INCOME_NAMES: Dictionary = {"rights": "Права на трансляцию", "ads": "Реклама в эфире", "sponsors": "Спонсоры",
	"highlights": "Продажа повторов", "bonus": "Премии и призы"}
const EXPENSE_NAMES: Dictionary = {"salary": "Зарплаты", "maintenance": "Содержание техники", "power": "Электроэнергия",
	"hire": "Найм", "training": "Обучение", "equipment": "Покупка и улучшение техники", "service": "Обслуживание и ремонт",
	"spares": "Запчасти", "fines": "Штрафы", "bonus": "Премии сотрудникам"}
# Каталог спонсоров. Платят за реальный показ логотипа на рекламных бортах стадиона.
const SPONSORS: Array = [
	{"name": "NORDLINE BANK", "color": "#123a73", "rate": 9.0, "goal": 12.0, "fee": 60.0, "min_rating": 45.0, "minutes": 40.0},
	{"name": "AURORA COLA", "color": "#a3122a", "rate": 8.0, "goal": 15.0, "fee": 50.0, "min_rating": 40.0, "minutes": 40.0},
	{"name": "KESTREL MOBILE", "color": "#1b6d46", "rate": 11.0, "goal": 10.0, "fee": 80.0, "min_rating": 55.0, "minutes": 35.0},
	{"name": "VOLTA ENERGY", "color": "#a55a00", "rate": 13.0, "goal": 18.0, "fee": 110.0, "min_rating": 65.0, "minutes": 35.0},
	{"name": "HALCYON AIR", "color": "#0d5c8c", "rate": 16.0, "goal": 20.0, "fee": 160.0, "min_rating": 72.0, "minutes": 30.0},
]
const LOG_LIMIT := 250

var director: Node = null
var budget: float = START_BUDGET
var income: Dictionary = {}
var expense: Dictionary = {}
var log: Array[Dictionary] = []
var history: Array[float] = []
var phase_income: Array[float] = [0.0, 0.0, 0.0, 0.0]
var phase_expense: Array[float] = [0.0, 0.0, 0.0, 0.0]
var sponsors: Array[Dictionary] = []
var spares: int = 2
var _sample_timer: float = 0.0
var _tick: float = 0.0


func setup(owner_director: Node) -> void:
	director = owner_director
	reset()


func reset() -> void:
	budget = START_BUDGET
	income.clear()
	expense.clear()
	for key in INCOME_NAMES:
		income[key] = 0.0
	for key in EXPENSE_NAMES:
		expense[key] = 0.0
	log.clear()
	history = [START_BUDGET]
	phase_income = [0.0, 0.0, 0.0, 0.0]
	phase_expense = [0.0, 0.0, 0.0, 0.0]
	spares = 2
	sponsors.clear()
	for entry in SPONSORS:
		sponsors.append({"name": entry["name"], "color": entry["color"], "rate": entry["rate"], "goal": entry["goal"],
			"fee": entry["fee"], "min_rating": entry["min_rating"], "minutes": entry["minutes"], "active": false,
			"left": 0.0, "earned": 0.0, "exposure": 0.0, "ad_index": -1})


func _stamp() -> String:
	var clock: int = int(director.match_sim.clock)
	return "%02d:%02d" % [clock / 60, clock % 60]


func _phase() -> int:
	return clampi(director.phase, 0, 3)


func add_income(category: String, amount: float, text: String) -> void:
	if amount <= 0.0:
		return
	budget += amount
	income[category] += amount
	phase_income[_phase()] += amount
	_record("in", category, amount, text)


# Возвращает false, если не хватает средств (при force списание идёт в минус).
func add_expense(category: String, amount: float, text: String, force: bool = false) -> bool:
	if amount <= 0.0:
		return true
	if budget < amount and not force:
		director.notify("Недостаточно средств (%.0f тыс. $): %s." % [amount, text])
		return false
	budget -= amount
	expense[category] += amount
	phase_expense[_phase()] += amount
	_record("out", category, amount, text)
	return true


func _record(kind: String, category: String, amount: float, text: String) -> void:
	# Мелкие регулярные начисления (раз в 5 с) сливаются в одну строку журнала.
	if not log.is_empty() and text.begins_with("~"):
		var last: Dictionary = log[log.size() - 1]
		if last["kind"] == kind and last["cat"] == category and last["text"] == text:
			last["amount"] += amount
			return
	log.append({"time": _stamp(), "kind": kind, "cat": category, "amount": amount, "text": text})
	if log.size() > LOG_LIMIT:
		log.pop_front()
	director.version += 1


func total_income() -> float:
	var total: float = 0.0
	for key in income:
		total += income[key]
	return total


func total_expense() -> float:
	var total: float = 0.0
	for key in expense:
		total += expense[key]
	return total


# ---------------- Доходы в минуту ----------------

func rights_per_minute() -> float:
	return 4.0 # фиксированный контракт на права трансляции


func ads_per_minute() -> float:
	# Реклама в эфире зависит от оценки качества, а также от того, нет ли сбоев сигнала.
	var factor: float = 0.4 if not director.faults.is_empty() else 1.0
	return (2.0 + director.rating() * 0.2) * factor


func sponsor_rate(sponsor: Dictionary) -> float:
	return sponsor["rate"] * sponsor["exposure"] if sponsor["active"] else 0.0


func sponsors_per_minute() -> float:
	var total: float = 0.0
	for sponsor in sponsors:
		total += sponsor_rate(sponsor)
	return total


func income_per_minute() -> float:
	return rights_per_minute() + ads_per_minute() + sponsors_per_minute()


func power_per_minute() -> float:
	return director.gear.power_per_minute() if director.gear != null else 0.0


func expense_per_minute() -> float:
	return director.staff.salary_per_minute() + director.maintenance_per_minute() + power_per_minute()


# ---------------- Спонсоры ----------------

func sign_sponsor(index: int) -> bool:
	var sponsor: Dictionary = sponsors[index]
	if sponsor["active"]:
		return false
	if director.rating() < sponsor["min_rating"]:
		director.notify("%s: нужна оценка трансляции не ниже %d." % [sponsor["name"], sponsor["min_rating"]])
		return false
	sponsor["active"] = true
	sponsor["left"] = sponsor["minutes"]
	add_income("sponsors", sponsor["fee"], "Подписан контракт: " + sponsor["name"])
	director.notify("Контракт со спонсором %s: +%.0f тыс. $ сразу." % [sponsor["name"], sponsor["fee"]])
	director.gear.sync_sponsor_ads()
	director.version += 1
	return true


func end_sponsor(index: int, reason: String) -> void:
	var sponsor: Dictionary = sponsors[index]
	if not sponsor["active"]:
		return
	sponsor["active"] = false
	sponsor["exposure"] = 0.0
	director.notify("Контракт %s завершён: %s." % [sponsor["name"], reason])
	director.gear.sync_sponsor_ads()
	director.version += 1


# Спонсоры платят премию за гол, если их логотип был виден.
func on_goal() -> void:
	for sponsor in sponsors:
		if sponsor["active"] and sponsor["exposure"] > 0.05:
			add_income("sponsors", sponsor["goal"], "Гол в эфире: бонус " + sponsor["name"])
			sponsor["earned"] += sponsor["goal"]


func on_replay_sold(label: String) -> void:
	add_income("highlights", 6.0, "Продажа повтора: " + label)


# ---------------- Тик ----------------

func update(delta: float) -> void:
	_sample_timer += delta
	if _sample_timer >= 20.0:
		_sample_timer = 0.0
		history.append(budget)
		if history.size() > 120:
			history.pop_front()
	var shares: Dictionary = director.gear.ad_shares()
	for sponsor in sponsors:
		sponsor["exposure"] = minf(2.0, shares.get(sponsor["name"], 0.0) * 5.0) if sponsor["active"] else 0.0
	_tick += delta
	if _tick < 5.0:
		return
	var minutes: float = _tick / 60.0
	_tick = 0.0
	add_income("rights", rights_per_minute() * minutes, "~Права на трансляцию")
	add_income("ads", ads_per_minute() * minutes, "~Реклама в эфире")
	for i in range(sponsors.size()):
		var sponsor: Dictionary = sponsors[i]
		if not sponsor["active"]:
			continue
		var pay: float = sponsor_rate(sponsor) * minutes
		if pay > 0.0:
			add_income("sponsors", pay, "~Показ логотипа: " + sponsor["name"])
			sponsor["earned"] += pay
		sponsor["left"] -= minutes
		if sponsor["left"] <= 0.0:
			end_sponsor(i, "срок истёк")
		elif director.rating() < sponsor["min_rating"] - 15.0:
			end_sponsor(i, "качество эфира ниже требований")
			add_expense("fines", sponsor["fee"] * 0.25, "Штраф спонсору " + sponsor["name"], true)
	add_expense("salary", director.staff.salary_per_minute() * minutes, "~Зарплаты", true)
	add_expense("maintenance", director.maintenance_per_minute() * minutes, "~Содержание техники", true)
	add_expense("power", power_per_minute() * minutes, "~Электроэнергия", true)
	if not director.faults.is_empty():
		add_expense("fines", 0.6 * minutes * director.faults.size(), "~Штраф за простой эфира", true)
	director.version += 1


# ---------------- Сохранение ----------------

func to_save() -> Dictionary:
	return {"budget": budget, "income": income, "expense": expense, "spares": spares,
		"sponsors": sponsors.map(func(s: Dictionary) -> Dictionary:
			return {"active": s["active"], "left": s["left"], "earned": s["earned"]}),
		"history": history, "log": log.slice(-60)}


func from_save(data: Dictionary) -> void:
	budget = float(data.get("budget", budget))
	spares = int(data.get("spares", spares))
	for key in data.get("income", {}):
		income[key] = float(data["income"][key])
	for key in data.get("expense", {}):
		if expense.has(key):
			expense[key] = float(data["expense"][key])
	var saved: Array = data.get("sponsors", [])
	for i in range(mini(saved.size(), sponsors.size())):
		sponsors[i]["active"] = bool(saved[i]["active"])
		sponsors[i]["left"] = float(saved[i]["left"])
		sponsors[i]["earned"] = float(saved[i]["earned"])
	var saved_history: Array = data.get("history", [])
	if not saved_history.is_empty():
		history.clear()
		for value in saved_history:
			history.append(float(value))
	var saved_log: Array = data.get("log", [])
	log.clear()
	for entry in saved_log:
		log.append(entry)
