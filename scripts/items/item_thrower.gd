class_name ItemThrower
extends Node

## 右键投掷当前选中格里的蓝浆果。
##
## 投掷参数都在这里调：
##   · throw_speed       初速度
##   · throw_angle_deg   相对水平的角度；正数 = 往前上方
##
## 物品被消费后才生成弹体；弹体碰到地面/墙自己爆炸，响度在
## blueberry_projectile.tscn 的 explosion_amp 上调。

const BERRY_ID := &"blueberry"
const THROW_WOOSH: AudioProfile = preload("res://audio/profiles/throw_woosh.tres")

@export var projectile_scene: PackedScene = preload("res://scenes/items/blueberry_projectile.tscn")
@export var throw_speed := 260.0
@export_range(0.0, 85.0) var throw_angle_deg := 35.0
## 使用冷却；UI 用从下到上的进度条显示
@export var use_cooldown := 5.0

var _player: Player
var _cooldown_left := 0.0
var _cooldown_def: ItemDef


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
	if _cooldown_left <= 0.0 or use_cooldown <= 0.0:
		return 1.0
	return clampf(1.0 - _cooldown_left / use_cooldown, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("throw"):
		if throw_one():
			get_viewport().set_input_as_handled()


## 供输入和测试共用：成功扔出返回 true。
func throw_one() -> bool:
	if _player == null or _player.is_seated() or _player.is_dashing():
		return false
	if _cooldown_left > 0.0:
		return false
	var inv := _player.get_node_or_null("Inventory") as Inventory
	if inv == null or projectile_scene == null:
		return false
	var stack := inv.get_slot(inv.active_slot)
	if stack == null or stack.is_empty() or stack.def == null:
		return false
	if stack.def.id != BERRY_ID:
		return false
	var used_def := stack.def
	if inv.remove_at(inv.active_slot, 1) <= 0:
		return false

	var p := projectile_scene.instantiate() as Node2D
	var parent := _room_parent()
	parent.add_child(p)
	var facing := _player.facing()
	p.global_position = _player.global_position + Vector2(facing * 10.0, -6.0)
	p.call("launch", facing, throw_speed, throw_angle_deg)
	if p is PhysicsBody2D:
		(p as PhysicsBody2D).add_collision_exception_with(_player)
	Audio.play(THROW_WOOSH, _player.global_position, "throw_woosh")

	_cooldown_left = maxf(use_cooldown, 0.0)
	_cooldown_def = used_def if _cooldown_left > 0.0 else null
	return true


func _room_parent() -> Node:
	var rooms := get_tree().get_first_node_in_group("room_system")
	if rooms != null and rooms.get("current") != null:
		return rooms.get("current") as Node
	return _player.get_parent()
