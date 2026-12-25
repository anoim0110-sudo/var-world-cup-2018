extends RefCounted
# Оборудование телецентра: свет студии, LED-экраны, звуковые каналы и зоны, сцена,
# пресеты камер и управление стадионом (табло, рекламные борта, прожекторы, трибуны).
# Все настройки применяются к реальным объектам: источникам света, материалам экранов,
# шинам звука и стадиону. Уровень оборудования (покупается в «Финансах») открывает функции.

const Cameras := preload("res://scripts/camera_manager.gd")
const ROOM_LAYER := 2

const SCENES: Array = [
	{"name": "Эфир", "key": 0.9, "accent": 0.8, "wall": 0.8, "spots": 0.8, "need": 1},
	{"name": "Экономичный", "key": 0.5, "accent": 0.2, "wall": 0.4, "spots": 0.0, "need": 1},
	{"name": "Гол", "key": 0.55, "accent": 1.5, "wall": 1.2, "spots": 1.4, "need": 2},
	{"name": "Перерыв", "key": 1.1, "accent": 0.5, "wall": 0.6, "spots": 0.5, "need": 2},
	{"name": "Новый год", "key": 0.7, "accent": 1.0, "wall": 1.0, "spots": 1.1, "need": 2},
	{"name": "Тёмный зал", "key": 0.15, "accent": 0.6, "wall": 1.0, "spots": 0.6, "need": 3},
]
const BASE_ENERGY: Dictionary = {"key": 0.42, "accent": 0.45, "wall": 0.5, "spots": 2.2}
const GROUP_NAMES: Dictionary = {"key": "Основной свет", "accent": "Акцентный свет", "wall": "Подсветка стены экранов",
	"spots": "Сценические прожекторы"}
const AIM_NAMES: Array[String] = ["Экраны", "Центр студии", "Рабочие места", "Серверная"]
const AIM_POINTS: Array[Vector3] = [Vector3(0, 2.6, -6.8), Vector3(0, 0.2, -4.0), Vector3(0, 0.8, 0.4), Vector3(8.3, 1.2, 0)]
const STRIP_MODES: Array[String] = ["Постоянный", "Пульсация", "Бегущая смена цвета"]
const STRIP_COLORS: Array[String] = ["#2a8cff", "#ff3b30", "#35d17b", "#ffd23f", "#b05cff", "#ffffff"]
const LOGO_SPEEDS: Array[float] = [0.0, 0.5, 1.2, 2.5]
const LOGO_NAMES: Array[String] = ["Стоп", "Медленно", "Средне", "Быстро"]
const MESSAGES: Array[String] = ["", "ФИНАЛ ЧМ 2018", "ПЕРЕРЫВ", "VAR CHECK", "ГОЛ!", "С НОВЫМ ГОДОМ!"]
const LIGHTING_NAMES: Array[String] = ["День", "Вечер", "Ночь"]
const LIGHTING_KEYS: Array[String] = ["day", "evening", "night"]
const FLOOD_LEVELS: Array[float] = [0.0, 0.4, 0.7, 1.0]
const FLOOD_NAMES: Array[String] = ["Выкл", "40%", "70%", "100%"]
const CROWD_NAMES: Array[String] = ["Пустые трибуны", "Половина", "Почти полные", "Аншлаг"]
const CROWD_VALUES: Array[float] = [0.2, 0.5, 0.8, 1.0]
const ZONE_NAMES: Dictionary = {"hall": "Основной зал", "stage": "Сценическая зона", "server": "Серверная"}
const CHANNEL_NAMES: Dictionary = {"crowd": "Стадион (трибуны)", "whistle": "Свисток арбитра", "kick": "Мяч и штанги",
	"beep": "Сигналы VAR"}
# Потребление, тыс. $/мин при полной яркости.
const POWER: Dictionary = {"key": 0.9, "accent": 0.4, "wall": 0.5, "spots": 0.9, "led_air": 0.6, "led_preview": 0.6,
	"led_wall": 0.7, "strip": 0.2, "logo": 0.2, "flood": 2.4, "score": 0.5, "ads": 1.0}

var director: Node = null
var room: Node3D = null
var stadium: Node = null
var audio: Node = null

var lights: Dictionary = {}
var key_tone: float = 0.5
var scene: String = "Эфир"
var led: Dictionary = {}
var spots: Array[Dictionary] = []
var strip_mode: int = 0
var strip_color: int = 0
var logo_speed: int = 1
var presets: Array[Dictionary] = []
var stadium_state: Dictionary = {}
var audio_levels: Dictionary = {}
var audio_mute: Dictionary = {}
var zones: Dictionary = {"hall": 1.0, "stage": 1.0, "server": 0.35}
var current_zone: String = "hall"
var master: float = 0.7

var _key_nodes: Array[OmniLight3D] = []
var _accent_node: OmniLight3D = null
var _wall_nodes: Array[OmniLight3D] = []
var _spot_nodes: Array[SpotLight3D] = []
var _strip_material: StandardMaterial3D = null
var _logo: Node3D = null
var _dims: Dictionary = {}
var _materials: Dictionary = {}
var _time: float = 0.0
var _flicker: float = 0.0
var _scene_return: String = ""
var _scene_timer: float = 0.0
var _zone_timer: float = 0.0
var _active: bool = false


func setup(owner_director: Node, stadium_node: Node, audio_node: Node) -> void:
	director = owner_director
	stadium = stadium_node
	audio = audio_node
	reset_defaults()


func reset_defaults() -> void:
	lights = {"key": {"on": true, "level": 0.9}, "accent": {"on": true, "level": 0.8},
		"wall": {"on": true, "level": 0.8}, "spots": {"on": true, "level": 0.8}}
	key_tone = 0.5
	scene = "Эфир"
	led = {"air": {"src": 2, "bright": 1.0}, "preview": {"src": 1, "bright": 1.0}, "wall": {"on": true, "bright": 1.0}}
	spots.clear()
	for i in range(3):
		spots.append({"on": true, "aim": i})
	strip_mode = 0
	strip_color = 0
	logo_speed = 1
	presets.clear()
	for i in range(6):
		presets.append({"set": false, "cam": 0, "zoom": 1.0, "pan": Vector2.ZERO})
	stadium_state = {"ads": 0, "ad_bright": 1.0, "score_on": true, "score_bright": 1.0, "message": 0, "flood": 3,
		"lighting": 2, "crowd": 3}
	audio_levels = {"crowd": 1.0, "whistle": 1.0, "kick": 1.0, "beep": 1.0}
	audio_mute = {"crowd": false, "whistle": false, "kick": false, "beep": false}
	master = 0.7


# ---------------- Уровни оборудования и возможности ----------------

func level_of(index: int) -> int:
	return director.equipment[index]["level"]


func light_level() -> int:
	return level_of(5)


func led_level() -> int:
	return level_of(6)


func stage_level() -> int:
	return level_of(7)


func scene_unlocked(item: Dictionary) -> bool:
	return light_level() >= item["need"]


func can_use_camera_sources() -> bool:
	return led_level() >= 2


func can_use_stadium_extras() -> bool:
	return led_level() >= 3


func can_aim_spots() -> bool:
	return stage_level() >= 2


func can_use_stage_effects() -> bool:
	return stage_level() >= 3


# Списки значений для форм приказов и интерфейса.
func arg_list(type: String) -> Array[String]:
	var out: Array[String] = []
	match type:
		"scene":
			for item: Dictionary in SCENES:
				out.append(item["name"])
		"lsrc":
			out.append_array(["Выкл", "Превью", "Эфир"])
			for n in Cameras.NAMES:
				out.append("Камера: " + n)
		"adm":
			out.append_array(["Ротация", "Выключено"])
			for sponsor: Dictionary in director.eco.sponsors:
				out.append("Только " + sponsor["name"])
		"lit":
			out.append_array(LIGHTING_NAMES)
		"flood":
			out.append_array(FLOOD_NAMES)
		"msg":
			for m in MESSAGES:
				out.append(m if m != "" else "(пусто)")
		"aim":
			out.append_array(AIM_NAMES)
		"preset":
			for i in range(6):
				out.append("Пресет %d" % (i + 1))
		"logo":
			out.append_array(LOGO_NAMES)
		"stripm":
			out.append_array(STRIP_MODES)
	return out


# ---------------- Привязка к студии ----------------

func bind_room(broadcast_room: Node3D) -> void:
	room = broadcast_room
	_materials.clear()
	_materials["off"] = _unshaded(null, Color.BLACK)
	_materials["air"] = _unshaded(director.air_texture())
	_materials["preview"] = _unshaded(director.preview_texture())
	for i in range(Cameras.NAMES.size()):
		_materials["cam%d" % i] = _unshaded(director.cameras.feeds[i].get_texture())
	_key_nodes.assign(room.get("_key_lights"))
	_accent_node = room.get("_accent_light")
	_strip_material = room.get("_strip_material")
	_wall_nodes.clear()
	for x: float in [-6.9, 6.9]:
		_wall_nodes.append(room.add_light(Vector3(x, 3.4, -5.6), Color("#cfe3ff"), 0.5, 6.0))
	_spot_nodes.clear()
	for i in range(3):
		var spot := SpotLight3D.new()
		spot.position = Vector3(-4.4 + i * 4.4, 4.1, -1.5)
		spot.spot_range = 12.0
		spot.spot_angle = 24.0
		spot.light_color = Color("#fff1d0")
		spot.light_energy = 1.0
		spot.light_cull_mask = ROOM_LAYER
		room.add_child(spot)
		var housing := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.13
		mesh.bottom_radius = 0.13
		mesh.height = 0.3
		housing.mesh = mesh
		housing.layers = ROOM_LAYER
		housing.position = spot.position + Vector3(0, 0.12, 0)
		room.add_child(housing)
		_spot_nodes.append(spot)
	# Вращающийся логотип телецентра на сцене.
	_logo = Node3D.new()
	_logo.position = Vector3(0, 0.06, -4.3)
	room.add_child(_logo)
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.9
	cyl.bottom_radius = 0.95
	cyl.height = 0.12
	disc.mesh = cyl
	var disc_material := StandardMaterial3D.new()
	disc_material.albedo_color = Color("#1b2a3e")
	disc_material.metallic = 0.6
	disc_material.roughness = 0.3
	disc.material_override = disc_material
	disc.layers = ROOM_LAYER
	_logo.add_child(disc)
	for i in range(3):
		var arm := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.5, 0.04, 0.12)
		arm.mesh = box
		var glow := StandardMaterial3D.new()
		glow.albedo_color = Color("#54c2ff")
		glow.emission_enabled = true
		glow.emission = Color("#54c2ff")
		glow.emission_energy_multiplier = 1.4
		arm.material_override = glow
		arm.position.y = 0.08
		arm.rotation.y = i * PI / 3.0
		arm.layers = ROOM_LAYER
		_logo.add_child(arm)
	# Затемняющие панели поверх экранов управляют яркостью.
	_dims.clear()
	_dims["air"] = _dim_quad(Vector3(2.45, 2.75, -6.84 + 0.062), Vector2(4.5, 2.53))
	_dims["preview"] = _dim_quad(Vector3(-2.45, 2.75, -6.84 + 0.062), Vector2(4.5, 2.53))
	_dims["wall_l"] = _dim_quad(Vector3(-6.925, 2.5, -6.84 + 0.07), Vector2(3.52, 3.04))
	_dims["wall_r"] = _dim_quad(Vector3(6.925, 2.5, -6.84 + 0.07), Vector2(3.52, 3.04))
	sync_sponsor_ads()
	_active = true
	apply_all()


func _unshaded(texture: Texture2D, color: Color = Color.WHITE) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = texture
	material.albedo_color = color
	return material


func _dim_quad(pos: Vector3, size: Vector2) -> MeshInstance3D:
	var quad := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = size
	quad.mesh = mesh
	quad.position = pos
	quad.layers = ROOM_LAYER
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0, 0, 0, 0)
	quad.material_override = material
	room.add_child(quad)
	return quad


func set_active(on: bool) -> void:
	_active = on and room != null
	if on:
		apply_all()
	else:
		release()


# При выходе из студии стадион и звук возвращаются к обычным значениям.
func release() -> void:
	if stadium != null:
		stadium.set_ad_mode("rotate")
		stadium.set_ad_brightness(1.0)
		stadium.set_score_state(true, 1.0, "")
		stadium.set_flood(1.0)
		stadium.set_lighting("night")
		stadium.set_crowd_scale(1.0)
	if audio != null:
		audio.zone_gain = 1.0
		for key in audio.channel_level:
			audio.channel_level[key] = 1.0
			audio.channel_mute[key] = false


func apply_all() -> void:
	if room == null:
		return
	_apply_lights()
	_apply_led()
	_apply_stage()
	_apply_stadium()
	_apply_audio()


# ---------------- Свет студии ----------------

func set_scene(name: String, silent: bool = false) -> bool:
	for item: Dictionary in SCENES:
		if item["name"] == name:
			if not scene_unlocked(item):
				if not silent:
					director.notify("Сценарий «%s» откроется при улучшении студийного света (ур. %d)." % [name, item["need"]])
				return false
			scene = name
			for group: String in ["key", "accent", "wall", "spots"]:
				lights[group]["level"] = item[group]
				lights[group]["on"] = item[group] > 0.0
			_apply_lights()
			director.version += 1
			return true
	return false


# Временный сценарий (например «Гол» на несколько секунд), затем возврат.
func flash_scene(name: String, seconds: float) -> void:
	var back: String = scene if _scene_return == "" else _scene_return
	if set_scene(name, true):
		_scene_return = back
		_scene_timer = seconds


func set_light(group: String, on: bool, level: float, bump: bool = true) -> void:
	lights[group]["on"] = on
	lights[group]["level"] = clampf(level, 0.0, 1.5)
	_apply_lights()
	if bump:
		director.version += 1


func set_tone(value: float) -> bool:
	if light_level() < 3:
		director.notify("Регулировка цветовой температуры — с уровнем студийного света 3.")
		return false
	key_tone = clampf(value, 0.0, 1.0)
	_apply_lights()
	return true


func _group_energy(group: String) -> float:
	var data: Dictionary = lights[group]
	return BASE_ENERGY[group] * data["level"] if data["on"] else 0.0


func _apply_lights() -> void:
	if room == null:
		return
	var fault: bool = not director.fault_of("light").is_empty()
	var key_color: Color = Color("#ffd9a8").lerp(Color("#dfeaff"), key_tone)
	for i in range(_key_nodes.size()):
		var factor: float = 1.0
		if fault:
			factor = 0.15 if (int(_time * 9.0) + i * 3) % 5 < 2 else 0.8
		_key_nodes[i].light_energy = _group_energy("key") * factor
		_key_nodes[i].light_color = key_color
	if _accent_node != null:
		_accent_node.light_energy = _group_energy("accent")
		_accent_node.light_color = Color(STRIP_COLORS[strip_color])
	for node in _wall_nodes:
		node.light_energy = _group_energy("wall")
	var spots_dead: bool = not director.fault_of("stage").is_empty()
	for i in range(_spot_nodes.size()):
		var on: bool = spots[i]["on"] and lights["spots"]["on"] and not (spots_dead and i == 0)
		_spot_nodes[i].light_energy = BASE_ENERGY["spots"] * lights["spots"]["level"] if on else 0.0
		_spot_nodes[i].visible = _spot_nodes[i].light_energy > 0.0


# ---------------- LED-экраны студии ----------------

func led_source_name(which: String) -> String:
	return arg_list("lsrc")[led[which]["src"]]


func set_led_source(which: String, src: int) -> bool:
	src = clampi(src, 0, 2 + Cameras.NAMES.size())
	if src >= 3 and not can_use_camera_sources():
		director.notify("Вывод камер на LED-экраны — с уровнем LED-экранов 2.")
		return false
	led[which]["src"] = src
	_apply_led()
	director.version += 1
	return true


func set_led_brightness(which: String, value: float) -> void:
	led[which]["bright"] = clampf(value, 0.0, 1.0)
	_apply_led()


func set_wall(on: bool, value: float) -> void:
	led["wall"]["on"] = on
	led["wall"]["bright"] = clampf(value, 0.0, 1.0)
	_apply_led()
	director.version += 1


func _material_for(src: int) -> Material:
	match src:
		0: return _materials["off"]
		1: return _materials["preview"]
		2: return _materials["air"]
	return _materials["cam%d" % (src - 3)]


func _set_dim(key: String, brightness: float) -> void:
	var material: StandardMaterial3D = _dims[key].material_override
	material.albedo_color = Color(0, 0, 0, clampf(1.0 - brightness, 0.0, 1.0))


func _apply_led() -> void:
	if room == null:
		return
	var fault: bool = not director.fault_of("led").is_empty()
	var air_screens: Array = room.get("_air_screens")
	var preview_screens: Array = room.get("_preview_screens")
	var air_src: int = led["air"]["src"]
	for screen: MeshInstance3D in air_screens:
		screen.material_override = _materials["off"] if fault else _material_for(air_src)
	for screen: MeshInstance3D in preview_screens:
		screen.material_override = _material_for(led["preview"]["src"])
	_set_dim("air", led["air"]["bright"])
	_set_dim("preview", led["preview"]["bright"])
	var wall: float = led["wall"]["bright"] if led["wall"]["on"] else 0.0
	_set_dim("wall_l", 0.12 if fault else wall)
	_set_dim("wall_r", wall)


# ---------------- Сцена ----------------

func set_spot(index: int, on: bool) -> void:
	spots[index]["on"] = on
	_apply_lights()
	director.version += 1


func aim_spot(index: int, aim: int) -> bool:
	if not can_aim_spots():
		director.notify("Наведение прожекторов — с уровнем сценического оборудования 2.")
		return false
	spots[index]["aim"] = clampi(aim, 0, AIM_POINTS.size() - 1)
	_apply_stage()
	director.version += 1
	return true


func aim_all(aim: int) -> bool:
	if not can_aim_spots():
		director.notify("Наведение прожекторов — с уровнем сценического оборудования 2.")
		return false
	for i in range(spots.size()):
		spots[i]["aim"] = clampi(aim, 0, AIM_POINTS.size() - 1)
	_apply_stage()
	director.version += 1
	return true


func set_logo(speed_index: int) -> bool:
	if not can_use_stage_effects():
		director.notify("Вращение логотипа и режимы ленты — с уровнем сценического оборудования 3.")
		return false
	logo_speed = clampi(speed_index, 0, LOGO_SPEEDS.size() - 1)
	director.version += 1
	return true


func set_strip(mode: int, color: int) -> bool:
	if (mode != 0 or color != 0) and not can_use_stage_effects():
		director.notify("Режимы и цвета ленты — с уровнем сценического оборудования 3.")
		return false
	strip_mode = clampi(mode, 0, STRIP_MODES.size() - 1)
	strip_color = clampi(color, 0, STRIP_COLORS.size() - 1)
	_apply_lights()
	director.version += 1
	return true


func _apply_stage() -> void:
	if room == null:
		return
	for i in range(_spot_nodes.size()):
		var spot: SpotLight3D = _spot_nodes[i]
		var target: Vector3 = AIM_POINTS[spots[i]["aim"]]
		if spot.is_inside_tree():
			spot.look_at(room.to_global(target), Vector3.UP)
		var color: Color = Color("#fff1d0") if i != 1 else Color(STRIP_COLORS[strip_color]).lerp(Color.WHITE, 0.5)
		spot.light_color = color


# ---------------- Пресеты камер ----------------

func save_preset(slot: int, on_air: bool) -> void:
	var source: Dictionary = director.air if on_air else director.preview
	presets[slot] = {"set": true, "cam": source["cam"], "zoom": source["zoom"], "pan": source["pan"]}
	director.notify("Пресет %d сохранён: %s, масштаб %.2f." % [slot + 1, Cameras.NAMES[source["cam"]], source["zoom"]])
	director.version += 1


# Вызывает пресет в превью (или сразу в эфир, если on_air).
func recall_preset(slot: int, on_air: bool = false) -> bool:
	var data: Dictionary = presets[slot]
	if not data["set"]:
		director.notify("Пресет %d пуст." % (slot + 1))
		return false
	if director.air["replay"] and on_air:
		return false
	director.set_preview(data["cam"])
	director.preview["zoom"] = data["zoom"]
	director.preview["pan"] = data["pan"]
	if on_air:
		director.take("cut", "staff")
	return true


# ---------------- Стадион ----------------

func sync_sponsor_ads() -> void:
	if stadium == null:
		return
	var names: Array = []
	var colors: Array = []
	for sponsor: Dictionary in director.eco.sponsors:
		if sponsor["active"]:
			names.append(sponsor["name"])
			colors.append(sponsor["color"])
	stadium.set_sponsor_ads(names, colors)
	_apply_stadium_ads()


func set_ads(mode_index: int) -> bool:
	if mode_index >= 2 and not can_use_stadium_extras():
		director.notify("Показ одного спонсора на всех бортах — с уровнем LED-экранов 3.")
		return false
	if mode_index >= 2 and not director.eco.sponsors[mode_index - 2]["active"]:
		director.notify("Нет контракта со спонсором «%s»." % director.eco.sponsors[mode_index - 2]["name"])
		return false
	stadium_state["ads"] = mode_index
	_apply_stadium_ads()
	director.version += 1
	return true


func _apply_stadium_ads() -> void:
	if stadium == null or not _active:
		return
	var mode_index: int = stadium_state["ads"]
	if mode_index == 0:
		stadium.set_ad_mode("rotate")
	elif mode_index == 1:
		stadium.set_ad_mode("off")
	else:
		var wanted: String = director.eco.sponsors[mode_index - 2]["name"]
		var at: int = stadium.ad_names.find(wanted)
		if at < 0:
			stadium.set_ad_mode("rotate")
		else:
			stadium.set_ad_mode("single", at)
	stadium.set_ad_brightness(stadium_state["ad_bright"])


func set_ad_brightness(value: float) -> void:
	stadium_state["ad_bright"] = clampf(value, 0.0, 1.0)
	_apply_stadium_ads()


func ad_shares() -> Dictionary:
	if stadium == null or not _active:
		return {}
	return stadium.ad_shares()


func set_score(on: bool, bright: float) -> void:
	stadium_state["score_on"] = on
	stadium_state["score_bright"] = clampf(bright, 0.0, 1.0)
	_apply_stadium()
	director.version += 1


func set_message(index: int) -> bool:
	if index > 0 and not can_use_stadium_extras():
		director.notify("Сообщения на табло — с уровнем LED-экранов 3.")
		return false
	stadium_state["message"] = clampi(index, 0, MESSAGES.size() - 1)
	_apply_stadium()
	director.version += 1
	return true


func set_flood(index: int) -> void:
	stadium_state["flood"] = clampi(index, 0, FLOOD_LEVELS.size() - 1)
	_apply_stadium()
	director.version += 1


func set_stadium_lighting(index: int) -> void:
	stadium_state["lighting"] = 2  # матчи проходят только ночью
	_apply_stadium()
	director.version += 1


func set_crowd(index: int) -> void:
	stadium_state["crowd"] = clampi(index, 0, CROWD_VALUES.size() - 1)
	_apply_stadium()
	director.version += 1


func _apply_stadium() -> void:
	if stadium == null or not _active:
		return
	var broken: bool = not director.fault_of("led").is_empty()
	stadium.set_score_state(stadium_state["score_on"] and not broken, stadium_state["score_bright"],
		MESSAGES[stadium_state["message"]])
	stadium.set_lighting(LIGHTING_KEYS[stadium_state["lighting"]])
	stadium.set_flood(FLOOD_LEVELS[stadium_state["flood"]])
	stadium.set_crowd_scale(CROWD_VALUES[stadium_state["crowd"]])
	_apply_stadium_ads()


# ---------------- Звук ----------------

func set_channel(name: String, level: float) -> void:
	audio_levels[name] = clampf(level, 0.0, 1.5)
	_apply_audio()


func set_mute(name: String, mute: bool) -> void:
	audio_mute[name] = mute
	_apply_audio()
	director.version += 1


func set_zone(name: String, level: float) -> void:
	zones[name] = clampf(level, 0.0, 1.5)
	_apply_audio()


func set_master(value: float) -> void:
	master = clampf(value, 0.0, 1.0)
	_apply_audio()


func _apply_audio() -> void:
	if audio == null or not _active:
		return
	for key in audio_levels:
		audio.channel_level[key] = audio_levels[key]
		audio.channel_mute[key] = audio_mute[key]
	audio.zone_gain = zones[current_zone]
	audio.volume = master


# ---------------- Потребление ----------------

func power_per_minute() -> float:
	var total: float = 0.0
	for group: String in ["key", "accent", "wall", "spots"]:
		total += POWER[group] * (lights[group]["level"] if lights[group]["on"] else 0.0)
	total += POWER["led_air"] * led["air"]["bright"] * (0.0 if led["air"]["src"] == 0 else 1.0)
	total += POWER["led_preview"] * led["preview"]["bright"] * (0.0 if led["preview"]["src"] == 0 else 1.0)
	total += POWER["led_wall"] * led["wall"]["bright"] * (1.0 if led["wall"]["on"] else 0.0)
	total += POWER["strip"] + (POWER["logo"] if logo_speed > 0 else 0.0)
	var floods: float = FLOOD_LEVELS[stadium_state["flood"]]
	total += POWER["flood"] * floods
	total += POWER["score"] * stadium_state["score_bright"] * (1.0 if stadium_state["score_on"] else 0.0)
	total += POWER["ads"] * stadium_state["ad_bright"] * (0.0 if stadium_state["ads"] == 1 else 1.0)
	return total * (1.0 - 0.1 * (light_level() - 1)) * 0.4


# ---------------- Кадр ----------------

func update(delta: float) -> void:
	_time += delta
	if _scene_timer > 0.0:
		_scene_timer -= delta
		if _scene_timer <= 0.0:
			var back: String = _scene_return
			_scene_return = ""
			set_scene(back, true)
	if room == null or not _active:
		return
	if not director.fault_of("light").is_empty():
		_flicker -= delta
		if _flicker <= 0.0:
			_flicker = 0.08
			_apply_lights()
	# Лента на ферме: постоянная, пульсирующая или бегущая.
	if _strip_material != null:
		var color: Color = Color(STRIP_COLORS[strip_color])
		var energy: float = 1.6 * lights["accent"]["level"] if lights["accent"]["on"] else 0.05
		if strip_mode == 1:
			energy *= 0.55 + 0.45 * sin(_time * 4.0)
		elif strip_mode == 2:
			color = Color.from_hsv(fposmod(_time * 0.15, 1.0), 0.8, 1.0)
		_strip_material.albedo_color = color
		_strip_material.emission = color
		_strip_material.emission_energy_multiplier = energy
	if _logo != null:
		var dead: bool = not director.fault_of("stage").is_empty()
		_logo.rotation.y += delta * (0.0 if dead else LOGO_SPEEDS[logo_speed])
	_zone_timer -= delta
	if _zone_timer <= 0.0:
		_zone_timer = 0.25
		_update_zone()


func _update_zone() -> void:
	var camera: Camera3D = room.get_viewport().get_camera_3d()
	if camera == null:
		return
	var local: Vector3 = room.to_local(camera.global_position)
	var zone: String = "hall"
	if local.x > 7.8:
		zone = "server"
	elif local.z < -3.0:
		zone = "stage"
	if zone != current_zone:
		current_zone = zone
		_apply_audio()
		director.version += 1
	elif audio != null and absf(audio.zone_gain - zones[zone]) > 0.001:
		_apply_audio()


# ---------------- Сохранение ----------------

func to_save() -> Dictionary:
	var preset_data: Array = []
	for p in presets:
		preset_data.append({"set": p["set"], "cam": p["cam"], "zoom": p["zoom"], "pan": [p["pan"].x, p["pan"].y]})
	return {"lights": lights, "tone": key_tone, "scene": scene, "led": led, "spots": spots, "strip_mode": strip_mode,
		"strip_color": strip_color, "logo": logo_speed, "presets": preset_data, "stadium": stadium_state,
		"audio_levels": audio_levels, "audio_mute": audio_mute, "zones": zones, "master": master}


func from_save(data: Dictionary) -> void:
	for key: String in ["lights", "led", "stadium", "audio_levels", "audio_mute", "zones"]:
		var target: Dictionary = {"lights": lights, "led": led, "stadium": stadium_state, "audio_levels": audio_levels,
			"audio_mute": audio_mute, "zones": zones}[key]
		var saved: Variant = data.get(key, {})
		if saved is Dictionary:
			for sub in saved:
				if target.has(sub):
					if target[sub] is Dictionary and saved[sub] is Dictionary:
						for leaf in saved[sub]:
							target[sub][leaf] = saved[sub][leaf]
					else:
						target[sub] = saved[sub]
	key_tone = float(data.get("tone", key_tone))
	scene = String(data.get("scene", scene))
	strip_mode = int(data.get("strip_mode", 0))
	strip_color = int(data.get("strip_color", 0))
	logo_speed = int(data.get("logo", logo_speed))
	master = float(data.get("master", master))
	var saved_spots: Variant = data.get("spots", [])
	if saved_spots is Array:
		for i in range(mini(saved_spots.size(), spots.size())):
			spots[i]["on"] = bool(saved_spots[i]["on"])
			spots[i]["aim"] = int(saved_spots[i]["aim"])
	var saved_presets: Variant = data.get("presets", [])
	if saved_presets is Array:
		for i in range(mini(saved_presets.size(), presets.size())):
			var p: Dictionary = saved_presets[i]
			presets[i] = {"set": bool(p["set"]), "cam": int(p["cam"]), "zoom": float(p["zoom"]),
				"pan": Vector2(p["pan"][0], p["pan"][1])}
	apply_all()
