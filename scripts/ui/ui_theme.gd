extends Node

## UI 主题（autoload）。
##
## 样式全在 res://scenes/ui/ui_theme.tres，由 project.godot 的 gui/theme/custom 全局生效：
## 场景里不用再挂 theme，脚本里也不用再设字体/颜色。
##
## 唯一必须运行时补的是字体：像素字体要关掉抗锯齿和次像素（见 PixelFont），
## 而导入的 ttf 是带抗锯齿导出的。这里改的是内存里那份项目主题，不落盘。

func _ready() -> void:
	var theme := ThemeDB.get_project_theme()
	if theme == null:
		push_warning("UiTheme: 没拿到项目主题，检查 project.godot 的 gui/theme/custom")
		return
	theme.default_font = PixelFont.get_font()
