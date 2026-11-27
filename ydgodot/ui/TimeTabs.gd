class_name TimeTabs
extends Control
## 案件主窗的浏览器式时刻标签栏，Win95 方角风格。挂在 case_win.bar 内。
## 每个页签是自绘 TimeTab（不用嵌套 Button——那会让元素堆在左上角）。
##
## 数据源实时取 desk.graph.timeline_known()。关闭 × 只移除视图页签，不改图数据；
## 从档案再次选择该时刻时，refresh(selected) 会重开该页签。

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
## 用户主动关掉的时刻页签（本地视图状态，不写图数据）。
var _closed: Dictionary = {}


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
	if desk != null and desk.graph != null:
		for sid in desk.graph.timeline_known():
			if not _closed.has(String(sid)):
				ids.append(String(sid))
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


## 关闭页签：只记本地视图状态。若关的是当前页签，宿主切回「现在」。
func _close_tab(tid: String) -> void:
	if tid == GraphState.PRESENT_TIME:
		return
	_closed[tid] = true
	tab_closed.emit(tid)
	rebuild()


## 外部切时刻后调用：若目标时刻曾被关闭，自动重开该页签（档案可再次打开）；
## 然后同步选中态。始终 rebuild——此时页签数少（≤几个），开销可忽略。
func refresh(selected: String = "") -> void:
	if selected != "" and _closed.has(selected):
		_closed.erase(selected)
	if desk != null and desk.graph != null:
		for sid in desk.graph.timeline_known():
			if _closed.has(String(sid)) and String(sid) == selected:
				_closed.erase(String(sid))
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
