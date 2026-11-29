extends Node

## 菜单没有房间，但 EchoSource 会找 room_system 组读边界。
## 这里给一个"四边全吸收"的假房间：波到屏幕边缘就散掉，不反弹出边框。

func _ready() -> void:
	add_to_group("room_system")


func acoustics() -> Vector2:
	return Vector2.ZERO


func edges() -> Vector4:
	return Vector4.ONE
