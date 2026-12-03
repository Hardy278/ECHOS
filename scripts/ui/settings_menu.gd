extends CanvasLayer

## 主菜单 / 暂停菜单共用的设置面板。

signal closed

const PixelFontLoader := preload("res://scripts/ui/pixel_font.gd")
const UI_CLICK: AudioProfile = preload("res://audio/profiles/ui_click.tres")
const MODE_NAMES := ["窗口化", "最大化", "全屏"]

var _dim: ColorRect
var _ui: Control
var _card: ColorRect
var _title: Label
var _status: Label
var _res_buttons: Array[Button] = []
var _mode_buttons: Array[Button] = []
var _adaptive: Button
var _back: Button
var _font: FontFile


func _ready() -> void:
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = PixelFontLoader.get_font()
	_build_ui()
	_dim.visible = false
	_ui.visible = false


func open() -> void:
	_dim.visible = true
	_ui.visible = true
	_refresh()
	_res_buttons[DisplaySettings.resolution_index].grab_focus()


func close() -> void:
	if not _dim.visible:
		return
	_dim.visible = false
	_ui.visible = false
	closed.emit()


func is_open() -> bool:
	return _dim.visible


func _unhandled_input(event: InputEvent) -> void:
	if not _dim.visible or not event.is_action_pressed("ui_cancel"):
		return
	close()
	get_viewport().set_input_as_handled()


func _build_ui() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.88)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	_fill(_dim)

	_ui = Control.new()
	_ui.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_ui)
	_fill(_ui)

	_card = ColorRect.new()
	_card.color = Color(0.035, 0.03, 0.018, 0.99)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.anchor_left = 0.5
	_card.anchor_top = 0.5
	_card.anchor_right = 0.5
	_card.anchor_bottom = 0.5
	_card.offset_left = -350.0
	_card.offset_top = -235.0
	_card.offset_right = 350.0
	_card.offset_bottom = 235.0
	_ui.add_child(_card)

	_title = _label(_card, "设置", 20.0, 16.0, 660.0, 46.0, 36)
	_title.add_theme_color_override("font_color", Color(0.95, 0.9, 0.75))
	_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_title.add_theme_constant_override("outline_size", 5)

	_label(_card, "分辨率", 30.0, 62.0, 620.0, 26.0, 18)
	for i in DisplaySettings.RESOLUTIONS.size():
		var r: Vector2i = DisplaySettings.RESOLUTIONS[i]
		var b := _button(_card, "%d × %d" % [r.x, r.y],
				48.0, 94.0 + float(i) * 34.0, 604.0, 30.0, 18)
		b.pressed.connect(_on_resolution.bind(i))
		_res_buttons.append(b)

	_label(_card, "窗口模式", 30.0, 272.0, 620.0, 26.0, 18)
	for i in MODE_NAMES.size():
		var b := _button(_card, MODE_NAMES[i],
				48.0 + float(i) * 202.0, 301.0, 190.0, 32.0, 17)
		b.pressed.connect(_on_mode.bind(i))
		_mode_buttons.append(b)

	_adaptive = _button(_card, "自适应窗口（屏幕 80%）",
			48.0, 349.0, 604.0, 34.0, 18)
	_adaptive.pressed.connect(_on_adaptive)

	_status = _label(_card, "", 30.0, 390.0, 620.0, 24.0, 15)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_color_override("font_color", Color(0.62, 0.68, 0.5))

	_back = _button(_card, "返回", 250.0, 424.0, 180.0, 34.0, 18)
	_back.pressed.connect(close)


func _on_resolution(index: int) -> void:
	DisplaySettings.set_resolution(index)
	_refresh()
	_status.text = "分辨率：%d × %d" % [
			DisplaySettings.RESOLUTIONS[index].x,
			DisplaySettings.RESOLUTIONS[index].y]


func _on_mode(mode: int) -> void:
	DisplaySettings.set_window_mode(mode)
	_refresh()
	_status.text = "窗口模式：%s" % MODE_NAMES[mode]


func _on_adaptive() -> void:
	DisplaySettings.set_adaptive_window()
	_refresh()
	_status.text = "已切换为自适应窗口"


func _refresh() -> void:
	for i in _res_buttons.size():
		var selected := i == DisplaySettings.resolution_index
		_res_buttons[i].add_theme_color_override("font_color",
				Color(1.0, 0.9, 0.55) if selected else Color(0.72, 0.68, 0.52))
	for i in _mode_buttons.size():
		var selected := i == DisplaySettings.window_mode
		_mode_buttons[i].add_theme_color_override("font_color",
				Color(1.0, 0.9, 0.55) if selected else Color(0.72, 0.68, 0.52))


func _label(parent: Control, text: String, x: float, y: float, w: float, h: float,
		size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.offset_left = x
	l.offset_top = y
	l.offset_right = x + w
	l.offset_bottom = y + h
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _font != null:
		l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, x: float, y: float, w: float, h: float,
		size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.offset_left = x
	b.offset_top = y
	b.offset_right = x + w
	b.offset_bottom = y + h
	b.flat = true
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_color_override("font_color", Color(0.75, 0.72, 0.56))
	b.add_theme_color_override("font_hover_color", Color(1, 0.92, 0.62))
	b.add_theme_color_override("font_focus_color", Color(1, 0.92, 0.62))
	b.add_theme_color_override("font_pressed_color", Color(1, 0.8, 0.35))
	b.add_theme_color_override("font_disabled_color", Color(0.32, 0.32, 0.28))
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	b.add_theme_constant_override("outline_size", 4)
	if _font != null:
		b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(func() -> void: Audio.play_ui(UI_CLICK))
	parent.add_child(b)
	return b


func _fill(c: Control) -> void:
	c.anchor_right = 1.0
	c.anchor_bottom = 1.0
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH
