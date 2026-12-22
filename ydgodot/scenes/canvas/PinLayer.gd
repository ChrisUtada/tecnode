class_name PinLayer
extends Control
## 连线钉点层 —— 墨色钉眼盖在卡面上（排在 `_card_layer` 所有卡片之后）。
##
## 每根线两端各一枚：纸白细圈（把红毛线端头压断，读作「线钻进钉眼」）+ 墨色圆点。
## 钉位由 `CanvasController._repaint_edges()` 算好（卡片边框上），本层只负责画。
## 尺寸按 1/zoom 反补，屏幕上恒定；alpha 跟随所在连线（cond 淡 / tried 压暗 / 焦点 dim）。

## 墨点半径（屏幕 px）
const PIN_R := 2.0
## 纸白细圈宽度（屏幕 px）
const RING_W := 1.0

## [{pos: Vector2, alpha: float}]
var _pins: Array = []
var _zoom := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 与 EdgeLayer 同一坑：零尺寸 Control 会被整块剔除，尺寸必须跟父层。
	if get_parent() is Control:
		size = (get_parent() as Control).size


func set_pins(pins: Array) -> void:
	_pins = pins
	queue_redraw()


func pin_count() -> int:
	return _pins.size()


func pins() -> Array:
	return _pins


## 相机倍率回灌（CanvasController._apply_view）。
func set_zoom(k: float) -> void:
	var k2 := clampf(k, 0.1, 4.0)
	if absf(k2 - _zoom) < 0.0005:
		return
	_zoom = k2
	queue_redraw()


func _draw() -> void:
	var z := maxf(_zoom, 0.01)
	var r := PIN_R / z
	var ring := RING_W / z
	for raw in _pins:
		var p: Dictionary = raw
		var a := clampf(float(p.get("alpha", 1.0)), 0.0, 1.0)
		if a <= 0.001:
			continue
		var pos: Vector2 = p["pos"]
		# 纸白细圈先画（稍大一圈，压住线头）
		draw_circle(pos, r + ring, Color(TecTheme.PAPER, a), true, -1.0, true)
		# 墨色钉眼
		draw_circle(pos, r, Color(TecTheme.INK, a), true, -1.0, true)
