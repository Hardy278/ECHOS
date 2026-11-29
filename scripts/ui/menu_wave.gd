extends ColorRect

## 把 EchoSource 的当前场贴到菜单全屏背景上。
## 每帧重取 field_texture()：viewport 后端会 ping-pong，compute 后端也会换占位纹理。

@export var source_path: NodePath

var _src: EchoSource
var _mat: ShaderMaterial


func _ready() -> void:
	_src = get_node_or_null(source_path) as EchoSource
	_mat = material as ShaderMaterial


func _process(_delta: float) -> void:
	if _src == null or _mat == null:
		return
	var tex := _src.field_texture()
	if tex != null:
		_mat.set_shader_parameter("field_tex", tex)
