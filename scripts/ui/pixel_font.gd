class_name PixelFont
extends RefCounted

## 全局共用的 Fusion Pixel 12px（含简中）。运行时直接读 TTF，并关掉抗锯齿/次像素。

const PATH := "res://fonts/fusion-pixel-12px-proportional-zh_hans.ttf"

static var _font: FontFile


static func get_font() -> FontFile:
	if _font != null:
		return _font
	var f := FontFile.new()
	if f.load_dynamic_font(PATH) != OK:
		return null
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	f.hinting = TextServer.HINTING_NONE
	_font = f
	return _font
