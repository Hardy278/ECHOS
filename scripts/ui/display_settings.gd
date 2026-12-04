extends Node

## 窗口策略（autoload）。只动 OS 窗口，不动基准视口/相机。
##
## 为什么只改窗口：世界尺子固定 480×270（EchoField），房间一屏一间，
## 相机固定在 (240,135)、zoom 2，所以逻辑分辨率永远是 960×540。
## 画面缩放交给 project.godot 的 canvas_items + keep：
## 等比塞满窗口，多出来的地方留黑边，画面永远不变形、不裁切。
##
## 这里只管四件事：窗口开多大、开在哪块屏、最小能多小、下次启动记住。

const CONFIG_PATH := "user://settings.cfg"
const CONFIG_VERSION := 4

## 逻辑分辨率，必须和 project.godot 的 viewport_width/height 一致
const BASE_SIZE := Vector2i(960, 540)
## 世界原生分辨率（= 声场 texel）。窗口取它的整数倍时，一个世界像素正好 k 个屏幕像素
const WORLD_SIZE := Vector2i(480, 270)
## 再小 UI 就挤了
const MIN_SIZE := Vector2i(640, 360)
## 首次启动 / 自适应时占屏幕可用区域的比例
const FIT_RATIO := 0.9

## 预设全是 480×270 的整数倍（2×..6×）：美术是整数放大，像素不会一宽一窄。
## 换成 1280×720 之类就会出现 2.67× 这种非整数倍，砖块像素一粗一细。
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(960, 540),
	Vector2i(1440, 810),
	Vector2i(1920, 1080),
	Vector2i(2400, 1350),
	Vector2i(2880, 1620),
]

const MODE_NAMES := ["窗口化", "最大化", "全屏"]
const MODE_WINDOWED := 0
const MODE_MAXIMIZED := 1
## 无边框全屏：切起来不闪、Alt+Tab 最稳
const MODE_FULLSCREEN := 2

var window_mode := MODE_WINDOWED
## 窗口化时最后一次的尺寸：拖过就用拖出来的，没拖过就用预设
var last_windowed_size := Vector2i.ZERO

var _applying := false
## 刚切完模式的那几帧，窗口的 mode / size 可能还没落定，先别反过来覆盖设置
var _sync_cooldown := 0
var _save_timer: Timer


func _ready() -> void:
	var w := get_window()
	if w != null:
		w.unresizable = false
		w.min_size = MIN_SIZE
		if not w.size_changed.is_connected(_on_window_size_changed):
			w.size_changed.connect(_on_window_size_changed)

	# 拖窗口时 size_changed 会刷屏，攒 0.4 秒再写盘
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.4
	_save_timer.timeout.connect(save_settings)
	add_child(_save_timer)

	if load_settings():
		_apply_all(false)
	else:
		# 首次启动：按屏幕挑一个刚好铺得开、又不超出屏幕的尺寸
		window_mode = MODE_WINDOWED
		last_windowed_size = fit_window_size()
		_apply_all(true)


func _process(_delta: float) -> void:
	# 用户从标题栏最大化 / 还原 / 全屏时，把状态跟回来，设置面板才不会显示错
	if _sync_cooldown > 0:
		_sync_cooldown -= 1
		return
	if _applying or DisplayServer.get_name() == "headless":
		return
	var w := get_window()
	if w == null:
		return
	var mode := _mode_from_window(w.mode)
	if mode >= 0 and mode != window_mode:
		window_mode = mode
		_save_timer.start()


# ---------------------------------------------------------------- 对外

func set_resolution(index: int) -> void:
	window_mode = MODE_WINDOWED
	last_windowed_size = RESOLUTIONS[clampi(index, 0, RESOLUTIONS.size() - 1)]
	_apply_all(true)


func set_window_mode(mode: int) -> void:
	window_mode = clampi(mode, MODE_WINDOWED, MODE_FULLSCREEN)
	_apply_all(true)


## "自适应窗口"：按当前屏幕重新挑一个尺寸
func set_adaptive_window() -> void:
	window_mode = MODE_WINDOWED
	last_windowed_size = fit_window_size()
	_apply_all(true)


## 当前窗口的像素尺寸
func window_size() -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return BASE_SIZE
	return DisplayServer.window_get_size()


## 屏幕可用区域（扣掉任务栏）：用窗口所在的那块屏，拿不到就退回主屏
func usable_rect() -> Rect2i:
	if DisplayServer.get_name() == "headless":
		return Rect2i(Vector2i.ZERO, BASE_SIZE * 2)
	var screen := DisplayServer.get_primary_screen()
	var w := get_window()
	if w != null:
		var current := DisplayServer.window_get_current_screen(w.get_window_id())
		if current >= 0:
			screen = current
	return DisplayServer.screen_get_usable_rect(screen)


# ---------------------------------------------------------------- 尺寸计算

## 等比塞进可用区域的 90%（保持 16:9），再夹到屏幕和下限之间
func fit_window_size() -> Vector2i:
	var usable := usable_rect()
	var k := minf(float(usable.size.x) / BASE_SIZE.x,
			float(usable.size.y) / BASE_SIZE.y) * FIT_RATIO
	return clamp_window_size(Vector2i((Vector2(BASE_SIZE) * k).round()))


## 夹到 [MIN_SIZE, 可用区域]
func clamp_window_size(size: Vector2i) -> Vector2i:
	var usable := usable_rect()
	var lo := Vector2i(mini(MIN_SIZE.x, usable.size.x), mini(MIN_SIZE.y, usable.size.y))
	return Vector2i(
			clampi(size.x, lo.x, usable.size.x),
			clampi(size.y, lo.y, usable.size.y))


func centered_position(size: Vector2i) -> Vector2i:
	var usable := usable_rect()
	return usable.position + (usable.size - size) / 2


# ---------------------------------------------------------------- 应用

func _apply_all(save: bool) -> void:
	_sync_cooldown = 4
	if DisplayServer.get_name() != "headless":
		_applying = true
		match window_mode:
			MODE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			MODE_MAXIMIZED:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
			_:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				var size := last_windowed_size
				if size == Vector2i.ZERO:
					size = fit_window_size()
				size = clamp_window_size(size)
				DisplayServer.window_set_size(size)
				DisplayServer.window_set_position(centered_position(size))
		_applying = false
		_log_state()

	if save:
		save_settings()


func _log_state() -> void:
	var size := DisplayServer.window_get_size()
	var usable := usable_rect()
	print("[显示] %s · 窗口 %d×%d · 画面 %.2f× · 屏幕可用 %d×%d" % [
			MODE_NAMES[window_mode], size.x, size.y,
			float(size.x) / float(WORLD_SIZE.x), usable.size.x, usable.size.y])


func _on_window_size_changed() -> void:
	if _applying:
		return
	var w := get_window()
	if w == null or w.mode != Window.MODE_WINDOWED:
		return
	last_windowed_size = w.size
	_save_timer.start()


## 窗口的真实状态 → 我们的模式编号；最小化等状态返回 -1（忽略）
func _mode_from_window(mode: int) -> int:
	match mode:
		Window.MODE_WINDOWED:
			return MODE_WINDOWED
		Window.MODE_MAXIMIZED:
			return MODE_MAXIMIZED
		Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN:
			return MODE_FULLSCREEN
	return -1


# ---------------------------------------------------------------- 存档

func load_settings() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return false
	if int(cfg.get_value("meta", "version", 0)) < CONFIG_VERSION:
		return false
	window_mode = clampi(int(cfg.get_value("display", "window_mode", window_mode)),
			MODE_WINDOWED, MODE_FULLSCREEN)
	var stored: Variant = cfg.get_value("display", "windowed_size", Vector2i.ZERO)
	if typeof(stored) == TYPE_VECTOR2I:
		last_windowed_size = stored
	return true


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", CONFIG_VERSION)
	cfg.set_value("display", "window_mode", window_mode)
	cfg.set_value("display", "windowed_size", last_windowed_size)
	cfg.save(CONFIG_PATH)
