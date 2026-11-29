class_name TimeTabs
extends Control
## 案件主窗的浏览器式时刻标签栏，Win95 方角风格。挂在 case_win.bar 内。
## 每个页签是自绘 TimeTab（不用嵌套 Button——那会让元素堆在左上角）。
##
## 数据源是「玩家实际打开过的时刻」（_opened），不是 graph.timeline_known()：
## 已知 / 探索过某一天 ≠ 打开过那一天，旧版一切档就把所有已知时刻全列出来，
## 既不符合浏览器式标签的直觉，也一次占满页眉。
## 关闭 × 从 _opened 移除视图页签，不改图数据；再次切回该档时 refresh 会重开。

signal tab_pressed(time_id: String)
signal tab_closed(time_id: String)
## 标签条可见性变化：1 个标签时隐藏（宿主显示原居中标题），≥2 个时显示。
signal strip_visibility_changed(show_strip: bool)

const TAB_H := 22.0
## 页签宽度**自适应**：少时给足长度（看着不局促），多时自动收窄，不越过右侧窗口按钮。
const TAB_W_MAX := 172.0
const TAB_W_MIN := 92.0
## 相邻页签共用 1px 竖线：间隔 -1 让边线重叠，与 Win95 的连排页签一致。
const GAP := -1.0

var desk: Desktop
var case_def: CaseLoader

## 标签是否接收输入。第 1 步纯视觉关着；第 2 步宿主接线时置 true。
var interactive := false

var _bar: HBoxContainer
var _selected_id: String = GraphState.PRESENT_TIME
## 打开过的时刻页签（本地视图状态，不写图数据）。
## 只有 refresh(selected) 会把 selected 加进来：切档 / 点节点 / 点页签各算一次打开；
## 剧情探索但没切过去的日子不会自动出现在这里。
var _opened: Dictionary = {}


func setup(p_desk: Desktop, p_case: CaseLoader) -> void:
	desk = p_desk
	case_def = p_case
	## PASS：让子页签命中，空白处交父 bar 做窗口拖动。
	mouse_filter = Control.MOUSE_FILTER_PASS if interactive else Control.MOUSE_FILTER_IGNORE

	_bar = HBoxContainer.new()
	_bar.name = "tabs"
	_bar.add_theme_constant_override("separation", int(GAP))
	_bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	_bar.mouse_filter = Control.MOUSE_FILTER_PASS if interactive else Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	## HBox 在裸 Control 里不会自己撑开：不显式给尺寸，页签高度就停在 22，
	## 和下方分隔线差 1px —— 那就是「浮在上面一层」的观感来源。
	_bar.size = size
	rebuild()


## 每条页签的宽度：按当前可用宽度平均分，夹在 [TAB_W_MIN, TAB_W_MAX]。
## 3 个页签时能拿到 172（不再局促），时刻开得多时自动收到 92，不会挤到右侧按钮下面。
func _tab_width(n: int) -> float:
	if n <= 0:
		return TAB_W_MAX
	if size.x <= 0.0:
		return TAB_W_MAX
	var fit := (size.x - GAP * float(n - 1)) / float(n)
	return clampf(fit, TAB_W_MIN, TAB_W_MAX)


func rebuild() -> void:
	if _bar == null:
		return
	_bar.size = size
	for c in _bar.get_children():
		_bar.remove_child(c)
		c.queue_free()
	var ids: Array = [GraphState.PRESENT_TIME]
	## 按案件里的日期顺序排；_opened 里若有案例外的 id，补在后面保证不丢页签。
	if case_def != null:
		for sid in case_def.memory_scene_ids():
			var id := String(sid)
			if id != GraphState.PRESENT_TIME and _opened.has(id):
				ids.append(id)
	for id in _opened.keys():
		var tid := String(id)
		if tid != GraphState.PRESENT_TIME and not ids.has(tid):
			ids.append(tid)
	var w := _tab_width(ids.size())
	for i in ids.size():
		_bar.add_child(_make_tab(String(ids[i]), w, i == 0))
	var show_strip := ids.size() >= 2
	_bar.visible = show_strip
	strip_visibility_changed.emit(show_strip)


func _make_tab(tid: String, w: float, is_first: bool) -> TimeTab:
	var t := TimeTab.new()
	t.name = "tab_" + tid
	t.custom_minimum_size = Vector2(w, TAB_H)
	t.size_flags_vertical = Control.SIZE_FILL
	t.setup(tid, case_def.time_label_of(tid) if case_def != null else tid,
		tid == _selected_id, tid != GraphState.PRESENT_TIME, interactive, is_first)
	t.pressed.connect(func(): tab_pressed.emit(tid))
	t.close_pressed.connect(func(): _close_tab(tid))
	return t


func set_selected(tid: String) -> void:
	_selected_id = tid
	if _bar == null:
		return
	for c in _bar.get_children():
		var t := c as TimeTab
		if t != null:
			t.set_selected(t.time_id == tid)


## 关闭页签：只改本地视图状态。若关的是当前页签，宿主切回「现在」。
func _close_tab(tid: String) -> void:
	if tid == GraphState.PRESENT_TIME:
		return
	_opened.erase(tid)
	tab_closed.emit(tid)
	rebuild()


## 只登记一个已打开页签，不改选中态（供测试与「开签但不切档」的路径使用）。
func open_tab(tid: String) -> void:
	if tid == "" or tid == GraphState.PRESENT_TIME:
		return
	_opened[tid] = true
	rebuild()


## 外部切时刻后调用：把目标时刻记为「已打开」，再重建并同步选中态。
## 关掉的页签一旦重新切回就会重开（剧情 / 档案 / 画布节点都算）。
## 始终 rebuild——页签数少，开销可忽略。
func refresh(selected: String = "") -> void:
	if selected != "" and selected != GraphState.PRESENT_TIME:
		_opened[selected] = true
	rebuild()
	if selected != "":
		set_selected(selected)


func tab_count() -> int:
	return _bar.get_child_count() if _bar != null else 0


func _notification(what: int) -> void:
	## 窗口缩放 → 页签跟着变宽 / 变窄（不重建节点，只改最小宽度）。
	if what == NOTIFICATION_RESIZED:
		_relayout()


func _relayout() -> void:
	if _bar == null:
		return
	_bar.size = size
	var w := _tab_width(_bar.get_child_count())
	for c in _bar.get_children():
		var t := c as TimeTab
		if t != null:
			t.custom_minimum_size.x = w

func is_strip_visible() -> bool:
	return _bar != null and _bar.visible
