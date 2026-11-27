class_name TimeTab
extends Control
## 单个时刻页签：自绘 Win95 方角 tab。
## 不用「Button 套子节点」——那会让 glyph / 文字 / × 全堆在左上角（布局错位）。
## 全部元素由 _draw 按坐标绘制，位置完全可控。
##
## 版式与系统窗标题栏同一套语法（见 SysWindow._sync_title_area）：
##   （时） ≣≣≣  7月5日  ≣≣≣  ×
## 「时」用 KindGlyph 的**圆形字牌**（不是方框），横纹三道 1px 在标题处断开，
## 标题在整条页签内居中（左右两块字牌 / × 宽度相近，视觉才平衡）。

signal pressed
signal close_pressed

var time_id := ""
var label_text := ""
var selected := false
var closable := true
var interactive := true
## 最左页签：左边线交给窗框的 2px 描边，自己不画（否则会叠成 3px 的黑边）。
var first := false

const PAD := 5.0
## 圆形字牌直径：页签高 22，留出上下各 2px 呼吸。与卡片字牌（20）同源，
## 只是这里受高度限制收一档，圈径 18 放 12px「时」仍有留缝。
const GLYPH_BOX := 18.0
const CLOSE_W := 16.0
## 横纹与文字之间留的缺口（SysWindow 用 7px，页签窄，收窄到 5px）
const STRIPE_GAP := 5.0
const RULE_SPACING := 4.0
const RULE_COUNT := 3

var _glyph: KindGlyph = null


func setup(id: String, text: String, is_selected: bool, can_close: bool, interact: bool,
		is_first: bool = false) -> void:
	time_id = id
	label_text = text
	selected = is_selected
	closable = can_close
	interactive = interact
	first = is_first
	mouse_filter = Control.MOUSE_FILTER_STOP if interact else Control.MOUSE_FILTER_IGNORE
	_ensure_glyph()
	_place_glyph()
	queue_redraw()


## 圆形「时」字牌：直接复用 KindGlyph，配色 / 字号 / 圆径规则与卡片、记忆卡完全一致，
## 不再自己画方框（旧版就是这里画了个 draw_rect 方框，与全局圆形字牌语汇脱节）。
func _ensure_glyph() -> void:
	if _glyph != null and is_instance_valid(_glyph):
		return
	_glyph = KindGlyph.new()
	_glyph.name = "glyph"
	_glyph.radius = GLYPH_BOX * 0.5
	_glyph.zoom = 1.0
	_glyph.col = TecTheme.INK
	## 字牌只是装饰，命中要留给页签本身（否则左半边点了没反应）。
	_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glyph)
	_glyph.set_kind("time")


func _place_glyph() -> void:
	if _glyph == null or not is_instance_valid(_glyph):
		return
	_glyph.size = Vector2(GLYPH_BOX, GLYPH_BOX)
	_glyph.position = Vector2(PAD, floor((size.y - GLYPH_BOX) * 0.5))
	_glyph.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_place_glyph()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var bg := TecTheme.CARD if selected else TecTheme.BG
	draw_rect(r, bg, true)

	## 边框只画**左右**两道竖线：
	## 顶边交给窗框的 2px 描边（旧版自画 1px 顶边，正好压在框线内侧那像素上，
	## 把整条窗沿切成「细一段粗一段」，页签看着就像贴上去的浮片）；
	## 底边交给窗口的分隔线（sep），页签与它齐平，选中时再把那 1px 抹掉连成一片。
	if not first:
		draw_rect(Rect2(0.0, 0.0, 1.0, size.y), TecTheme.INK, true)
	draw_rect(Rect2(size.x - 1.0, 0.0, 1.0, size.y), TecTheme.INK, true)
	if selected:
		## 抹掉自己正下方那 1px 分隔线，页签和内容区连体（浏览器标签页的开合感）。
		## 这一笔能生效是因为 bar 排在 sep 之后绘制（见 WindowController 里的 move_child）。
		draw_rect(Rect2(1.0, size.y, size.x - 2.0, 1.0), bg, true)

	var font: Font = TecTheme.font()
	var fs: int = TecTheme.FS_BODY
	var mid_y: float = round(size.y * 0.5)
	var asc: float = font.get_ascent(fs)
	var desc: float = font.get_descent(fs)
	var baseline: float = mid_y + (asc - desc) * 0.5

	## 标题：在**整条页签**内居中。旧版在「字牌右缘 → × 左缘」之间居中，
	## 那段区间整体右移了半个字牌宽，日期看着就是偏右的。
	var tw: float = font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var text_x: float = floor((size.x - tw) * 0.5)
	draw_string(font, Vector2(text_x, baseline), label_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TecTheme.TEXT)

	## 三道横纹：左侧从字牌外缘到标题左侧缺口，右侧从标题右侧缺口到 × 左侧。
	## 选中用强调青、未选中用墨色 —— 与 SysWindow 激活 / 非激活同一套规则。
	var rule_col: Color = TecTheme.SPOT_ACCENT if selected else TecTheme.INK
	var left_from: float = PAD + GLYPH_BOX + 3.0
	var right_to: float = size.x - PAD - (CLOSE_W if closable else 0.0)
	_draw_rules(left_from, text_x - STRIPE_GAP, rule_col)
	_draw_rules(text_x + tw + STRIPE_GAP, right_to, rule_col)

	## 右：关闭 ×（与标题之间留白），用两笔直线代替字体「×」——12px 的 × 又小又虚。
	if closable:
		var cx: float = size.x - PAD - CLOSE_W * 0.5
		var cy: float = mid_y
		var d: float = 3.0
		draw_line(Vector2(cx - d, cy - d), Vector2(cx + d, cy + d), TecTheme.INK, 1.0)
		draw_line(Vector2(cx + d, cy - d), Vector2(cx - d, cy + d), TecTheme.INK, 1.0)


## 一段三道 1px 横纹；区间太窄（<6px）就不画，免得糊成一个黑块。
func _draw_rules(x0: float, x1: float, col: Color) -> void:
	if x1 - x0 < 6.0:
		return
	var mid: float = round(size.y * 0.5)
	for i in RULE_COUNT:
		var y: float = mid - RULE_SPACING + float(i) * RULE_SPACING
		draw_line(Vector2(x0, y), Vector2(x1, y), col, 1.0)


func _gui_input(event: InputEvent) -> void:
	if not interactive:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed:
			return
		if closable and mb.position.x >= size.x - PAD - CLOSE_W - 2.0:
			close_pressed.emit()
		else:
			pressed.emit()
		accept_event()


func set_selected(on: bool) -> void:
	if selected == on:
		return
	selected = on
	queue_redraw()
