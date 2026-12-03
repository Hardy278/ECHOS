extends CanvasLayer

## 游戏内暂停菜单。Esc 开关；打开时暂停整棵树，并在这层里盖一块深色遮罩，
## 不修改主世界本身。

const PixelFontLoader := preload("res://scripts/ui/pixel_font.gd")
const MENU_SCENE := "res://scenes/menu.tscn"
const UI_CLICK: AudioProfile = preload("res://audio/profiles/ui_click.tres")

@onready var _dim: ColorRect = $Dim
@onready var _main_ui: Control = $MainUI
@onready var _title: Label = $MainUI/Title
@onready var _continue: Button = $MainUI/Continue
@onready var _select_save: Button = $MainUI/SelectSave
@onready var _settings: Button = $MainUI/Settings
@onready var _quit_to_menu: Button = $MainUI/QuitToMenu
@onready var _quit_game: Button = $MainUI/QuitGame
@onready var _status: Label = $MainUI/Status

@onready var _save_select: CanvasLayer = $SaveSelect

var _buttons: Array[Button] = []
var _settings_menu: CanvasLayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dim.visible = false
	_main_ui.visible = false
	_buttons = [_continue, _select_save, _settings, _quit_to_menu, _quit_game]
	_load_font()
	_setup_focus()
	_continue.pressed.connect(close)
	_select_save.pressed.connect(_open_save_select)
	_settings.pressed.connect(_on_settings)
	_quit_to_menu.pressed.connect(_on_quit_to_menu)
	_quit_game.pressed.connect(_on_quit_game)
	for b in _buttons:
		b.pressed.connect(_play_ui_click)
	_save_select.load_requested.connect(_on_save_select_load)


func _unhandled_input(event: InputEvent) -> void:
	if _save_select.is_open():
		return
	if _settings_menu != null and _settings_menu.is_open():
		return
	if not event.is_action_pressed("ui_cancel"):
		return
	if not _dim.visible:
		open()
	else:
		close()
	get_viewport().set_input_as_handled()


func open() -> void:
	if _dim.visible:
		return
	_dim.visible = true
	_main_ui.visible = true
	_status.text = ""
	get_tree().paused = true
	_continue.grab_focus()


func close() -> void:
	if not _dim.visible:
		return
	_dim.visible = false
	_main_ui.visible = false
	get_tree().paused = false


func _on_settings() -> void:
	if _settings_menu == null:
		_settings_menu = (load("res://scenes/ui/settings_menu.tscn") as PackedScene).instantiate()
		add_child(_settings_menu)
	_settings_menu.open()


func _on_quit_to_menu() -> void:
	close()
	Music.set_mode(&"menu", 1.2)
	get_tree().change_scene_to_file(MENU_SCENE)


func _on_quit_game() -> void:
	get_tree().quit()


func _open_save_select() -> void:
	_save_select.open(true)


func _on_save_select_load(slot: int) -> void:
	if SaveSystem.load_game(slot):
		_save_select.close()
		close()
	else:
		_save_select.show_error("读档失败")


func _load_font() -> void:
	var font := PixelFontLoader.get_font()
	if font == null:
		return
	_title.add_theme_font_override("font", font)
	for b in _buttons:
		b.add_theme_font_override("font", font)
	_status.add_theme_font_override("font", font)


func _play_ui_click() -> void:
	Audio.play_ui(UI_CLICK)


func _setup_focus() -> void:
	for i in _buttons.size():
		var b := _buttons[i]
		b.focus_neighbor_top = _buttons[(i - 1 + _buttons.size()) % _buttons.size()].get_path()
		b.focus_neighbor_bottom = _buttons[(i + 1) % _buttons.size()].get_path()
