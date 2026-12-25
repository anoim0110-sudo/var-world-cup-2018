extends Control
# Пульт оператора: камеры, повтор, офсайдные линии, рекомендация арбитру.

signal closed

const VarSystem := preload("res://scripts/var_system.gd")
const Cameras := preload("res://scripts/camera_manager.gd")

var var_system: VarSystem = null
var cameras: Cameras = null
var lines: Array[MeshInstance3D] = []
var _picture: TextureRect = null
var _timeline: HSlider = null
var _info: Label = null
var _title: Label = null
var _time_label: Label = null
var _decisions: VBoxContainer = null
var _play_button: Button = null
var _camera_buttons: Array[Button] = []
var _speed_buttons: Array[Button] = []
var _placing: int = -1
var _quad: GridContainer = null
var _quad_button: Button = null
var _marks: Control = null
var _distance: Label = null
var _saved_box: VBoxContainer = null
var _dragging: bool = false
var _share_label: Label = null
var _history_box: VBoxContainer = null
var _match_info: Label = null
var _status: Label = null
var _status_match: Label = null
var _marks_ready: bool = false


func build(system: VarSystem, manager: Cameras, stadium: Node3D) -> void:
	var_system = system
	cameras = manager
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = _make_theme()
	var background := ColorRect.new()
	background.color = Color("#0b121b")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)
	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 16)
	margin.add_child(root)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 210
	root.add_child(left)
	_heading(left, "КАМЕРЫ")
	for i in range(Cameras.NAMES.size()):
		var button := _button(left, "%d  %s" % [(i + 1) % 10, Cameras.NAMES[i]] if i < 10 else "    " + Cameras.NAMES[i],
			select_camera.bind(i))
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_camera_buttons.append(button)

	var centre := VBoxContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(centre)
	var bar := HBoxContainer.new()
	centre.add_child(bar)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 18)
	bar.add_child(_status)
	_status_match = Label.new()
	_status_match.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_match.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_match.add_theme_color_override("font_color", Color("#9fb6cc"))
	bar.add_child(_status_match)
	_title = _heading(centre, "")
	_picture = TextureRect.new()
	_picture.texture = cameras.program.get_texture()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_picture.gui_input.connect(_on_picture_input)
	centre.add_child(_picture)
	_quad = GridContainer.new()
	_quad.columns = 2
	_quad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_quad.visible = false
	centre.add_child(_quad)
	for i in range(4):
		var cell := TextureRect.new()
		cell.texture = cameras.quad_views[i].get_texture()
		cell.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cell.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cell.gui_input.connect(_on_cell_input.bind(i))
		_quad.add_child(cell)
	_marks = Control.new()
	_marks.custom_minimum_size.y = 10
	_marks.draw.connect(_draw_marks)
	centre.add_child(_marks)
	_timeline = HSlider.new()
	_timeline.step = 0.001
	_timeline.focus_mode = Control.FOCUS_NONE
	_timeline.value_changed.connect(func(v: float) -> void:
		var_system.replay.playing = false
		var_system.replay.seek(v))
	centre.add_child(_timeline)
	var transport := HBoxContainer.new()
	centre.add_child(transport)
	_button(transport, "⏮ В начало", func() -> void: var_system.replay.seek(0.0))
	_button(transport, "-1 с", func() -> void: var_system.replay.step(-30))
	_button(transport, "◀ Кадр", func() -> void: var_system.replay.step(-1))
	_play_button = _button(transport, "▶ Пуск", toggle_play)
	_button(transport, "Кадр ▶", func() -> void: var_system.replay.step(1))
	_button(transport, "+1 с", func() -> void: var_system.replay.step(30))
	_button(transport, "−5", func() -> void: var_system.replay.step(-5))
	_button(transport, "+5", func() -> void: var_system.replay.step(5))
	for value: float in [1.0, 0.5, 0.25, 0.1]:
		var button := _button(transport, "×%s" % str(value), func() -> void: var_system.replay.speed = value)
		button.toggle_mode = true
		button.set_meta("speed", value)
		_speed_buttons.append(button)
	var fast := _button(transport, "×2", func() -> void: var_system.replay.speed = 2.0)
	fast.toggle_mode = true
	fast.set_meta("speed", 2.0)
	_speed_buttons.append(fast)
	_time_label = Label.new()
	transport.add_child(_time_label)
	var extra := HBoxContainer.new()
	centre.add_child(extra)
	_quad_button = _button(extra, "▦ 4 камеры (Q)", toggle_quad)
	_quad_button.toggle_mode = true
	_button(extra, "📌 Отметить кадр (M)", func() -> void: var_system.replay.add_mark())
	_button(extra, "К следующей отметке (.)", func() -> void: var_system.replay.next_mark())
	_button(extra, "A", func() -> void: var_system.replay.loop_a = var_system.replay.time)
	_button(extra, "B", func() -> void: var_system.replay.loop_b = var_system.replay.time)
	_button(extra, "Сброс A–B", func() -> void:
		var_system.replay.loop_a = -1.0
		var_system.replay.loop_b = -1.0)
	var tip := Label.new()
	tip.text = "  ПКМ + мышь — сдвиг кадра"
	tip.add_theme_color_override("font_color", Color("#8b9bab"))
	extra.add_child(tip)

	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 420
	root.add_child(right)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(tabs)
	# --- Эпизод: описание и связь с арбитром ---
	var episode := VBoxContainer.new()
	episode.name = "Эпизод"
	tabs.add_child(episode)
	_heading(episode, "ПРОВЕРКА ЭПИЗОДА")
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size.x = 400
	episode.add_child(_info)
	_heading(episode, "СВЯЗЬ С АРБИТРОМ")
	_decisions = VBoxContainer.new()
	episode.add_child(_decisions)
	# --- Линии ---
	var tools := VBoxContainer.new()
	tools.name = "Линии"
	tabs.add_child(tools)
	_heading(tools, "ОФСАЙДНЫЕ ЛИНИИ")
	_button(tools, "Линия защитника (синяя): клик по полю", func() -> void: _placing = 0)
	_button(tools, "Линия нападающего (красная): клик по полю", func() -> void: _placing = 1)
	for i in range(2):
		var row := HBoxContainer.new()
		tools.add_child(row)
		var name_label := Label.new()
		name_label.text = "Синяя  " if i == 0 else "Красная"
		name_label.custom_minimum_size.x = 80
		row.add_child(name_label)
		for step: float in [-0.2, -0.05, 0.05, 0.2]:
			var nudge := _button(row, "%+d см" % roundi(step * 100.0), nudge_line.bind(i, step))
			nudge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_distance = Label.new()
	tools.add_child(_distance)
	_button(tools, "Убрать линии", hide_lines)
	_heading(tools, "ИЗОБРАЖЕНИЕ")
	_button(tools, "Приблизить (+ / колесо)", func() -> void: change_zoom(1.25))
	_button(tools, "Отдалить (−)", func() -> void: change_zoom(0.8))
	_button(tools, "Сбросить сдвиг кадра", func() -> void: cameras.pan = Vector2.ZERO)
	# --- Моменты и передача в эфир ---
	var moments := VBoxContainer.new()
	moments.name = "Моменты"
	tabs.add_child(moments)
	_heading(moments, "ЗАФИКСИРОВАННЫЕ МОМЕНТЫ")
	_saved_box = VBoxContainer.new()
	moments.add_child(_saved_box)
	_heading(moments, "BROADCAST")
	_button(moments, "📡 Передать текущий повтор в эфир", _share_current)
	_share_label = Label.new()
	_share_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_share_label.add_theme_color_override("font_color", Color("#8b9bab"))
	moments.add_child(_share_label)
	# --- История решений ---
	var history := VBoxContainer.new()
	history.name = "История"
	tabs.add_child(history)
	_heading(history, "ИСТОРИЯ РЕШЕНИЙ")
	_history_box = VBoxContainer.new()
	history.add_child(_history_box)
	# --- Матч ---
	var match_page := VBoxContainer.new()
	match_page.name = "Матч"
	tabs.add_child(match_page)
	_heading(match_page, "ИНФОРМАЦИЯ О МАТЧЕ")
	_match_info = Label.new()
	_match_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_match_info.custom_minimum_size.x = 400
	match_page.add_child(_match_info)
	_button(right, "Встать из-за пульта (E)", close)

	for color: Color in [Color(0.1, 0.45, 1.0, 0.85), Color(1.0, 0.15, 0.15, 0.85)]:
		var line := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.09, 0.02, 68.0)
		line.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		line.material_override = material
		line.layers = Cameras.LINES_MASK
		line.visible = false
		stadium.add_child(line)
		lines.append(line)
	visible = false
	# Эпизод мог начаться, пока оператор уже сидел за пультом.
	var_system.alert_started.connect(func() -> void:
		if visible:
			open())


func _make_theme() -> Theme:
	var result := Theme.new()
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = {"normal": Color("#18222f"), "hover": Color("#243448"), "pressed": Color("#1f5d8f"), "focus": Color("#18222f")}[state]
		box.set_corner_radius_all(4)
		box.set_content_margin_all(6)
		box.set_border_width_all(1)
		box.border_color = Color("#2b3b4f")
		result.set_stylebox(state, "Button", box)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#101923")
	panel.set_corner_radius_all(4)
	panel.set_content_margin_all(10)
	result.set_stylebox("panel", "TabContainer", panel)
	var selected := StyleBoxFlat.new()
	selected.bg_color = Color("#1f5d8f")
	selected.set_corner_radius_all(4)
	selected.set_content_margin_all(6)
	result.set_stylebox("tab_selected", "TabContainer", selected)
	var idle := StyleBoxFlat.new()
	idle.bg_color = Color("#18222f")
	idle.set_corner_radius_all(4)
	idle.set_content_margin_all(6)
	result.set_stylebox("tab_unselected", "TabContainer", idle)
	result.set_stylebox("tab_hovered", "TabContainer", idle)
	result.set_color("font_selected_color", "TabContainer", Color.WHITE)
	result.set_color("font_unselected_color", "TabContainer", Color("#9fb6cc"))
	result.set_font_size("font_size", "Button", 14)
	return result


func _share_current() -> void:
	var label: String = "Ручная передача %d'" % (int(var_system.match_sim.clock / 60.0) + 1)
	if var_system.state == VarSystem.State.ALERT:
		label = "VAR (в процессе): " + var_system.incident["title"].capitalize()
	if var_system.share_clip(label):
		_share_label.text = "Передано в Broadcast: " + label
	else:
		_share_label.text = "Нечего передавать: откройте повтор эпизода (клип короче 1 секунды или уже передан)."


func _refresh_side() -> void:
	var m = var_system.match_sim
	var lines_text: Array[String] = []
	for item in var_system.history:
		lines_text.append("%d'  %s → %s  [%s, %d с]" % [item["minute"], item["title"].capitalize(), item["decision"],
			"верно" if item["correct"] else "ошибка", item["seconds"]])
	if _history_box.get_child_count() != var_system.history.size():
		for child in _history_box.get_children():
			child.queue_free()
		if lines_text.is_empty():
			var empty := Label.new()
			empty.text = "Решений пока не было."
			_history_box.add_child(empty)
		for text in lines_text:
			var row := Label.new()
			row.text = text
			row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.custom_minimum_size.x = 400
			_history_box.add_child(row)
	var half_text: String = "перерыв" if m._break > 0.0 else "%d-й тайм" % m.half
	_match_info.text = "%s %d : %d %s\nВремя: %02d:%02d · %s\nПроверок VAR: %d · верных: %d\nПередано в Broadcast: %d клип(ов)" % [
		m.TEAM_NAMES[0], m.score[0], m.score[1], m.TEAM_NAMES[1], int(m.clock / 60.0), int(m.clock) % 60, half_text,
		var_system.total_count, var_system.correct_count, var_system.shared_clips.size()]


func _heading(parent: Node, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color("#54c2ff"))
	label.add_theme_font_size_override("font_size", 22)
	parent.add_child(label)
	return label


func _button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func open() -> void:
	visible = true
	cameras.set_program_open(true)
	var_system.reviewing = true
	var checking: bool = var_system.state == VarSystem.State.ALERT
	if not checking and not var_system.free_review:
		var_system.start_free_review()
	_fill_saved()
	for child in _decisions.get_children():
		child.queue_free()
	if checking:
		var data: Dictionary = var_system.incident
		_title.text = data["title"]
		_info.text = "Решение на поле: %s\n\n%s\nРекомендуемая камера: %s" % [
			data["field"], data["note"], Cameras.NAMES[data["camera"]]]
		for i in range(data["options"].size()):
			_button(_decisions, data["options"][i]["text"], _submit.bind(i))
		select_camera(data["camera"])
	else:
		_title.text = "ПОВТОР ПОСЛЕДНИХ СЕКУНД" if var_system.free_review else "ПРЯМОЙ ЭФИР"
		_info.text = "Спорных эпизодов сейчас нет. Уведомление появится, когда арбитр запросит проверку."
		select_camera(cameras.program_index)


func close() -> void:
	if not visible:
		return
	visible = false
	_placing = -1
	_dragging = false
	_show_quad(false)
	hide_lines()
	cameras.set_program_open(false)
	var_system.end_review()
	closed.emit()


func _submit(choice: int) -> void:
	var_system.submit(choice)
	close()


func _fill_saved() -> void:
	for child in _saved_box.get_children():
		child.queue_free()
	if var_system.state != VarSystem.State.PLAY or var_system.saved.is_empty():
		var label := Label.new()
		label.text = "M в комнате — сохранить последние 15 секунд."
		label.add_theme_color_override("font_color", Color("#8b9bab"))
		_saved_box.add_child(label)
		return
	for i in range(var_system.saved.size()):
		_button(_saved_box, "▶ " + var_system.saved[i]["label"], func() -> void:
			var_system.end_review()
			var_system.reviewing = true
			var_system.start_free_review(i)
			_title.text = "ЗАФИКСИРОВАННЫЙ МОМЕНТ")


func toggle_quad() -> void:
	_show_quad(not cameras.quad_open)


func _show_quad(on: bool) -> void:
	cameras.set_quad(on)
	_quad.visible = on
	_picture.visible = not on
	_quad_button.button_pressed = on


func _on_cell_input(event: InputEvent, cell: int) -> void:
	if event is InputEventMouseButton and event.pressed:
		var click: InputEventMouseButton = event
		if click.button_index == MOUSE_BUTTON_LEFT:
			select_camera(cameras.quad_indices[cell])
			_show_quad(false)


func _draw_marks() -> void:
	var replay := var_system.replay
	if replay.duration() <= 0.0:
		return
	for mark in replay.marks:
		var x: float = mark / replay.duration() * _marks.size.x
		_marks.draw_rect(Rect2(x - 2.0, 0.0, 4.0, 10.0), Color("#ffd23f"))


func nudge_line(index: int, step: float) -> void:
	if lines[index].visible:
		# «+» всегда в сторону атаки (к воротам, которые ближе к линии).
		place_line(index, lines[index].position.x + step * (1.0 if lines[index].position.x >= 0.0 else -1.0))


func select_camera(index: int) -> void:
	if cameras.quad_open:
		_show_quad(false)
	cameras.set_program(index)
	for i in range(_camera_buttons.size()):
		_camera_buttons[i].button_pressed = i == index


func change_zoom(factor: float) -> void:
	cameras.zoom = clampf(cameras.zoom * factor, 0.6, 5.0)


func toggle_play() -> void:
	var replay := var_system.replay
	if not replay.playing and replay.time >= replay.duration() - 0.02:
		replay.seek(0.0)
	replay.playing = not replay.playing


func hide_lines() -> void:
	for line in lines:
		line.visible = false
	cameras.line_x = INF


func place_line(index: int, x: float) -> void:
	lines[index].position = Vector3(clampf(x, -52.5, 52.5), 0.03 + index * 0.005, 0)
	lines[index].visible = true
	cameras.line_x = lines[index].position.x


func _on_picture_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _dragging:
		var motion: InputEventMouseMotion = event
		cameras.pan_by(-motion.relative * 0.06 / cameras.zoom)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_dragging = event.pressed
		if event.double_click:
			cameras.pan = Vector2.ZERO
		return
	if not (event is InputEventMouseButton and event.pressed):
		return
	var click: InputEventMouseButton = event
	if click.button_index == MOUSE_BUTTON_WHEEL_UP:
		change_zoom(1.15)
	elif click.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		change_zoom(1.0 / 1.15)
	elif click.button_index == MOUSE_BUTTON_LEFT and _placing >= 0:
		var shown: Vector2 = Vector2(cameras.program.size)
		var factor: float = minf(_picture.size.x / shown.x, _picture.size.y / shown.y)
		var pixel: Vector2 = (click.position - (_picture.size - shown * factor) * 0.5) / factor
		if not Rect2(Vector2.ZERO, shown).has_point(pixel):
			return
		var point: Vector3 = cameras.ground_point(pixel)
		if point != Vector3.INF:
			place_line(_placing, point.x)
			_placing = -1


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed():
		return
	var key: InputEventKey = event
	var code: Key = key.physical_keycode
	if code == KEY_SPACE:
		toggle_play()
	elif code == KEY_LEFT:
		var_system.replay.step(-1)
	elif code == KEY_RIGHT:
		var_system.replay.step(1)
	elif code == KEY_EQUAL or code == KEY_KP_ADD:
		change_zoom(1.25)
	elif code == KEY_MINUS or code == KEY_KP_SUBTRACT:
		change_zoom(0.8)
	elif code == KEY_Q:
		toggle_quad()
	elif code == KEY_M:
		var_system.replay.add_mark()
	elif code == KEY_PERIOD:
		var_system.replay.next_mark()
	elif code >= KEY_1 and code <= KEY_9:
		select_camera(code - KEY_1)
	elif code == KEY_0:
		select_camera(9)
	else:
		return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not visible:
		return
	var replay := var_system.replay
	var has_clip: bool = var_system.free_review or var_system.state == VarSystem.State.ALERT
	_timeline.editable = has_clip
	if has_clip:
		_timeline.max_value = replay.duration()
		_timeline.set_value_no_signal(replay.time)
		_time_label.text = "  %.2f / %.2f с · кадр %d" % [replay.time, replay.duration(), roundi(replay.time * 30.0)]
	else:
		_time_label.text = "  LIVE"
	_marks.queue_redraw()
	var checking: bool = var_system.state == VarSystem.State.ALERT
	_status.text = "● ПРОВЕРКА VAR" if checking else ("● СВОБОДНЫЙ ПОВТОР" if var_system.free_review else "● ПРЯМОЙ ЭФИР")
	_status.add_theme_color_override("font_color", Color("#ff5a4d") if checking else (Color("#ffd23f") if var_system.free_review else Color("#35d17b")))
	var mm = var_system.match_sim
	_status_match.text = "%s %d : %d %s   %02d:%02d   VAR %d/%d" % [mm.TEAM_NAMES[0], mm.score[0], mm.score[1], mm.TEAM_NAMES[1],
		int(mm.clock / 60.0), int(mm.clock) % 60, var_system.correct_count, var_system.total_count]
	_refresh_side()
	_distance.text = "" if not (lines[0].visible and lines[1].visible) else \
		"Между линиями: %d см" % roundi(absf(lines[0].position.x - lines[1].position.x) * 100.0)
	_play_button.text = "⏸ Пауза" if replay.playing else "▶ Пуск"
	for button in _speed_buttons:
		button.button_pressed = is_equal_approx(replay.speed, button.get_meta("speed"))
