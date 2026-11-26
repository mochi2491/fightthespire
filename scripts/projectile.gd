class_name Projectile
extends Node2D
## 飛び道具。main.gd が生成・移動・当たり判定・削除を管理する。

const SPEED := 520.0
const SIZE := Vector2(44, 32)
## 当たったときのデータ(Fighter.ATTACKS と同じ形式)
const DATA := {
	"damage": 80, "hitstun": 16, "blockstun": 12,
	"knockback": 220.0, "hitstop": 8, "blockstop": 5, "guard": "mid",
}

var shooter: Fighter
var direction := 1
var color := Color.WHITE
var _age := 0


func tick(delta: float) -> void:
	position.x += SPEED * direction * delta
	_age += 1
	queue_redraw()


func get_hitbox() -> Rect2:
	return Rect2(position - SIZE / 2.0, SIZE)


func _draw() -> void:
	var pulse := 1.0 + 0.12 * sin(_age * 0.6)
	draw_circle(Vector2(-direction * 22, 0), 10, Color(color, 0.3))
	draw_circle(Vector2(-direction * 12, 0), 14, Color(color, 0.4))
	draw_circle(Vector2.ZERO, 22 * pulse, Color(color, 0.35))
	draw_circle(Vector2.ZERO, 15 * pulse, color.lightened(0.3))
	draw_circle(Vector2.ZERO, 8, Color.WHITE)
	if Fighter.show_hitboxes:
		draw_rect(Rect2(-SIZE / 2.0, SIZE), Color(1, 0, 0, 0.9), false, 2.0)
