class_name Hud
extends Node2D
## 体力バー・タイマー・ラウンド勝利数・メッセージを描画する。

const BAR_WIDTH := 500.0
const BAR_HEIGHT := 28.0
const BAR_Y := 30.0

var main: Node  # main.gd


func _draw() -> void:
	if main == null:
		return
	var font := ThemeDB.fallback_font
	var p1: Fighter = main.p1
	var p2: Fighter = main.p2

	# 体力バー(中央側に向かって減る)
	_draw_bar(Rect2(40, BAR_Y, BAR_WIDTH, BAR_HEIGHT), float(p1.health) / p1.max_health, true)
	_draw_bar(Rect2(740, BAR_Y, BAR_WIDTH, BAR_HEIGHT), float(p2.health) / p2.max_health, false)

	draw_string(font, Vector2(40, BAR_Y + 54), "P1", HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
	draw_string(font, Vector2(1240 - 40, BAR_Y + 54), "P2", HORIZONTAL_ALIGNMENT_RIGHT, 40, 22)

	# ラウンド勝利マーカー
	for i in main.WINS_NEEDED:
		var won1: bool = main.wins[0] > i
		var won2: bool = main.wins[1] > i
		draw_circle(Vector2(530 - i * 24, BAR_Y + 46), 8, Color.GOLD if won1 else Color(1, 1, 1, 0.2))
		draw_circle(Vector2(750 + i * 24, BAR_Y + 46), 8, Color.GOLD if won2 else Color(1, 1, 1, 0.2))

	# タイマー
	draw_string(font, Vector2(560, BAR_Y + 34), str(main.time_left), HORIZONTAL_ALIGNMENT_CENTER, 160, 44)

	# 中央メッセージ
	if main.message != "":
		_draw_outlined(font, Vector2(0, 330), main.message, 80)
	if main.sub_message != "":
		_draw_outlined(font, Vector2(0, 400), main.sub_message, 36)

	# 操作説明
	var hint := Color(1, 1, 1, 0.6)
	draw_string(font, Vector2(20, 684), "P1: A/D move  W jump  S crouch  F light  G heavy  H special  R break", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, hint)
	draw_string(font, Vector2(660, 684), "P2: J/L move  I jump  K crouch  ; light  : heavy  ] special  P break", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, hint)
	draw_string(font, Vector2(20, 708), "Hold back to block (down-back for low)   F1: hitboxes   Esc: quit", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, hint)


func _draw_bar(rect: Rect2, ratio: float, anchor_right: bool) -> void:
	ratio = clampf(ratio, 0.0, 1.0)
	draw_rect(rect.grow(3), Color(0, 0, 0, 0.7))
	draw_rect(rect, Color(0.45, 0.1, 0.1))
	var w := rect.size.x * ratio
	var x := rect.position.x + (rect.size.x - w if anchor_right else 0.0)
	var col := Color(0.95, 0.85, 0.2) if ratio > 0.3 else Color(1.0, 0.45, 0.15)
	draw_rect(Rect2(x, rect.position.y, w, rect.size.y), col)


func _draw_outlined(font: Font, pos: Vector2, text: String, size: int) -> void:
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 1280, size, 8, Color.BLACK)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 1280, size, Color.WHITE)
