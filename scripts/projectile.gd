class_name Projectile
extends Node2D
## 飛び道具。main.gd が生成・移動・当たり判定・削除を管理する。
## 速さ・大きさ・当たったときの性能は、撃った技の MoveData から読む。

var shooter: Fighter
## 撃った技のデータ(当たったときのダメージやのけぞりもここから読む)
var move: MoveData
var direction := 1
var color := Color.WHITE
var _age := 0


func tick(delta: float) -> void:
	position.x += move.projectile_speed * direction * delta
	_age += 1
	queue_redraw()


func get_hitbox() -> Rect2:
	return Rect2(position - move.projectile_size / 2.0, move.projectile_size)


func _draw() -> void:
	var pulse := 1.0 + 0.12 * sin(_age * 0.6)
	draw_circle(Vector2(-direction * 22, 0), 10, Color(color, 0.3))
	draw_circle(Vector2(-direction * 12, 0), 14, Color(color, 0.4))
	draw_circle(Vector2.ZERO, 22 * pulse, Color(color, 0.35))
	draw_circle(Vector2.ZERO, 15 * pulse, color.lightened(0.3))
	draw_circle(Vector2.ZERO, 8, Color.WHITE)
	if Fighter.show_hitboxes:
		draw_rect(Rect2(-move.projectile_size / 2.0, move.projectile_size), Color(1, 0, 0, 0.9), false, 2.0)
