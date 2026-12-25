extends Node3D
# Сборка сцены, HUD, меню и связи между системами.

const Room := preload("res://scripts/room_controller.gd")
const Rooms := preload("res://scripts/rooms.gd")
const RoomMenu := preload("res://scripts/room_menu.gd")
const Director := preload("res://scripts/broadcast_director.gd")
const BroadcastUI := preload("res://scripts/broadcast_ui.gd")
const SETTINGS := "user://settings.cfg"
const Stadium := preload("res://scripts/stadium_controller.gd")
const Match := preload("res://scripts/match_controller.gd")
const NewYear := preload("res://scripts/new_year.gd")
const VarSystem := preload("res://scripts/var_system.gd")
const Cameras := preload("res://scripts/camera_manager.gd")
const PlayerController := preload("res://scripts/player_controller.gd")
const ReviewUI := preload("res://scripts/review_ui.gd")
const Audio := preload("res://scripts/audio.gd")
const Incidents := preload("res://scripts/incidents.gd")

const INCIDENT_NAMES: Array[String] = ["Офсайд", "Гол / не гол", "Фол в штрафной", "Игра рукой",
	"Красная карточка", "Идентификация"]

var room: Room = null
var room_index: int = -1
var room_menu: RoomMenu = null
var director: Director = null
var broadcast_ui: BroadcastUI = null
var _started: bool = false
var stadium: Stadium = null
var match_sim: Match = null
var var_system: VarSystem = null
var cameras: Cameras = null
var player: PlayerController = null
var review: ReviewUI = null
var audio: Audio = null
var sun: DirectionalLight3D = null
var new_year: Node3D = null
var scene_environment: Environment = null

var _hud: Control = null
var _score: Label = null
var _hint: Label = null
var _radio: Label = null
var _banner: PanelContainer = null
var _banner_text: Label = null
var _banner_time: float = 0.0
var _menu: PanelContainer = null
var _full: CheckButton = null
var _report: PanelContainer = null
var _fps: Label = null
var _log: Array[String] = []


func _ready() -> void:
	_create_environment()
	var pitch := Node3D.new()
	pitch.name = "WORLD_CUP_2018_STADIUM"
	# Поле ниже комнаты (комната — ложа на трибуне), длинной стороной вдоль окна.
	pitch.position = Vector3(66.0, -14.0, 0.0)
	pitch.rotation_degrees.y = 90.0
	add_child(pitch)
	stadium = Stadium.new()
	pitch.add_child(stadium)
	stadium.build()
	stadium.sun = sun
	stadium.environment = scene_environment
	stadium.set_lighting("night")  # все матчи проходят ночью, под прожекторами
	stadium.set_flood(1.0)
	new_year = NewYear.new()
	stadium.add_child(new_year)
	new_year.decorate_stadium(stadium.HALF_L, stadium.HALF_W)
	match_sim = Match.new()
	pitch.add_child(match_sim)
	match_sim.build()
	var_system = VarSystem.new()
	add_child(var_system)
	var_system.setup(match_sim)
	cameras = Cameras.new()
	add_child(cameras)
	cameras.build(pitch, match_sim.ball)
	player = PlayerController.new()
	add_child(player)
	audio = Audio.new()
	add_child(audio)
	director = Director.new()
	add_child(director)
	director.setup(match_sim, cameras, var_system, audio, pitch)
	director.gear.stadium = stadium
	_create_ui(pitch)
	broadcast_ui = BroadcastUI.new()
	_menu.get_parent().add_child(broadcast_ui)
	_menu.get_parent().move_child(broadcast_ui, _menu.get_index())
	broadcast_ui.build(director)
	broadcast_ui.closed.connect(func() -> void:
		get_viewport().disable_3d = false
		_hud.visible = true
		player.enabled = true
		if player.seated:
			player.stand()
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)

	var_system.message.connect(_on_message)
	var_system.alert_started.connect(_on_alert)
	var_system.decision_shown.connect(_on_decision)
	match_sim.goal_scored.connect(func(_team: int) -> void:
		new_year.launch_fireworks()
		audio.cheer()
		audio.whistle())
	match_sim.kick_happened.connect(audio.kick)
	match_sim.ball.frame_hit.connect(func() -> void:
		audio.post()
		audio.cheer_small())
	match_sim.whistle_blown.connect(audio.whistle)
	match_sim.announce.connect(_on_message)
	match_sim.half_time.connect(func() -> void:
		_show_banner("ПЕРЕРЫВ\n%d : %d" % match_sim.score, Color.WHITE, 8.0))
	match_sim.full_time.connect(_show_report)
	player.sat_down.connect(_on_sat)
	review.closed.connect(func() -> void:
		get_viewport().disable_3d = false
		_hud.visible = true
		player.stand())
	player.stood_up.connect(func() -> void: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	_set_quality(1)
	load_room(_saved_room())
	room_menu = RoomMenu.new()
	_menu.get_parent().add_child(room_menu)
	room_menu.chosen.connect(_on_room_chosen)
	room_menu.cancelled.connect(_close_rooms)
	room_menu.fullscreen_pressed.connect(func() -> void: set_fullscreen(not _full.button_pressed))
	var config := ConfigFile.new()
	if config.load(SETTINGS) == OK and config.get_value("game", "fullscreen", false):
		set_fullscreen(true)
	# Матч начинается после выбора комнаты.
	room_menu.open(-1, room_index)
	_hud.visible = false
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# Заменяет комнату; матч, камеры и VAR остаются теми же.
func load_room(index: int) -> void:
	index = clampi(index, 0, Rooms.LIST.size() - 1)
	if index == room_index:
		return
	if room != null:
		remove_child(room)
		room.queue_free()
	room_index = index
	var script: GDScript = load(Rooms.LIST[index]["script"])
	room = script.new()
	room.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(room)
	room.build()
	var room_decor: Node3D = NewYear.new()
	room.add_child(room_decor)
	room_decor.decorate_room(index)
	room.bind(match_sim)
	var on_air: bool = is_broadcast()
	director.set_active(on_air)
	if on_air:
		room.bind_broadcast(director)
	cameras.assign_screens(room.live_feed_screens, room.screen_cameras)
	player.enter_room(room.stations, room.spawn, room.spawn_yaw, room.has_window)


func set_fullscreen(on: bool) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_MAXIMIZED)
	_full.set_pressed_no_signal(on)
	var config := ConfigFile.new()
	config.load(SETTINGS)
	config.set_value("game", "fullscreen", on)
	config.save(SETTINGS)


func is_broadcast() -> bool:
	return room_index >= 0 and Rooms.LIST[room_index].get("mode", "") == "broadcast"


func console_open() -> bool:
	return review.visible or broadcast_ui.visible


func _open_broadcast(tab: int) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().disable_3d = true
	_hud.visible = false
	_banner.visible = false
	_banner_time = 0.0
	broadcast_ui.open(tab)


func _saved_room() -> int:
	var config := ConfigFile.new()
	return int(config.get_value("game", "room", 0)) if config.load(SETTINGS) == OK else 0


func open_rooms() -> void:
	if console_open() or player.seated:
		return
	_menu.visible = false
	_hud.visible = false
	room_menu.open(room_index)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_room_chosen(index: int) -> void:
	# При запуске всегда ставим оператора на точку входа.
	load_room(index)
	var config := ConfigFile.new()
	config.load(SETTINGS)
	config.set_value("game", "room", index)
	config.save(SETTINGS)
	_close_rooms()
	if not _started:
		_started = true
		audio.whistle()
	_on_message("Локация: %s." % Rooms.LIST[index]["name"])


func _close_rooms() -> void:
	room_menu.visible = false
	_hud.visible = true
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func near_door() -> bool:
	return Vector2(player.position.x - room.door_point.x, player.position.z - room.door_point.z).length() < 1.2


func _create_environment() -> void:
	var environment := Environment.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#3f78c4")
	sky_material.sky_horizon_color = Color("#c3d9ee")
	sky_material.ground_horizon_color = Color("#9aa7b2")
	sky_material.ground_bottom_color = Color("#4b535a")
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#dce7f0")
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world := WorldEnvironment.new()
	scene_environment = environment
	world.environment = environment
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.light_color = Color("#fff3df")
	sun.light_energy = 0.75
	sun.light_cull_mask = 1 | 64 | 128 # только стадион и люди: в комнату солнце не проходит
	sun.directional_shadow_max_distance = 190.0
	add_child(sun)


func _on_sat() -> void:
	if is_broadcast():
		_open_broadcast(room.tab_for_station(player.station))
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().disable_3d = true # пока открыт пульт, комнату не рисуем
	_hud.visible = false
	_banner.visible = false
	_banner_time = 0.0
	review.open()


func _label(parent: Node, size: int, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _create_ui(pitch: Node3D) -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Control.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_hud)
	_score = _label(_hud, 28)
	_score.position = Vector2(24, 18)
	_fps = _label(_hud, 18, Color("#9fe8b0"))
	_fps.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_fps.position.x -= 110
	_fps.position.y += 16
	var cross := _label(_hud, 26)
	cross.text = "+"
	cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint = _label(_hud, 24, Color("#ffe58a"))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -70
	_radio = _label(_hud, 19, Color("#d6ecff"))
	_radio.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_radio.offset_left = 24
	_radio.offset_top = -200
	_radio.offset_bottom = -90

	review = ReviewUI.new()
	layer.add_child(review)
	review.build(var_system, cameras, pitch)

	_banner = PanelContainer.new()
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.offset_top = 80
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	layer.add_child(_banner)
	_banner_text = _label(_banner, 26)
	_banner_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_create_menu(layer)


func _create_menu(layer: CanvasLayer) -> void:
	_menu = PanelContainer.new()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_menu.grow_vertical = Control.GROW_DIRECTION_BOTH
	_menu.visible = false
	_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	_menu.add_theme_stylebox_override("panel", _panel_style())
	layer.add_child(_menu)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 460
	_menu.add_child(box)
	_label(box, 30).text = "VAR WORLD CUP 2018"
	_menu_button(box, "Продолжить", _toggle_menu)
	_menu_button(box, "Сменить VAR-комнату", func() -> void:
		_toggle_menu()
		open_rooms())
	_label(box, 18).text = "Графика"
	var quality := OptionButton.new()
	for name_text in ["Низкая", "Средняя", "Высокая"]:
		quality.add_item(name_text)
	quality.selected = 1
	quality.item_selected.connect(_set_quality)
	box.add_child(quality)
	var shadows := CheckButton.new()
	shadows.text = "Тени на стадионе"
	shadows.toggled.connect(func(on: bool) -> void: sun.shadow_enabled = on)
	box.add_child(shadows)
	_full = CheckButton.new()
	_full.text = "Полный экран (F11)"
	_full.toggled.connect(set_fullscreen)
	box.add_child(_full)
	_slider(box, "Чувствительность мыши", 0.0005, 0.006, 0.0022, func(v: float) -> void: player.sensitivity = v)
	_slider(box, "Угол обзора", 55.0, 90.0, 72.0, func(v: float) -> void: player.camera.fov = v)
	_slider(box, "Громкость", 0.0, 1.0, 0.7, func(v: float) -> void: audio.volume = v)
	_label(box, 18).text = "Запустить эпизод сейчас"
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	for i in range(Incidents.TYPES.size()):
		_menu_button(grid, INCIDENT_NAMES[i], func() -> void:
			_toggle_menu()
			if not var_system.trigger(Incidents.TYPES[i]):
				_on_message("Сначала завершите текущую проверку."))
	_label(box, 18).text = "Ход времени матча"
	var rate := OptionButton.new()
	for name_text in ["Реальный", "Ускоренный ×3", "Быстрый ×8"]:
		rate.add_item(name_text)
	rate.selected = 1
	rate.item_selected.connect(func(i: int) -> void: match_sim.clock_rate = [1.0, 3.0, 8.0][i])
	box.add_child(rate)
	_menu_button(box, "Отчёт о матче и проверках", func() -> void:
		_toggle_menu()
		_show_report())
	_menu_button(box, "Выйти из игры", func() -> void: get_tree().quit())


func _menu_button(parent: Node, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)


func _slider(parent: Node, text: String, from: float, to: float, value: float, action: Callable) -> void:
	_label(parent, 18).text = text
	var slider := HSlider.new()
	slider.min_value = from
	slider.max_value = to
	slider.step = (to - from) / 100.0
	slider.value = value
	slider.value_changed.connect(action)
	parent.add_child(slider)


func _set_quality(level: int) -> void:
	get_viewport().scaling_3d_scale = [0.7, 0.85, 1.0][level]
	get_viewport().msaa_3d = Viewport.MSAA_4X if level == 2 else (Viewport.MSAA_2X if level == 1 else Viewport.MSAA_DISABLED)
	cameras.feeds_per_frame = [1, 2, 3][level]
	stadium.set_crowd_density([0.45, 0.75, 1.0][level])


# Итоги: счёт, журнал проверок, точность оператора.
func _show_report() -> void:
	if _report != null:
		_report.queue_free()
	if review.visible:
		review.close()
	broadcast_ui.close()
	_report = PanelContainer.new()
	_report.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_report.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_report.grow_vertical = Control.GROW_DIRECTION_BOTH
	_report.add_theme_stylebox_override("panel", _panel_style())
	_menu.get_parent().add_child(_report)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 760
	_report.add_child(box)
	_label(box, 30).text = "ОТЧЁТ VAR · %s" % ("матч окончен" if match_sim.finished else "матч идёт")
	_label(box, 24).text = "Франция %d : %d Хорватия" % match_sim.score
	if var_system.history.is_empty():
		_label(box, 18).text = "Проверок пока не было."
	else:
		_label(box, 20, Color("#54c2ff")).text = "Верных решений: %d из %d (%d%%)" % [var_system.correct_count,
			var_system.total_count, roundi(100.0 * var_system.correct_count / var_system.total_count)]
	for entry: Dictionary in var_system.history.slice(-8):
		var line := _label(box, 16, Color("#8ee6a8") if entry["correct"] else Color("#ff8a80"))
		line.text = "%d'  %s — %s  (%d с)  %s" % [entry["minute"], entry["title"], entry["decision"],
			entry["seconds"], "✔" if entry["correct"] else "✘"]
		line.tooltip_text = entry["explain"]
	_menu_button(box, "Закрыть", func() -> void:
		_report.queue_free()
		_report = null
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	if match_sim.finished:
		_menu_button(box, "Новый матч", func() -> void:
			_report.queue_free()
			_report = null
			var_system.history.clear()
			var_system.saved.clear()
			var_system.correct_count = 0
			var_system.total_count = 0
			var_system.replay.clear()
			match_sim.new_match()
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#101a26")
	style.set_content_margin_all(20)
	style.set_corner_radius_all(8)
	return style


func _toggle_menu() -> void:
	_menu.visible = not _menu.visible
	get_tree().paused = _menu.visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _menu.visible or console_open() else Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: InputEventKey = event
		if key.physical_keycode == KEY_F11:
			set_fullscreen(not _full.button_pressed)
			return
		if room_menu.visible:
			if key.physical_keycode == KEY_ESCAPE and room_menu.current >= 0:
				_close_rooms()
			return
		if key.physical_keycode == KEY_ESCAPE:
			if review.visible:
				review.close()
			elif broadcast_ui.visible:
				broadcast_ui.close()
			else:
				_toggle_menu()
		elif key.physical_keycode == KEY_E and not get_tree().paused:
			if review.visible:
				review.close()
			elif broadcast_ui.visible:
				broadcast_ui.close()
			elif not player.seated:
				if player.nearby_station() >= 0:
					player.sit(player.nearby_station())
				elif near_door():
					open_rooms()
		elif key.physical_keycode == KEY_TAB and not get_tree().paused and is_broadcast() and not console_open() and not player.seated:
			# Меню сотрудников из любой точки студии.
			player.enabled = false
			_open_broadcast(8)
			get_viewport().set_input_as_handled()
		elif key.physical_keycode == KEY_N and not get_tree().paused:
			var_system.trigger()
		elif key.physical_keycode == KEY_M and not get_tree().paused and not console_open():
			if is_broadcast():
				director.save_moment()
			else:
				var_system.save_moment()
	elif event is InputEventMouseButton and event.pressed and not console_open() and not _menu.visible and not room_menu.visible and _report == null:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ESC должен работать и на паузе.
func _notification(what: int) -> void:
	if what == NOTIFICATION_READY:
		process_mode = Node.PROCESS_MODE_ALWAYS
		for child in get_children():
			if not child is CanvasLayer:
				child.process_mode = Node.PROCESS_MODE_PAUSABLE


func _on_message(text: String) -> void:
	_log.append(text)
	while _log.size() > 4:
		_log.pop_front()
	_radio.text = "\n".join(_log)


func _on_alert() -> void:
	audio.whistle()
	audio.beep()
	if is_broadcast():
		_show_banner("ПРОВЕРКА VAR: %s\nРешает дежурная бригада — покажите это зрителям" % var_system.incident["title"],
			Color("#ffd23f"), 6.0)
		return
	_show_banner("⚠ VAR CHECK: %s\nПодойдите к любому пульту и нажмите E" % var_system.incident["title"],
		Color("#ffd23f"), 8.0)


func _on_decision(title: String, text: String, correct: bool) -> void:
	audio.whistle()
	_show_banner(title + "\n" + text, Color("#7dffa0") if correct else Color("#ff8a80"), 6.0)


func _show_banner(text: String, color: Color, seconds: float) -> void:
	_banner_text.text = text
	_banner_text.add_theme_color_override("font_color", color)
	_banner.reset_size()
	_banner.visible = not console_open()
	_banner_time = seconds


func _process(delta: float) -> void:
	if _banner_time > 0.0:
		_banner_time -= delta
		if _banner_time <= 0.0:
			_banner.visible = false
	var clock: String = "%02d:%02d" % [int(match_sim.clock) / 60, int(match_sim.clock) % 60]
	stadium.set_scoreboard(match_sim.score[0], match_sim.score[1], clock)
	stadium.set_excitement(audio.excitement())
	_score.text = "ФРАНЦИЯ  %d : %d  ХОРВАТИЯ    %s%s" % [match_sim.score[0], match_sim.score[1], clock,
		"" if var_system.is_live() else "   ⏸ VAR"]
	_fps.text = "%d FPS" % Engine.get_frames_per_second()
	if player.seated:
		_hint.text = ""
	elif player.nearby_station() >= 0:
		_hint.text = "E — пульт: " + room.stations[player.nearby_station()]["role"] if is_broadcast() else "E — сесть за пульт"
	elif near_door():
		_hint.text = "E — перейти в другую комнату"
	elif is_broadcast():
		_hint.text = "E у рабочего места — пульт · TAB — сотрудники · M — сохранить момент · ESC — меню"
	elif var_system.state == VarSystem.State.ALERT:
		_hint.text = "Эпизод ждёт проверки: подойдите к рабочему месту"
	else:
		_hint.text = "WASD — ходьба · мышь — обзор · M — зафиксировать момент · N — эпизод · ESC — меню"
