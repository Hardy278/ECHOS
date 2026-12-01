extends Node2D

## 主场景：相机与听觉基准。
## 调试 HUD 已移除；背包和交互提示在 Hud 下各自独立。

@onready var listener: EchoListener = $Player/EchoListener
@onready var camera: Camera2D = $Camera
@onready var world: EchoWorld = get_node_or_null("EchoWorld") as EchoWorld


func _ready() -> void:
	camera.make_current()
	# 当前画面用谁的听觉：现在只有 player；以后相机跟谁就换谁
	if world != null:
		world.active_listener = listener
	# 主世界背景音乐：和菜单层交叉，不重开
	Music.set_mode(&"game", 1.2)
	# 主菜单选中的槽位；直接启动 main 时不自动读档
	if SaveSystem.pending_slot > 0:
		var slot := SaveSystem.pending_slot
		SaveSystem.pending_slot = 0
		SaveSystem.load_game.call_deferred(slot)
