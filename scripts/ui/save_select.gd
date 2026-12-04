extends CanvasLayer

## 多槽存档选择界面。主菜单和暂停菜单共用。
##
## 界面全在 save_select.tscn（卡片、标题、按钮组）；这里只做：
## 按 SaveSystem.SLOT_COUNT 生成槽位按钮、把存档状态写回标签、转发读取/新建请求。
## 槽位是单选按钮组，选中的那一格由主题的 pressed 样式标出来。

signal load_requested(slot: int)
signal new_requested(slot: int)
signal closed

const UI_CLICK: AudioProfile = preload("res://audio/profiles/ui_click.tres")

@onready var _dim: ColorRect = $Dim
@onready var _layout: Control = $Layout
@onready var _title: Label = %Title
@onready var _slots: VBoxContainer = %Slots
@onready var _status: Label = %Status
@onready var _load_btn: Button = %Load
@onready var _save_btn: Button = %Save
@onready var _delete_btn: Button = %Delete
@onready var _back_btn: Button = %Back

var _slot_group := ButtonGroup.new()
var _slot_buttons: Array[Button] = []
var _selected := 1
var _can_save := false
var _new_mode := false


func _ready() -> void:
	_build_slots()
	_load_btn.pressed.connect(_play_click)
	_load_btn.pressed.connect(_on_load)
	_save_btn.pressed.connect(_play_click)
	_save_btn.pressed.connect(_on_save)
	_delete_btn.pressed.connect(_play_click)
	_delete_btn.pressed.connect(_on_delete)
	_back_btn.pressed.connect(_play_click)
	_back_btn.pressed.connect(close)


# ---------------------------------------------------------------- 对外

func open(can_save: bool, new_mode := false) -> void:
	_can_save = can_save
	_new_mode = new_mode
	_selected = clampi(SaveSystem.active_slot, 1, SaveSystem.SLOT_COUNT)
	_status.text = ""
	_dim.visible = true
	_layout.visible = true
	_refresh()
	_slot_buttons[_selected - 1].grab_focus()


func close() -> void:
	if not _dim.visible:
		return
	_dim.visible = false
	_layout.visible = false
	closed.emit()


func is_open() -> bool:
	return _dim.visible


func show_error(text: String) -> void:
	_status.text = text


func _unhandled_input(event: InputEvent) -> void:
	if not _dim.visible:
		return
	if not event.is_action_pressed("ui_cancel"):
		return
	close()
	get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- 槽位

func _build_slots() -> void:
	for i in SaveSystem.SLOT_COUNT:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = _slot_group
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_play_click)
		b.pressed.connect(_on_slot.bind(i + 1))
		_slots.add_child(b)
		_slot_buttons.append(b)


func _on_slot(slot: int) -> void:
	_selected = slot
	_refresh()


# ---------------------------------------------------------------- 动作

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
	for i in _slot_buttons.size():
		var slot := i + 1
		var has := SaveSystem.has_save(slot)
		var tail := ("有存档  " + SaveSystem.slot_timestamp(slot)) if has else "空"
		_slot_buttons[i].text = "存档 %d  ·  %s" % [slot, tail]
		_slot_buttons[i].button_pressed = slot == _selected

	var selected_has := SaveSystem.has_save(_selected)
	_load_btn.text = "开始" if _new_mode else "读取"
	_load_btn.disabled = false if _new_mode else not selected_has
	_delete_btn.disabled = not selected_has
	_delete_btn.visible = not _new_mode
	_save_btn.visible = _can_save

	if _new_mode:
		_status.text = "已有存档，开始后会覆盖" if selected_has else "选择槽位开始新游戏"


func _play_click() -> void:
	Audio.play_ui(UI_CLICK)
