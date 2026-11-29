extends Node

## 单槽存档。钟的保存点调用 save_game()；主场景启动时尝试 load_game()。
##
## 存的东西：
##   · 当前房间 coord + 玩家世界坐标
##   · Inventory 的 4 格和选中格
##   · Channels 的 fired / opened 锁存（开关、信道门）
##
## 不存：草、敌人、临时掉落的浆果弹体、房间内非 Persistent 的瞬时状态。

signal saved

const VERSION := 1

## 测试可以改成 res:// 下的临时路径；正式游戏默认 user://
var save_path := "user://savegame.json"


func has_save() -> bool:
	return FileAccess.file_exists(save_path)


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))


func save_game() -> bool:
	var player := get_tree().get_first_node_in_group("player") as Player
	var rooms := get_tree().get_first_node_in_group("room_system") as RoomSystem
	if player == null or rooms == null or rooms.current == null:
		push_error("SaveSystem: 没有玩家或当前房间，无法保存")
		return false
	var inv := player.get_node_or_null("Inventory") as Inventory
	if inv == null:
		push_error("SaveSystem: 玩家没有 Inventory")
		return false

	var pos := player.global_position
	var data := {
		"version": VERSION,
		"room": [rooms.current_coord.x, rooms.current_coord.y],
		"player": [pos.x, pos.y],
		"channels": Channels.snapshot(),
		"inventory": inv.snapshot(),
	}

	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		push_error("SaveSystem: 打不开存档路径 %s" % save_path)
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	saved.emit()
	return true


func load_game() -> bool:
	if not has_save():
		return false
	var text := FileAccess.get_file_as_string(save_path)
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

	# 先恢复锁存，再加载房间：门/开关在 _ready 里读 Channels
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

	var inv := player.get_node_or_null("Inventory") as Inventory
	if inv != null:
		inv.restore(data.get("inventory", {}), _item_defs())
	return true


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
