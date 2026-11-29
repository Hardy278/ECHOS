shader_type canvas_item;

// 主菜单背景：直接显示 EchoSource 的场，而不是 EchoWorld 的软光合成。
// UV 只取场中心 86%：场边缘不在屏幕内，所以不会看到矩形边界。
// 保留原始波形（R）并叠一层梯度边缘，让声波环清楚一点；线性过滤保持平滑。

uniform sampler2D field_tex : filter_linear, repeat_enable;
uniform float gain = 1.7;
uniform float edge_gain = 1.0;
uniform vec3 tint = vec3(0.88, 0.79, 0.52);
uniform vec3 bg = vec3(0.008, 0.006, 0.004);

void fragment() {
	vec2 uv = 0.5 + (UV - 0.5) * 0.86;
	vec2 px = vec2(1.0 / 480.0, 1.0 / 270.0);

	float c = abs(texture(field_tex, uv).r);
	float env = texture(field_tex, uv).b;
	float dx = abs(texture(field_tex, uv + vec2(px.x, 0.0)).r)
			- abs(texture(field_tex, uv - vec2(px.x, 0.0)).r);
	float dy = abs(texture(field_tex, uv + vec2(0.0, px.y)).r)
			- abs(texture(field_tex, uv - vec2(0.0, px.y)).r);
	float edge = length(vec2(dx, dy));

	float v = clamp(c * gain + env * 0.35 + edge * edge_gain, 0.0, 1.0);
	// 压对比：抬一点谷、压一点峰，波峰不再像亮线一样扎眼
	v = pow(v, 0.75) * 0.94 + 0.025;
	COLOR = vec4(bg + tint * v, 1.0);
}
