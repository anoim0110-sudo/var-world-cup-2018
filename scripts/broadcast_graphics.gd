extends Control
# Итоговый эфирный кадр 1280×720: картинка камеры, переходы и телевизионная графика.

const Match := preload("res://scripts/match_controller.gd")
const COLORS: Array[Color] = [Color("#1d3f9e"), Color("#d3202a")]
const PANEL := Color(0.04, 0.07, 0.12, 0.92)

var director: Node = null
var _font: Font = ThemeDB.fallback_font


func _text(pos: Vector2, value: String, size_px: int, color: Color = Color.WHITE,
		width: float = -1.0, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(_font, pos, value, align, width, size_px, color)


func _draw() -> void:
	if director == null or not director.active:
		return
	var full := Rect2(Vector2.ZERO, size)
	_picture(full, director.air, director.air_slot, 1.0)
	var transition: Dictionary = director.transition
	if not transition.is_empty() and transition["kind"] == "mix":
		_picture(full, director.preview, 1 - director.air_slot, clampf(transition["t"], 0.0, 1.0))
	if not director.fault_of("uplink").is_empty():
		_glitch()
	if director.fault_of("graphics").is_empty():
		_overlays()
	if not transition.is_empty() and transition["kind"] == "stinger":
		_stinger(transition["t"])


func _picture(area: Rect2, source: Dictionary, slot: int, alpha: float) -> void:
	if director.signal_lost(source):
		draw_rect(area, Color(0.02, 0.02, 0.02, alpha))
		for i in range(60):
			draw_rect(Rect2(randf() * size.x, randf() * size.y, randf() * 90.0, 3.0), Color(0.5, 0.5, 0.5, 0.5 * alpha))
		_text(Vector2(0, size.y * 0.5), "НЕТ СИГНАЛА", 64, Color(1, 1, 1, alpha), size.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	draw_texture_rect(director.views[slot].get_texture(), area, false, Color(1, 1, 1, alpha))


func _glitch() -> void:
	var texture: Texture2D = director.views[director.air_slot].get_texture()
	var source_size: Vector2 = texture.get_size()
	for i in range(9):
		var y: float = randf() * (size.y - 40.0)
		var h: float = randf_range(8.0, 36.0)
		draw_texture_rect_region(texture, Rect2(randf_range(-60.0, 60.0), y, size.x, h),
			Rect2(0, y / size.y * source_size.y, source_size.x, h / size.y * source_size.y))
		draw_rect(Rect2(0, y, size.x, 2), Color(0.3, 1.0, 0.8, 0.5))


func _overlays() -> void:
	var sim: Node = director.match_sim
	if director.show_score:
		draw_rect(Rect2(32, 26, 438, 62), Color(0, 0, 0, 0.35))
		draw_rect(Rect2(36, 30, 430, 54), PANEL)
		draw_rect(Rect2(36, 30, 430, 2), Color("#54c2ff"))
		for team in range(2):
			var x: float = 36.0 + team * 230.0
			draw_rect(Rect2(x, 30, 8, 54), COLORS[team])
		_text(Vector2(56, 66), "ФРА", 28)
		_text(Vector2(130, 68), "%d : %d" % [sim.score[0], sim.score[1]], 34, Color("#ffe58a"), 110, HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(268, 66), "ХОР", 28)
		_text(Vector2(350, 66), "%02d:%02d" % [int(sim.clock) / 60, int(sim.clock) % 60], 26, Color("#9fd4ff"), 100, HORIZONTAL_ALIGNMENT_RIGHT)
	var replay: bool = director.air["replay"]
	draw_rect(Rect2(1084, 30, 160, 40), Color("#d3202a") if replay else PANEL)
	_text(Vector2(1084, 59), "● ПОВТОР" if replay else "● LIVE", 24, Color.WHITE, 160, HORIZONTAL_ALIGNMENT_CENTER)
	if director.var_system.state == 3 or director.var_system.state == 4: # ALERT, DECIDING
		draw_rect(Rect2(480, 96, 320, 48), Color("#ffd23f"))
		_text(Vector2(480, 130), "ПРОВЕРКА VAR", 28, Color("#111111"), 320, HORIZONTAL_ALIGNMENT_CENTER)
	match director.overlay:
		"lineups": _lineups()
		"stats": _stats()
	if not director.lower.is_empty() and director.overlay == "":
		var lower: Dictionary = director.lower
		# Плашка выезжает слева, держится и уезжает перед исчезновением.
		var age: float = lower.get("age", 1.0)
		var slide: float = clampf(minf(age / 0.35, lower["time"] / 0.35), 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - slide, 3.0)
		var dx: float = -(1.0 - ease_out) * 1000.0
		draw_rect(Rect2(160 + dx, 570, 960, 96), PANEL)
		draw_rect(Rect2(160 + dx, 570, 960, 4), lower["color"])
		draw_rect(Rect2(160 + dx, 570, 14, 96), lower["color"])
		_text(Vector2(200 + dx, 606), lower["title"], 24, lower["color"])
		_text(Vector2(200 + dx, 648), lower["text"], 34)


func _lineups() -> void:
	draw_rect(Rect2(160, 110, 960, 550), PANEL)
	_text(Vector2(160, 150), "СОСТАВЫ КОМАНД · ФИНАЛ 2018", 30, Color("#ffe58a"), 960, HORIZONTAL_ALIGNMENT_CENTER)
	for team in range(2):
		var x: float = 210.0 + team * 480.0
		draw_rect(Rect2(x, 176, 400, 42), COLORS[team])
		_text(Vector2(x + 14, 206), Match.TEAM_NAMES[team].to_upper(), 28)
		for k in range(11):
			var i: int = team * 11 + k
			var y: float = 256.0 + k * 36.0
			var number: int = director.match_sim.shirt[i]
			var out: bool = director.match_sim.sent_off.has(i)
			var color: Color = Color("#ff6b60") if out else Color.WHITE
			_text(Vector2(x + 10, y), str(number), 24, Color("#9fd4ff"), 40, HORIZONTAL_ALIGNMENT_RIGHT)
			_text(Vector2(x + 70, y), director.player_name(team, number) + ("  (удалён)" if out else ""), 24, color)


func _stats() -> void:
	draw_rect(Rect2(290, 110, 700, 550), PANEL)
	_text(Vector2(290, 150), "СТАТИСТИКА МАТЧА", 30, Color("#ffe58a"), 700, HORIZONTAL_ALIGNMENT_CENTER)
	draw_rect(Rect2(320, 170, 10, 34), COLORS[0])
	_text(Vector2(344, 198), "Франция", 26)
	_text(Vector2(660, 198), "Хорватия", 26, Color.WHITE, 276, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(Rect2(950, 170, 10, 34), COLORS[1])
	var total: float = director.possession[0] + director.possession[1]
	var share: int = roundi(100.0 * director.possession[0] / total)
	var rows: Array = [["Владение, %", share, 100 - share]]
	for entry: Array in director.STAT_NAMES:
		if entry[0] != "goal":
			rows.append([entry[1], director.stats[0][entry[0]], director.stats[1][entry[0]]])
	for i in range(rows.size()):
		var y: float = 250.0 + i * 44.0
		var a: float = rows[i][1]
		var b: float = rows[i][2]
		var sum: float = maxf(1.0, a + b)
		_text(Vector2(320, y), str(rows[i][1]), 28, Color.WHITE, 80)
		_text(Vector2(880, y), str(rows[i][2]), 28, Color.WHITE, 80, HORIZONTAL_ALIGNMENT_RIGHT)
		_text(Vector2(290, y - 6), rows[i][0], 22, Color("#c5d6e8"), 700, HORIZONTAL_ALIGNMENT_CENTER)
		draw_rect(Rect2(640 - 230 * a / sum, y + 6, 230 * a / sum, 5), COLORS[0].lightened(0.3))
		draw_rect(Rect2(640, y + 6, 230 * b / sum, 5), COLORS[1])


func _stinger(t: float) -> void:
	# Шторка с логотипом проезжает через экран; смена кадра скрыта под ней.
	var width: float = size.x * 1.5
	var x: float = lerpf(-width, size.x, t)
	draw_rect(Rect2(x, 0, width, size.y), Color("#0d1b2e"))
	draw_rect(Rect2(x, 0, 18, size.y), Color("#54c2ff"))
	draw_rect(Rect2(x + width - 18, 0, 18, size.y), Color("#54c2ff"))
	_text(Vector2(x, size.y * 0.5 + 20), "WORLD CUP 2018", 72, Color.WHITE, width, HORIZONTAL_ALIGNMENT_CENTER)
