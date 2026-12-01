extends Node

## 全局背景音乐，挂在 autoload 上。
##
## 曲目来自两个 MusicSet：
##   · audio/menu_music.tres  —— 菜单
##   · audio/game_music.tres  —— 主世界（新加的 ambient deep bubbly rumble loop）
##
## 每条 MusicLayer 自己配 stream / volume_db / bus / loop。切模式只是把所有层
## 交叉到各自的目标音量，播放器不重开；主世界不再静音。

const MENU_SET_PATH := "res://audio/menu_music.tres"
const GAME_SET_PATH := "res://audio/game_music.tres"

var _players: Array[AudioStreamPlayer] = []
var _player_mode: Array[StringName] = []
var _targets: Array[float] = []
var _fade: Tween
var _mode: StringName = &"menu"
var _started := false
var _fading_out := false


func _ready() -> void:
	_load_set(MENU_SET_PATH, &"menu")
	_load_set(GAME_SET_PATH, &"game")
	_started = not _players.is_empty()
	_fade_to_targets(2.2)


## 菜单 / 主世界。只改音量，不重开播放器；切场景时尾巴自动接上。
func set_mode(mode: StringName, seconds := 1.2) -> void:
	if _fading_out or mode == _mode:
		return
	_mode = mode
	_fade_to_targets(seconds)


## 退出用：所有层淡出并停止。
func fade_out_all(seconds := 1.0) -> void:
	if _fading_out:
		return
	_fading_out = true
	if _fade != null:
		_fade.kill()
	_fade = create_tween().set_parallel(true)
	for p in _players:
		_fade.tween_property(p, "volume_db", -60.0, seconds)
	await get_tree().create_timer(seconds).timeout
	for p in _players:
		p.stop()


## 调试/探针
func playing() -> bool:
	return _started and not _players.is_empty() and _players[0].playing


func position() -> float:
	return _players[0].get_playback_position() if not _players.is_empty() else 0.0


func _load_set(path: String, mode: StringName) -> void:
	var music_set := load(path)
	var layers: Array = music_set.get("layers") if music_set != null else []
	for i in layers.size():
		var layer: Resource = layers[i]
		var stream := layer.get("stream") as AudioStream
		if stream == null:
			continue
		var p := AudioStreamPlayer.new()
		p.name = "%s_%d" % [mode, i]
		p.stream = stream
		p.bus = layer.get("bus")
		p.volume_db = -60.0
		add_child(p)

		if bool(layer.get("loop")):
			if stream is AudioStreamWAV:
				var wav := stream as AudioStreamWAV
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav.loop_begin = 0
				var frames := int(wav.get_length() * wav.mix_rate)
				if frames > 0:
					wav.loop_end = frames
			elif stream is AudioStreamMP3:
				(stream as AudioStreamMP3).loop = true

		p.play()
		_players.append(p)
		_player_mode.append(mode)
		_targets.append(float(layer.get("volume_db")))


func _fade_to_targets(seconds: float) -> void:
	if _fade != null:
		_fade.kill()
	_fade = create_tween().set_parallel(true)
	for i in _players.size():
		var db := _targets[i] if _player_mode[i] == _mode else -60.0
		_fade.tween_property(_players[i], "volume_db", db, seconds)
