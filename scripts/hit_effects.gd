class_name HitEffects
extends Node2D
## 打撃が当たったときのヒットエフェクト(仮)。当たった場所に光と放射状の線を出す。
## main.gd が毎物理フレーム tick() を呼ぶ。キャラより手前に描く。

## 技の強さ(弱 / 中 / 強 / 必殺技)ごとの大きさと長さ
const SIZE_BY_STRENGTH := [34.0, 48.0, 62.0, 72.0]
const FRAMES_BY_STRENGTH := [10, 12, 15, 16]
const RAY_COUNT := 8

var _sparks: Array[Dictionary] = []


## pos は当たった場所(ステージ上)、dir は攻撃の向き(1 = 右へ)
func spawn(pos: Vector2, strength: int, dir: int) -> void:
	var s := clampi(strength, 0, 3)
	_sparks.append({
		"pos": pos,
		"size": SIZE_BY_STRENGTH[s],
		"frames": FRAMES_BY_STRENGTH[s],
		"age": 0,
		"dir": dir,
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
