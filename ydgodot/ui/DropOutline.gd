class_name DropOutline
extends Control
## 拖拽落点统一描边：一层虚线框，盖在所有窗口 / 图标之上。
## 只画框，不参与命中；宿主负责把目标矩形换算成 desk 局部坐标后交进来。

const DASH := 6.0
const WIDTH := 2.0

var _outline := Rect2()
## TidyFeel：落点高亮做轻微呼吸（对齐 draw_folder_hover_highlight 的就绪感）。
## 只改描边宽度/颜色相位，不改 outline_rect —— 测试对该矩形有精确断言。
var _phase := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(true)


func _process(dt: float) -> void:
	if not visible:
		return
	_phase = wrapf(_phase + dt * 4.0, 0.0, TAU)
	queue_redraw()


func show_rect(rect: Rect2) -> void:
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		clear_outline()
		return
	_outline = rect
	visible = true
	queue_redraw()


func clear_outline() -> void:
	_outline = Rect2()
	visible = false
	queue_redraw()


func outline_rect() -> Rect2:
	return _outline


func _draw() -> void:
	if _outline.size.x <= 1.0 or _outline.size.y <= 1.0:
		return
	var r := _outline
	var col := TecTheme.LINE
	## 呼吸期在 0..1 之间浮动，仅影响线宽（1.5~2.5），颜色始终是同一支墨。
	var pulse := 0.5 + 0.5 * sin(_phase)
	var w := WIDTH - 0.5 + pulse
	draw_dashed_line(Vector2(r.position.x, r.position.y),
		Vector2(r.end.x, r.position.y), col, w, DASH, true, false)
	draw_dashed_line(Vector2(r.position.x, r.end.y),
		Vector2(r.end.x, r.end.y), col, w, DASH, true, false)
	draw_dashed_line(Vector2(r.position.x, r.position.y),
		Vector2(r.position.x, r.end.y), col, w, DASH, true, false)
	draw_dashed_line(Vector2(r.end.x, r.position.y),
		Vector2(r.end.x, r.end.y), col, w, DASH, true, false)
