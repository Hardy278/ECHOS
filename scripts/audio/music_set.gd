class_name MusicSet
extends Resource

## 一组叠加播放的背景音乐层。菜单/主世界各自选一个 MusicSet。
## 用 Resource 而不是 MusicLayer，避免新脚本的全局类名在未导入时解析失败。
@export var layers: Array[Resource] = []
