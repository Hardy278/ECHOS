class_name MusicLayer
extends Resource

## 一条背景音乐层。路径、音量、总线、是否循环全部在 .tres 里配。
@export var stream: AudioStream
@export_range(-80.0, 6.0, 0.5) var volume_db := -20.0
@export var loop := true
@export var bus := &"Master"
