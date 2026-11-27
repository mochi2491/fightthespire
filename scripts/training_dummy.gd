class_name TrainingDummy
extends CpuController
## トレーニングモードの相手(ダミー)。決まった動きを繰り返し、設定に応じてガードする。
## CPU と同じく「レバーとボタンの入力」を作って Fighter に渡す。

enum Action { STAND, CROUCH, JUMP }
enum Guard { NONE, ALL, AFTER_HIT }

## ガードし始める飛び道具との距離
## (早くから後ろを押すと後ろに歩いて間合いが変わるので、当たる直前だけ押す)
const PROJECTILE_GUARD_DIST := 120.0
## 「1発目を食らったらガード」で、行動可能になってからガードを続けるフレーム数
const AFTER_HIT_GUARD_FRAMES := 30

var action := Action.STAND
var guard := Guard.NONE

var _after_hit_timer := 0


func reset() -> void:
	super.reset()
	_after_hit_timer = 0


func update(projectiles: Array) -> void:
	_pressed.clear()
	dir = 0
	up = false
	down = action == Action.CROUCH

	# 食らっている間と、行動可能になってしばらくは「1発目以降」のガードを有効にする
	if me.state in [Fighter.State.HITSTUN, Fighter.State.DOWN, Fighter.State.WAKEUP, Fighter.State.BLOCKSTUN]:
		_after_hit_timer = AFTER_HIT_GUARD_FRAMES
	elif _after_hit_timer > 0:
		_after_hit_timer -= 1

	if _should_guard() and _threatened(projectiles):
		dir = -me.facing
		var opp_move := me.opponent.current_move()
		if opp_move != null and opp_move.guard == "low":
			down = true
		elif opp_move != null and opp_move.guard == "high":
			down = false
		return

	if action == Action.JUMP:
		up = true


func _should_guard() -> bool:
	match guard:
		Guard.ALL:
			return true
		Guard.AFTER_HIT:
			return _after_hit_timer > 0
	return false


## 相手の攻撃判定がもうすぐ出るか、相手の飛び道具が近くまで来ている。
## ガードは当たった瞬間の入力で決まるので、後ろは判定が出る直前から押せば足りる。
## (相手が技を出した瞬間から押すと、後ろに歩いて間合いが変わってしまう)
func _threatened(projectiles: Array) -> bool:
	if me.state == Fighter.State.BLOCKSTUN:
		return true
	var opp := me.opponent
	var m := opp.current_move()
	if opp.state == Fighter.State.ATTACK and m != null and not m.projectile:
		if opp.state_frame >= m.first_active_frame() - 1 and opp.state_frame <= m.last_active_frame():
			return true
	for p: Projectile in projectiles:
		if not is_instance_valid(p) or p.shooter == me:
			continue
		var dx := me.position.x - p.position.x
		if signf(dx) == float(p.direction) and absf(dx) < PROJECTILE_GUARD_DIST:
			return true
	return false
