extends Control
# Экран выбора VAR-комнаты: список, крупное превью и описание.

signal chosen(index: int)
signal cancelled
signal fullscreen_pressed

const Rooms := preload("res://scripts/rooms.gd")

var current: int = -1 # комната, в которой находимся
var selected: int = 0
var _buttons: Array[Button] = []
var _preview: TextureRect = null
var _title: Label = null
var _info: Label = null
var _places: Label = null
var _choose: Button = null
var _back: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.color = Color("#080f18")
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 56)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	margin.add_child(column)
	_label(column, 44, Color.WHITE).text = "VAR WORLD CUP 2018"
	_label(column, 24, Color("#54c2ff")).text = "Выберите локацию: VAR-комната или телетрансляция"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 32)
	row.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(row)

	var list := VBoxContainer.new()
	list.custom_minimum_size.x = 360
	list.add_theme_constant_override("separation", 10)
	row.add_child(list)
	for i in range(Rooms.LIST.size()):
		var button := Button.new()
		button.custom_minimum_size.y = 58
		button.add_theme_font_size_override("font_size", 24)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.pressed.connect(select.bind(i))
		list.add_child(button)
		_buttons.append(button)

	var card := VBoxContainer.new()
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	card.add_theme_constant_override("separation", 14)
	row.add_child(card)
	_preview = TextureRect.new()
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.size_flags_vertical = SIZE_EXPAND_FILL
	card.add_child(_preview)
	_title = _label(card, 34, Color.WHITE)
	_info = _label(card, 20, Color("#c5d6e8"))
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_places = _label(card, 18, Color("#9fe8b0"))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 14)
	card.add_child(actions)
	_choose = _action(actions, func() -> void: chosen.emit(selected))
	_back = _action(actions, func() -> void: cancelled.emit())
	_back.text = "Назад"
	var full := _action(actions, func() -> void: fullscreen_pressed.emit())
	full.text = "Окно / весь экран (F11)"
	full.custom_minimum_size.x = 320
	var quit := _action(actions, func() -> void: get_tree().quit())
	quit.text = "Выйти из игры"


func _label(parent: Node, size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _action(parent: Node, action: Callable) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(260, 52)
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


# inside — комната, где мы сейчас; -1 при запуске игры.
func open(inside: int, start: int = -1) -> void:
	current = inside
	visible = true
	_back.visible = current >= 0
	select(start if start >= 0 else maxi(current, 0))
	_choose.grab_focus()


func select(index: int) -> void:
	selected = index
	for i in range(_buttons.size()):
		_buttons[i].button_pressed = i == index
		_buttons[i].text = "  %s %s%s" % ["▶" if i == index else "   ", Rooms.LIST[i]["name"],
			"   • вы здесь" if i == current else ""]
	var room: Dictionary = Rooms.LIST[index]
	_preview.texture = load(room["preview"]) if ResourceLoader.exists(room["preview"]) else null
	_title.text = room["name"]
	_info.text = room["info"]
	_places.text = room["places"]
	_choose.text = "Остаться здесь" if index == current else ("Начать матч здесь" if current < 0 else "Перейти в комнату")
