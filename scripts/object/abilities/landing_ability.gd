extends SoundAbility

## 落地发声技能.

@export var amp_min := 0.05
@export var signal_name := &"landed"
## 落地速度低于这个值就当普通落脚，不播放摔落声。
## landed 的 strength 现在以 600 为基准归一，所以 480 ≈ 高处的明显摔落。
@export var min_fall_speed := 480.0

var _pending := -1.0
var _connected := false


func _ready() -> void:
	# 能力挂在普通 Node 容器下时，父节点不是角色本身，要往上找带 landed 信号的祖先
	var src := _ancestor_with_signal(signal_name)
	if src != null:
		src.connect(signal_name, _on_signed)
		_connected = true


func _on_signed(strength: float) -> void:
	var s := clampf(strength, 0.0, 1.0)
	# 小跳、走下小台阶不播；只有摔得够重才进入待发。
	if s * 600.0 < min_fall_speed:
		return
	_pending = s


func _tick(_delta: float) -> float:
	if _pending < 0.0:
		return -1.0
	var s := _pending
	_pending = -1.0
	return s


func _amp_for(strength: float) -> float:
	return amp_min + (amp - amp_min) * strength


func is_wired() -> bool:
	return _connected
