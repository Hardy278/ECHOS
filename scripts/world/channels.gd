extends Node

## 信道总线（autoload：Channels）。
##
## 按钮**发**信道，门**订阅**信道；两边谁也不认识谁。
## 一条信道可以被任意多个按钮驱动（OR），也可以被任意多扇门订阅（广播）。
##
## 房间是"进来建、出去拆"的，所以"哪条信道响过了""哪扇门开过了"
## 必须活在这里，不能挂在房间里的节点上。

signal fired(channel: StringName)

## 信道命名规范：小写字母开头，只允许 a-z 0-9 _ . -
## 建议写法：<房间>.<机关>，例如 r0_0.sw1 / r0_0.gate1
const NAME_PATTERN := "^[a-z][a-z0-9_.-]*$"

var _fired: Dictionary = {}
var _opened: Dictionary = {}
var _doors: Dictionary = {}      # 门 id → WeakRef（用来查重）
var _door_channels: Dictionary = {}  # 门 id → 它订阅的信道列表
var save_key := &"channels"


func _ready() -> void:
	add_to_group("save_participants")


func reset_session() -> void:
	_fired.clear()
	_opened.clear()
	_doors.clear()
	_door_channels.clear()


func save_phase() -> int:
	# 必须在房间加载前恢复，门/开关的 _ready 会读它
	return -1


func capture_save() -> Dictionary:
	return snapshot()


func restore_save(data: Dictionary) -> void:
	restore(data)


## 一条信道响了一次。锁存：同一条信道不会重复触发。
func fire(channel: StringName) -> void:
	if channel == &"":
		push_error("Channels: 空信道名，忽略")
		return
	if _fired.get(channel, false):
		return
	_fired[channel] = true
	fired.emit(channel)


func is_fired(channel: StringName) -> bool:
	return bool(_fired.get(channel, false))


## 门登记自己订阅的信道，Switch 才能在门不在当前房间时也知道"只差这一条"。
## 注册表刻意不随房间释放：跨房间的门必须继续参与完成判断。
func register_door_channels(id: StringName, channels: Array) -> void:
	if String(id).is_empty():
		push_error("Channels: 门没有填 id，不能登记信道")
		return
	if channels.is_empty():
		push_error("Channels: Door '%s' 没有订阅任何信道" % id)
		return

	var clean: Array = []
	for c in channels:
		if not is_valid_channel(c):
			push_error("Channels: Door '%s' 的信道名 '%s' 不合规范" % [id, c])
			return
		clean.append(c)

	if _door_channels.has(id):
		var existing: Array = _door_channels[id]
		if existing != clean:
			push_error("Channels: 门 id '%s' 对应了不同信道。同一 id 的门必须共享同一组信道" % id)
		return
	_door_channels[id] = clean


## 这条信道如果现在响，会不会让某扇已登记的门刚好满足全部条件。
func completes_door(channel: StringName) -> bool:
	if is_fired(channel):
		return false
	for id in _door_channels:
		var chans: Array = _door_channels[id]
		if not chans.has(channel):
			continue
		var missing_other := false
		for c in chans:
			if c != channel and not is_fired(c):
				missing_other = true
				break
		if not missing_other:
			return true
	return false


## 这些信道是不是都响过了
func is_all_fired(list: Array) -> bool:
	if list.is_empty():
		return false
	for c in list:
		if not is_fired(c):
			return false
	return true


## 这些信道里响了几条
func fired_count(list: Array) -> int:
	var n := 0
	for c in list:
		if is_fired(c):
			n += 1
	return n


## 门登记自己的 id：同一个 id 默认只能有一扇门活着。
## 防止"复制一扇门、改了位置忘了改 id"这种撞车。
## SoundDoor 传 allow_duplicate = true：同 id 的门共享音量槽，不算撞车。
func register_door(id: StringName, door: Node, allow_duplicate := false) -> void:
	if id == &"":
		push_error("Channels: 门没有填 id（%s）" % door.name)
		return
	var ref: WeakRef = _doors.get(id)
	var other: Node = ref.get_ref() if ref != null else null
	if other != null and other != door and other.is_inside_tree():
		if allow_duplicate:
			return
		push_error("Channels: 门 id '%s' 撞车：%s 和 %s" % [id,
				String(other.get_path()), String(door.get_path())])
	_doors[id] = weakref(door)


func is_opened(id: StringName) -> bool:
	return bool(_opened.get(id, false))


func mark_opened(id: StringName) -> void:
	_opened[id] = true


## 信道名是否合规范
func is_valid_channel(channel: StringName) -> bool:
	if String(channel).is_empty():
		return false
	var re := RegEx.new()
	re.compile(NAME_PATTERN)
	return re.search(String(channel)) != null


## 存档用：把锁存的 fired / opened 拍成普通字典（键转成 String，方便 JSON）。
func snapshot() -> Dictionary:
	var fired := {}
	for k in _fired:
		fired[String(k)] = true
	var opened := {}
	for k in _opened:
		opened[String(k)] = true
	return {"fired": fired, "opened": opened}


## 读档用：先恢复锁存，再让房间加载，房间里的门/开关会按新状态初始化。
func restore(data: Dictionary) -> void:
	_fired.clear()
	_opened.clear()
	for k in data.get("fired", {}):
		_fired[StringName(k)] = true
	for k in data.get("opened", {}):
		_opened[StringName(k)] = true
