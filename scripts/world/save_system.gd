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
	if not has_save(slot):
		return false
	active_slot = clampi(slot, 1, SLOT_COUNT)
	var text := FileAccess.get_file_as_string(slot_path(active_slot))
	var data = JSON.parse_string(text)
	if not (data is Dictionary):
		push_error("SaveSystem: 存档不是合法 JSON")
		return false

	var player := get_tree().get_first_node_in_group("player") as Player
	var rooms := get_tree().get_first_node_in_group("room_system") as RoomSystem
	if player == null or rooms == null:
		return false

	var room_arr: Array = data.get("room", [])
	if room_arr.size() < 2:
		return false
	var coord := Vector2i(int(room_arr[0]), int(room_arr[1]))

	# 先恢复 room_state / channels，再加载房间：门/开关和 Persistent 在 _ready 里读它们。
	var participants = data.get("participants", null)
	if participants is Dictionary:
		_restore_participants(participants, -1)
	else:
		Channels.restore(data.get("channels", {}))
	rooms.begin(coord)
	if rooms.current == null or rooms.current_coord != coord:
		return false

	var pos_arr: Array = data.get("player", [])
	if pos_arr.size() >= 2:
		var pos := Vector2(float(pos_arr[0]), float(pos_arr[1]))
		player.global_position = pos
		player.velocity = Vector2.ZERO
		rooms.set_checkpoint(coord, pos)

	if participants is Dictionary:
		_restore_participants(participants, 1)
	else:
		var inv := player.get_node_or_null("Inventory") as Inventory
		if inv != null:
			inv.restore(data.get("inventory", {}), _item_defs())
	return true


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


## res://items/*.tres 扫一遍，id → ItemDef。读档时把 id 还原成资源。
func _item_defs() -> Dictionary:
	var out := {}
	var dir := DirAccess.open("res://items")
	if dir == null:
		return out
	for f in dir.get_files():
		var file := f.trim_suffix(".remap")
		if not file.ends_with(".tres"):
			continue
		var res := load("res://items/" + file)
		if res is ItemDef:
			out[res.id] = res
	return out
