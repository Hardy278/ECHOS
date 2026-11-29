extends Label

## 屏幕下方的通用交互提示。
## 只监听 Player.prompt_changed；物品拾取和钟的保存点都通过 Player.set_prompt 注册。

const PixelFontLoader := preload("res://scripts/ui/pixel_font.gd")

var _player: Player


func _ready() -> void:
	visible = false
	var font := PixelFontLoader.get_font()
	if font != null:
		add_theme_font_override("font", font)
	add_theme_font_size_override("font_size", 16)
	_player = get_tree().get_first_node_in_group("player") as Player
	if _player != null:
		_player.prompt_changed.connect(_on_prompt_changed)


func _on_prompt_changed(text: String) -> void:
	self.text = text
	visible = not text.is_empty()
