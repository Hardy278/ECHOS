class_name ThrowSpec
extends Resource

## 一次"使用"的世界表现：生成什么弹体、初速、角度、冷却、音效。
## ItemDef 只引用它，Thrower 只读它，双方都不认识蓝浆果。
@export var projectile_scene: PackedScene
@export var speed := 260.0
@export_range(0.0, 85.0) var angle_deg := 35.0
@export var cooldown := 5.0
@export var audio: AudioProfile
