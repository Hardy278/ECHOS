class_name ItemThrower
extends Node

## 右键投掷当前选中格里、带 ThrowSpec 的物品。
## 换物品不需要改这里：弹体场景、速度、角度、冷却、音效全在物品的 ThrowSpec 上。

var _player: Player
var _cooldown_left := 0.0
var _cooldown_duration := 0.0
var _cooldown_def: ItemDef
var _hint_shown := false
var _hint_gen := 0

const HINT_TEXT := "按鼠标右键投掷"
const HINT_SECONDS := 4.0


## 第一次捡到可投掷物品：显示几秒，或玩家一按右键就消失。
func show_first_throw_hint() -> void:
	if _hint_shown or _player == null:
		return
	_hint_shown = true
	_hint_gen += 1
	var gen := _hint_gen
	_player.set_prompt(self, HINT_TEXT, Player.PROMPT_PRIORITY_HINT)
	await get_tree().create_timer(HINT_SECONDS).timeout
	if gen == _hint_gen and is_instance_valid(_player):
		_player.clear_prompt(self)


func _hide_hint() -> void:
	if _hint_gen == 0:
		return
	_hint_gen += 1
	if is_instance_valid(_player):
		_player.clear_prompt(self)


func _ready() -> void:
	_player = get_parent() as Player


func _process(delta: float) -> void:
	if _cooldown_left <= 0.0:
		return
	_cooldown_left = maxf(0.0, _cooldown_left - delta)
	if _cooldown_left <= 0.0:
		_cooldown_def = null


## 这件物品是不是还在冷却。不传 def = 问"有没有任何冷却"。
func is_cooling(def: ItemDef = null) -> bool:
	if _cooldown_left <= 0.0:
		return false
	return def == null or _cooldown_def == def


## 0 = 刚用掉，1 = 冷却完毕。UI 用它画进度条。
func cooldown_progress() -> float:
	if _cooldown_left <= 0.0 or _cooldown_duration <= 0.0:
		return 1.0
	return clampf(1.0 - _cooldown_left / _cooldown_duration, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("throw"):
		_hide_hint()
		if throw_one():
			get_viewport().set_input_as_handled()


## 供输入和测试共用：成功扔出返回 true。
func throw_one() -> bool:
	if _player == null or _player.is_seated() or _player.is_dashing():
		return false
	if _cooldown_left > 0.0:
		return false
	var inv := _player.get_node_or_null("Inventory") as Inventory
	if inv == null:
		return false
	var stack := inv.get_slot(inv.active_slot)
	if stack == null or stack.is_empty() or stack.def == null:
		return false
	var def := stack.def
	var spec := def.get("throw_spec") as Resource
	if spec == null:
		return false
	var scene := spec.get("projectile_scene") as PackedScene
	if scene == null:
		return false
	if inv.remove_at(inv.active_slot, 1) <= 0:
		return false

	var p := scene.instantiate() as Node2D
	var parent := _room_parent()
	parent.add_child(p)
	var facing := _player.facing()
	p.global_position = _player.global_position + Vector2(facing * 10.0, -6.0)
	p.call("launch", facing, float(spec.get("speed")), float(spec.get("angle_deg")))
	if p is PhysicsBody2D:
		(p as PhysicsBody2D).add_collision_exception_with(_player)

	var audio := spec.get("audio") as AudioProfile
	if audio != null:
		Audio.play(audio, _player.global_position, "throw_%s" % def.id)

	_cooldown_duration = maxf(float(spec.get("cooldown")), 0.0)
	_cooldown_left = _cooldown_duration
	_cooldown_def = def if _cooldown_left > 0.0 else null
	return true


func _room_parent() -> Node:
	var rooms := get_tree().get_first_node_in_group("room_system")
	if rooms != null and rooms.get("current") != null:
		return rooms.get("current") as Node
	return _player.get_parent()
