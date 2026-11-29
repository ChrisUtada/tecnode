class_name ArchiveWin
extends SysWindow
## 档案窗＝**已解锁时刻的总目录**。
##
## 时间不做画布卡片：展开访客记录 / 走进某一天之后，那一天自动列在这里。
## 窗里没有收纳 / 取出的手势（那套语义只属于物品与证据），
## 单击一行 = 切到那一天，与页眉页签是同一个动作（只翻页，不弹放映卡）。
## 未读时刻在行内挂一个「新」小标，点过即清（与节点的「新」角标同一规则）。

## 点一行 = 切到该时刻。
signal time_selected(time_id: String)

var graph: GraphState
var case_def: CaseLoader
var _rows: VBoxContainer
var _list_sig := ""


func setup_archive(p_graph: GraphState, p_case: CaseLoader, w: float = 300.0, h: float = 330.0) -> void:
	graph = p_graph
	case_def = p_case
	setup("档案", w, h)

	var scroll := ScrollContainer.new()
	scroll.name = "archive_scroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)

	_rows = VBoxContainer.new()
	_rows.name = "rows"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 3)
	scroll.add_child(_rows)
	refresh_archive()


## 清单条目：所有**已解锁**时刻（按日期倒序，越上面越晚）。
## 数据源必须是 `timeline_known()` 而不是 `stored`：时刻不再有「收进档案」这个动作，
## 它从被发现的那一刻起就属于档案。
func items() -> Array:
	if graph == null:
		return []
	var known: Array = graph.timeline_known()
	var out: Array = known.duplicate()
	out.sort_custom(func(a, b): return known.find(b) < known.find(a))
	return out


func refresh_archive() -> void:
	if _rows == null or graph == null or case_def == null:
		return
	var ids := items()
	## 签名带上未读态：时刻被点过之后「新」小标要跟着熄灭，不能只按id缓存。
	var parts: Array = []
	for tid in ids:
		var key := graph.key_of("time", String(tid))
		parts.append(String(tid) + ("!new" if graph.has_unread(key) else ""))
	var sig := "v2:" + ",".join(parts)
	if sig == _list_sig:
		return
	_list_sig = sig
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	if ids.is_empty():
		var hint := "「档案」还是空的。继续调查，走过的日子会自己记在这里。"
		var empty := TecTheme.label(hint, TecTheme.FS_BODY, TecTheme.MUTED)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.custom_minimum_size = Vector2(220.0, 0)
		_rows.add_child(empty)
		return
	for i in ids.size():
		_rows.add_child(_make_row(String(ids[i]), i == ids.size() - 1))


## 一行：无按钮的清单行，整行单击 = 切到那一天。
## 外壳走 ListRow.panel —— 与其它收纳窗同一套 30px 行高、1px 发丝线、8px 内边距；
## 最后一行由 ListRow 自己去掉发丝线。
func _make_row(tid: String, last: bool = false) -> Control:
	var row := ListRow.panel("row_" + tid, 30, not last)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.tooltip_text = "切到这一天"
	row.gui_input.connect(func(ev: InputEvent): _on_row_input(ev, tid))

	var shell := HBoxContainer.new()
	shell.name = "shell"
	shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(shell)

	var meta := VBoxContainer.new()
	meta.name = "meta"
	meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meta.add_theme_constant_override("separation", 1)
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shell.add_child(meta)

	var title_text := case_def.time_label_of(tid)
	var title := TecTheme.label(title_text, TecTheme.FS_BODY, TecTheme.TEXT)
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.tooltip_text = title_text
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta.add_child(title)

	var brief := _brief_of(tid)
	var sub := TecTheme.label(brief, TecTheme.FS_BODY, TecTheme.MUTED)
	sub.clip_text = true
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.tooltip_text = brief
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta.add_child(sub)

	## 「新」小标：与卡片右上角那颗同源（NodeState.unread），接触即清。
	var badge := TecTheme.label("新", TecTheme.FS_BODY, TecTheme.TEXT)
	badge.name = "unread"
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.custom_minimum_size = Vector2(20.0, 18.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override("normal", TecTheme.flat(TecTheme.CARD, TecTheme.R_PILL, TecTheme.INK, 1))
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.visible = graph.has_unread(graph.key_of("time", tid))
	shell.add_child(badge)
	return row


func _brief_of(tid: String) -> String:
	var b := case_def.time_brief_of(tid)
	var parts: Array = []
	var where := String(b.get("where", ""))
	var who := String(b.get("who", ""))
	if where != "":
		parts.append(where)
	if who != "":
		parts.append(who)
	var head := " —— ".join(parts)
	var sum := String(b.get("sum", ""))
	if head == "" and sum == "":
		return "（还没有关于这一天的记录）"
	if head == "":
		return sum
	if sum == "":
		return head
	return head + "　" + sum


func _on_row_input(ev: InputEvent, tid: String) -> void:
	if not ev is InputEventMouseButton:
		return
	var mb := ev as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
		time_selected.emit(tid)


## 测试 / dbg 钩子：等价于玩家点了一行。
func press_time(tid: String) -> bool:
	if graph == null or not items().has(tid):
		return false
	time_selected.emit(tid)
	return true


## 测试钩子：清单里各档的显示信息（顺序 = 窗里的顺序）
func rows_info() -> Array:
	if _rows == null or graph == null:
		return []
	var out: Array = []
	for c in _rows.get_children():
		## 空清单提示是个普通 Label，不算一行。
		if not String(c.name).begins_with("row_"):
			continue
		var tid := String(c.name).trim_prefix("row_")
		var parts := _row_labels(c)
		out.append({
			"id": tid,
			"label": parts[0],
			"sub": parts[1],
			"status": parts[2],
			"unread": parts[3],
		})
	return out


## 读一行里的三段文字 + 未读态，供测试钩子用。
func _row_labels(row: Control) -> Array:
	var out: Array = ["", "", "", false]
	## 统一外壳：row → shell(HBox) → meta(VBox) 两行文字 + badge。
	var shell := row.get_child(0) as HBoxContainer
	if shell == null:
		return out
	var meta := shell.get_child(0) as VBoxContainer
	if meta != null and meta.get_child_count() >= 2:
		out[0] = (meta.get_child(0) as Label).text
		out[1] = (meta.get_child(1) as Label).text
	var badge := shell.get_node_or_null("unread") as Label
	out[3] = badge != null and badge.visible
	return out
