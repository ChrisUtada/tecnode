shader_type canvas_item;
// ─────────────────────────────────────────────────────────────────────────────
// 红线毛线（节点连线）—— 第 1 步：圆柱明暗 + 绞股斜纹，不含纤维 / 毛边。
//
// 顶点约定（`EdgeLayer._build_geo()` 生成的三角带）：
//   UV.x = 横向 -1..+1（法线两侧，-1 = 左/暗边，+1 = 右/亮边）
//   UV.y = 沿弧长（**屏幕像素**，已乘 camera zoom）→ 绞股周期与缩放无关
//   COLOR.rgb = 状态明暗乘子（1.0 正常 / 0.68 压暗，顶点色灰度）
//   COLOR.a = 总透明度（cond 34% / 焦点 dim / 入场淡入都在这里）
//
// 材质色三档来自 TecTheme（col_dark / col_base / col_hi），运行期由
// `EdgeLayer._ensure_material()` 覆盖 uniform；默认值只是兜底。
// ─────────────────────────────────────────────────────────────────────────────

uniform vec4 col_dark : source_color = vec4(0.494118, 0.121569, 0.109804, 1.0); // MAT_THREAD_DARK #7E1F1C
uniform vec4 col_base : source_color = vec4(0.709804, 0.196078, 0.164706, 1.0); // MAT_THREAD      #B5322A
uniform vec4 col_hi : source_color = vec4(0.850980, 0.329412, 0.290196, 1.0);   // MAT_THREAD_HI   #D9544A
uniform float twist_period = 5.0;   // 一股一拧的周期（屏幕 px）
uniform float twist_slope = 0.55;   // 斜纹坡度：绞股随横向偏移的相位

void fragment() {
	float u = UV.x;            // -1 左/暗边 .. +1 右/亮边
	float v = UV.y;            // 弧长（屏幕 px）
	float shade = COLOR.r;     // 状态明暗乘子

	// 圆柱截面：边缘收薄变暗，中间饱满
	float cyl = sqrt(max(1.0 - u * u, 0.0));

	// 绞股：三条斜向明暗带，随 v 推进、随 u 倾斜
	float twist = sin((v / max(twist_period, 0.5) + u * twist_slope) * TAU);

	// 主色 → 先按截面压暗边缘
	vec3 c = mix(col_base.rgb, col_dark.rgb, (1.0 - cyl) * 0.75);

	// 绞股凹槽（谷）再压一档暗股
	float groove = smoothstep(-0.10, -0.85, twist);
	c = mix(c, col_dark.rgb, groove * 0.55);

	// 右侧受光面 + 绞股峰（脊）→ 亮股高光
	float peak = smoothstep(0.25, 0.90, twist);
	float lit = smoothstep(-0.35, 0.75, u) * peak * cyl;
	c = mix(c, col_hi.rgb, lit * 0.85);

	c *= shade;

	// 横向抗锯齿：fwidth 让任意 zoom / 线宽下轮廓边缘都只软 1 个屏幕像素
	float aa = max(fwidth(u), 0.0001);
	float alpha = 1.0 - smoothstep(1.0 - aa, 1.0, abs(u));

	COLOR = vec4(c, COLOR.a * alpha);
}
