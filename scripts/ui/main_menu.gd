extends Node2D

## 启动主菜单。
##
## 背景是一路独立的 EchoSource：随机往声场里发声，EchoWorld 把它显示成全屏波形。
## ECHOS 和四个选项按从上到下的顺序逐个淡入 + 下移浮现。

const GAME_SCENE := "res://scenes/main.tscn"
const UI_CLICK: AudioProfile = preload("res://audio/profiles/ui_click.tres")

@onready var _echo: EchoSource = $EchoSource
@onready var _title: Label = $MenuUI/Root/Title
@onready var _new: Button = $MenuUI/Root/NewGame
@onready var _load: Button = $MenuUI/Root/LoadGame
@onready var _settings: Button = $MenuUI/Root/Settings
@onready var _quit: Button = $MenuUI/Root/Quit
@onready var _status: Label = $MenuUI/Root/Status
@onready var _save_select: CanvasLayer = $SaveSelect

var _buttons: Array[Button] = []
var _intro_items: Array[Control] = []
var _targets: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _emit_wait := 1.3
var _intro_done := false
var _leaving := false
var _settings_menu: CanvasLayer


func _ready() -> void:
	_rng.randomize()
	_buttons = [_new, _load, _settings, _quit]
	_setup_buttons()
	# 背景改用 menu_wave 直接显示原始场，EchoWorld 的软光显示层不再需要
	for c in $EchoWorld.get_children():
		if c is CanvasLayer and c.layer == -1:
			c.visible = false

	_status.text = "读档失败" if SaveSystem.startup_load_failed else ""
	SaveSystem.startup_load_failed = false
	_status.modulate.a = 0.0
	_prepare_intro()
	_run_intro()


func _process(delta: float) -> void:
	if _echo == null:
		return
	_emit_wait -= delta
	if _emit_wait > 0.0:
		return
	_emit_wait = _next_emit_wait()
	_emit_random()


## 时间有起伏，平均间隔约 1.9 秒。
func _next_emit_wait() -> float:
	var r := _rng.randf()
	if r < 0.35:
		return _rng.randf_range(0.6, 1.1)
	elif r < 0.65:
		return _rng.randf_range(1.1, 2.0)
	elif r < 0.87:
		return _rng.randf_range(2.0, 3.2)
	return _rng.randf_range(3.5, 5.5)


func _setup_buttons() -> void:
	_new.pressed.connect(_on_new_game)
	_load.pressed.connect(_open_save_select)
	_settings.pressed.connect(_on_settings)
	_quit.pressed.connect(_on_quit)
	for b in _buttons:
		b.pressed.connect(_play_ui_click)
	_save_select.load_requested.connect(_on_save_select_load)
	_save_select.new_requested.connect(_on_save_select_new)

	_load.disabled = not SaveSystem.has_any_save()
	# 上下键在按钮之间走，回车/空格触发
	for i in _buttons.size():
		var b := _buttons[i]
		if i > 0:
			b.focus_neighbor_top = _buttons[i - 1].get_path()
		if i < _buttons.size() - 1:
			b.focus_neighbor_bottom = _buttons[i + 1].get_path()


func _play_ui_click() -> void:
	Audio.play_ui(UI_CLICK)


func _prepare_intro() -> void:
	_intro_items = [_title, _new, _load, _settings, _quit, _status]
	for c in _intro_items:
		_targets[c] = c.position.y
		c.modulate.a = 0.0
		c.position.y += 22.0


func _run_intro() -> void:
	for c in _intro_items:
		c.visible = true
		var target: float = _targets[c]
		var tw := create_tween().set_parallel(true)
		tw.tween_property(c, "modulate:a", 1.0, 0.42)
		tw.tween_property(c, "position:y", target, 0.42) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		await tw.finished
		await get_tree().create_timer(0.07).timeout

	_intro_done = true
	if not _load.disabled:
		_load.grab_focus()
	else:
		_new.grab_focus()


func _emit_random() -> void:
	# 随机点往中心收 30%：仍然有边缘，但主体更集中
	var p := Vector2(_rng.randf_range(0.0, 480.0), _rng.randf_range(0.0, 270.0))
	p = p.lerp(Vector2(240.0, 135.0), 0.3)
	_echo.emit_at(p, _rng.randf_range(0.18, 0.42), 2)


func _on_new_game() -> void:
	if _leaving:
		return
	_save_select.open(false, true)


func _open_save_select() -> void:
	if _leaving:
		return
	_save_select.open(false)


func _on_save_select_load(slot: int) -> void:
	SaveSystem.pending_slot = slot
	_save_select.close()
	_start_game()


func _on_save_select_new(slot: int) -> void:
	# pending_slot = 0 表示新游戏；active_slot 决定以后写哪一槽
	SaveSystem.pending_slot = 0
	SaveSystem.active_slot = slot
	_save_select.close()
	_start_game()


func _on_settings() -> void:
	if _leaving:
		return
	if _settings_menu == null:
		var scene := load("res://scenes/ui/settings_menu.tscn") as PackedScene
		_settings_menu = scene.instantiate() as CanvasLayer
		# 关掉设置后把焦点还给"设置"，别让键盘用户迷路
		_settings_menu.closed.connect(_settings.grab_focus)
		add_child(_settings_menu)
	_settings_menu.open()


func _on_quit() -> void:
	if _leaving:
		return
	_leaving = true
	for b in _buttons:
		b.disabled = true
	await Music.fade_out_all(0.35)
	get_tree().quit()


func _start_game() -> void:
	_leaving = true
	for b in _buttons:
		b.disabled = true
	# 先从菜单混音交叉到主世界，再切场景；autoload 会接着把游戏层推上来
	Music.set_mode(&"game", 1.2)
	get_tree().change_scene_to_file(GAME_SCENE)
