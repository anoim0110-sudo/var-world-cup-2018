extends RefCounted
# Список доступных VAR-комнат. Загружается только выбранная.

const LIST: Array[Dictionary] = [
	{"name": "Основная VAR", "script": "res://scripts/room_controller.gd", "preview": "res://previews/room0.png",
		"info": "Классическая комната: видеостена на десять экранов, три пульта VAR и AVAR, панорамное окно на поле.",
		"places": "3 рабочих места · 16 × 12 м"},
	{"name": "VIP VAR", "script": "res://scripts/room_vip.gd", "preview": "res://previews/room1.png",
		"info": "Ложа на трибуне: эркерное остекление почти до пола, дерево и кожа, большой центральный экран, бар и лаунж.",
		"places": "2 рабочих места · 14 × 11 м"},
	{"name": "Original VAR", "script": "res://scripts/room_original.gd", "preview": "res://previews/room2.png",
		"info": "Аппаратная в телевизионном фургоне: тесный проход, стена из двадцати с лишним мониторов, стойки и пульт режиссёра. Без окон.",
		"places": "3 рабочих места · 4,8 × 13 м"},
	{"name": "Малая VAR", "script": "res://scripts/room_small.gd", "preview": "res://previews/room3.png",
		"info": "Кабина на одного: угловой стол, восемь мониторов, акустическая плитка и узкое окно на поле.",
		"places": "1 рабочее место · 6,4 × 5,6 м"},
	{"name": "Продвинутая VAR", "script": "res://scripts/room_advanced.gd", "preview": "res://previews/room4.png",
		"info": "Операционный зал: дуга мониторов, пять станций, серверная за стеклом и тактический стол с живой картой матча.",
		"places": "5 рабочих мест · 18 × 14 м"},
	{"name": "Broadcast Center", "script": "res://scripts/room_broadcast.gd", "preview": "res://previews/room5.png",
		"mode": "broadcast",
		"info": "РЕЖИМ ТЕЛЕТРАНСЛЯЦИИ: вы выбираете камеры, делаете повторы, выводите графику и статистику — сами или с нанятой командой.",
		"places": "6 рабочих мест · 20 × 14 м"},
]
