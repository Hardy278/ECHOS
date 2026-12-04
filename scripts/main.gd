extends Node2D

## 主场景：相机与听觉基准。
## 调试 HUD 已移除；背包和交互提示在 Hud 下各自独立。

const MENU_SCENE := "res://scenes/ui/menu.tscn"

@onready var listener: EchoListener = $Player/EchoListener
@onready var camera: Camera2D = $Camera
@onready var world: EchoWorld = get_node_or_null("EchoWorld") as EchoWorld
@onready var rooms: RoomSystem = $Rooms


func _ready() -> void:
	camera.make_current()
	# 当前画面用谁的听觉：现在只有 player；以后相机跟谁就换谁
	if world != null:
		world.active_listener = listener
	# 主世界背景音乐：和菜单层交叉，不重开
	Music.set_mode(&"game", 1.2)
	_start_session.call_deferred()


func _start_session() -> void:
	var slot := SaveSystem.pending_slot
	SaveSystem.pending_slot = 0
	Channels.reset_session()
	if slot > 0:
		if not SaveSystem.load_game(slot):
			SaveSystem.startup_load_failed = true
			Music.set_mode(&"menu", 1.2)
			get_tree().change_scene_to_file(MENU_SCENE)
		return
	rooms.begin(rooms.start_coord)
