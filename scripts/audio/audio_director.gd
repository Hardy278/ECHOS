extends Node

## 音频导演（autoload：`Audio`）：全局声道池。
##
## 分工：能力说"我发什么、在哪儿"（AudioProfile + 世界坐标），
## 导演说"给不给你喇叭"。它只干四件事：建池、分配/回收、按 importance 抢占、
## 维持 sustain 循环。
##
## **不碰声场、不读回、不做随机。** 声场那边的 amp 只服务画面和门的阈值。
##
## 声道池挂在 root 而不是房间下：RoomSystem 切房会 queue_free 掉旧房间，
## 声音如果挂在房间里，一声关门会被砍在中间。挂在 root 上，尾巴自然响完。

## 池子大小。硬左右分声需要双声道槽，所以比原来多一倍。
const POOL := 24
## 普通声音用不满整池：最后这几条留给 importance >= AudioProfile.CRITICAL。
const RESERVE := 2
## 横向多远完全分到左/右；这个范围内做等功率交叉，不硬切。
const PAN_RANGE := 48.0

## 总开关。**运行时**在远程检查器里关掉它，整条音频链路立刻变空操作，
## 用来现场判断"某个掉帧到底是不是音频的锅"。
@export var enabled := true

var _world: Node2D
var _idle: Array[AudioStreamPlayer] = []
## UI 点击等非空间声音：没有位置，也不参与距离衰减。
var _ui_player: AudioStreamPlayer
## 正在响的一次性声道：[{p, profile, imp}]
var _live: Array = []
## sustain 循环：profile → {pL, pR, owner, at}
var _loops: Dictionary = {}
## profile → 变体游标（轮转）
var _rot: Dictionary = {}
## 去重键 → 上次触发的 msec
var _last: Dictionary = {}
## 听者位置：角色的耳朵，不是相机
var _listener := Vector2(240, 135)


func _ready() -> void:
	_build_buses()
	_world = Node2D.new()
	_world.name = "Voices"
	add_child(_world)
	for i in POOL:
		var p := _make_player()
		_world.add_child(p)
		_idle.append(p)


func _make_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = &"Dry"
	return p


## Dry / Wet / Tick / UI 四条基础总线；Master 上挂限幅。
func _build_buses() -> void:
	for bus_name in ["Dry", "Wet", "Tick", "UI"]:
		if AudioServer.get_bus_index(bus_name) != -1:
			continue
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, &"Master")

	# 湿声总线：给 tick/钟声一点空间感
	var wet := AudioServer.get_bus_index(&"Wet")
	if wet != -1 and AudioServer.get_bus_effect_count(wet) == 0:
		var rev := AudioEffectReverb.new()
		rev.room_size = 0.65
		rev.damping = 0.55
		rev.wet = 0.38
		rev.dry = 0.0
		AudioServer.add_bus_effect(wet, rev)

	# 干声总线：保持中性，真正的左右分离交给下面的 L/R 总线。
	var dry := AudioServer.get_bus_index(&"Dry")
	if dry != -1 and AudioServer.get_bus_effect_count(dry) == 0:
		var stereo := AudioEffectStereoEnhance.new()
		stereo.pan_pullout = 1.0
		AudioServer.add_bus_effect(dry, stereo)

	# 每个基础总线派生 L/R 两条硬声部。
	for base in ["Dry", "Wet", "Tick"]:
		for side in ["L", "R"]:
			var bus_name := "%s_%s" % [side, base]
			if AudioServer.get_bus_index(bus_name) != -1:
				continue
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, StringName(base))
			var panner := AudioEffectPanner.new()
			panner.pan = -1.0 if side == "L" else 1.0
			AudioServer.add_bus_effect(idx, panner)

	# 钟 tick 专用：只切高频，不加混响
	var tick_bus := AudioServer.get_bus_index(&"Tick")
	if tick_bus != -1 and AudioServer.get_bus_effect_count(tick_bus) == 0:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 2200.0
		AudioServer.add_bus_effect(tick_bus, lp)

	# UI 点击：削掉高频，避免按键声太尖
	var ui_bus := AudioServer.get_bus_index(&"UI")
	if ui_bus != -1 and AudioServer.get_bus_effect_count(ui_bus) == 0:
		var ui_lp := AudioEffectLowPassFilter.new()
		ui_lp.cutoff_hz = 1600.0
		AudioServer.add_bus_effect(ui_bus, ui_lp)

	# 十几个声源 + 一声喊，不限幅就削顶。
	var master := AudioServer.get_bus_index(&"Master")
	if master != -1 and AudioServer.get_bus_effect_count(master) == 0:
		for cls in ["AudioEffectHardLimiter", "AudioEffectLimiter"]:
			if not ClassDB.class_exists(cls):
				continue
			AudioServer.add_bus_effect(master, ClassDB.instantiate(cls))
			break


func _process(_delta: float) -> void:
	# finished 信号在换流 / stop() 时不一定发，统一每帧扫 playing 更省心。
	for i in range(_live.size() - 1, -1, -1):
		var e: Dictionary = _live[i]
		var p: AudioStreamPlayer = e.p
		if not is_instance_valid(p) or not p.playing:
			_live.remove_at(i)
			if is_instance_valid(p) and not _idle.has(p):
				_idle.append(p)

	# 持有者没了（切房会把整间房的能力一起释放）→ 循环跟着走。
	for prof in _loops.keys():
		var e: Dictionary = _loops[prof]
		if not is_instance_valid(e.owner):
			release(prof)

	var pl := get_tree().get_first_node_in_group("player") as Node2D
	if pl != null:
		_listener = pl.global_position

	# 循环也要跟着听者走，否则钟声会停在创建时的左右位置。
	for prof in _loops.keys():
		var e: Dictionary = _loops[prof]
		if not is_instance_valid(e.pL) or not is_instance_valid(e.pR):
			continue
		var at: Vector2 = e.at
		if e.owner is Node2D:
			at = (e.owner as Node2D).global_position
		_apply_loop_pan(e, at)


# ---------------------------------------------------------------- 对外

## 非空间的 UI 声音（按钮点击等）。
func play_ui(profile: AudioProfile) -> void:
	if not enabled or profile == null or profile.is_silent():
		return
	if _ui_player == null:
		_ui_player = AudioStreamPlayer.new()
		_ui_player.name = "UI"
		_ui_player.bus = &"UI"
		add_child(_ui_player)
	_ui_player.stream = _next_stream(profile)
	_ui_player.volume_db = profile.volume_db
	_ui_player.play()


## 一次性声音。`key` 非空时按 profile.min_interval 去重（同一把门的两次触发）。
func play(profile: AudioProfile, at: Vector2, key := "") -> void:
	if not enabled:
		return
	if profile == null or profile.is_silent():
		return                    # 没做素材 = 静默，不借声道也不报警
	if not key.is_empty() and _too_soon(profile, key):
		return
	var pl := get_tree().get_first_node_in_group("player") as Node2D
	if pl != null:
		_listener = pl.global_position
	var stream := _next_stream(profile)
	if stream == null:
		return
	var gains := _pan_gains(at)
	var left := _take_slot(profile.importance)
	if left == null:
		return
	var right := _take_slot(profile.importance)
	_setup_voice(left, stream, at, profile, "L", gains.x)
	_live.append({"p": left, "profile": profile, "imp": profile.importance})
	if right != null:
		_setup_voice(right, stream, at, profile, "R", gains.y)
		_live.append({"p": right, "profile": profile, "imp": profile.importance})
	if not key.is_empty():
		_last[key] = Time.get_ticks_msec()


## 等功率交叉：一条声源由 L/R 两个播放器同时播放，靠音量而不是切总线来定位。
func _setup_voice(p: AudioStreamPlayer, stream: AudioStream, at: Vector2,
		profile: AudioProfile, side: String, gain: float) -> void:
	p.stream = stream
	p.bus = _side_bus(profile.bus, side)
	p.pitch_scale = 1.0
	p.volume_db = profile.volume_db + _distance_db(at, profile) \
			+ linear_to_db(maxf(gain, 0.001))
	p.play()


## 持续声音：**同一个 profile 只占一条循环**（7 个果实 = 1 条）。
## 位置只接受离听者更近的那个贡献者——7 个来源每帧轮流写位置会抖。
func sustain(profile: AudioProfile, at: Vector2, owner: Node) -> void:
	if not enabled:
		return
	if profile == null or profile.is_silent() or owner == null:
		return
	var pl := get_tree().get_first_node_in_group("player") as Node2D
	if pl != null:
		_listener = pl.global_position
	var e = _loops.get(profile)
	if e != null:
		var cur_l: AudioStreamPlayer = e.pL
		var cur_r: AudioStreamPlayer = e.pR
		if is_instance_valid(cur_l) and cur_l.playing:
			e.owner = owner                     # 续期：还有人在响
			if e.at != at or e.listener != _listener:
				_apply_loop_pan(e, at)
			return
	var stream := _next_stream(profile)
	if stream == null:
		return
	var gains := _pan_gains(at)
	var left := _take_slot(AudioProfile.CRITICAL)   # 循环不被抢
	var right := _take_slot(AudioProfile.CRITICAL)
	if left == null or right == null:
		if left != null:
			left.stop()
			_idle.append(left)
		return
	_setup_voice(left, stream, at, profile, "L", gains.x)
	_setup_voice(right, stream, at, profile, "R", gains.y)
	_loops[profile] = {
		"pL": left, "pR": right, "owner": owner,
		"profile": profile, "profile_bus": profile.bus,
		"profile_volume": profile.volume_db,
		"at": at, "listener": _listener,
	}


func _apply_loop_pan(e: Dictionary, at: Vector2) -> void:
	var gains := _pan_gains(at)
	var cur_l: AudioStreamPlayer = e.pL
	var cur_r: AudioStreamPlayer = e.pR
	cur_l.bus = _side_bus(e.profile_bus, "L")
	cur_r.bus = _side_bus(e.profile_bus, "R")
	cur_l.volume_db = e.profile_volume + _distance_db(at, e.profile) \
			+ linear_to_db(maxf(gains.x, 0.001))
	cur_r.volume_db = e.profile_volume + _distance_db(at, e.profile) \
			+ linear_to_db(maxf(gains.y, 0.001))
	e.at = at
	e.listener = _listener


## 收掉一条循环（激波推进结束、持有者要走）。
func release(profile: AudioProfile) -> void:
	if profile == null:
		return
	var e = _loops.get(profile)
	if e == null:
		return
	_loops.erase(profile)
	for p in [e.pL, e.pR]:
		if is_instance_valid(p):
			p.stop()
			if not _idle.has(p):
				_idle.append(p)


## 切房 / 重开时清干净（现在没人调，留给以后"整房静音"用）。
func stop_all() -> void:
	for i in range(_live.size() - 1, -1, -1):
		var p: AudioStreamPlayer = _live[i].p
		if is_instance_valid(p):
			p.stop()
			if not _idle.has(p):
				_idle.append(p)
	_live.clear()
	for prof in _loops.keys().duplicate():
		release(prof)


func stats() -> String:
	return "声道 %d/%d · 循环 %d" % [_live.size(), POOL, _loops.size()]


func listener_position() -> Vector2:
	return _listener


func live_count() -> int:
	return _live.size()


func idle_count() -> int:
	return _idle.size()


func loop_count() -> int:
	return _loops.size()


# ---------------------------------------------------------------- 内部

## 左右完全分开的两条总线；横向距离在 PAN_RANGE 内做等功率交叉，不做硬切。
func _side_bus(base: StringName, side: String) -> StringName:
	var bus_name := "%s_%s" % [side, base]
	return StringName(bus_name) if AudioServer.get_bus_index(bus_name) != -1 else base


## 返回 (left_gain, right_gain)，等功率。
func _pan_gains(at: Vector2) -> Vector2:
	var t := clampf((at.x - _listener.x) / PAN_RANGE, -1.0, 1.0)
	# 近中心也更快偏向一侧，避免左右听起来差不多；仍然连续，不硬切。
	var pan := signf(t) * pow(absf(t), 0.65)
	return Vector2(sqrt((1.0 - pan) * 0.5), sqrt((1.0 + pan) * 0.5))


## 普通播放器没有 2D 衰减，距离音量在这里手动算。
func _distance_db(at: Vector2, profile: AudioProfile) -> float:
	if profile.max_distance <= 0.0:
		return 0.0
	var d := at.distance_to(_listener)
	if d >= profile.max_distance:
		return -60.0
	var falloff := pow(1.0 - d / profile.max_distance, maxf(profile.attenuation, 0.01))
	return linear_to_db(maxf(falloff, 0.001))


func _take_slot(imp: int) -> AudioStreamPlayer:
	var reserved := 0 if imp >= AudioProfile.CRITICAL else RESERVE
	if _idle.size() <= reserved:
		var v := _weakest(imp)
		if v < 0:
			return null
		var p: AudioStreamPlayer = _live[v].p
		_live.remove_at(v)
		p.stop()
		return p
	return _idle.pop_back()


## 池里比 imp 更不重要的那条的下标；没有就 -1。
func _weakest(imp: int) -> int:
	var worst := -1
	var low := imp
	for i in _live.size():
		var e: Dictionary = _live[i]
		if e.imp >= AudioProfile.CRITICAL:
			continue                      # 关键音永远不被抢
		if e.imp < low:
			low = e.imp
			worst = i
	return worst


func _too_soon(profile: AudioProfile, key: String) -> bool:
	if profile.min_interval <= 0.0 or not _last.has(key):
		return false
	var elapsed := Time.get_ticks_msec() - int(_last[key])
	return elapsed < int(profile.min_interval * 1000.0)


## 变体轮转：不是随机，所以每条变体都一定会被用到，也一定可复现。
func _next_stream(profile: AudioProfile) -> AudioStream:
	var n := profile.streams.size()
	if n <= 0:
		return null
	var i := int(_rot.get(profile, 0)) % n
	_rot[profile] = (i + 1) % n
	return profile.streams[i]
