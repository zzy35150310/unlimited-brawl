extends Node
## 音效：程序化生成音（AudioStreamWAV 运行时合成，无外部素材依赖）

var volume: float = 1.0

var _cache: Dictionary = {}
var _player: AudioStreamPlayer

func _ready() -> void:
	_player = AudioStreamPlayer.new()
	add_child(_player)
	# 读取存档里的音量设置（SaveMgr 在 Sfx 之前加载）
	set_volume(float(SaveMgr.settings.get("volume", 1.0)))

## 设置音量（0~1）。音量交给 AudioStreamPlayer 处理，
## 不烘进生成的波形里，这样调节后已缓存的音效也会立刻生效。
func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	_player.volume_db = -80.0 if volume <= 0.001 else linear_to_db(volume)

func _spec(name: String) -> Dictionary:
	match name:
		"move":
			return {"f": 620.0, "f2": 0.0, "dur": 0.06, "type": "square", "vol": 0.22}
		"confirm":
			return {"f": 760.0, "f2": 0.0, "dur": 0.12, "type": "sine", "vol": 0.4}
		"lock":
			return {"f": 460.0, "f2": 720.0, "dur": 0.2, "type": "sine", "vol": 0.45}
		"error":
			return {"f": 165.0, "f2": 0.0, "dur": 0.22, "type": "saw", "vol": 0.3}
		"hit":
			return {"f": 220.0, "f2": 0.0, "dur": 0.08, "type": "noise", "vol": 0.5}
	return {}

func _gen(name: String) -> AudioStreamWAV:
	var sp := _spec(name)
	var rate := 22050
	var n := int(sp["dur"] * rate)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var f: float = sp["f"]
	var f2: float = sp.get("f2", 0.0)
	var half := n / 2 if f2 > 0.0 else n
	for i in n:
		var tt := float(i) / float(rate)
		var fr := f if i < half else f2
		var v := 0.0
		var env := 1.0 - float(i) / float(n)
		match String(sp["type"]):
			"sine":
				v = sin(tt * fr * TAU)
			"square":
				v = 1.0 if fmod(tt * fr, 1.0) < 0.5 else -1.0
			"saw":
				v = fmod(tt * fr, 1.0) * 2.0 - 1.0
			"noise":
				v = randf() * 2.0 - 1.0
		var s := int(clamp(v * env * float(sp["vol"]), -1.0, 1.0) * 32000.0)
		bytes.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = bytes
	return wav

func play(name: String) -> void:
	if not _cache.has(name):
		_cache[name] = _gen(name)
	_player.stream = _cache[name]
	_player.play()

func play_hit() -> void:
	play("hit")

## 立刻停掉正在播的音效并释放缓存（切场景、测试收尾、退出前都可调用）
func stop_all() -> void:
	if is_instance_valid(_player):
		_player.stop()
		_player.stream = null
	_cache.clear()
