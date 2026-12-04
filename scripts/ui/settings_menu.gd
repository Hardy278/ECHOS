extends CanvasLayer

## 主菜单 / 暂停菜单共用的设置面板。
##
## 界面、排版、配色全在 settings_menu.tscn + ui_theme.tres 里；
## 这里只做四件事：按 DisplaySettings 的预设生成两行按钮、把窗口状态写回标签、
## 管开关和焦点、注入像素字体。没有任何坐标和尺寸。

signal closed

const UI_CLICK: AudioProfile = preload("res://audio/profiles/ui_click.tres")

@onready var _dim: ColorRect = $Dim
@onready var _layout: Control = $Layout
@onready var _resolution_row: HBoxContainer = %ResolutionRow
@onready var _mode_row: HBoxContainer = %ModeRow
@onready var _adaptive: Button = %Adaptive
@onready var _info: Label = %Info
@onready var _note: Label = %Note
@onready var _back: Button = %Back

var _resolution_group := ButtonGroup.new()
var _mode_group := ButtonGroup.new()
var _res_buttons: Array[Button] = []
var _mode_buttons: Array[Button] = []


func _ready() -> void:
	_build_resolution_buttons()
	_build_mode_buttons()
	_wire_actions()
	_wire_focus()


# ---------------------------------------------------------------- 对外

func open() -> void:
	_dim.visible = true
	_layout.visible = true
	_refresh()
	_focus_current()


func close() -> void:
	if not _dim.visible:
		return
	_dim.visible = false
	_layout.visible = false
	closed.emit()


func is_open() -> bool:
	return _dim.visible


func _unhandled_input(event: InputEvent) -> void:
	if not _dim.visible:
		return
	if not event.is_action_pressed("ui_cancel"):
		return
	close()
	get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- 生成按钮

func _build_resolution_buttons() -> void:
	for i in DisplaySettings.RESOLUTIONS.size():
		var r: Vector2i = DisplaySettings.RESOLUTIONS[i]
		var b := _make_toggle_button("%d × %d" % [r.x, r.y], _resolution_group)
		b.pressed.connect(_on_resolution.bind(i))
		_resolution_row.add_child(b)
		_res_buttons.append(b)


func _build_mode_buttons() -> void:
	for i in DisplaySettings.MODE_NAMES.size():
		var b := _make_toggle_button(DisplaySettings.MODE_NAMES[i], _mode_group)
		b.pressed.connect(_on_mode.bind(i))
		_mode_row.add_child(b)
		_mode_buttons.append(b)


## 单选按钮：样式（选中态、字体色、内边距）全由主题给，这里只接数据。
func _make_toggle_button(text: String, group: ButtonGroup) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_group = group
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(_play_click)
	return b


func _wire_actions() -> void:
	_adaptive.pressed.connect(_play_click)
	_adaptive.pressed.connect(_on_adaptive)
	_back.pressed.connect(_play_click)
	_back.pressed.connect(close)


# ---------------------------------------------------------------- 状态

func _refresh() -> void:
	var size := DisplaySettings.window_size()
	var windowed := DisplaySettings.window_mode == DisplaySettings.MODE_WINDOWED
	for i in _res_buttons.size():
		_res_buttons[i].button_pressed = windowed \
				and DisplaySettings.RESOLUTIONS[i] == size
	for i in _mode_buttons.size():
		_mode_buttons[i].button_pressed = i == DisplaySettings.window_mode

	_info.text = "当前：%s · 窗口 %d × %d · 画面放大 %.2f×" % [
			DisplaySettings.MODE_NAMES[DisplaySettings.window_mode],
			size.x, size.y, float(size.x) / float(DisplaySettings.WORLD_SIZE.x)]
	var usable := DisplaySettings.usable_rect()
	_note.text = "屏幕可用 %d × %d · 画面固定 16:9，窗口比例不同时自动留黑边" % [
			usable.size.x, usable.size.y]


func _focus_current() -> void:
	var size := DisplaySettings.last_windowed_size
	if size == Vector2i.ZERO:
		size = DisplaySettings.window_size()
	for i in DisplaySettings.RESOLUTIONS.size():
		if DisplaySettings.RESOLUTIONS[i] == size:
			_res_buttons[i].grab_focus()
			return
	_res_buttons[0].grab_focus()


# ---------------------------------------------------------------- 焦点

## 方向键在面板内部走：两行各自左右，行间上下；到头就停在原地，
## 不要把焦点漏到后面那个菜单上。Tab / Shift+Tab 同样在面板里循环。
func _wire_focus() -> void:
	_wire_row(_res_buttons)
	_wire_row(_mode_buttons)
	for b in _res_buttons:
		b.focus_neighbor_top = b.get_path_to(b)
		b.focus_neighbor_bottom = b.get_path_to(_mode_buttons[0])
	for b in _mode_buttons:
		b.focus_neighbor_top = b.get_path_to(_res_buttons[0])
		b.focus_neighbor_bottom = b.get_path_to(_adaptive)
	_stay(_adaptive)
	_stay(_back)
	_adaptive.focus_neighbor_top = _adaptive.get_path_to(_mode_buttons[0])
	_adaptive.focus_neighbor_bottom = _adaptive.get_path_to(_back)
	_back.focus_neighbor_top = _back.get_path_to(_adaptive)
	_back.focus_neighbor_bottom = _back.get_path_to(_back)

	var chain: Array[Button] = _res_buttons.duplicate()
	chain.append_array(_mode_buttons)
	chain.append(_adaptive)
	chain.append(_back)
	for i in chain.size():
		chain[i].focus_next = chain[i].get_path_to(chain[(i + 1) % chain.size()])
		chain[i].focus_previous = chain[i].get_path_to(chain[(i - 1 + chain.size()) % chain.size()])


func _wire_row(row: Array[Button]) -> void:
	for i in row.size():
		var b: Button = row[i]
		b.focus_neighbor_left = b.get_path_to(row[maxi(i - 1, 0)])
		b.focus_neighbor_right = b.get_path_to(row[mini(i + 1, row.size() - 1)])


## 左右方向留在原地
func _stay(b: Button) -> void:
	b.focus_neighbor_left = b.get_path_to(b)
	b.focus_neighbor_right = b.get_path_to(b)


# ---------------------------------------------------------------- 交互

func _on_resolution(index: int) -> void:
	DisplaySettings.set_resolution(index)
	_refresh()


func _on_mode(mode: int) -> void:
	DisplaySettings.set_window_mode(mode)
	_refresh()


func _on_adaptive() -> void:
	DisplaySettings.set_adaptive_window()
	_refresh()


func _play_click() -> void:
	Audio.play_ui(UI_CLICK)
