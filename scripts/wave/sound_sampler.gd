extends Node

## 共享的声场采样服务（autoload：SoundSampler）。
##
## 把"从 GPU 读回声场"这件事**集中成每 N 个物理帧一次**。
##
## 采样：
##   · 玩家自己那一路（喊叫 / 落地 / 心跳 / 激波）
##   · 所有 `EchoSource.contributes_to_environment == true` 的临时声源
##     （蓝浆果爆炸等；以后钟、水、其他环境声也可以打开这个标记）
##
## 取所有采样源在同一像素上的最大包络 B。这样声控门能听见环境声，
## 又不会把门自己的回声源算进去（门不打开这个标记）。
##
## 世界坐标 = 场 texel 坐标（1 texel = 1 世界单位，房间原点就是场原点），
## 所以这里不做任何换算，直接靠坐标取像素。

## 多少物理帧读一次。包络半衰约 0.34s，10Hz 足够，也躲开读回的开销
const SAMPLE_EVERY := 6
## 算梯度时的取样间距（world = texel）
const GRAD_STEP := 2.0

## Node → Image。所有源每 N 帧读一次；查询时只做 get_pixel
var _imgs: Dictionary = {}
var _tick := 0


func _physics_process(_delta: float) -> void:
	_tick += 1
	if _tick % maxi(SAMPLE_EVERY, 1) != 0:
		return
	_refresh()


func _refresh() -> void:
	var sources: Array[Node] = []
	var player_src := _find_player_source()
	if player_src != null:
		sources.append(player_src)

	for n in get_tree().get_nodes_in_group("echo_sources"):
		var src := n as EchoSource
		if src == null or not is_instance_valid(src):
			continue
		if not src.contributes_to_environment or sources.has(src):
			continue
		sources.append(src)

	var next: Dictionary = {}
	for s in sources:
		var img := _read_field(s)
		if img != null:
			next[s] = img
	_imgs = next


## compute 后端的场是 RD 纹理，Texture.get_image() 拿不到；它自己实现了 read_image()。
func _read_field(src: Node) -> Image:
	if src == null or not is_instance_valid(src):
		return null
	if src.has_method("read_image"):
		return src.call("read_image") as Image
	if src.has_method("field_texture"):
		var tex: Texture2D = src.call("field_texture")
		if tex != null:
			return tex.get_image()
	return null


# ---------------------------------------------------------------- 查询

## 这一点此刻有多响（所有采样源里最大的包络 B，0..1）
func envelope(pos: Vector2) -> float:
	var best := 0.0
	for s in _imgs:
		var img: Image = _imgs[s]
		if img == null:
			continue
		var p := _clamp_px(img, pos)
		best = maxf(best, img.get_pixel(p.x, p.y).b)
	return best


## 3×3 邻域的最大值：贴着实体边缘取样时不会正好落在节点上读到 0
func envelope_max(pos: Vector2) -> float:
	if _imgs.is_empty():
		return 0.0
	var best := 0.0
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			best = maxf(best, envelope(pos + Vector2(dx, dy)))
	return best


## 包络的梯度：指着"变响"的方向
func gradient(pos: Vector2) -> Vector2:
	if _imgs.is_empty():
		return Vector2.ZERO
	var l := envelope(pos - Vector2(GRAD_STEP, 0))
	var r := envelope(pos + Vector2(GRAD_STEP, 0))
	var u := envelope(pos - Vector2(0, GRAD_STEP))
	var d := envelope(pos + Vector2(0, GRAD_STEP))
	return Vector2(r - l, d - u) / (2.0 * GRAD_STEP)


## 声辐射压：F ∝ -∇(u²)，也就是**从响的地方被推向安静的地方**。
func radiation(pos: Vector2) -> Vector2:
	var e := envelope(pos)
	if e <= 0.0:
		return Vector2.ZERO
	return -gradient(pos) * e * e * 4.0


# ---------------------------------------------------------------- 内部

func _clamp_px(img: Image, pos: Vector2) -> Vector2i:
	var w := img.get_width()
	var h := img.get_height()
	return Vector2i(
			clampi(int(pos.x), 0, w - 1),
			clampi(int(pos.y), 0, h - 1))


## 玩家自己那一路声源（Player/Echo）
func _find_player_source() -> Node:
	for s in get_tree().get_nodes_in_group("echo_sources"):
		var n: Node = (s as Node).get_parent()
		while n != null:
			if n.is_in_group("player"):
				return s
			n = n.get_parent()
	return null
