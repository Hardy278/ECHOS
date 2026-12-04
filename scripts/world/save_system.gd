extends Node

## 多槽存档。钟的保存点写当前 active_slot；主菜单/暂停菜单的存档选择界面
## 可以选择、读取、保存、删除任意一槽。
##
## 存的东西：
##   · 当前房间 coord + 玩家世界坐标
##   · save_participants 组里的系统（Channels / Inventory / RoomStateStore）
##   · RoomStateStore 里的 Persistent 内存快照
##
## 不存：草、敌人、临时掉落的浆果弹体、房间内非 Persistent 的瞬时状态。

signal saved

const VERSION := 1
const SLOT_COUNT := 3
const SAVE_DIR := "user://saves"
const LEGACY_PATH := "user://savegame.json"

## 当前写档槽位（钟的保存点用）
var active_slot := 1
## 主菜单选了"读取"后，等主场景加载时消费
var pending_slot := 0
## 主场景启动读档失败时，由返回后的主菜单显示。
var startup_load_failed := false


func _ready() -> void:
	_ensure_dir()
	_migrate_legacy()


func slot_path(slot: int) -> String:
	return "%s/slot_%d.json" % [SAVE_DIR, clampi(slot, 1, SLOT_COUNT)]


func has_save(slot := -1) -> bool:
	if slot < 0:
		slot = active_slot
	return FileAccess.file_exists(slot_path(slot))


func has_any_save() -> bool:
	for i in range(1, SLOT_COUNT + 1):
		if has_save(i):
			return true
	return false


func delete_save(slot := -1) -> void:
	if slot < 0:
		slot = active_slot
	var path := slot_path(slot)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## 当前这一局写到哪个槽。不传 = active_slot。
func save_game(slot := -1) -> bool:
	if slot < 0:
		slot = active_slot
	active_slot = clampi(slot, 1, SLOT_COUNT)
	var player := get_tree().get_first_node_in_group("player") as Player
	var rooms := get_tree().get_first_node_in_group("room_system") as RoomSystem
	if player == null or rooms == null or rooms.current == null:
		push_error("SaveSystem: 没有玩家或当前房间，无法保存")
		return false
	var inv := player.get_node_or_null("Inventory") as Inventory
	if inv == null:
		push_error("SaveSystem: 玩家没有 Inventory")
		return false

	_ensure_dir()
	var pos := player.global_position
	var data := {
		"version": VERSION,
		"room": [rooms.current_coord.x, rooms.current_coord.y],
		"player": [pos.x, pos.y],
		"participants": _capture_participants(),
		"saved_at": Time.get_datetime_string_from_system(),
	}

	var f := FileAccess.open(slot_path(active_slot), FileAccess.WRITE)
	if f == null:
		push_error("SaveSystem: 打不开存档路径 %s" % slot_path(active_slot))
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	saved.emit()
	return true


func load_game(slot := -1) -> bool:
	if slot < 0:
		slot = active_slot
	slot = clampi(slot, 1, SLOT_COUNT)
	if not has_save(slot):
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(slot_path(slot)))
	if not (data is Dictionary):
		push_error("SaveSystem: 存档不是合法 JSON")
		return false

	var player := get_tree().get_first_node_in_group("player") as Player
	var rooms := get_tree().get_first_node_in_group("room_system") as RoomSystem
	if player == null or rooms == null:
		return false

	var room_position = _read_pair(data.get("room"))
	if room_position == null:
		return false
	var position := player.global_position
	if data.has("player"):
		var saved_position = _read_pair(data["player"])
		if saved_position == null:
			return false
		position = saved_position

	var participants = _load_participants(data)
	if participants == null:
		return false

	var coord := Vector2i(room_position)
	if not rooms.restore_room(coord, position, _restore_participants.bind(participants, -1)):
		return false

	_restore_participants(participants, 1)
	active_slot = slot
	return true


func _read_pair(value: Variant) -> Variant:
	if not (value is Array) or value.size() < 2:
		return null
	for i in 2:
		if not (value[i] is float or value[i] is int):
			return null
	var pair := Vector2(value[0], value[1])
	return pair if pair.is_finite() else null


## 把旧版顶层字段和当前参与者格式统一成一份完整快照。
func _load_participants(data: Dictionary) -> Variant:
	var stored = data.get("participants")
	if stored != null and not (stored is Dictionary):
		return null
	var participants: Dictionary = stored.duplicate() if stored is Dictionary else {
		"channels": data.get("channels", {}),
		"inventory": data.get("inventory", {}),
	}
	for key in ["room_state", "channels", "inventory"]:
		if not participants.has(key):
			participants[key] = {}
	for value in participants.values():
		if not (value is Dictionary):
			return null

	var channels: Dictionary = participants["channels"]
	if not (channels.get("fired", {}) is Dictionary and channels.get("opened", {}) is Dictionary):
		return null
	for room in participants["room_state"].values():
		if not (room is Dictionary):
			return null
	var inventory: Dictionary = participants["inventory"]
	if not (inventory.get("slots", []) is Array):
		return null
	return participants


## 所有参与者按 phase 分两批：房间加载前 / 后。
func _capture_participants() -> Dictionary:
	var out := {}
	for n in get_tree().get_nodes_in_group("save_participants"):
		if n == null or not n.has_method("capture_save"):
			continue
		var raw_key: Variant = n.get("save_key")
		if raw_key == null:
			continue
		var key := String(raw_key)
		if key.is_empty():
			continue
		out[key] = n.call("capture_save")
	return out


func _restore_participants(data: Dictionary, phase: int) -> void:
	for n in get_tree().get_nodes_in_group("save_participants"):
		if n == null or not n.has_method("restore_save") or not n.has_method("save_phase"):
			continue
		if int(n.call("save_phase")) != phase:
			continue
		var raw_key: Variant = n.get("save_key")
		if raw_key == null:
			continue
		var key := String(raw_key)
		if key.is_empty() or not data.has(key):
			continue
		n.call("restore_save", data[key])


## 菜单显示用：没有存档返回空串
func slot_timestamp(slot: int) -> String:
	if not has_save(slot):
		return ""
	var t := FileAccess.get_modified_time(slot_path(slot))
	if t <= 0:
		return ""
	var dt := Time.get_datetime_dict_from_unix_time(t)
	return "%04d-%02d-%02d %02d:%02d" % [
			int(dt.year), int(dt.month), int(dt.day), int(dt.hour), int(dt.minute)]


func _ensure_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))


## 旧的单槽存档自动搬进槽 1，然后退休旧文件。
## 不能留着旧文件：删掉槽 1 后下次启动它会再次被迁移回来。
func _migrate_legacy() -> void:
	if not FileAccess.file_exists(LEGACY_PATH):
		return
	if not has_save(1):
		var text := FileAccess.get_file_as_string(LEGACY_PATH)
		if not text.is_empty():
			var f := FileAccess.open(slot_path(1), FileAccess.WRITE)
			if f != null:
				f.store_string(text)
				f.close()
				_retire_legacy()
				return
		# 复制失败/空文件：保留原文件，下次再试
		return
	_retire_legacy()


func _retire_legacy() -> void:
	var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(LEGACY_PATH))
	if err != OK:
		push_warning("SaveSystem: 旧存档迁移后无法删除 %s (%d)" % [LEGACY_PATH, err])
