class_name Hud
extends Node2D
## 体力バー・タイマー・ラウンド勝利数・メッセージを描画する。

const BAR_WIDTH := 500.0
const BAR_HEIGHT := 28.0
const BAR_Y := 30.0
## ガード耐久値のバー(体力バーの下、中央寄り)
const GUARD_BAR_WIDTH := 280.0
const GUARD_BAR_HEIGHT := 7.0
const GUARD_BAR_GAP := 4.0
## ゲージ(画面の下、左右の端)
const METER_SEG_WIDTH := 90.0
const METER_HEIGHT := 12.0
const METER_GAP := 6.0
const METER_Y := 640.0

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

	_draw_guard_bar(p1, 480.0, true)
	_draw_guard_bar(p2, 800.0, false)
	_draw_meter(font, p1, true)
	_draw_meter(font, p2, false)

	draw_string(font, Vector2(40, BAR_Y + 54), "P1", HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
	var p2_label := "P2"
	if p2.cpu is TrainingDummy:
		p2_label = "DUMMY  P2"
	elif p2.cpu:
		p2_label = "CPU  P2"
	draw_string(font, Vector2(1240 - 200, BAR_Y + 54), p2_label, HORIZONTAL_ALIGNMENT_RIGHT, 200, 22)

	# ラウンド勝利マーカー(トレーニング中は出さない)
	for i in (0 if main.training else main.WINS_NEEDED):
		var won1: bool = main.wins[0] > i
		var won2: bool = main.wins[1] > i
		draw_circle(Vector2(530 - i * 24, BAR_Y + 46), 8, Color.GOLD if won1 else Color(1, 1, 1, 0.2))
		draw_circle(Vector2(750 + i * 24, BAR_Y + 46), 8, Color.GOLD if won2 else Color(1, 1, 1, 0.2))

	# タイマー(トレーニング中は設定を表示)
	if main.training:
		_draw_training(font)
	else:
		draw_string(font, Vector2(560, BAR_Y + 34), str(main.time_left), HORIZONTAL_ALIGNMENT_CENTER, 160, 44)

	# コンボカウンター(2ヒット以上で表示、攻撃側の体力バーの下)
	for i in 2:
		var hits: int = main.combo_hits[i]
		var timer: int = main.combo_timer[i]
		if hits < 2 or timer <= 0:
			continue
		var alpha := clampf(timer / 20.0, 0.0, 1.0)
		var align := HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		var x := 40.0 if i == 0 else 840.0
		var accent := Color(1.0, 0.85, 0.25, alpha)
		draw_string_outline(font, Vector2(x, 150), "%d HITS" % hits, align, 400, 48, 8, Color(0, 0, 0, alpha))
		draw_string(font, Vector2(x, 150), "%d HITS" % hits, align, 400, 48, accent)
		var dmg_text := "%d DAMAGE" % main.combo_damage[i]
		draw_string_outline(font, Vector2(x, 180), dmg_text, align, 400, 22, 6, Color(0, 0, 0, alpha))
		draw_string(font, Vector2(x, 180), dmg_text, align, 400, 22, Color(1, 1, 1, alpha))
		if main.training:
			# トレーニングでは最後の1発にかかったコンボ補正と始動補正を出す
			var scale_text := "SCALE %d%%  (START %d%%)" % [roundi(main.combo_scale[i] * 100.0), roundi(main.combo_starter[i] * 100.0)]
			draw_string_outline(font, Vector2(x, 206), scale_text, align, 400, 18, 5, Color(0, 0, 0, alpha))
			draw_string(font, Vector2(x, 206), scale_text, align, 400, 18, Color(0.75, 0.9, 1.0, alpha))

	# 技の結果(ANTI-AIR など)。ステージ上の位置に出すのでカメラのゆれは無視する
	if main.feedback_timer > 0:
		var a := clampf(main.feedback_timer / 15.0, 0.0, 1.0)
		var rise: float = (main.FEEDBACK_FRAMES - main.feedback_timer) * 0.6
		# ステージ上の位置を画面上の位置に直す(カメラのゆれは無視する)
		var screen_pos: Vector2 = main.get_viewport().get_canvas_transform() * main.feedback_position
		var pos: Vector2 = screen_pos - Vector2(200, rise)
		var c: Color = main.feedback_color
		draw_string_outline(font, pos, main.feedback_text, HORIZONTAL_ALIGNMENT_CENTER, 400, 40, 8, Color(0, 0, 0, a))
		draw_string(font, pos, main.feedback_text, HORIZONTAL_ALIGNMENT_CENTER, 400, 40, Color(c, a))

	# 中央メッセージ
	if main.message != "":
		_draw_outlined(font, Vector2(0, 330), main.message, 80)
	if main.sub_message != "":
		_draw_outlined(font, Vector2(0, 400), main.sub_message, 36)

	# 操作説明
	var hint := Color(1, 1, 1, 0.6)
	draw_string(font, Vector2(16, 684), "P1: WASD move  F light  G medium  H heavy  F+G throw  V/B special  N parry  V+B super", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, hint)
	draw_string(font, Vector2(648, 684), "P2: IJKL move  ; light  : medium  ] heavy  ;+: throw  M/, special  . parry  M+, super", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, hint)
	draw_string(font, Vector2(20, 708), "Fwd x2: dash  Back x2: backstep  Light x3: chain   Special (V weak / B strong) + fwd: anti-air / + back: thrust   F1: hitboxes   F2: P2 CPU   F3: training (Tab: menu)   Esc: quit", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, hint)


func _draw_training(font: Font) -> void:
	draw_string(font, Vector2(540, BAR_Y + 26), "TRAINING", HORIZONTAL_ALIGNMENT_CENTER, 200, 26, Color(0.5, 0.9, 1.0))
	var c := Color(1, 1, 1, 0.85)
	var status := "Tab: メニュー   F4: 位置リセット"
	if main.is_recording():
		var sec: float = main.recorder.frames.size() / 60.0
		status = "● 録画中  %.1f / %.0f 秒   (Tab で終わる)" % [sec, RecordPad.MAX_FRAMES / 60.0]
		c = Color(1.0, 0.45, 0.45)
	elif main.is_playing_back():
		status = "▶ 再生中%s   (Tab で止める)" % ("(繰り返し)" if main.loop_playback else "")
		c = Color(0.5, 1.0, 0.6)
	draw_string(font, Vector2(390, BAR_Y + 56), status, HORIZONTAL_ALIGNMENT_CENTER, 500, 16, c)
	# 最後に当てた/ガードされた技の有利フレーム
	if main.frame_result != "":
		var adv: int = main.frame_advantage
		var col := Color(0.5, 1.0, 0.6) if adv > 0 else (Color(1.0, 0.5, 0.45) if adv < 0 else Color.WHITE)
		draw_string_outline(font, Vector2(340, 614), main.frame_result, HORIZONTAL_ALIGNMENT_CENTER, 600, 26, 6, Color.BLACK)
		draw_string(font, Vector2(340, 614), main.frame_result, HORIZONTAL_ALIGNMENT_CENTER, 600, 26, col)
	if main.show_frame_meter:
		_draw_frame_meter(font)
	if main.menu_open:
		_draw_menu(font)


## フレームメーターの色(main.gd の Meter と同じ順)
const METER_COLORS := [
	Color(0.22, 0.22, 0.25),  # 動ける
	Color(0.38, 0.38, 0.44),  # 空中で動ける
	Color(0.3, 0.8, 0.4),  # 発生前
	Color(0.95, 0.3, 0.3),  # 持続
	Color(0.3, 0.5, 1.0),  # 硬直
	Color(1.0, 0.85, 0.2),  # のけぞり
	Color(0.75, 0.65, 0.3),  # ガード硬直
	Color(0.3, 0.75, 0.75),  # ステップ・ジャンプの踏み込み
	Color(0.65, 1.0, 1.0),  # 当身の受付
	Color(0.65, 0.45, 0.9),  # ダウン・起き上がり(無敵)
	Color(0.9, 0.55, 0.85),  # 掴まれ・投げ抜け
]
const METER_LEGEND := [
	[2, "発生前"], [3, "持続"], [4, "硬直"], [5, "のけぞり"], [6, "ガード硬直"],
	[7, "ステップ"], [8, "当身"], [9, "ダウン"], [10, "投げ"],
]
const METER_CELL := 6.0
const METER_CELL_GAP := 1.0
const METER_ROW_Y := [655.0, 664.0]
const METER_ROW_H := 7.0


## フレームメーター: 1マス = 1F。上が 1P、下が 2P
func _draw_frame_meter(font: Font) -> void:
	var rows: Array = main.frame_meter
	var count: int = rows[0].size()
	var pitch := METER_CELL + METER_CELL_GAP
	var meter_max: int = main.FRAME_METER_MAX
	var x0 := 640.0 - meter_max * pitch / 2.0
	draw_rect(Rect2(x0 - 30, METER_ROW_Y[0] - 3, meter_max * pitch + 34, METER_ROW_H * 2 + 8), Color(0, 0, 0, 0.6))
	for r in 2:
		draw_string(font, Vector2(x0 - 26, METER_ROW_Y[r] + 7), "P%d" % (r + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.7))
		for i in count:
			var cat: int = rows[r][i]
			draw_rect(Rect2(x0 + i * pitch, METER_ROW_Y[r], METER_CELL, METER_ROW_H), METER_COLORS[cat])
	# 色の見方
	var x := 372.0
	for entry: Array in METER_LEGEND:
		draw_rect(Rect2(x, 627, 9, 9), METER_COLORS[entry[0]])
		draw_string(font, Vector2(x + 12, 636), entry[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.75))
		x += 12.0 + font.get_string_size(entry[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10.0


func _draw_menu(font: Font) -> void:
	var lines: Array = main.menu_lines()
	var w := 640.0
	var line_h := 30.0
	var h := 70.0 + lines.size() * line_h + 30.0
	var rect := Rect2(640.0 - w / 2.0, 360.0 - h / 2.0, w, h)
	draw_rect(Rect2(0, 0, 1280, 720), Color(0, 0, 0, 0.45))
	draw_rect(rect, Color(0.06, 0.08, 0.12, 0.95))
	draw_rect(rect, Color(0.5, 0.9, 1.0, 0.8), false, 2.0)
	draw_string(font, rect.position + Vector2(0, 40), "トレーニングメニュー", HORIZONTAL_ALIGNMENT_CENTER, w, 24, Color(0.5, 0.9, 1.0))
	for i in lines.size():
		var y := rect.position.y + 80.0 + i * line_h
		var selected: bool = i == main.menu_index
		if selected:
			draw_rect(Rect2(rect.position.x + 12, y - 21, w - 24, line_h - 2), Color(0.5, 0.9, 1.0, 0.18))
		var col := Color.WHITE if selected else Color(1, 1, 1, 0.75)
		draw_string(font, Vector2(rect.position.x + 32, y), lines[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)
		var value: String = lines[i][1]
		if value != "":
			var shown := value if main.menu_is_action(i) else "◀ %s ▶" % value
			draw_string(font, Vector2(rect.position.x + 260, y), shown, HORIZONTAL_ALIGNMENT_LEFT, w - 290, 18, Color(1.0, 0.85, 0.4) if selected else Color(1.0, 0.85, 0.4, 0.7))
	draw_string(font, Vector2(rect.position.x, rect.end.y - 16), "上下: 選ぶ   左右: 変える   弱 / Enter: 決定   Tab: 閉じる", HORIZONTAL_ALIGNMENT_CENTER, w, 14, Color(1, 1, 1, 0.6))


func _draw_bar(rect: Rect2, ratio: float, anchor_right: bool) -> void:
	ratio = clampf(ratio, 0.0, 1.0)
	draw_rect(rect.grow(3), Color(0, 0, 0, 0.7))
	draw_rect(rect, Color(0.45, 0.1, 0.1))
	var w := rect.size.x * ratio
	var x := rect.position.x + (rect.size.x - w if anchor_right else 0.0)
	var col := Color(0.95, 0.85, 0.2) if ratio > 0.3 else Color(1.0, 0.45, 0.15)
	draw_rect(Rect2(x, rect.position.y, w, rect.size.y), col)


## ガード耐久値を区切りごとに描く。区切り 0 が中央側で、外側から減る。
## 失った区切りは赤く表示する。inner_x は中央側の端の x 座標。
func _draw_guard_bar(f: Fighter, inner_x: float, left_side: bool) -> void:
	var n := Fighter.GUARD_SEGMENTS
	var seg_w := (GUARD_BAR_WIDTH - GUARD_BAR_GAP * (n - 1)) / n
	var y := BAR_Y + BAR_HEIGHT + 6.0
	for i in n:
		var offset := i * (seg_w + GUARD_BAR_GAP)
		var x := inner_x - offset - seg_w if left_side else inner_x + offset
		var rect := Rect2(x, y, seg_w, GUARD_BAR_HEIGHT)
		draw_rect(rect.grow(2), Color(0, 0, 0, 0.7))
		if i >= f.guard_segments:
			# ガードブレイクで失った区切りは赤く塗り、斜線を引く
			draw_rect(rect, Color(0.75, 0.12, 0.12))
			draw_line(rect.position, rect.end, Color(1.0, 0.6, 0.6), 1.5)
			draw_line(Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y), Color(1.0, 0.6, 0.6), 1.5)
			continue
		draw_rect(rect, Color(0.15, 0.2, 0.35))
		var ratio := clampf(float(f.guard_value - i * Fighter.GUARD_SEGMENT_SIZE) / Fighter.GUARD_SEGMENT_SIZE, 0.0, 1.0)
		var w := seg_w * ratio
		var fx := x + (seg_w - w if left_side else 0.0)
		draw_rect(Rect2(fx, y, w, GUARD_BAR_HEIGHT), Color(0.4, 0.75, 1.0))


## ゲージを1本ずつ描く。P1 は左端から右へ、P2 は右端から左へ溜まる。溜まった本数を数字でも出す
func _draw_meter(font: Font, f: Fighter, left_side: bool) -> void:
	var n := Fighter.METER_BARS
	var full := int(f.meter / Fighter.METER_BAR)
	for i in n:
		var offset := i * (METER_SEG_WIDTH + METER_GAP)
		var x := 70.0 + offset if left_side else 1210.0 - offset - METER_SEG_WIDTH
		var rect := Rect2(x, METER_Y, METER_SEG_WIDTH, METER_HEIGHT)
		draw_rect(rect.grow(2), Color(0, 0, 0, 0.7))
		draw_rect(rect, Color(0.15, 0.15, 0.2))
		var ratio := clampf((f.meter - i * Fighter.METER_BAR) / Fighter.METER_BAR, 0.0, 1.0)
		var w := METER_SEG_WIDTH * ratio
		var fx := x if left_side else x + METER_SEG_WIDTH - w
		var col := Color(1.0, 0.8, 0.2) if ratio >= 1.0 else Color(0.6, 0.5, 0.2)
		draw_rect(Rect2(fx, METER_Y, w, METER_HEIGHT), col)
	var num_x := 40.0 if left_side else 1222.0
	draw_string_outline(font, Vector2(num_x, METER_Y + 14), str(full), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 6, Color.BLACK)
	draw_string(font, Vector2(num_x, METER_Y + 14), str(full), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1.0, 0.8, 0.2) if full > 0 else Color(1, 1, 1, 0.6))


func _draw_outlined(font: Font, pos: Vector2, text: String, size: int) -> void:
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 1280, size, 8, Color.BLACK)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 1280, size, Color.WHITE)
