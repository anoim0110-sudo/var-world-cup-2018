extends Control
# Центр управления телепроизводством: превью и эфир, микшер, 10 отделов
# (режиссура, камеры, повторы, графика, звук, персонал, статистика, техотдел,
# планирование, финансы), приказы, очередь утверждений и журнал событий.

signal closed

const Cameras := preload("res://scripts/camera_manager.gd")
const Staff := preload("res://scripts/broadcast_staff.gd")

const BG := Color("#0a0f16")
const PANEL := Color("#121a25")
const ACCENT := Color("#54c2ff")
const GOOD := Color("#9fe8b0")
const WARN := Color("#ffd76a")
const BAD := Color("#ff8a80")
const TABS: Array[String] = ["Режиссёр", "Камеры", "Повторы", "Графика", "Звук", "Свет", "LED", "Сцена", "Персонал",
	"Статистика", "Финансы", "Техподдержка"]
# Отдел вкладки → сотрудник (или -1).
const TAB_ROLE: Array[int] = [0, 1, 2, 3, 6, 7, 7, 7, -1, 4, -1, 5]
const ORDER_COLORS: Dictionary = {"queued": Color("#9fb6cc"), "running": Color("#54c2ff"), "done": Color("#9fe8b0"),
	"error": Color("#ff8a80"), "failed": Color("#ff8a80"), "expired": Color("#ffb26b"), "cancelled": Color("#6f8296")}
const ORDER_STATUS: Dictionary = {"queued": "в очереди", "running": "выполняется", "done": "готово", "error": "ошибка",
	"failed": "сорван", "expired": "просрочен", "cancelled": "отменён"}

var director: Node = null
var _tabs: TabContainer = null
var _pages: Array[VBoxContainer] = []
var _page_version: Array[int] = []
var _preview: TextureRect = null
var _air: TextureRect = null
var _preview_label: Label = null
var _air_label: Label = null
var _prev_frame: StyleBoxFlat = null
var _air_frame: StyleBoxFlat = null
var _status: Label = null
var _meters: Label = null
var _money: Label = null
var _alarm: Label = null
var _queue: VBoxContainer = null
var _events: Label = null
var _thumbs: Array[Button] = []
var _control_air: bool = true
var _control_button: Button = null
var _version: int = -1
var _staff_version: int = -1
var _queue_version: int = -1
var _timer: float = 0.0
var _clock: float = 0.0
var _stats_label: Label = null
var _replay_label: Label = null
var _fault_labels: Dictionary = {}
var _popup_open: int = 0
var _sel: Dictionary = {} # выбранные в форме приказа параметры, чтобы не терялись при обновлении


func build(broadcast_director: Node) -> void:
	director = broadcast_director
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	visible = false
	var theme_data := Theme.new()
	theme_data.default_font_size = 16
	for state: Array in [["normal", "#1b2634"], ["hover", "#26374c"], ["pressed", "#155e86"], ["disabled", "#141b24"]]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(state[1])
		box.set_corner_radius_all(4)
		box.set_content_margin_all(5)
		theme_data.set_stylebox(state[0], "Button", box)
		theme_data.set_stylebox(state[0], "OptionButton", box)
		theme_data.set_stylebox(state[0], "MenuButton", box)
	var panel := StyleBoxFlat.new()
	panel.bg_color = PANEL
	panel.set_content_margin_all(9)
	panel.set_corner_radius_all(6)
	panel.border_color = Color("#1f2d3d")
	panel.set_border_width_all(1)
	theme_data.set_stylebox("panel", "PanelContainer", panel)
	theme_data.set_stylebox("panel", "TabContainer", panel)
	theme = theme_data
	var back := ColorRect.new()
	back.color = BG
	back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(back)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	margin.add_child(root)
	_build_top(root)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	root.add_child(body)
	_build_left(body)
	_tabs = TabContainer.new()
	_tabs.custom_minimum_size.x = 780
	_tabs.add_theme_font_size_override("font_size", 12)
	_tabs.tab_focus_mode = FOCUS_NONE
	body.add_child(_tabs)
	for title in TABS:
		var scroll := ScrollContainer.new()
		scroll.name = title
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_tabs.add_child(scroll)
		var page := VBoxContainer.new()
		page.size_flags_horizontal = SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", 6)
		scroll.add_child(page)
		_pages.append(page)
		_page_version.append(-1)
	_tabs.tab_changed.connect(_on_tab_changed)


func _on_tab_changed(index: int) -> void:
	_rebuild_page(index)
	# Короткое появление страницы.
	var page: Node = _tabs.get_child(index)
	page.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(page, "modulate:a", 1.0, 0.18)


func _label(parent: Node, text: String, size_px: int = 16, color: Color = Color("#dce7f3")) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _wrap(label: Label) -> Label:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 100
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	return label


func _button(parent: Node, text: String, action: Callable, expand: bool = true) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = FOCUS_NONE
	if expand:
		button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _row(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	return row


func _box(parent: Node) -> VBoxContainer:
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(frame)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	frame.add_child(box)
	return box


func _bar(parent: Node, value: float, color: Color, group: String = "", role: int = -1) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(90, 12)
	bar.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	bar.max_value = 100.0
	bar.value = value
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#0b121a")
	bg.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg)
	if group != "":
		bar.add_to_group(group)
		bar.set_meta("role", role)
	parent.add_child(bar)
	return bar


func _slider(parent: Node, value: float, low: float, high: float, action: Callable) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.05
	slider.value = value
	slider.focus_mode = FOCUS_NONE
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.custom_minimum_size.x = 120
	slider.value_changed.connect(action)
	parent.add_child(slider)
	return slider


func _toggle(parent: Node, text: String, pressed: bool, action: Callable) -> Button:
	var button := Button.new()
	button.text = ("● " if pressed else "○ ") + text
	button.toggle_mode = true
	button.button_pressed = pressed
	button.focus_mode = FOCUS_NONE
	button.pressed.connect(func() -> void: action.call(not pressed))
	parent.add_child(button)
	return button


func _choice(parent: Node, items: Array, selected: int, action: Callable, locked_from: int = 9999) -> OptionButton:
	var option := OptionButton.new()
	option.focus_mode = FOCUS_NONE
	option.size_flags_horizontal = SIZE_EXPAND_FILL
	for i in range(items.size()):
		option.add_item(items[i])
		if i >= locked_from:
			option.set_item_disabled(i, true)
	option.select(clampi(selected, 0, items.size() - 1))
	option.item_selected.connect(action)
	_popup_guard(option.get_popup())
	parent.add_child(option)
	return option


func _unit_line(page: VBoxContainer, index: int) -> void:
	var unit: Dictionary = director.equipment[index]
	var row := _row(page)
	_label(row, "%s · ур.%d · состояние" % [director.EQUIP_NAMES[index], unit["level"]], 13, Color("#9fb6cc"))
	_bar(row, unit["condition"], GOOD if unit["condition"] > 50.0 else BAD)


func _popup_guard(popup: PopupMenu) -> void:
	# Пока открыто выпадающее меню, страницы не пересобираются.
	popup.about_to_popup.connect(func() -> void: _popup_open += 1)
	popup.popup_hide.connect(func() -> void: _popup_open = maxi(0, _popup_open - 1))


func _build_top(root: VBoxContainer) -> void:
	var top := _row(root)
	top.add_theme_constant_override("separation", 20)
	_label(top, "BROADCAST CONTROL CENTER", 24, ACCENT)
	_status = _label(top, "", 18)
	_money = _label(top, "", 18, WARN)
	_alarm = _label(top, "", 18, BAD)
	_meters = _label(top, "", 15, GOOD)
	_meters.size_flags_horizontal = SIZE_EXPAND_FILL
	_meters.clip_text = true
	_button(top, "Всё вручную", func() -> void: director.staff.cancel_all(), false)
	_button(top, "Встать (E)", close, false)


func _monitor(parent: Node, title: String, color: Color) -> Array:
	var box := VBoxContainer.new()
	parent.add_child(box)
	var label := _label(box, title, 17, color)
	var frame := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color.BLACK
	style.border_color = color
	style.set_border_width_all(4)
	style.set_corner_radius_all(3)
	style.set_content_margin_all(0)
	frame.add_theme_stylebox_override("panel", style)
	box.add_child(frame)
	var picture := TextureRect.new()
	picture.custom_minimum_size = Vector2(480, 270)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.add_child(picture)
	return [picture, label, style]


func _build_left(body: HBoxContainer) -> void:
	var left := VBoxContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)
	var screens := _row(left)
	screens.add_theme_constant_override("separation", 10)
	var a: Array = _monitor(screens, "ПРЕВЬЮ — следующий кадр", Color("#32d17b"))
	_preview = a[0]
	_preview_label = a[1]
	_prev_frame = a[2]
	var b: Array = _monitor(screens, "ЭФИР", Color("#ff5a4d"))
	_air = b[0]
	_air_label = b[1]
	_air_frame = b[2]
	var mixer := _row(left)
	_button(mixer, "CUT (пробел)", func() -> void: director.take("cut"))
	_button(mixer, "MIX (Enter)", func() -> void: director.take("mix"))
	_button(mixer, "STINGER (T)", func() -> void: director.take("stinger"))
	_button(mixer, "ПРЯМОЙ ЭФИР (L)", func() -> void: director.go_live("stinger"))
	_button(mixer, "Момент (M)", func() -> void: director.save_moment())
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	left.add_child(grid)
	for i in range(Cameras.NAMES.size()):
		var button := _button(grid, "%d  %s" % [i + 1, Cameras.NAMES[i]], director.set_preview.bind(i))
		button.icon = director.cameras.feeds[i].get_texture()
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.custom_minimum_size = Vector2(150, 105)
		button.add_theme_font_size_override("font_size", 13)
		button.clip_text = true
		_thumbs.append(button)
	var bottom := _row(left)
	bottom.size_flags_vertical = SIZE_EXPAND_FILL
	bottom.add_theme_constant_override("separation", 10)
	for title in ["ОЧЕРЕДЬ: УТВЕРЖДЕНИЕ И ПРИКАЗЫ", "ИСТОРИЯ СОБЫТИЙ"]:
		var frame := PanelContainer.new()
		frame.size_flags_horizontal = SIZE_EXPAND_FILL
		bottom.add_child(frame)
		var box := VBoxContainer.new()
		frame.add_child(box)
		_label(box, title, 14, ACCENT)
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		box.add_child(scroll)
		if title == "ИСТОРИЯ СОБЫТИЙ":
			_events = _label(scroll, "", 14, Color("#c5d6e8"))
			_events.size_flags_horizontal = SIZE_EXPAND_FILL
			_events.clip_text = true
		else:
			_queue = VBoxContainer.new()
			_queue.size_flags_horizontal = SIZE_EXPAND_FILL
			scroll.add_child(_queue)


func open(tab: int = 0) -> void:
	visible = true
	_tabs.current_tab = clampi(tab, 0, TABS.size() - 1)
	_version = -1
	_staff_version = -1
	_queue_version = -1
	for i in range(_page_version.size()):
		_page_version[i] = -1
	_refresh()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


# ---------------- Карточка сотрудника ----------------

func _person_menu(parent: Node, role: int) -> void:
	var staff: Staff = director.staff
	var m: Dictionary = staff.members[role]
	var menu := MenuButton.new()
	menu.text = "Заменить…" if m["hired"] else "Нанять…"
	menu.focus_mode = FOCUS_NONE
	menu.size_flags_horizontal = SIZE_EXPAND_FILL
	var popup: PopupMenu = menu.get_popup()
	popup.add_item("Штатный: %s, ур. %d — %.0f тыс. $" % [Staff.PEOPLE[role], Staff.BASE_LEVEL[role],
		Staff.hire_cost(Staff.BASE_LEVEL[role])], 100)
	for i in range(staff.candidates[role].size()):
		var c: Dictionary = staff.candidates[role][i]
		popup.add_item("%s, ур. %d — %.0f тыс. $" % [c["name"], c["level"], c["cost"]], i)
	popup.id_pressed.connect(func(id: int) -> void: staff.hire(role, -1 if id == 100 else id))
	_popup_guard(popup)
	parent.add_child(menu)


func _staff_card(page: VBoxContainer, role: int) -> void:
	var staff: Staff = director.staff
	var m: Dictionary = staff.members[role]
	var box := _box(page)
	var head := _row(box)
	var led := _label(head, "●", 18, GOOD if m["hired"] and not m["rest"] else (WARN if m["hired"] else Color("#566373")))
	led.add_to_group("bc_led")
	led.set_meta("role", role)
	var name_label := _label(head, "%s · %s" % [Staff.ROLES[role], m["name"] if m["hired"] else "вакансия"], 17, Color.WHITE)
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	name_label.clip_text = true
	if not m["hired"]:
		_label(box, "Должность свободна. Выберите сотрудника:", 14, Color("#9fb6cc"))
		_person_menu(box, role)
		return
	_label(head, "%s  ×%.2f" % ["★".repeat(m["level"]) + "☆".repeat(5 - m["level"]), staff.speed(role)], 15, WARN)
	var seat: Array = ["Рабочее место: %s" % director.get_meta("seat_names", ["", "", "", "", "", "", ""])[role]]
	_label(box, seat[0], 13, Color("#7f93a8"))
	var status := _label(box, "Статус: " + m["status"], 14, GOOD)
	status.clip_text = true
	status.set_meta("role", role)
	status.add_to_group("broadcast_status")
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	box.add_child(grid)
	_label(grid, "Усталость", 13, Color("#9fb6cc"))
	_bar(grid, m["fatigue"], WARN, "bc_fatigue", role)
	_label(grid, "Загрузка", 13, Color("#9fb6cc"))
	_bar(grid, m["load"], ACCENT, "bc_load", role)
	_label(grid, "Опыт", 13, Color("#9fb6cc"))
	_bar(grid, m["xp"] * 10.0, GOOD)
	_label(grid, "Точность", 13, Color("#9fb6cc"))
	_bar(grid, staff.accuracy(role) * 100.0, GOOD, "bc_accuracy", role)
	var task_name: String = "нет"
	for entry: Array in Staff.TASKS[role]:
		if entry[0] == m["task"]:
			task_name = entry[1]
	_wrap(_label(box, "Дежурная задача: %s" % task_name, 13, Color("#c5d6e8")))
	for task: Array in Staff.TASKS[role]:
		var button := _button(box, ("● " if m["task"] == task[0] else "○ ") + task[1],
			func() -> void: staff.assign(role, task[0]))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var row := _row(box)
	_button(row, ("● " if m["mode"] == "approve" else "○ ") + "Я утверждаю", func() -> void: staff.set_mode(role, "approve"))
	_button(row, ("● " if m["mode"] == "auto" else "○ ") + "Авто", func() -> void: staff.set_mode(role, "auto"))
	_button(row, "Забрать всё", func() -> void: staff.cancel(role), false)
	var pay_row := _row(box)
	_label(pay_row, "Ставка ×%.1f (%.1f тыс. $/мин)" % [m["pay"], Staff.SALARY[role] * m["level"] * 0.1 * m["pay"]], 13, WARN)
	_button(pay_row, "−", func() -> void: staff.set_pay(role, m["pay"] - 0.1), false)
	_button(pay_row, "+", func() -> void: staff.set_pay(role, m["pay"] + 0.1), false)
	_button(pay_row, "Премия (25)", func() -> void: staff.bonus(role))
	var row2 := _row(box)
	var train := _button(row2, "Обучить (50 тыс. $)", func() -> void: staff.train(role))
	train.disabled = m["level"] >= 5 or m["training"] > 0.0
	_person_menu(row2, role)
	_button(row2, "Уволить", func() -> void: staff.dismiss(role), false)
	var history: Array = m["history"].slice(-4)
	history.reverse()
	if not history.is_empty():
		_wrap(_label(box, "Журнал:\n" + "\n".join(history), 12, Color("#7f93a8")))


# ---------------- Приказы ----------------

func _order_text(o: Dictionary) -> String:
	var line: String = "%s — %s" % [o["text"], ORDER_STATUS[o["status"]]]
	if o["status"] == "queued":
		line += " (срок %d с, %s)" % [int(maxf(0.0, o["deadline"])), Staff.PRIORITY_NAMES[o["priority"]].to_lower()]
	elif o["status"] == "running":
		line += " %d%%" % int(100.0 * (1.0 - o["time"] / maxf(0.01, o["total"])))
	elif o["result"] != "":
		line += ": " + o["result"]
	return line


func _order_form(page: VBoxContainer, role: int) -> void:
	var staff: Staff = director.staff
	var m: Dictionary = staff.members[role]
	var box := _box(page)
	_label(box, "ПРИКАЗЫ ОТДЕЛУ", 14, ACCENT)
	if not m["hired"]:
		_label(box, "Приказы невозможны: должность не занята.", 14, Color("#9fb6cc"))
		return
	var sel: Dictionary = _sel.get(role, {"kind": 0, "arg": 0, "prio": 1})
	_sel[role] = sel
	var kinds: Array = Staff.ORDER_KINDS[role]
	sel["kind"] = clampi(sel["kind"], 0, kinds.size() - 1)
	var kind_row := _row(box)
	var kind_option := OptionButton.new()
	kind_option.focus_mode = FOCUS_NONE
	kind_option.size_flags_horizontal = SIZE_EXPAND_FILL
	for k: Array in kinds:
		kind_option.add_item(k[1])
	kind_option.select(sel["kind"])
	kind_option.item_selected.connect(func(i: int) -> void:
		sel["kind"] = i
		sel["arg"] = 0
		_page_version[_tabs.current_tab] = -1)
	_popup_guard(kind_option.get_popup())
	kind_row.add_child(kind_option)
	var arg_type: String = kinds[sel["kind"]][2]
	if arg_type != "none":
		var arg_option := OptionButton.new()
		arg_option.focus_mode = FOCUS_NONE
		arg_option.size_flags_horizontal = SIZE_EXPAND_FILL
		match arg_type:
			"cam":
				for n in Cameras.NAMES:
					arg_option.add_item(n)
			"angle":
				arg_option.add_item("Авто (лучший ракурс)")
				for n in Cameras.NAMES:
					arg_option.add_item(n)
			"level":
				for n in ["Тихо", "Умеренно", "Громко", "Максимум"]:
					arg_option.add_item(n)
			"equip":
				for n in director.EQUIP_NAMES:
					arg_option.add_item(n)
			_:
				for n in director.gear.arg_list(arg_type):
					arg_option.add_item(n)
		arg_option.select(clampi(sel["arg"] + (1 if arg_type == "angle" else 0), 0, arg_option.item_count - 1))
		arg_option.item_selected.connect(func(i: int) -> void: sel["arg"] = i - (1 if arg_type == "angle" else 0))
		_popup_guard(arg_option.get_popup())
		kind_row.add_child(arg_option)
	var send_row := _row(box)
	var prio := OptionButton.new()
	prio.focus_mode = FOCUS_NONE
	for n in Staff.PRIORITY_NAMES:
		prio.add_item("Приоритет: " + n)
	prio.select(sel["prio"])
	prio.item_selected.connect(func(i: int) -> void: sel["prio"] = i)
	_popup_guard(prio.get_popup())
	send_row.add_child(prio)
	_button(send_row, "Выдать приказ", func() -> void:
		staff.submit(role, kinds[sel["kind"]][0], sel["arg"], sel["prio"]))
	var shown: Array[Dictionary] = staff.orders_of(role, 6)
	for o in shown:
		var line := _row(box)
		var label := _label(line, _order_text(o), 13, ORDER_COLORS[o["status"]])
		label.set_meta("order", o["id"])
		label.add_to_group("bc_order")
		_wrap(label)
		if o["status"] in ["queued", "running"]:
			_button(line, "✘", func() -> void: staff.cancel_order(o["id"]), false)
	if shown.is_empty():
		_label(box, "Приказов пока не было.", 13, Color("#7f93a8"))


func _department(page: VBoxContainer, role: int) -> void:
	_staff_card(page, role)
	_order_form(page, role)


# ---------------- Вкладки ----------------

func _rebuild_page(i: int) -> void:
	var page: VBoxContainer = _pages[i]
	_page_version[i] = director.version * 7919 + director.staff.version
	_fault_labels.clear()
	_stats_label = null
	_replay_label = null
	_control_button = null
	for child in page.get_children():
		page.remove_child(child)
		child.queue_free()
	if TAB_ROLE[i] >= 0:
		if i in [6, 7]:
			_order_form(page, TAB_ROLE[i]) # карточка светооператора — на вкладке «Свет»
		else:
			_department(page, TAB_ROLE[i])
	match i:
		0: _director_page(page)
		1: _cameras_page(page)
		2: _replay_page(page)
		3: _graphics_page(page)
		4: _audio_page(page)
		5: _light_page(page)
		6: _led_page(page)
		7: _stage_page(page)
		8: _staff_page(page)
		9: _stats_page(page)
		10: _finance_page(page)
		11: _tech_page(page)


func _director_page(page: VBoxContainer) -> void:
	var box := _box(page)
	_label(box, "Пульт режиссёра", 16, ACCENT)
	var row := _row(box)
	_button(row, "Лучшая камера → превью", func() -> void: director.set_preview(director.best_live_camera()))
	_button(row, "Лучшая камера → эфир", func() -> void:
		director.set_preview(director.best_live_camera())
		director.take("cut"))
	var auto := CheckButton.new()
	auto.text = "После повтора возвращаться в эфир самому"
	auto.focus_mode = FOCUS_NONE
	auto.button_pressed = director.auto_return
	auto.toggled.connect(func(on: bool) -> void: director.auto_return = on)
	box.add_child(auto)
	var history := _box(page)
	_label(history, "ИСТОРИЯ ЭФИРА (переключения)", 14, ACCENT)
	var lines: Array = director.air_history.slice(-8)
	lines.reverse()
	_wrap(_label(history, "\n".join(lines) if not lines.is_empty() else "Переключений ещё не было.", 13, Color("#c5d6e8")))
	_plan_page(page)


func _cameras_page(page: VBoxContainer) -> void:
	var box := _box(page)
	_label(box, "Управление камерой (стрелки, +/−)", 16, ACCENT)
	_control_button = _button(box, "", func() -> void: _control_air = not _control_air)
	var row := _row(box)
	_button(row, "◀", func() -> void: director.adjust(_control_air, Vector2(-2, 0), 1.0))
	_button(row, "▲", func() -> void: director.adjust(_control_air, Vector2(0, -1.5), 1.0))
	_button(row, "▼", func() -> void: director.adjust(_control_air, Vector2(0, 1.5), 1.0))
	_button(row, "▶", func() -> void: director.adjust(_control_air, Vector2(2, 0), 1.0))
	var second := _row(box)
	_button(second, "Крупнее", func() -> void: director.adjust(_control_air, Vector2.ZERO, 1.15))
	_button(second, "Шире", func() -> void: director.adjust(_control_air, Vector2.ZERO, 1.0 / 1.15))
	_button(second, "Держать кадр", func() -> void: director.toggle_hold(_control_air))
	_button(second, "Сброс", func() -> void: director.reset_camera(_control_air))
	_label(box, "Быстрый выбор в превью", 14)
	var quick := _row(box)
	for entry: Array in [["Общий", 0], ["Крупный", 6], ["Ворота Л", 2], ["Ворота П", 3], ["Бровка", 4]]:
		_button(quick, entry[0], director.set_preview.bind(entry[1]))
	var health := _box(page)
	_label(health, "МОНИТОРИНГ КАМЕР", 14, ACCENT)
	var fault: Dictionary = director.fault_of("camera")
	_label(health, "Сигнал: " + ("ПОТЕРЯН — «%s»" % Cameras.NAMES[fault["cam"]] if not fault.is_empty() else "все камеры работают"),
		14, BAD if not fault.is_empty() else GOOD)
	var eq: Dictionary = director.equipment[0]
	_label(health, "Парк камер: уровень %d, состояние %d%%, качество картинки: %s" % [eq["level"], int(eq["condition"]),
		["базовое", "MSAA 2×", "MSAA 4×"][eq["level"] - 1]], 13)
	var preset_box := _box(page)
	_label(preset_box, "ПРЕСЕТЫ КАМЕР (камера, масштаб, сдвиг)", 14, ACCENT)
	for slot in range(6):
		var p: Dictionary = director.gear.presets[slot]
		var row2 := _row(preset_box)
		var label := _label(row2, "%d: %s" % [slot + 1, "%s ×%.2f" % [Cameras.NAMES[p["cam"]], p["zoom"]] if p["set"] else "пусто"], 13)
		label.custom_minimum_size.x = 200
		label.clip_text = true
		_button(row2, "Записать превью", func() -> void: director.gear.save_preset(slot, false), false)
		_button(row2, "Записать эфир", func() -> void: director.gear.save_preset(slot, true), false)
		var recall := _button(row2, "→ Превью", func() -> void: director.gear.recall_preset(slot, false), false)
		recall.disabled = not p["set"]
		var cut := _button(row2, "→ Эфир", func() -> void: director.gear.recall_preset(slot, true), false)
		cut.disabled = not p["set"]


func _replay_page(page: VBoxContainer) -> void:
	var box := _box(page)
	_label(box, "Моменты матча (свежие сверху)", 16, ACCENT)
	if director.moments.is_empty():
		_wrap(_label(box, "Пока нет. Моменты появляются после ударов, фолов, карточек и голов, или нажмите M.", 14))
	for i in range(director.moments.size() - 1, maxi(-1, director.moments.size() - 7), -1):
		var moment: Dictionary = director.moments[i]
		var row := _row(box)
		var label := _label(row, moment["label"], 15)
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		_button(row, "В превью", func() -> void: director.cue_replay(moment["id"]), false)
		_button(row, "В эфир", func() -> void: director.air_replay(moment["id"]), false)
	var ctl := _box(page)
	_label(ctl, "Управление повтором", 16, ACCENT)
	_replay_label = _label(ctl, "", 14)
	var transport := _row(ctl)
	_button(transport, "Пуск / пауза", func() -> void: director.toggle_pause())
	for value: float in [1.0, 0.5, 0.25]:
		_button(transport, "×%s" % value, func() -> void: director.set_speed(value))
	_button(transport, "Назад в эфир", func() -> void: director.go_live("stinger"))
	_label(ctl, "Ракурс повтора", 14)
	var grid := GridContainer.new()
	grid.columns = 3
	ctl.add_child(grid)
	for i in range(Cameras.NAMES.size()):
		_button(grid, Cameras.NAMES[i], func() -> void: director.set_angle(i))
	_label(ctl, "Сервер повторов: уровень %d, буфер %d с, клип %d с, состояние %d%%" % [director.equipment[1]["level"],
		director.buffer.max_frames / 30, director.clip_frames() / 30, int(director.equipment[1]["condition"])], 13)


func _graphics_page(page: VBoxContainer) -> void:
	var box := _box(page)
	_label(box, "Постоянная графика", 16, ACCENT)
	_button(box, ("● " if director.show_score else "○ ") + "Счёт и время",
		func() -> void: director.set_score_bug(not director.show_score))
	var row := _row(box)
	_button(row, "Составы", func() -> void: director.show_lineups())
	_button(row, "Статистика", func() -> void: director.show_stats())
	_button(row, "Убрать плашки", func() -> void: director.hide_graphics())
	_label(box, "Плашки по последним событиям", 16, ACCENT)
	var names: Dictionary = {"goal": "Автор гола", "yellow": "Жёлтая карточка", "red": "Удаление", "sub": "Замена"}
	for kind: String in names:
		var entry: Dictionary = director.last_event(kind)
		var button := _button(box, names[kind] + (": —" if entry.is_empty() else ": №%d %s (%d')" % [
			entry["number"], director.player_name(entry["team"], entry["number"]), entry["minute"]]),
			func() -> void: director.show_event_graphic(kind, entry["team"], entry["number"]))
		button.disabled = entry.is_empty()
	if not director.goals.is_empty():
		_wrap(_label(box, "Голы: " + ", ".join(director.goals.map(func(g: Dictionary) -> String:
			return "%s %d'" % [director.player_name(g["team"], g["number"]), g["minute"]])), 14))


func _audio_page(page: VBoxContainer) -> void:
	var gear: RefCounted = director.gear
	var box := _box(page)
	_label(box, "Микшер трансляции", 16, ACCENT)
	var master_row := _row(box)
	_label(master_row, "Мастер", 14).custom_minimum_size.x = 150
	_slider(master_row, gear.master, 0.0, 1.0, func(v: float) -> void: gear.set_master(v))
	for channel: String in gear.CHANNEL_NAMES:
		var row := _row(box)
		var name_label := _label(row, gear.CHANNEL_NAMES[channel], 14)
		name_label.custom_minimum_size.x = 150
		_slider(row, gear.audio_levels[channel], 0.0, 1.5, func(v: float) -> void: gear.set_channel(channel, v))
		_toggle(row, "MUTE" if not gear.audio_mute[channel] else "MUTE (вкл)", gear.audio_mute[channel],
			func(on: bool) -> void: gear.set_mute(channel, on))
	var noise := _box(page)
	_label(noise, "Шум стадиона в эфире", 14, ACCENT)
	var names: Array = ["Тихо", "Умеренно", "Громко", "Максимум"]
	var row2 := _row(noise)
	for i in range(4):
		_button(row2, ("● " if director.crowd_level == i else "○ ") + names[i], func() -> void: director.set_crowd(i))
	var zones := _box(page)
	_label(zones, "ЗВУКОВЫЕ ЗОНЫ (слышно там, где вы стоите)", 14, ACCENT)
	for zone: String in gear.ZONE_NAMES:
		var row3 := _row(zones)
		var here: String = " ◀ вы здесь" if gear.current_zone == zone else ""
		_label(row3, gear.ZONE_NAMES[zone] + here, 14, GOOD if here != "" else Color("#c5d6e8")).custom_minimum_size.x = 210
		_slider(row3, gear.zones[zone], 0.0, 1.5, func(v: float) -> void: gear.set_zone(zone, v))
	var fault: Dictionary = director.fault_of("audio")
	var state := _box(page)
	_label(state, "Тракт: " + ("СБОЙ — " + fault["title"] if not fault.is_empty() else "исправен"), 14,
		BAD if not fault.is_empty() else GOOD)
	_label(state, "Итоговое усиление стадиона: ×%.2f" % director.audio.gain, 13)
	_unit_line(state, 3)
	var fix := _button(state, "Устранить сбой звука" if not fault.is_empty() else "Сбоев звука нет",
		func() -> void: director.start_fix(fault["id"]))
	fix.disabled = fault.is_empty()


func _light_page(page: VBoxContainer) -> void:
	var gear: RefCounted = director.gear
	var box := _box(page)
	_label(box, "Световые сценарии студии (уровень света %d)" % gear.light_level(), 16, ACCENT)
	var grid := GridContainer.new()
	grid.columns = 3
	box.add_child(grid)
	for item: Dictionary in gear.SCENES:
		var open_scene: bool = gear.scene_unlocked(item)
		var button := _button(grid, ("● " if gear.scene == item["name"] else "○ ") + item["name"] + ("" if open_scene else " 🔒%d" % item["need"]),
			func() -> void: gear.set_scene(item["name"]))
		button.disabled = not open_scene
	var groups := _box(page)
	_label(groups, "ПРИБОРЫ", 14, ACCENT)
	for group: String in gear.GROUP_NAMES:
		var row := _row(groups)
		var name_label := _label(row, gear.GROUP_NAMES[group], 14)
		name_label.custom_minimum_size.x = 210
		_toggle(row, "Вкл", gear.lights[group]["on"], func(on: bool) -> void:
			gear.set_light(group, on, gear.lights[group]["level"]))
		_slider(row, gear.lights[group]["level"], 0.0, 1.5, func(v: float) -> void:
			gear.set_light(group, gear.lights[group]["on"], v, false))
	var tone_row := _row(groups)
	_label(tone_row, "Цветовая температура (тёплый ↔ холодный)", 13).custom_minimum_size.x = 300
	var tone := _slider(tone_row, gear.key_tone, 0.0, 1.0, func(v: float) -> void: gear.set_tone(v))
	tone.editable = gear.light_level() >= 3
	_unit_line(groups, 5)
	var stadium_box := _box(page)
	_label(stadium_box, "ОСВЕЩЕНИЕ СТАДИОНА", 14, ACCENT)
	_label(stadium_box, "Время суток: ночь (матчи проходят только ночью)", 13, Color("#9fb6cc"))
	_label(stadium_box, "Прожекторы стадиона", 13, Color("#9fb6cc"))
	var flood_row := _row(stadium_box)
	for i in range(4):
		_button(flood_row, ("● " if gear.stadium_state["flood"] == i else "○ ") + gear.FLOOD_NAMES[i], func() -> void: gear.set_flood(i))
	_wrap(_label(stadium_box, "Ночью без прожекторов картинка камер тёмная. Прожекторы потребляют больше всего энергии.", 12, Color("#7f93a8")))


func _led_page(page: VBoxContainer) -> void:
	var gear: RefCounted = director.gear
	var box := _box(page)
	_label(box, "LED-экраны студии (уровень %d)" % gear.led_level(), 16, ACCENT)
	var sources: Array[String] = gear.arg_list("lsrc")
	var locked: int = 3 if not gear.can_use_camera_sources() else 9999
	for which: String in ["air", "preview"]:
		var row := _row(box)
		_label(row, "Экран «%s»" % ("Эфир" if which == "air" else "Превью"), 14).custom_minimum_size.x = 110
		_choice(row, sources, gear.led[which]["src"], func(i: int) -> void: gear.set_led_source(which, i), locked)
		_slider(row, gear.led[which]["bright"], 0.0, 1.0, func(v: float) -> void: gear.set_led_brightness(which, v))
	var wall := _row(box)
	_toggle(wall, "Стена мониторов", gear.led["wall"]["on"], func(on: bool) -> void:
		gear.set_wall(on, gear.led["wall"]["bright"]))
	_slider(wall, gear.led["wall"]["bright"], 0.0, 1.0, func(v: float) -> void: gear.led["wall"]["bright"] = v; gear._apply_led())
	_unit_line(box, 6)
	var stadium_box := _box(page)
	_label(stadium_box, "ТАБЛО И БОРТА СТАДИОНА", 16, ACCENT)
	var score := _row(stadium_box)
	_toggle(score, "Табло", gear.stadium_state["score_on"], func(on: bool) -> void:
		gear.set_score(on, gear.stadium_state["score_bright"]))
	_slider(score, gear.stadium_state["score_bright"], 0.0, 1.0, func(v: float) -> void:
		gear.stadium_state["score_bright"] = v
		gear._apply_stadium())
	_label(stadium_box, "Сообщение на табло" + ("" if gear.can_use_stadium_extras() else " (🔒 уровень LED 3)"), 13, Color("#9fb6cc"))
	var messages := GridContainer.new()
	messages.columns = 3
	stadium_box.add_child(messages)
	for i in range(gear.MESSAGES.size()):
		var button := _button(messages, ("● " if gear.stadium_state["message"] == i else "○ ") + (gear.MESSAGES[i] if gear.MESSAGES[i] != "" else "(пусто)"),
			func() -> void: gear.set_message(i))
		button.disabled = i > 0 and not gear.can_use_stadium_extras()
	_label(stadium_box, "Рекламные борта", 13, Color("#9fb6cc"))
	var ads := _row(stadium_box)
	var modes: Array[String] = gear.arg_list("adm")
	_choice(ads, modes, gear.stadium_state["ads"], func(i: int) -> void: gear.set_ads(i), 2 if not gear.can_use_stadium_extras() else 9999)
	_slider(ads, gear.stadium_state["ad_bright"], 0.0, 1.0, func(v: float) -> void: gear.set_ad_brightness(v))
	var shares: Dictionary = gear.ad_shares()
	var lines: Array[String] = []
	for sponsor: Dictionary in director.eco.sponsors:
		if sponsor["active"]:
			lines.append("%s: показ %d%%, доход %.1f тыс. $/мин" % [sponsor["name"], roundi(shares.get(sponsor["name"], 0.0) * 100.0),
				director.eco.sponsor_rate(sponsor)])
	_wrap(_label(stadium_box, "\n".join(lines) if not lines.is_empty() else "Спонсоров нет: подпишите контракт во вкладке «Финансы».", 12, Color("#9fb6cc")))


func _stage_page(page: VBoxContainer) -> void:
	var gear: RefCounted = director.gear
	var box := _box(page)
	_label(box, "Сцена студии (уровень %d)" % gear.stage_level(), 16, ACCENT)
	var aims: Array[String] = gear.arg_list("aim")
	for i in range(3):
		var row := _row(box)
		_toggle(row, "Прожектор %d" % (i + 1), gear.spots[i]["on"], func(on: bool) -> void: gear.set_spot(i, on))
		var choice := _choice(row, aims, gear.spots[i]["aim"], func(a: int) -> void: gear.aim_spot(i, a))
		choice.disabled = not gear.can_aim_spots()
	if not gear.can_aim_spots():
		_label(box, "🔒 Наведение прожекторов — уровень сцены 2", 12, Color("#7f93a8"))
	_label(box, "Логотип телецентра" + ("" if gear.can_use_stage_effects() else " (🔒 уровень 3)"), 13, Color("#9fb6cc"))
	var logo := _row(box)
	for i in range(gear.LOGO_NAMES.size()):
		var button := _button(logo, ("● " if gear.logo_speed == i else "○ ") + gear.LOGO_NAMES[i], func() -> void: gear.set_logo(i))
		button.disabled = not gear.can_use_stage_effects()
	_label(box, "Светодиодная лента фермы", 13, Color("#9fb6cc"))
	var strip := _row(box)
	_choice(strip, gear.STRIP_MODES, gear.strip_mode, func(m: int) -> void: gear.set_strip(m, gear.strip_color),
		1 if not gear.can_use_stage_effects() else 9999)
	var colors := _row(box)
	for i in range(gear.STRIP_COLORS.size()):
		var swatch := _button(colors, ("●" if gear.strip_color == i else " "), func() -> void: gear.set_strip(gear.strip_mode, i))
		swatch.modulate = Color(gear.STRIP_COLORS[i])
		swatch.disabled = i > 0 and not gear.can_use_stage_effects()
	_unit_line(box, 7)
	var crowd := _box(page)
	_label(crowd, "ТРИБУНЫ СТАДИОНА", 14, ACCENT)
	var row2 := _row(crowd)
	for i in range(gear.CROWD_NAMES.size()):
		_button(row2, ("● " if gear.stadium_state["crowd"] == i else "○ ") + gear.CROWD_NAMES[i], func() -> void: gear.set_crowd(i))


func _staff_page(page: VBoxContainer) -> void:
	var staff: Staff = director.staff
	var box := _box(page)
	_label(box, "ВСЕ СОТРУДНИКИ", 16, ACCENT)
	for role in range(Staff.ROLES.size()):
		var m: Dictionary = staff.members[role]
		var row := _row(box)
		var title := _label(row, "%s — %s" % [Staff.ROLES[role], m["name"] if m["hired"] else "вакансия"], 14,
			Color.WHITE if m["hired"] else Color("#566373"))
		title.custom_minimum_size.x = 250
		title.clip_text = true
		if m["hired"]:
			_label(row, "ур.%d" % m["level"], 13, WARN)
			_bar(row, m["fatigue"], WARN, "bc_fatigue", role)
			_bar(row, m["load"], ACCENT, "bc_load", role)
			_label(row, "%d" % staff.queue_of(role).size(), 13, Color("#9fb6cc"))
		else:
			_button(row, "Нанять штатного", func() -> void: staff.hire(role))
		_button(row, "→", func() -> void: _tabs.current_tab = _dept_tab(role), false)
	_label(box, "Полоски: усталость и загрузка; число — приказов в очереди.", 12, Color("#7f93a8"))
	var dist := _box(page)
	_label(dist, "АВТОРАСПРЕДЕЛЕНИЕ ЗАДАЧ", 14, ACCENT)
	var kinds: Array[Array] = []
	for role in range(Staff.ROLES.size()):
		for k: Array in Staff.ORDER_KINDS[role]:
			if k[2] == "none" and not kinds.any(func(x: Array) -> bool: return x[0] == k[0]):
				kinds.append(k)
	var sel: Dictionary = _sel.get(-1, {"kind": 0, "prio": 1})
	_sel[-1] = sel
	var option := OptionButton.new()
	option.focus_mode = FOCUS_NONE
	for k in kinds:
		option.add_item(k[1])
	option.select(clampi(sel["kind"], 0, kinds.size() - 1))
	option.item_selected.connect(func(i: int) -> void: sel["kind"] = i)
	_popup_guard(option.get_popup())
	dist.add_child(option)
	var send := _row(dist)
	var prio := OptionButton.new()
	prio.focus_mode = FOCUS_NONE
	for n in Staff.PRIORITY_NAMES:
		prio.add_item("Приоритет: " + n)
	prio.select(sel["prio"])
	prio.item_selected.connect(func(i: int) -> void: sel["prio"] = i)
	_popup_guard(prio.get_popup())
	send.add_child(prio)
	_button(send, "Поручить свободному отделу", func() -> void:
		staff.dispatch(kinds[clampi(sel["kind"], 0, kinds.size() - 1)][0], 0, sel["prio"]))
	var all := _box(page)
	_label(all, "ОЧЕРЕДЬ ПРИКАЗОВ", 14, ACCENT)
	var any_order: bool = false
	for role in range(Staff.ROLES.size()):
		for o in staff.queue_of(role):
			any_order = true
			var line := _row(all)
			var label := _label(line, "%s · %s" % [Staff.ROLES[role], _order_text(o)], 13, ORDER_COLORS[o["status"]])
			label.set_meta("order", o["id"])
			label.add_to_group("bc_order")
			_wrap(label)
			if o["status"] == "queued":
				for other in range(Staff.ROLES.size()):
					if other != role and staff.can_order(other, o["kind"]) and staff.members[other]["hired"]:
						_button(line, "→ " + Staff.ROLES[other], func() -> void: staff.reassign(o["id"], other), false)
			_button(line, "✘", func() -> void: staff.cancel_order(o["id"]), false)
	if not any_order:
		_label(all, "Очередь пуста.", 13, Color("#7f93a8"))
	var report := _box(page)
	_label(report, "ИТОГИ СМЕНЫ", 14, ACCENT)
	_label(report, "Приказов выполнено: %d · не выполнено: %d" % [staff.stats_orders_done, staff.stats_orders_failed], 14)


func _dept_tab(role: int) -> int:
	return TAB_ROLE.find(role)


func _stats_page(page: VBoxContainer) -> void:
	var box := _box(page)
	_label(box, "Статистика матча", 16, ACCENT)
	_stats_label = _label(box, "", 15)
	var row := _row(box)
	_button(row, "Внести следующее", func() -> void: director.enter_stat())
	_button(row, "Внести всё", func() -> void: director.enter_all_stats())
	_button(row, "Показать в эфире", func() -> void: director.show_stats())


func _tech_page(page: VBoxContainer) -> void:
	var box := _box(page)
	_label(box, "Техническая поддержка", 16, ACCENT)
	if director.faults.is_empty():
		_label(box, "Сбоев нет.", 15, GOOD)
	for fault: Dictionary in director.faults:
		var row := _row(box)
		var label := _label(row, fault["title"], 14, BAD)
		label.add_to_group("bc_fault")
		_wrap(label)
		var button := _button(row, "Устранить", func() -> void: director.start_fix(fault["id"]), false)
		_fault_labels[fault["id"]] = button
	var gear := _box(page)
	_label(gear, "ОБОРУДОВАНИЕ", 14, ACCENT)
	for i in range(director.EQUIP_NAMES.size()):
		var g: Dictionary = director.equipment[i]
		var row := _row(gear)
		var name_label := _label(row, "%s · ур.%d" % [director.EQUIP_NAMES[i], g["level"]], 13)
		name_label.custom_minimum_size.x = 210
		_bar(row, g["condition"], GOOD if g["condition"] > 50.0 else BAD)
		_button(row, "Обслужить (25)", func() -> void: director.maintain(i), false)
	var parts := _box(page)
	_label(parts, "ЗАПЧАСТИ", 14, ACCENT)
	_label(parts, "В запасе: %d. Каждая ускоряет ремонт сбоя вдвое." % director.eco.spares, 14)
	var row2 := _row(parts)
	_button(row2, "Купить 1 (15)", func() -> void: director.buy_spares(1))
	_button(row2, "Купить 5 (75)", func() -> void: director.buy_spares(5))


func _plan_page(page: VBoxContainer) -> void:
	var box := _box(page)
	_label(box, "ПЛАН ПРОИЗВОДСТВА", 16, ACCENT)
	for ph in range(4):
		var current: bool = ph == director.phase
		_label(box, "%s %s" % ["▶" if current else "·", director.PHASE_NAMES[ph]], 15, WARN if current else Color("#7f93a8"))
		if current:
			for item: Array in director.plan_items(ph):
				_label(box, "    %s %s" % ["✔" if item[2] else "✘", item[1]], 14, GOOD if item[2] else BAD)
		else:
			var text: String = ""
			for item: Array in director.plan_items(ph):
				text += "    ○ " + item[1] + "\n"
			_label(box, text.strip_edges(), 13, Color("#566373"))
	_button(box, "Выдать приказы по плану текущей фазы", func() -> void: _issue_plan_orders())
	var hist := _box(page)
	_label(hist, "ИТОГИ ФАЗ", 14, ACCENT)
	_wrap(_label(hist, "\n".join(director.plan_history) if not director.plan_history.is_empty() else "Фазы ещё не закрыты. За каждый выполненный пункт — премия 15 тыс. $.", 13))


# Автоматически выдаёт приказы под невыполненные пункты плана.
func _issue_plan_orders() -> void:
	var staff: Staff = director.staff
	var low: int = 0
	for i in range(director.equipment.size()):
		if director.equipment[i]["condition"] < director.equipment[low]["condition"]:
			low = i
	for item: Array in director.plan_items():
		if item[2]:
			continue
		match item[0]:
			"lineups": staff.dispatch("lineups", 0, 2)
			"gear", "maintained": staff.dispatch("maintain", low, 1)
			"replay": staff.dispatch("air_replay", -1, 1)
			"stats":
				if director.pending_stats.size() > 0:
					staff.dispatch("enter_stats", 0, 1)
				if director.phase in [2, 3]:
					staff.dispatch("show_stats", 0, 1)
	director.notify("Приказы по плану выданы.")


func _chart(parent: Node, values: Array[float]) -> void:
	var chart := Control.new()
	chart.custom_minimum_size = Vector2(300, 90)
	chart.size_flags_horizontal = SIZE_EXPAND_FILL
	chart.draw.connect(func() -> void:
		chart.draw_rect(Rect2(Vector2.ZERO, chart.size), Color("#0b121a"))
		if values.size() < 2:
			return
		var low: float = values.min()
		var high: float = maxf(values.max(), low + 1.0)
		var points := PackedVector2Array()
		for i in range(values.size()):
			points.append(Vector2(float(i) / (values.size() - 1) * chart.size.x,
				chart.size.y - 6.0 - (values[i] - low) / (high - low) * (chart.size.y - 12.0)))
		chart.draw_polyline(points, ACCENT, 2.0, true)
		chart.draw_string(ThemeDB.fallback_font, Vector2(6, 14), "%.0f" % high, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#7f93a8"))
		chart.draw_string(ThemeDB.fallback_font, Vector2(6, chart.size.y - 4), "%.0f" % low, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#7f93a8")))
	parent.add_child(chart)


func _finance_page(page: VBoxContainer) -> void:
	var eco: RefCounted = director.eco
	var box := _box(page)
	_label(box, "ФИНАНСЫ ТЕЛЕКОМПАНИИ", 16, ACCENT)
	_label(box, "Бюджет: %.0f тыс. $" % eco.budget, 22, WARN if eco.budget >= 0.0 else BAD)
	var net: float = eco.income_per_minute() - eco.expense_per_minute()
	_label(box, "Доход %.1f / расход %.1f тыс. $ в минуту → %+.1f" % [eco.income_per_minute(), eco.expense_per_minute(), net],
		14, GOOD if net >= 0.0 else BAD)
	_label(box, "Права %.1f · реклама %.1f · спонсоры %.1f   |   зарплаты %.1f · техника %.1f · энергия %.1f" % [
		eco.rights_per_minute(), eco.ads_per_minute(), eco.sponsors_per_minute(), director.staff.salary_per_minute(),
		director.maintenance_per_minute(), eco.power_per_minute()], 12, Color("#9fb6cc"))
	_chart(box, eco.history)
	var stats := _box(page)
	_label(stats, "СТАТИСТИКА", 14, ACCENT)
	var text: String = "ДОХОДЫ (всего %.0f)\n" % eco.total_income()
	for key: String in eco.INCOME_NAMES:
		text += "  %s: %.0f\n" % [eco.INCOME_NAMES[key], eco.income[key]]
	text += "РАСХОДЫ (всего %.0f)\n" % eco.total_expense()
	for key: String in eco.EXPENSE_NAMES:
		if eco.expense[key] > 0.0:
			text += "  %s: %.0f\n" % [eco.EXPENSE_NAMES[key], eco.expense[key]]
	text += "ПО ФАЗАМ (доход − расход)\n"
	for ph in range(4):
		text += "  %s: %+.0f\n" % [director.PHASE_NAMES[ph], eco.phase_income[ph] - eco.phase_expense[ph]]
	_wrap(_label(stats, text.strip_edges(), 13, Color("#c5d6e8")))
	var sponsors := _box(page)
	_label(sponsors, "СПОНСОРСКИЕ КОНТРАКТЫ", 14, ACCENT)
	_wrap(_label(sponsors, "Спонсор платит за показ логотипа на рекламных бортах стадиона и бонус за гол при видимом лого. Нужна оценка эфира не ниже порога.", 12, Color("#7f93a8")))
	for i in range(eco.sponsors.size()):
		var sponsor: Dictionary = eco.sponsors[i]
		var row := _row(sponsors)
		var info: String = "%s · ставка %.0f/мин · бонус за гол %.0f · порог %d" % [sponsor["name"], sponsor["rate"], sponsor["goal"], sponsor["min_rating"]]
		if sponsor["active"]:
			info = "%s · осталось %d мин · показ ×%.2f · заработано %.0f" % [sponsor["name"], ceili(sponsor["left"]), sponsor["exposure"], sponsor["earned"]]
		var label := _label(row, info, 12, GOOD if sponsor["active"] else Color("#c5d6e8"))
		label.clip_text = true
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		if sponsor["active"]:
			_button(row, "Расторгнуть", func() -> void: eco.end_sponsor(i, "расторгнут вами"), false)
		else:
			var sign := _button(row, "Подписать +%.0f" % sponsor["fee"], func() -> void: eco.sign_sponsor(i), false)
			sign.disabled = director.rating() < sponsor["min_rating"]
	var gear := _box(page)
	_label(gear, "ПОКУПКА И МОДЕРНИЗАЦИЯ ТЕХНИКИ", 14, ACCENT)
	var effects: Array = ["качество картинки камер", "буфер и длина повтора", "скорость починки", "скорость починки", "скорость починки",
		"сценарии света и экономия энергии", "камеры на LED, сообщения табло, спонсор на всех бортах", "наведение прожекторов, ленты, логотип"]
	for i in range(director.EQUIP_NAMES.size()):
		var unit: Dictionary = director.equipment[i]
		var row2 := _row(gear)
		var label2 := _label(row2, "%s · ур.%d · %s" % [director.EQUIP_NAMES[i], unit["level"], effects[i]], 12)
		label2.clip_text = true
		label2.size_flags_horizontal = SIZE_EXPAND_FILL
		var button := _button(row2, "Улучшить (%.0f)" % director.upgrade_cost(i) if unit["level"] < 3 else "Максимум",
			func() -> void: director.upgrade(i), false)
		button.disabled = unit["level"] >= 3
	var log_box := _box(page)
	_label(log_box, "ИСТОРИЯ ОПЕРАЦИЙ (последние 12)", 14, ACCENT)
	var lines: Array[String] = []
	for k in range(eco.log.size() - 1, maxi(-1, eco.log.size() - 13), -1):
		var entry: Dictionary = eco.log[k]
		lines.append("%s  %s%.1f  %s" % [entry["time"], "+" if entry["kind"] == "in" else "−", entry["amount"], String(entry["text"]).trim_prefix("~")])
	_wrap(_label(log_box, "\n".join(lines) if not lines.is_empty() else "Операций пока не было.", 12, Color("#c5d6e8")))
	_button(page, "Сбросить прогресс телецентра", func() -> void: director.reset_progress())


func _queue_rebuild() -> void:
	for child in _queue.get_children():
		_queue.remove_child(child)
		child.queue_free()
	var staff: Staff = director.staff
	for proposal: Dictionary in staff.proposals:
		var row := _row(_queue)
		var label := _label(row, "%s: %s" % [Staff.ROLES[proposal["role"]], proposal["text"]], 14, Color("#ffe58a"))
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		label.clip_text = true
		_button(row, "✔ Да", func() -> void: staff.approve(proposal["id"]), false)
		_button(row, "✘", func() -> void: staff.reject(proposal["id"]), false)
	for role in range(Staff.ROLES.size()):
		for o in staff.queue_of(role):
			var line := _label(_queue, "%s · %s" % [Staff.ROLES[role], _order_text(o)], 13, ORDER_COLORS[o["status"]])
			line.clip_text = true
			line.set_meta("order", o["id"])
			line.add_to_group("bc_order")
		if staff.working(role) and staff.members[role]["running"] == 0:
			var task: String = ""
			for entry: Array in Staff.TASKS[role]:
				if entry[0] == staff.members[role]["task"]:
					task = entry[1]
			var line2 := _label(_queue, "%s · %s · %s" % [Staff.ROLES[role], task,
				"авто" if staff.members[role]["mode"] == "auto" else "с утверждением"], 13, Color("#9fb6cc"))
			line2.clip_text = true
	if _queue.get_child_count() == 0:
		_label(_queue, "Приказов и поручений нет — вы делаете всё сами.", 14, Color("#9fb6cc"))


# ---------------- Обновление ----------------

func _source_name(source: Dictionary) -> String:
	return ("ПОВТОР · " if source["replay"] else "") + Cameras.NAMES[source["cam"]]


func _refresh() -> void:
	_air.texture = director.air_texture()
	_preview.texture = director.preview_texture()
	_preview_label.text = "ПРЕВЬЮ — " + _source_name(director.preview)
	_air_label.text = "ЭФИР — " + _source_name(director.air)
	var clock: int = int(director.match_sim.clock)
	_status.text = "%02d:%02d · %d : %d · %s" % [clock / 60, clock % 60, director.match_sim.score[0],
		director.match_sim.score[1], director.PHASE_NAMES[director.phase]]
	_money.text = "Бюджет %.0f тыс. $ (%+.1f/мин)" % [director.budget, director.income_per_minute() - director.expense_per_minute()]
	_money.add_theme_color_override("font_color", WARN if director.budget >= 0.0 else BAD)
	_alarm.text = "" if director.faults.is_empty() else "⚠ СБОЙ: %d" % director.faults.size()
	var parts: Array[String] = []
	var metrics: Dictionary = director.metrics()
	for key: String in metrics:
		parts.append("%s %d" % [key, roundi(metrics[key])])
	_meters.text = "Качество %d | %s" % [roundi(director.rating()), " · ".join(parts)]
	for i in range(_thumbs.size()):
		var color := Color.WHITE
		var tag: String = ""
		if not director.air["replay"] and director.air["cam"] == i:
			color = Color("#ff8a80")
			tag = "  ● ЭФИР"
		elif not director.preview["replay"] and director.preview["cam"] == i:
			color = Color("#8ee6a8")
			tag = "  ○ ПРЕВЬЮ"
		if director.signal_lost({"cam": i, "replay": false}):
			color = Color(0.35, 0.35, 0.35)
			tag = "  НЕТ СИГНАЛА"
		_thumbs[i].modulate = color
		_thumbs[i].text = "%d %s%s" % [i + 1, Cameras.NAMES[i], tag]
	# Страницы пересобираются только при изменениях и только видимая вкладка.
	var stamp: int = director.version * 7919 + director.staff.version
	if _popup_open == 0 and _page_version[_tabs.current_tab] != stamp:
		_rebuild_page(_tabs.current_tab)
	if _queue_version != stamp and _popup_open == 0:
		_queue_version = stamp
		_queue_rebuild()
		var recent: Array = director.log_lines.slice(-14)
		recent.reverse()
		_events.text = "\n".join(recent)
	if _control_button != null and is_instance_valid(_control_button):
		_control_button.text = "Сейчас управляю: %s (нажмите, чтобы сменить)" % ("ЭФИРОМ" if _control_air else "ПРЕВЬЮ")
	var staff: Staff = director.staff
	for status in get_tree().get_nodes_in_group("broadcast_status"):
		status.text = "Статус: " + staff.members[status.get_meta("role")]["status"]
	for bar: ProgressBar in get_tree().get_nodes_in_group("bc_fatigue"):
		bar.value = staff.members[bar.get_meta("role")]["fatigue"]
	for bar: ProgressBar in get_tree().get_nodes_in_group("bc_load"):
		bar.value = staff.members[bar.get_meta("role")]["load"]
	for bar: ProgressBar in get_tree().get_nodes_in_group("bc_accuracy"):
		bar.value = staff.accuracy(bar.get_meta("role")) * 100.0
	for label: Label in get_tree().get_nodes_in_group("bc_order"):
		var o: Dictionary = staff.get_order(label.get_meta("order"))
		if not o.is_empty():
			label.text = _order_text(o) if not label.text.begins_with(Staff.ROLES[o["role"]]) else "%s · %s" % [Staff.ROLES[o["role"]], _order_text(o)]
	if _replay_label != null and is_instance_valid(_replay_label):
		var replay: RefCounted = director.player_replay
		_replay_label.text = "Нет загруженного повтора" if replay.clip.is_empty() else "%.1f / %.1f с · ×%s%s" % [
			replay.time, replay.duration(), replay.speed, "" if replay.playing else " · пауза"]
	if _stats_label != null and is_instance_valid(_stats_label):
		var total: float = director.possession[0] + director.possession[1]
		var share: int = roundi(100.0 * director.possession[0] / total)
		var lines: Array[String] = ["Не внесено событий: %d" % director.pending_stats.size(),
			"Владение: Франция %d%% — Хорватия %d%%" % [share, 100 - share]]
		for entry: Array in director.STAT_NAMES:
			lines.append("%s: %d — %d" % [entry[1], director.stats[0][entry[0]], director.stats[1][entry[0]]])
		_stats_label.text = "\n".join(lines)
	for fault: Dictionary in director.faults:
		var button: Button = _fault_labels.get(fault["id"])
		if button != null and is_instance_valid(button) and fault["duration"] > 0.0:
			button.text = "%d%%" % int(fault["progress"] * 100.0)


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	# Тэлли-рамки: эфир пульсирует красным, превью спокойно зелёное.
	var pulse: float = 0.65 + 0.35 * sin(_clock * 4.0)
	_air_frame.border_color = Color(1.0, 0.25 * pulse, 0.2 * pulse, 1.0).lerp(Color("#7a1f1a"), 1.0 - pulse)
	_prev_frame.border_color = Color("#32d17b") if director.transition.is_empty() else Color("#ffd76a")
	if not director.faults.is_empty():
		_alarm.modulate.a = 0.5 + 0.5 * sin(_clock * 8.0)
	else:
		_alarm.modulate.a = 1.0
	for led: Label in get_tree().get_nodes_in_group("bc_led"):
		var m: Dictionary = director.staff.members[led.get_meta("role")]
		if m["hired"]:
			var busy: bool = m["running"] != 0 or m["training"] > 0.0
			led.add_theme_color_override("font_color", (WARN if m["rest"] else (ACCENT if busy else GOOD)))
			led.modulate.a = 0.55 + 0.45 * sin(_clock * 6.0) if busy else 1.0
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.2
		_refresh()


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed:
		return
	var key: int = event.physical_keycode
	var handled := true
	if key >= KEY_1 and key <= KEY_9:
		director.set_preview(key - KEY_1)
	elif key == KEY_0:
		director.set_preview(9)
	elif key == KEY_SPACE:
		director.take("cut")
	elif key == KEY_ENTER or key == KEY_KP_ENTER:
		director.take("mix")
	elif key == KEY_T:
		director.take("stinger")
	elif key == KEY_L:
		director.go_live("stinger")
	elif key == KEY_M:
		director.save_moment()
	elif key == KEY_R:
		if not director.moments.is_empty():
			director.air_replay(director.moments.back()["id"])
	elif key == KEY_LEFT:
		director.adjust(_control_air, Vector2(-2, 0), 1.0)
	elif key == KEY_RIGHT:
		director.adjust(_control_air, Vector2(2, 0), 1.0)
	elif key == KEY_UP:
		director.adjust(_control_air, Vector2(0, -1.5), 1.0)
	elif key == KEY_DOWN:
		director.adjust(_control_air, Vector2(0, 1.5), 1.0)
	elif key == KEY_EQUAL or key == KEY_KP_ADD:
		director.adjust(_control_air, Vector2.ZERO, 1.15)
	elif key == KEY_MINUS or key == KEY_KP_SUBTRACT:
		director.adjust(_control_air, Vector2.ZERO, 1.0 / 1.15)
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()
