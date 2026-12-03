extends CanvasLayer

## 多槽存档选择界面。主菜单和暂停菜单共用。
## 槽位数量来自 SaveSystem.SLOT_COUNT；读取/保存/删除都走 SaveSystem。

signal load_requested(slot: int)
signal new_requested(slot: int)
signal closed

const PixelFontLoader := preload("res://scripts/ui/pixel_font.gd")
const UI_CLICK: AudioProfile = preload("res://audio/profiles/ui_click.tres")

var _dim: ColorRect
var _ui: Control
var _card: ColorRect
var _title: Label
var _status: Label
var _slot_buttons: Array[Button] = []
var _load_btn: Button
var _save_btn: Button
var _delete_btn: Button
var _back_btn: Button
var _font: FontFile
var _selected := 1
var _can_save := false
var _new_mode := false


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = PixelFontLoader.get_font()
	_build_ui()
	_dim.visible = false
	_ui.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not _dim.visible or not event.is_action_pressed("ui_cancel"):
		return
	close()
	get_viewport().set_input_as_handled()


func open(can_save: bool, new_mode := false) -> void:
	_can_save = can_save
	_new_mode = new_mode
	_selected = clampi(SaveSystem.active_slot, 1, SaveSystem.SLOT_COUNT)
	_status.text = ""
	_dim.visible = true
	_ui.visible = true
	_refresh()
	_slot_buttons[_selected - 1].grab_focus()


func close() -> void:
	if not _dim.visible:
		return
	_dim.visible = false
	_ui.visible = false
	closed.emit()


func is_open() -> bool:
	return _dim.visible


func show_error(text: String) -> void:
	_status.text = text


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
	_card.offset_left = -340.0
	_card.offset_top = -220.0
	_card.offset_right = 340.0
	_card.offset_bottom = 220.0
	_ui.add_child(_card)

	_title = _label(_card, "选择存档", 20.0, 18.0, 640.0, 52.0, 36)
	_title.add_theme_color_override("font_color", Color(0.95, 0.9, 0.75))
	_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_title.add_theme_constant_override("outline_size", 5)

	for i in SaveSystem.SLOT_COUNT:
		var b := _button(_card, "", 30.0, 82.0 + float(i) * 54.0, 620.0, 46.0, 20)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_on_slot.bind(i + 1))
		_slot_buttons.append(b)

	_status = _label(_card, "", 30.0, 250.0, 620.0, 28.0, 16)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_color_override("font_color", Color(0.62, 0.68, 0.5))

	_load_btn = _button(_card, "读取", 40.0, 292.0, 140.0, 44.0, 20)
	_save_btn = _button(_card, "保存", 195.0, 292.0, 140.0, 44.0, 20)
	_delete_btn = _button(_card, "删除", 350.0, 292.0, 140.0, 44.0, 20)
	_back_btn = _button(_card, "返回", 505.0, 292.0, 140.0, 44.0, 20)

	_load_btn.pressed.connect(_on_load)
	_save_btn.pressed.connect(_on_save)
	_delete_btn.pressed.connect(_on_delete)
	_back_btn.pressed.connect(close)


func _on_slot(slot: int) -> void:
	_selected = slot
	_refresh()


func _on_load() -> void:
	if _new_mode:
		new_requested.emit(_selected)
		return
	if SaveSystem.has_save(_selected):
		load_requested.emit(_selected)


func _on_save() -> void:
	if not _can_save:
		return
	if SaveSystem.save_game(_selected):
		_status.text = "已保存到存档 %d" % _selected
	else:
		_status.text = "保存失败"
	_refresh()


func _on_delete() -> void:
	SaveSystem.delete_save(_selected)
	_status.text = "已删除存档 %d" % _selected
	_refresh()


func _refresh() -> void:
	_title.text = "选择存档开始游戏" if _new_mode else "选择存档"
	for i in SaveSystem.SLOT_COUNT:
		var slot := i + 1
		var has := SaveSystem.has_save(slot)
		var stamp := SaveSystem.slot_timestamp(slot)
		var prefix := "▶ " if slot == _selected else "   "
		var tail := ("有存档  " + stamp) if has else "空"
		var b := _slot_buttons[i]
		b.text = "%s存档 %d  ·  %s" % [prefix, slot, tail]
		b.add_theme_color_override("font_color",
				Color(1.0, 0.9, 0.55) if slot == _selected else Color(0.72, 0.68, 0.52))

	var sel_has := SaveSystem.has_save(_selected)
	_load_btn.text = "开始" if _new_mode else "读取"
	_load_btn.disabled = false if _new_mode else not sel_has
	_delete_btn.disabled = not sel_has
	_delete_btn.visible = not _new_mode
	_save_btn.visible = _can_save

	if _new_mode:
		_status.text = "已有存档，开始后会覆盖" if sel_has else "选择槽位开始新游戏"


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
