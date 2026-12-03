extends Node

## 窗口设置：分辨率、窗口模式、自适应窗口。
## 只改 OS 窗口，不改游戏基准视口/相机。

const CONFIG_PATH := "user://settings.cfg"
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(960, 540),
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]
const MODE_WINDOWED := 0
const MODE_MAXIMIZED := 1
const MODE_FULLSCREEN := 2

var resolution_index := 1
var window_mode := MODE_WINDOWED


func _ready() -> void:
	# 允许自由拉伸，画面由 canvas_items stretch 自适应
	var window := get_window()
	if window != null:
		window.unresizable = false
	load_settings()
	_apply_all(false)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	resolution_index = clampi(int(cfg.get_value("display", "resolution", resolution_index)),
			0, RESOLUTIONS.size() - 1)
	window_mode = clampi(int(cfg.get_value("display", "window_mode", window_mode)),
			MODE_WINDOWED, MODE_FULLSCREEN)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "resolution", resolution_index)
	cfg.set_value("display", "window_mode", window_mode)
	cfg.save(CONFIG_PATH)


func set_resolution(index: int) -> void:
	resolution_index = clampi(index, 0, RESOLUTIONS.size() - 1)
	# 选分辨率 = 回到窗口化，否则尺寸看不出变化
	window_mode = MODE_WINDOWED
	_apply_all(true)


func set_window_mode(mode: int) -> void:
	window_mode = clampi(mode, MODE_WINDOWED, MODE_FULLSCREEN)
	_apply_all(true)


func set_adaptive_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	window_mode = MODE_WINDOWED
	var screen := DisplayServer.screen_get_size()
	var size := (Vector2(screen) * 0.8).round()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var window := get_window()
	if window != null:
		window.unresizable = false
		window.size = Vector2i(size)
		window.position = (screen - Vector2i(size)) / 2
	save_settings()


func _apply_all(save: bool) -> void:
	if DisplayServer.get_name() != "headless":
		match window_mode:
			MODE_MAXIMIZED:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
			MODE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			_:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_size(RESOLUTIONS[resolution_index])

		if window_mode == MODE_WINDOWED:
			var screen := DisplayServer.screen_get_size()
			var size := RESOLUTIONS[resolution_index]
			if screen.x > size.x and screen.y > size.y:
				DisplayServer.window_set_position((screen - size) / 2)

	if save:
		save_settings()
