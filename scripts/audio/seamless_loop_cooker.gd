class_name SeamlessLoopCooker
extends Node

## 通用的无缝循环烘焙器。
##
## 用 AudioEffectCapture 把整段 source 录成 PCM，取 [start, end]，
## 把尾部 crossfade 段与头部做等功率交叉，输出一个首尾连续的 AudioStreamWAV。
## 这样 silent_end 不再是特例，任何曲子只要给一份 SeamlessLoopConfig 就能烘焙。

func cook(config: Resource) -> AudioStreamWAV:
	var source := config.get("source") as AudioStream
	var start := float(config.get("start_sec"))
	var end := float(config.get("end_sec"))
	var crossfade := float(config.get("crossfade_sec"))
	var out_path := String(config.get("output_path"))
	if source == null or end <= start or out_path.is_empty():
		push_error("SeamlessLoopCooker: 配置不完整")
		return null

	var length := end - start
	crossfade = clampf(crossfade, 0.01, length * 0.5)

	var cap_bus := AudioServer.bus_count
	AudioServer.add_bus(cap_bus)
	AudioServer.set_bus_name(cap_bus, "SeamlessLoopCapture")
	AudioServer.set_bus_send(cap_bus, "Master")
	var eff := AudioEffectCapture.new()
	eff.buffer_length = end + 1.0
	AudioServer.add_bus_effect(cap_bus, eff)

	var player := AudioStreamPlayer.new()
	player.stream = source
	player.bus = "SeamlessLoopCapture"
	add_child(player)
	eff.clear_buffer()
	player.play()

	await get_tree().create_timer(end + 0.5).timeout
	player.stop()
	var frames := eff.get_frames_available()
	var buf := eff.get_buffer(frames)

	AudioServer.remove_bus_effect(cap_bus, 0)
	AudioServer.remove_bus(cap_bus)
	player.queue_free()

	var sr := int(AudioServer.get_mix_rate())
	var start_i := int(start * sr)
	var end_i := int(end * sr)
	var xf := int(crossfade * sr)
	if end_i >= buf.size() or xf <= 0 or end_i - start_i <= xf:
		push_error("SeamlessLoopCooker: 录音太短 %d < %d" % [buf.size(), end_i])
		return null

	var out_len := (end_i - start_i) - xf
	var head_len := out_len - xf
	var out := PackedVector2Array()
	out.resize(out_len)

	# 从交叉段之后的头部开始，播到原曲尾部前一个交叉段
	for i in head_len:
		out[i] = buf[start_i + xf + i]

	# 结尾：尾巴淡出 + 开头淡入，等功率
	for i in xf:
		var t := float(i) / float(xf)
		var tail := buf[end_i - xf + i]
		var head := buf[start_i + i]
		var ga := cos(t * PI * 0.5)
		var gb := sin(t * PI * 0.5)
		out[head_len + i] = tail * ga + head * gb

	var bytes := PackedByteArray()
	bytes.resize(out.size() * 4)
	for i in out.size():
		var l := int(round(clampf(out[i].x, -1.0, 1.0) * 32767.0))
		var r := int(round(clampf(out[i].y, -1.0, 1.0) * 32767.0))
		bytes.encode_s16(i * 4, l)
		bytes.encode_s16(i * 4 + 2, r)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sr
	wav.stereo = true
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = out_len

	var err := ResourceSaver.save(wav, out_path)
	if err != OK:
		push_error("SeamlessLoopCooker: 保存失败 %s (%d)" % [out_path, err])
		return null
	return wav
