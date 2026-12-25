extends Node
# Все звуки синтезируются при запуске — внешние файлы не нужны.

const MIX := 22050

var _crowd: AudioStreamPlayer = null
var _whistle: AudioStreamPlayer = null
var _beep: AudioStreamPlayer = null
var _cheer: float = 0.0
var _kick: AudioStreamPlayer = null
var _post: AudioStreamPlayer = null
var volume: float = 0.7
var gain: float = 1.0 # технические сбои трансляции
# Каналы микшера студии: уровень 0..1.5 и Mute (используются пультом звукорежиссёра).
var channel_level: Dictionary = {"crowd": 1.0, "whistle": 1.0, "kick": 1.0, "beep": 1.0}
var channel_mute: Dictionary = {"crowd": false, "whistle": false, "kick": false, "beep": false}
var zone_gain: float = 1.0 # звуковая зона, в которой находится слушатель


func channel(name: String) -> float:
	return 0.0 if channel_mute[name] else channel_level[name] * zone_gain


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var low: float = 0.0
	var mid: float = 0.0
	var samples := PackedFloat32Array()
	samples.resize(MIX * 6)
	for i in range(samples.size()):
		var white: float = rng.randf_range(-1.0, 1.0)
		low += 0.035 * (white - low)
		mid += 0.25 * (white - mid)
		var swell: float = 0.8 + 0.2 * sin(TAU * i / samples.size() * 3.0)
		samples[i] = (low * 1.8 + (mid - low) * 0.25) * swell
	_crowd = _player(_wav(samples, true))
	_crowd.play()
	_whistle = _player(_wav(_tone(2350.0, 0.6, 28.0), false))
	_beep = _player(_wav(_tone(880.0, 0.35, 8.0), false))
	_kick = _player(_wav(_thud(110.0, 0.12, 40.0), false))
	_post = _player(_wav(_thud(640.0, 0.4, 12.0), false))


func _tone(frequency: float, seconds: float, trill: float) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(int(MIX * seconds))
	for i in range(samples.size()):
		var t: float = float(i) / MIX
		var fade: float = minf(1.0, minf(t * 40.0, (seconds - t) * 12.0))
		samples[i] = sin(TAU * frequency * t + sin(TAU * trill * t) * 3.0) * 0.3 * fade
	return samples


# Затухающий удар: мяч по ноге или штанге.
func _thud(frequency: float, seconds: float, decay: float) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(int(MIX * seconds))
	for i in range(samples.size()):
		var t: float = float(i) / MIX
		samples[i] = sin(TAU * frequency * t) * exp(-t * decay) * 0.6
	return samples


func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = samples.size()
	return stream


func _player(stream: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	add_child(player)
	return player


func whistle() -> void:
	_whistle.volume_db = linear_to_db(maxf(0.001, volume * 0.6 * channel("whistle")))
	_whistle.play()


func beep() -> void:
	_beep.volume_db = linear_to_db(maxf(0.001, volume * 0.8 * channel("beep")))
	_beep.play()


func cheer() -> void:
	_cheer = 1.0


func excitement() -> float:
	return _cheer


func _process(delta: float) -> void:
	_cheer = maxf(0.0, _cheer - delta * 0.2)
	# За стеклом комнаты толпа звучит приглушённо.
	_crowd.volume_db = linear_to_db(maxf(0.001, volume * gain * channel("crowd") * (0.35 + _cheer * 0.65)))


func kick() -> void:
	_kick.volume_db = linear_to_db(maxf(0.001, volume * 0.35 * channel("kick")))
	_kick.play()


func post() -> void:
	_post.volume_db = linear_to_db(maxf(0.001, volume * 0.6 * channel("kick")))
	_post.play()


func cheer_small() -> void:
	_cheer = maxf(_cheer, 0.55)
