class_name EdgeLayer
extends Control
## 画布连线（Web `paintEdges()` 的 Godot 版）—— **红色毛线**（材质色，TecTheme.MAT_THREAD*）。
##
## 四态（一处实现；靠线型 + 明暗 + 透明度冗余区分，不单靠颜色）：
##   已连通/已探索：3.5px 主红毛线实线 —— entity / move
##   可连未试：    同款毛线，透明度 34% —— cond
##   试过未成：    4px 实 / 4px 空的断口小段，整条压暗 68% —— tried
##   拖动中：      4px 主红毛线 + 末端箭头（ghost）
##
## 画法：每条边生成一条「法线 × 弧长」UV 的三角带，交给 `ui/shaders/thread.gdshader`
## 做圆柱明暗 + 绞股斜纹（第 1 步不含纤维 / 毛边）。几何仍来自 24 段采样的二次贝塞尔，
## 中点抬升 `min(70, |dx| × 0.16)`（Web 的 `Q` 控制点）。
##
## 坐标：**world 空间**（与卡片同一坐标系）。本层挂在 `_card_layer` 里、排在卡片之前，
## 于是平移 / 缩放自动跟随，不需要每帧换算屏幕坐标。线宽与虚线节奏都按 1/k 反补，
## 屏幕上恒为 3.5px / 4+4px。

const SEGMENTS := 24
## 屏幕恒定线宽（实际 world 宽度 = 该值 / zoom）
const THREAD_W := 3.5
const GHOST_WIDTH := 4.0
const GHOST_ARROW := 7.0
const GHOST_ARROW_W := 2.0
const THREAD_SHADER := "res://ui/shaders/thread.gdshader"

## 材质色三档（引自调色板；shader uniform 也从这里灌）
const THREAD_MAIN := TecTheme.MAT_THREAD
const THREAD_DARK := TecTheme.MAT_THREAD_DARK
const THREAD_HI := TecTheme.MAT_THREAD_HI

## 1-bit + 材质色：状态不单靠颜色 —— 实线 / 淡化 / 断口 / 加粗+箭头是冗余。
##   width 屏幕 px（按 1/zoom 反补） / shade 明暗乘子 / alpha 总透明度
const STYLE := {
	"entity": {"width": THREAD_W, "shade": 1.0, "dash": 0.0, "gap": 0.0, "alpha": 1.0},
	"move": {"width": THREAD_W, "shade": 1.0, "dash": 0.0, "gap": 0.0, "alpha": 1.0},
	"cond": {"width": THREAD_W, "shade": 1.0, "dash": 0.0, "gap": 0.0, "alpha": 0.34},
	"tried": {"width": THREAD_W, "shade": 0.68, "dash": 4.0, "gap": 4.0, "alpha": 1.0},
}

## [{a: Vector2, b: Vector2, kind: String, dim: bool, id: String}]
var _segments: Array = []
## F2：按「边身份」缓存贝塞尔采样点。拖动时只有和被拖卡相连的几条边端点会变，
## 其余静态边直接复用上一帧的 24 点折线，不再每帧全量重采样。
## `_items` 是带 `pts` 的绘制项；`_segments` 保留原始输入供 segment_count / 调试。
var _items: Array = []
var _curve_cache: Dictionary = {}     # id -> {a, b, pts}
var _curve_cache_on := true
var _curve_builds := 0
## 拖动幽灵线（Web `08-interact.js:63`）：`{a, b}` 或空。从被拖节点的中心直连指针，
## 直线（不走贝塞尔）。
var _ghost := {}
## 相机倍率：线宽、虚线节奏、UV 弧长都按 zoom 换算，屏幕上恒为同一观感。
## 不补偿的话，1.3px 的实体线在 0.62x 下只剩 0.8px（被纸纹底吃成虚影），
## 5-4 的虚线周期也被压成 3-2、糊成实线。
var _zoom := 1.0
## 毛线材质（整个 canvas item 共用一份；ghost 层也一样）。
var _mat: ShaderMaterial


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 尺寸必须跟着父层（世界层 2000×1300）。只写 anchors 会留下 0×0 的矩形，
	# 而零尺寸的 Control 在渲染时会被整块剔除 —— 线画了但一个像素都不出。
	if get_parent() is Control:
		size = (get_parent() as Control).size
	_ensure_material()


func _ensure_material() -> void:
	if _mat != null:
		return
	var sh := load(THREAD_SHADER) as Shader
	if sh == null:
		return
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("col_dark", THREAD_DARK)
	_mat.set_shader_parameter("col_base", THREAD_MAIN)
	_mat.set_shader_parameter("col_hi", THREAD_HI)
	material = _mat


func set_segments(segs: Array) -> void:
	_segments = segs
	var alive := {}
	var next_items: Array = []
	for raw in segs:
		var s: Dictionary = raw
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		var sid := String(s.get("id", ""))
		if sid == "":
			sid = _fallback_id(a, b, String(s.get("kind", "entity")))
		alive[sid] = true
		var pts: PackedVector2Array
		var cached: Dictionary = _curve_cache.get(sid, {})
		if _curve_cache_on and not cached.is_empty() \
				and (cached["a"] as Vector2).is_equal_approx(a) \
				and (cached["b"] as Vector2).is_equal_approx(b):
			pts = cached["pts"]
		else:
			pts = _curve(a, b)
			_curve_builds += 1
			_curve_cache[sid] = {"a": a, "b": b, "pts": pts}
		## 直接写回本次新建的 segment 字典，避免每帧再 duplicate 一份。
		s["pts"] = pts
		s["sid"] = sid
		next_items.append(s)
	# 结构收缩时把旧边从缓存里清掉（60 条边规模，线性扫描足够便宜）。
	for sid in _curve_cache.keys():
		if not alive.has(sid):
			_curve_cache.erase(sid)
	_items = next_items
	queue_redraw()


func _fallback_id(a: Vector2, b: Vector2, kind: String) -> String:
	return "%s|%s|%s" % [str(a), str(b), kind]


## 基准 / 回归：临时关掉缓存等于回到 F2 之前的「每帧全量采样」。
func dbg_set_curve_cache(on: bool) -> void:
	_curve_cache_on = on
	if not on:
		_curve_cache.clear()
	queue_redraw()


func dbg_curve_builds() -> int:
	return _curve_builds


func dbg_reset_curve_builds() -> void:
	_curve_builds = 0


func dbg_curve_cache_size() -> int:
	return _curve_cache.size()


## 测试接缝：给定两端点与状态，返回该边生成的毛线几何（headless 下 `_draw()` 不跑）。
## 返回 {pts, uvs, cols, idx, runs, curve}。
func dbg_thread_geometry(a: Vector2, b: Vector2, kind: String = "entity", zoom: float = 1.0) -> Dictionary:
	var k: String = kind if STYLE.has(kind) else "entity"
	var st: Dictionary = STYLE[k]
	var pts := _curve(a, b)
	var z := maxf(zoom, 0.01)
	var g := _build_geo(pts, float(st["width"]) * 0.5 / z, z,
		float(st["shade"]), float(st["alpha"]), float(st["dash"]), float(st["gap"]), 0.0)
	g["curve"] = pts
	return g


## 相机倍率回灌（Desktop `_apply_view`）。只影响下一次重绘，不动几何。
func set_zoom(k: float) -> void:
	var k2 := clampf(k, 0.1, 4.0)
	if absf(k2 - _zoom) < 0.0005:
		return
	_zoom = k2
	queue_redraw()


func segment_count() -> int:
	return _segments.size()


## 拖动中每帧调一次（world 坐标）。传同一个点或空调用 `clear_ghost()` 收起。
func set_ghost(a: Vector2, b: Vector2) -> void:
	_ghost = {"a": a, "b": b}
	queue_redraw()


func clear_ghost() -> void:
	if _ghost.is_empty():
		return
	_ghost = {}
	queue_redraw()


func has_ghost() -> bool:
	return not _ghost.is_empty()


func ghost_points() -> Dictionary:
	return _ghost.duplicate()


func _draw() -> void:
	_ensure_material()
	for raw in _items:
		var s: Dictionary = raw
		var kind := String(s.get("kind", "entity"))
		if not STYLE.has(kind):
			kind = "entity"
		var st: Dictionary = STYLE[kind]
		var pts: PackedVector2Array = s["pts"]
		if pts.size() < 2:
			continue
		var alpha: float = float(st["alpha"]) * (0.12 if bool(s.get("dim", false)) else 1.0)
		## 入场 pop 期间按两端卡片的最低不透明度淡入：避免「线先出现、节点后出现」。
		alpha *= clampf(float(s.get("alpha", 1.0)), 0.0, 1.0)
		var z := maxf(_zoom, 0.01)
		var g := _build_geo(pts, float(st["width"]) * 0.5 / z, z,
			float(st["shade"]), alpha, float(st["dash"]), float(st["gap"]),
			_phase(String(s.get("sid", ""))))
		_submit(g)
	# 幽灵线最后画，压在既有连线上面（Web 是 appendChild 到同一个 svg，天然在最上层）
	if not _ghost.is_empty():
		_draw_ghost(_ghost["a"], _ghost["b"])


## 拖动线：一段直毛线 + 末端两笔箭头（箭头也是短毛线带，一起走 thread shader）。
## 都按相机倍率反补，屏幕上尺寸恒定。
func _draw_ghost(a: Vector2, b: Vector2) -> void:
	var z := maxf(_zoom, 0.01)
	_submit(_build_geo(PackedVector2Array([a, b]), GHOST_WIDTH * 0.5 / z, z,
		1.0, 1.0, 0.0, 0.0, 0.0))
	var delta := b - a
	if delta.length() < 0.5:
		return
	var dir := delta.normalized()
	var side := Vector2(-dir.y, dir.x)
	var wing := GHOST_ARROW / z
	var tip := b
	var hw := GHOST_ARROW_W * 0.5 / z
	var arm_pos := tip - dir * wing + side * wing * 0.55
	var arm_neg := tip - dir * wing - side * wing * 0.55
	_submit(_build_geo(PackedVector2Array([tip, arm_pos]), hw, z, 1.0, 1.0, 0.0, 0.0, 0.0))
	_submit(_build_geo(PackedVector2Array([tip, arm_neg]), hw, z, 1.0, 1.0, 0.0, 0.0, 0.0))


## 把一批毛线三角带交给渲染服务器（本 canvas item 的 material 就是 thread.gdshader）。
func _submit(g: Dictionary) -> void:
	var pts: PackedVector2Array = g["pts"]
	if pts.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(
		get_canvas_item(), g["idx"], pts, g["cols"], g["uvs"])


## 每条边的绞股相位错开一点，免得整屏绞纹齐刷刷对齐（无副作用的确定性哈希）。
func _phase(sid: String) -> float:
	if sid == "":
		return 0.0
	return float(absi(sid.hash()) % 1000) / 1000.0 * 5.0


## 生成一条边的毛线三角带。
##   half_w：world 空间的半宽（= 屏幕线宽 × 0.5 / zoom）
##   zoom：相机倍率（UV.y 换算成屏幕弧长）
##   dash / gap：屏幕 px（dash <= 0 表示整条实线）
##   shade / alpha：顶点色（灰度明暗乘子 + 总透明度）
##   phase：绞股相位偏移（屏幕 px）
## 返回 {pts, uvs, cols, idx, runs}；runs = 切出的段数（实线 1，虚线 > 1）。
func _build_geo(pts: PackedVector2Array, half_w: float, zoom: float,
		shade: float, alpha: float, dash: float, gap: float, phase: float) -> Dictionary:
	var out_pts := PackedVector2Array()
	var out_uvs := PackedVector2Array()
	var out_cols := PackedColorArray()
	var out_idx := PackedInt32Array()
	var n := pts.size()
	if n < 2:
		return {"pts": out_pts, "uvs": out_uvs, "cols": out_cols, "idx": out_idx, "runs": 0}

	# 累积弧长（world）+ 每点切线（中心差分，端点取邻段方向）
	var arcs := PackedFloat32Array()
	arcs.resize(n)
	var tang := PackedVector2Array()
	tang.resize(n)
	for i in n:
		if i > 0:
			arcs[i] = arcs[i - 1] + pts[i - 1].distance_to(pts[i])
		var a := pts[maxi(i - 1, 0)]
		var b := pts[mini(i + 1, n - 1)]
		var d := b - a
		tang[i] = d.normalized() if d.length_squared() > 1e-9 else Vector2.RIGHT
	var total := arcs[n - 1]

	# 运行段：实线整条；虚线按屏幕弧长切成 dash 小段（4 实 / 4 空）。
	# 直接按世界弧长步进（不做相位取模），不会踩旧 `_draw_dashed` 的浮点死循环坑。
	var runs: Array = []
	if dash <= 0.0 or gap < 0.0:
		runs.append(Vector2(0.0, total))
	else:
		var z := maxf(zoom, 0.01)
		var period_w := (dash + gap) / z
		var dash_w := dash / z
		if period_w <= 0.0001:
			runs.append(Vector2(0.0, total))
		else:
			var guard := 0
			var s0 := 0.0
			while s0 < total and guard < 4096:
				guard += 1
				var s1 := minf(s0 + dash_w, total)
				if s1 - s0 > 0.01:
					runs.append(Vector2(s0, s1))
				s0 += period_w

	var col := TecTheme.tint(shade, alpha)
	for run in runs:
		var s0: float = run.x
		var s1: float = run.y
		# 子折线：首尾插值点 + 落在区间内的原始折线点
		var sub_p := PackedVector2Array()
		var sub_s := PackedFloat32Array()
		var sub_t := PackedVector2Array()
		var first := _sample_on(pts, tang, arcs, s0)
		sub_p.append(first[0])
		sub_t.append(first[1])
		sub_s.append(s0)
		for i in range(1, n - 1):
			if arcs[i] > s0 + 1e-4 and arcs[i] < s1 - 1e-4:
				sub_p.append(pts[i])
				sub_t.append(tang[i])
				sub_s.append(arcs[i])
		var last := _sample_on(pts, tang, arcs, s1)
		if s1 > s0 + 1e-4:
			sub_p.append(last[0])
			sub_t.append(last[1])
			sub_s.append(s1)
		if sub_p.size() < 2:
			continue
		var base := out_pts.size()
		for k in sub_p.size():
			var nrm := Vector2(-sub_t[k].y, sub_t[k].x)
			var v := sub_s[k] * zoom + phase
			out_pts.append(sub_p[k] - nrm * half_w)
			out_pts.append(sub_p[k] + nrm * half_w)
			out_uvs.append(Vector2(-1.0, v))
			out_uvs.append(Vector2(1.0, v))
			out_cols.append(col)
			out_cols.append(col)
		for k in range(sub_p.size() - 1):
			var o := base + k * 2
			out_idx.append(o)
			out_idx.append(o + 1)
			out_idx.append(o + 2)
			out_idx.append(o + 1)
			out_idx.append(o + 3)
			out_idx.append(o + 2)
	return {"pts": out_pts, "uvs": out_uvs, "cols": out_cols, "idx": out_idx, "runs": runs.size()}


## 在折线上按弧长 s 取（点, 切线）：落在哪一段就在两端之间线性插值。
func _sample_on(pts: PackedVector2Array, tang: PackedVector2Array,
		arcs: PackedFloat32Array, s: float) -> Array:
	var n := pts.size()
	var sc := clampf(s, 0.0, arcs[n - 1])
	var i := 0
	while i < n - 2 and arcs[i + 1] < sc:
		i += 1
	var seg := arcs[i + 1] - arcs[i]
	var t := 0.0 if seg <= 1e-6 else clampf((sc - arcs[i]) / seg, 0.0, 1.0)
	var p := pts[i].lerp(pts[i + 1], t)
	var tn := tang[i].lerp(tang[i + 1], t)
	if tn.length_squared() <= 1e-9:
		tn = tang[i]
	return [p, tn.normalized()]


## 二次贝塞尔：控制点抬升 = min(70, |dx| × 0.16)
func _curve(a: Vector2, b: Vector2) -> PackedVector2Array:
	var ctrl := Vector2((a.x + b.x) * 0.5, (a.y + b.y) * 0.5 - minf(70.0, absf(b.x - a.x) * 0.16))
	var out := PackedVector2Array()
	for i in SEGMENTS + 1:
		var t := float(i) / float(SEGMENTS)
		var u := 1.0 - t
		out.append(a * (u * u) + ctrl * (2.0 * u * t) + b * (t * t))
	return out
