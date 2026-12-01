class_name SeamlessLoopConfig
extends Resource

## 一首曲子的无缝循环烘焙配置。复制这份 .tres，换 source / 区间 / 输出路径即可。
@export var source: AudioStream
@export_range(0.0, 600.0, 0.001) var start_sec := 0.0
@export_range(0.0, 600.0, 0.001) var end_sec := 0.0
@export_range(0.05, 10.0, 0.01) var crossfade_sec := 1.0
@export var output_path := "res://music/loop.res"
