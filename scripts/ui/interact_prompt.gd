extends Label

## 屏幕下方的通用交互提示。样式走全局主题的 PromptLabel。
## 只监听 Player.prompt_changed；物品拾取和钟的保存点都通过 Player.set_prompt 注册。

var _player: Player


func _ready() -> void:
	visible = false
	_player = get_tree().get_first_node_in_group("player") as Player
	if _player != null:
		_player.prompt_changed.connect(_on_prompt_changed)


func _on_prompt_changed(text: String) -> void:
	self.text = text
	visible = not text.is_empty()
