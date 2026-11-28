class_name HitEffects
extends Node2D
## 打撃が当たったときのヒットエフェクト(仮)。当たった場所に光と放射状の線を出す。
## ガードしたときは、青白い盾の形の光と、攻撃してきた側へ飛び散る火花を出す(ヒットより小さく短い)。
## main.gd が毎物理フレーム tick() を呼ぶ。キャラより手前に描く。

## 技の強さ(弱 / 中 / 強 / 必殺技)ごとの大きさと長さ
const SIZE_BY_STRENGTH := [34.0, 48.0, 62.0, 72.0]
const FRAMES_BY_STRENGTH := [10, 12, 15, 16]
const RAY_COUNT := 8
## ガードのエフェクトはヒットのこの割合の大きさ・長さ
const GUARD_SIZE_SCALE := 0.8
const GUARD_FRAMES_SCALE := 0.7
const GUARD_SPARK_COUNT := 6

var _sparks: Array[Dictionary] = []


## pos は当たった場所(ステージ上)、dir は攻撃の向き(1 = 右へ)。guard ならガードのエフェクト
func spawn(pos: Vector2, strength: int, dir: int, guard := false) -> void:
	var s := clampi(strength, 0, 3)
	var size: float = SIZE_BY_STRENGTH[s]
	var frames: int = FRAMES_BY_STRENGTH[s]
	if guard:
		size *= GUARD_SIZE_SCALE
		frames = maxi(int(frames * GUARD_FRAMES_SCALE), 6)
	_sparks.append({
		"pos": pos,
		"size": size,
		"frames": frames,
		"age": 0,
		"dir": dir,
		"guard": guard,
		# 線の向きを毎回少しずらして、同じ形が続かないようにする
		"spin": randf() * TAU,
	})
	queue_redraw()


func tick() -> void:
	if _sparks.is_empty():
		return
	for sp: Dictionary in _sparks:
		sp["age"] += 1
	_sparks = _sparks.filter(func(sp: Dictionary) -> bool: return sp["age"] < sp["frames"])
	queue_redraw()


func clear() -> void:
	_sparks.clear()
	queue_redraw()


func _draw() -> void:
	for sp: Dictionary in _sparks:
		if sp["guard"]:
			_draw_guard(sp)
			continue
		var t: float = float(sp["age"]) / sp["frames"]
		var size: float = sp["size"]
		var pos: Vector2 = sp["pos"]
		var dir: int = sp["dir"]
		var fade := 1.0 - t
		# 最初の数フレームは白い閃光
		if sp["age"] < 3:
			draw_circle(pos, size * (0.55 + 0.15 * sp["age"]), Color(1, 1, 1, 0.9))
		# 外に広がる輪
		draw_arc(pos, size * (0.4 + 0.9 * t), 0.0, TAU, 28, Color(1.0, 0.85, 0.4, 0.8 * fade), 3.0 + 3.0 * fade)
		# 放射状の線(攻撃の向きに長く伸ばす)
		for i in RAY_COUNT:
			var a: float = sp["spin"] + TAU * i / RAY_COUNT
			var v := Vector2.from_angle(a)
			var stretch := 1.0 + 0.6 * maxf(v.x * dir, 0.0)
			var inner := size * (0.3 + 0.7 * t) * stretch
			var outer := size * (0.8 + 0.9 * t) * stretch
			draw_line(pos + v * inner, pos + v * outer, Color(1.0, 0.95, 0.7, fade), 4.0 * fade + 1.0)
		# 芯
		draw_circle(pos, size * 0.28 * fade, Color(1.0, 0.75, 0.3, fade))


## ガード: 攻撃を受け止めた側に青白い盾の弧、攻撃してきた側へ火花が飛び散る
func _draw_guard(sp: Dictionary) -> void:
	var t: float = float(sp["age"]) / sp["frames"]
	var size: float = sp["size"]
	var pos: Vector2 = sp["pos"]
	var dir: int = sp["dir"]
	var fade := 1.0 - t
	var back := -dir  # 火花が飛ぶ向き(攻撃してきた側)
	if sp["age"] < 2:
		draw_circle(pos, size * 0.45, Color(0.85, 0.95, 1.0, 0.85))
	# 盾の弧(攻撃してきた側に向けた半円)
	var center := pos + Vector2(dir * size * 0.25, 0)
	var start := PI / 2.0 if back < 0 else -PI / 2.0
	var radius := size * (0.6 + 0.3 * t)
	draw_arc(center, radius, start, start + PI, 20, Color(0.55, 0.85, 1.0, 0.9 * fade), 5.0 * fade + 1.5)
	draw_arc(center, radius * 0.7, start, start + PI, 16, Color(0.9, 0.97, 1.0, 0.7 * fade), 2.5)
	# 火花(攻撃してきた側へ、扇形に飛び散る)
	for i in GUARD_SPARK_COUNT:
		var a: float = (float(i) / (GUARD_SPARK_COUNT - 1) - 0.5) * PI * 0.8 + sin(sp["spin"] + i) * 0.15
		var v := Vector2(cos(a) * back, sin(a))
		var inner := size * (0.4 + 0.9 * t)
		var outer := inner + size * 0.35 * fade
		draw_line(pos + v * inner, pos + v * outer, Color(0.8, 0.93, 1.0, fade), 3.0 * fade + 1.0)
