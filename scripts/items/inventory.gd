class_name Inventory
extends Node

## 背包：4 格，每格一个 ItemStack。
##
## 规则（对应设计）：
##   · 每种物品只占一格；同种物品只往这一格里叠。
##   · 一格上限由 ItemDef.max_stack 决定（蓝浆果 = 5）。
##   · 4 格 = 最多 4 种物品；蓝浆果最多 5 个，不会靠第二格再叠 5 个。
##   · 这里只管"收不收得下 / 加减数量"；不碰场景、不碰 UI、不碰拾取实体。
##
## 世界实体（ItemEntity）被拾取时调用 can_add() + add()；收得下才删除实体。

signal changed

const SLOT_COUNT := 4

var slots: Array[ItemStack] = []
## 当前选中的栏位（鼠标滚轮切换）。UI 用它画粗亮边框。
var active_slot := 0
var save_key := &"inventory"


func _ready() -> void:
	add_to_group("save_participants")


func save_phase() -> int:
	# 等房间/玩家恢复后再还原背包
	return 1


func capture_save() -> Dictionary:
	return snapshot()


func restore_save(data: Dictionary) -> void:
	restore(data, _item_defs())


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


func _init() -> void:
	slots.resize(SLOT_COUNT)
	for i in SLOT_COUNT:
		slots[i] = ItemStack.new()


func set_active_slot(index: int) -> void:
	var next := wrapi(index, 0, SLOT_COUNT)
	if next == active_slot:
		return
	active_slot = next
	changed.emit()


## dir = +1 下一格，-1 上一格。滚轮下滚通常传 +1。
func cycle_active(dir: int) -> void:
	set_active_slot(active_slot + dir)


func active_stack() -> ItemStack:
	return get_slot(active_slot)


func get_slot(index: int) -> ItemStack:
	if index < 0 or index >= slots.size():
		return null
	return slots[index]


func count(def: ItemDef) -> int:
	if def == null:
		return 0
	for s in slots:
		if not s.is_empty() and s.def == def:
			return s.count
	return 0


func slot_of(def: ItemDef) -> int:
	if def == null:
		return -1
	for i in slots.size():
		if not slots[i].is_empty() and slots[i].def == def:
			return i
	return -1


func empty_slot() -> int:
	for i in slots.size():
		if slots[i].is_empty():
			return i
	return -1


## 这 n 个能不能**全部**收下。拾取实体先问这个，true 才删实体。
func can_add(def: ItemDef, amount: int = 1) -> bool:
	if def == null or amount <= 0:
		return false
	var idx := slot_of(def)
	if idx >= 0:
		return slots[idx].can_add(amount)
	return empty_slot() >= 0 and amount <= def.max_stack


## 返回实际收下的数量。can_add() 为 true 时它一定等于 amount。
func add(def: ItemDef, amount: int = 1) -> int:
	if not can_add(def, amount):
		return 0
	var idx := slot_of(def)
	if idx < 0:
		idx = empty_slot()
		slots[idx].def = def
	var added := slots[idx].add(amount)
	if added > 0:
		# 当前选中格是空的，就把选中移到这里，捡起来就能看到
		if slots[active_slot].is_empty():
			active_slot = idx
		changed.emit()
	return added


## 从这一格拿走。返回实际拿走数量。
func remove_at(index: int, amount: int = 1) -> int:
	var s := get_slot(index)
	if s == null:
		return 0
	var removed := s.remove(amount)
	if removed > 0:
		changed.emit()
	return removed


func remove(def: ItemDef, amount: int = 1) -> int:
	if def == null:
		return 0
	var idx := slot_of(def)
	return remove_at(idx, amount) if idx >= 0 else 0


func is_empty() -> bool:
	for s in slots:
		if not s.is_empty():
			return false
	return true


## 存档用：每格只记物品 id + 数量；空 dict 表示空格。
func snapshot() -> Dictionary:
	var arr: Array = []
	for s in slots:
		if s.is_empty():
			arr.append({})
		else:
			arr.append({"id": String(s.def.id), "count": s.count})
	return {"active": active_slot, "slots": arr}


## 读档用：item_defs 是 id → ItemDef 的目录。超出当前定义的 id 直接跳过。
func restore(data: Dictionary, item_defs: Dictionary) -> void:
	for s in slots:
		s.clear()
	var arr: Array = data.get("slots", [])
	for i in mini(arr.size(), slots.size()):
		var d = arr[i]
		if not (d is Dictionary) or d.is_empty():
			continue
		var id := StringName(str(d.get("id", "")))
		var def := item_defs.get(id) as ItemDef
		if def == null:
			continue
		var c := clampi(int(d.get("count", 0)), 0, def.max_stack)
		if c <= 0:
			continue
		slots[i].def = def
		slots[i].count = c
	active_slot = wrapi(int(data.get("active", 0)), 0, SLOT_COUNT)
	changed.emit()
