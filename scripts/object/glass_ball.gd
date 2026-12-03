extends Node2D

## 玻璃球：不是普通点光源，而是靠一条很轻的持续声音把自己和别人照亮。
## Sprite 挂 EchoWorld 的实体材质；EchoSource 每 0.1 秒推一声很轻的响，
## 光就来自这套声音合成，而不是 PointLight2D。

@onready var _sprite: Sprite2D = $Sprite


func _ready() -> void:
	var world := get_tree().get_first_node_in_group("echo_world")
	if world != null and world.has_method("entity_material"):
		_sprite.material = world.entity_material()

	var body := get_node_or_null("Body") as AcousticBody
	if body != null:
		body.visual = _sprite
