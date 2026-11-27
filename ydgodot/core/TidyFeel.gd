class_name TidyFeel
extends RefCounted
## 拖拽手感参数与物理工具（复刻 TidyUp 2000 的落定反馈）。
##
## 实证来源：从 TidyUp2000.exe 的 data.win 字符串表提取出的脚本/变量名，
##   drag_threshold / drag_lerp_speed / spring_strength / spring_damping /
##   angle_spring_* / squash_spring_* / shake_amount / shake_decay /
##   hover_offset_y / hover_timer / bounce_delay / popup_bounce。
## 具体数值常量在 GameMaker 字节码里，这里的手感值是按同等体感设定的起点，可调。
##
## 设计约束：本类只做数学与参数，不碰命中判定、不碰玩法语义。
## 音效只留接口占位（play_sfx），后续接入真实素材即可，不阻塞手感调试。

# ── 跟手 ──────────────────────────────────────────────────────────
## 镜像卡追原卡的插值率（每帧 motion 事件）：越小越"沉"，越大越"贴手"。
const DRAG_LERP_SPEED := 0.55
## 起拖阈值（像素）：复用 NodeCard.DRAG_THRESHOLD，这里只作调参台显示用。
const DRAG_THRESHOLD := 5.0
## 速度→倾斜角度的最大弧度（约 4 度）
const ANGLE_MAX := 0.07
## 速度采样归一化尺度（像素/帧）：达到该速度时倾斜到 ANGLE_MAX
const ANGLE_SPEED_REF := 22.0

# ── 落定弹簧 ──────────────────────────────────────────────────────
## 位置回弹时长（秒）：与现有 spring_back 的 0.30 对齐，保持测试节拍。
const LAND_TIME := 0.30
## 挤压幅度（scale y 压缩比例，x 反向补偿保持体积感）
const SQUASH_AMOUNT := 0.16
## 挤压回弹时长（秒）
const SQUASH_TIME := 0.32
## 轻震幅度（像素）与衰减时长
const SHAKE_AMOUNT := 2.4
const SHAKE_TIME := 0.22
## 倾斜回弹时长
const ANGLE_TIME := 0.30

# ── 音效占位名（对齐游戏里的 sndFile_pop / sndFolder_open 等）─────
const SFX_LAND := "sndFile_pop"
const SFX_OPEN := "sndFolder_open"
const SFX_CLOSE := "sndFolder_close"
const SFX_REJECT := "sndUi_unable"


## 半隐式欧拉弹簧一步积分。返回 [value, velocity]。
## 供调参台与需要真实弹簧运动（而非 tween）的场合使用。
static func spring_step(value: float, velocity: float, target: float,
		strength: float, damping: float, dt: float) -> Array:
	var accel: float = (target - value) * strength - velocity * damping
	var v: float = velocity + accel * dt
	return [value + v * dt, v]


## 速度向量 → 倾斜角（右移轻微顺时针，左移逆时针），限制在 ±ANGLE_MAX。
static func tilt_for_velocity(v: Vector2) -> float:
	var speed := v.length()
	if speed < 0.01:
		return 0.0
	return clampf((v.x / speed) * (speed / ANGLE_SPEED_REF) * ANGLE_MAX,
		-ANGLE_MAX, ANGLE_MAX)


## 挤压变形：land 瞬间 y 压缩、x 微张；t∈[0,1] 从最大变形回到 1。
static func squash_at(t: float) -> Vector2:
	var k: float = sin(clampf(t, 0.0, 1.0) * PI) * SQUASH_AMOUNT
	return Vector2(1.0 + k * 0.6, 1.0 - k)


## 轻震衰减：t∈[0,1] 从 SHAKE_AMOUNT 衰减到 0。
static func shake_at(t: float) -> float:
	return SHAKE_AMOUNT * (1.0 - clampf(t, 0.0, 1.0))


## 音效占位：留调用点，不实际播放。接素材时替换函数体即可。
static func play_sfx(_name: String) -> void:
	pass
