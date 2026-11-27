class_name StorageWin
extends SysWindow
## 收纳窗（物品 / 证据共用一个类，只差标题与收录规则）
##
## 对齐 Web 版的 bag-win / clue-win：窗里是一份清单，每行一条；
## 取回 / 上推演统一走拖出（对齐 MatrixWin 口径），行内不再放状态按钮。
## 物品收物与词；证据只收证（规则在 GraphState.ledger_store 里）。

## 请求取回（窗口只表达意图；真正的 graph.take_back 由桌面控制器执行）
signal take_requested(key: String)
signal to_matrix(key: String)
## 行被按住（Web：按住一行拖走 = 三个落点；单击 = 取回）。桌面侧接管后续手势。
signal row_pressed(key: String, from_kind: String, at_global: Vector2)

var store_kind: String = GraphState.BAG
var graph: GraphState
var case_def: CaseLoader
## S11：案件收起后禁止再写进度（取回 / 拖出 / 去推演）。
var writes_enabled := true
var _action_btns: Array[Button] = []
var _rows: VBoxContainer
var _scroll: ScrollContainer
var _list_sig := ""


func setup_store(p_title: String, p_kind: String, p_graph: GraphState, p_case: CaseLoader, w: float = 240.0, h: float = 220.0) -> void:
	store_kind = p_kind
	graph = p_graph
	case_def = p_case
	setup(p_title, w, h)

	content.add_theme_constant_override("separation", 0)
	_scroll = get_node_or_null("body/content/store_scroll") as ScrollContainer
	_rows = _scroll.get_node_or_null("rows") as VBoxContainer if _scroll != null else null
	if _scroll == null or _rows == null:
		push_error("StorageWin.tscn 缺少 store_scroll / rows")
		return
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 4)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refresh_store()


## 清单条目 = 收纳去向是这个窗的节点
func items() -> Array:
	var out: Array = []
	if graph == null:
		return out
	for key in graph.stored.keys():
		if String(graph.stored[key]) == store_kind:
			out.append(key)
	out.sort()
	return out


func refresh_store() -> void:
	if _rows == null:
		return
	var list := items()
	var sig := "v1:"
	for key in list:
		var n := graph.node(String(key))
		sig += String(key) + String.chr(31) + n.label + String.chr(31) \
			+ n.bag_from + String.chr(30)
	if sig == _list_sig:
		return
	_list_sig = sig
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	if list.is_empty():
		var hint := "「物品」还是空的。把物与词拖到左侧「物品」图标或窗口上收纳；拖出清单行放回画布。"
		if store_kind == GraphState.LEDGER:
			hint = "「证据」还是空的。把证拖到左侧「证据」图标或窗口上收纳；拖出清单行放回画布或推演桌布。"
		var empty := TecTheme.label(hint, TecTheme.FS_BODY, TecTheme.MUTED)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.custom_minimum_size = Vector2(180.0, 0)
		_rows.add_child(empty)
		return
	for key in list:
		_rows.add_child(_make_row(String(key)))


## 一行：纯标签（无按钮）；**整行可按住拖走**（Web `06-storage.js` 的行拖拽）。
## 拖出到画布 = 取回；拖到推演图标 / 桌布 = 上推演。
func _make_row(key: String) -> Control:
	var n := graph.node(key)
	## D2：清单行不再做成独立盒子，只留底部 1px 发丝线。
	var row := ListRow.panel("row_" + key.replace(":", "_"), 30)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.gui_input.connect(func(ev: InputEvent): _on_row_input(ev, key))
	var hb := HBoxContainer.new()
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_theme_constant_override("separation", 6)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hb)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_col.add_theme_constant_override("separation", 1)
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(text_col)

	var label_text := n.label if n.label != "" else key
	var label := TecTheme.label(label_text, TecTheme.FS_BODY, TecTheme.TEXT)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = label_text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_child(label)

	# 袋清单标注来源（Web 版 bagFrom 口径）。放第二行：长来源只在自己的
	# 文本列里省略，不会把「取回 / 上桌布」挤出条目。
	if store_kind == GraphState.BAG:
		var from_id := n.bag_from
		if from_id != "":
			var from_text := "来自 " + case_def.label_of(CaseLoader.kind_of_ref(from_id), from_id)
			var src := TecTheme.label(from_text, TecTheme.FS_BODY, TecTheme.MUTED)
			src.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			src.clip_text = true
			src.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			src.tooltip_text = from_text
			src.mouse_filter = Control.MOUSE_FILTER_IGNORE
			text_col.add_child(src)

	## K2 统一口径（对齐 MatrixWin 2026-10-25 改判）：行内不再放任何会改变状态的按钮。
	## 旧版「取回画布」「去推演」按钮是行的子节点，会被 `_on_row_input` 的
	## `accept_event()` 吞掉，真实点击永远收不到（已实证）。取回 / 上桌布统一走拖出：
	## 拖出清单行 → 画布 = 取回，拖到推演图标 / 桌布 = 上推演。
	## 保留 take_requested / to_matrix 信号供桌面侧与调试钩子使用。
	return row


func set_writes_enabled(on: bool) -> void:
	writes_enabled = on
	for b in _action_btns:
		if b != null and is_instance_valid(b):
			b.disabled = not on


func _on_row_input(ev: InputEvent, key: String) -> void:
	if not writes_enabled:
		return
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			row_pressed.emit(key, store_kind, mb.global_position)
			## 不再 accept_event：它原本只为防止事件传给行内的「取回 / 去推演」子按钮；
			## 按钮已移除，吞掉事件不再有必要。Desktop._input 在 viewport 层收事件，
			## 不受此影响；行拖与单击取回仍由桌面 sdrag 会话接管。


func _take(key: String) -> void:
	if not writes_enabled or graph == null or not graph.stored.has(key):
		return
	take_requested.emit(key)
