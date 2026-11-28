class_name RecordPad
extends CpuController
## トレーニングの録画: 1P のキーでダミーを動かし、その入力を1フレームずつ記録する。
## 前後は向きに対して記録するので、左右が入れ替わっても同じ動きを再生できる。

const BUTTONS := ["light", "medium", "heavy", "special", "system1", "system2"]
## 録画できる長さ(フレーム)
const MAX_FRAMES := 600

var frames: Array = []


func update(_projectiles: Array) -> void:
	_pressed.clear()
	dir = int(signf(Input.get_axis("p1_left", "p1_right")))
	down = Input.is_action_pressed("p1_down")
	up = Input.is_action_pressed("p1_up")
	var pressed: Array = []
	for b: String in BUTTONS:
		if Input.is_action_just_pressed("p1_" + b):
			_press(b)
			pressed.append(b)
	frames.append({"d": dir * me.facing, "dn": down, "u": up, "p": pressed})


func is_full() -> bool:
	return frames.size() >= MAX_FRAMES


## 何も入力しない(録画中の 1P 側)
class IdlePad:
	extends CpuController

	func update(_projectiles: Array) -> void:
		_pressed.clear()
		dir = 0
		down = false
		up = false
