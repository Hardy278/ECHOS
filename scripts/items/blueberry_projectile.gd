extends CharacterBody2D

## 摔炮式蓝浆果：往前上方扔出，碰到地面/墙就爆炸并发出巨响。
##
## 发声方式照抄门：EchoSource.emit_at(pos, amp, 3)，等 2.8 秒让它衰减完，
## 再 clear_field()。没有额外的淡出/寿命逻辑。
##
## 响度 = explosion_amp（Inspector 可调）。

const GameConst := preload("res://scripts/world/constants.gd")
## 响完多久清场；和 DoorBase.CLEAR_AFTER 一样
const CLEAR_AFTER := 2.8

## 爆炸响度（注入声场的振幅）
@export var explosion_amp := 1.5
## 连续注入几帧，让巨响更厚；和门一样 3 帧
@export var explosion_steps := 3
## 一直没撞到东西的兜底寿命
@export var max_life := 6.0

var _life := 0.0
var _exploded := false

@onready var _visual: Polygon2D = $Visual
@onready var _shape: CollisionShape2D = $Shape
@onready var _echo: EchoSource = $EchoSource


func _ready() -> void:
	# SoundSampler 会额外读这个组里的场，声控门/草才听得见爆炸
	_echo.add_to_group("explosion_sources")


func launch(facing: float, speed: float, angle_deg: float) -> void:
	var rad := deg_to_rad(angle_deg)
	var dir := Vector2(cos(rad) * signf(facing), -sin(rad))
	velocity = dir * speed


func _physics_process(delta: float) -> void:
	if _exploded:
		return

	_life += delta
	velocity.y += GameConst.GRAVITY * delta
	move_and_slide()

	if get_slide_collision_count() > 0 or is_on_floor() or is_on_wall() or is_on_ceiling():
		_explode()
	elif _life >= max_life:
		_explode()


func _explode() -> void:
	if _exploded:
		return
	_exploded = true
	velocity = Vector2.ZERO
	set_physics_process(false)
	_shape.set_deferred("disabled", true)
	_visual.visible = false

	if _echo != null:
		_echo.emit_at(global_position, explosion_amp, explosion_steps)

	await get_tree().create_timer(CLEAR_AFTER).timeout
	if not is_inside_tree():
		return
	if _echo != null:
		_echo.clear_field()
	queue_free()
