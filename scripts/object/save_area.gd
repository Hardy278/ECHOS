extends Area2D

## 钟脚下的保存点：玩家进入范围时把下方提示切成"按 X 保存"，
## 按 X 写入存档；保存后短暂显示"已保存"。
##
## 不直接操作 UI：通过 Player.set_prompt(self, text, priority) 注册，
## 优先级比拾取（10）高，所以钟旁边有浆果时 X 归保存。

@export var prompt_text := "按 X 保存"
@export var saved_text := "已保存"
@export var failed_text := "保存失败"

const SAVE_SUCCESS: AudioProfile = preload("res://audio/profiles/save_success.tres")

var _player: Player
var _busy := false


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node2D) -> void:
	if not (body is Player):
		return
	_player = body as Player
	_player.set_prompt(self, prompt_text, Player.PROMPT_PRIORITY_SAVE)


func _on_body_exited(body: Node2D) -> void:
	if body != _player:
		return
	_player.clear_prompt(self)
	_player = null
	_busy = false


func _unhandled_input(event: InputEvent) -> void:
	if _player == null or _busy:
		return
	if not event.is_action_pressed("sit"):
		return
	if _player.was_interaction_consumed():
		return

	_busy = true
	_player.mark_interaction_consumed()
	var ok := SaveSystem.save_game()
	if ok:
		Audio.play(SAVE_SUCCESS, _player.global_position, "save_success")
	_player.set_prompt(self, saved_text if ok else failed_text,
			Player.PROMPT_PRIORITY_SAVE_RESULT)

	await get_tree().create_timer(1.0).timeout
	_busy = false
	if is_instance_valid(_player) and _player != null and is_inside_tree():
		_player.set_prompt(self, prompt_text, Player.PROMPT_PRIORITY_SAVE)
