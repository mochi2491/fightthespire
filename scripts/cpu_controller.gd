class_name CpuController
extends RefCounted
## CPU の操作。人間と同じく「レバーとボタンの入力」を作って Fighter に渡す。
## 相手の動きは REACTION_FRAMES 前のものしか見えない(人間の反応速度の再現)。
## main.gd が毎物理フレーム、Fighter.tick() の前に update() を呼ぶ。

## 反応の遅さ(フレーム)。小さいほど強い。
const REACTION_FRAMES := 12
## 見えた攻撃をガードする確率
const BLOCK_CHANCE := 0.6
## 飛んできた相手を対空で落とそうとする確率
const ANTI_AIR_CHANCE := 0.5
## 攻撃が当たったら必殺技キャンセルする確率
const COMBO_CHANCE := 0.8
## 飛び道具に反応する距離と、ジャンプで避けられる最短距離
const PROJECTILE_REACT_DIST := 260.0
const PROJECTILE_JUMP_MIN_DIST := 150.0

const CLOSE_RANGE := 120.0

# ジャンプの軌道に合わせた判断の値(相手との距離は中心どうし、高さは足元から)
## 飛び込み: 降りながらこの距離まで近づいたら空中強を出す
const JUMP_IN_ATTACK_DIST := 140.0
## 対空必殺技(前+必殺技)を出す、降りてくる相手の高さと距離
const AA_SPECIAL_HEIGHT := 270.0
const AA_SPECIAL_DIST := 140.0
## 通常技の対空(2強)を出す、降りてくる相手の高さと距離
const AA_NORMAL_HEIGHT := 250.0
const AA_NORMAL_DIST := 170.0
const MID_RANGE := 380.0

# Fighter が読む入力
var dir := 0
var down := false
var up := false

var me: Fighter

var _pressed := {}
var _history: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _plan := ""
var _plan_timer := 0
var _guard_timer := 0
var _guard_crouch := false
var _reacted_attack := -1
var _reacted_jump := false
var _reacted_projectiles := {}
var _cancel_tried := -1
## 必殺技キャンセルで入れるレバー(キャンセルはヒットストップ明けなので、それまで押し続ける)
var _cancel_dir := 0


func _init(fighter: Fighter) -> void:
	me = fighter
	_rng.randomize()


func reset() -> void:
	dir = 0
	down = false
	up = false
	_pressed.clear()
	_history.clear()
	_plan = ""
	_plan_timer = 0
	_guard_timer = 0
	_reacted_attack = -1
	_reacted_jump = false
	_reacted_projectiles.clear()
	_cancel_tried = -1


func just_pressed(action: String) -> bool:
	return _pressed.has(action)


func update(projectiles: Array) -> void:
	_pressed.clear()
	up = false
	var opp := me.opponent
	_history.append(_snapshot(opp))
	if _history.size() > REACTION_FRAMES:
		_history.pop_front()
	var seen: Dictionary = _history[0]
	var dist := absf(opp.position.x - me.position.x)

	# 自分が攻撃中: 当たったのを確認したら必殺技キャンセル
	if me.state == Fighter.State.ATTACK:
		dir = _cancel_dir if _cancel_tried == me.attack_serial else 0
		_try_cancel(opp)
		return

	# ジャンプ中: 降りながら相手に近づいたら空中攻撃
	if me.state == Fighter.State.JUMP:
		if _plan == "jump_in" and me.velocity.y > 0.0 and dist < JUMP_IN_ATTACK_DIST:
			_press("heavy")
			_plan = ""
		return

	# ガード硬直中はガードを続ける。踏み込み中はジャンプ方向を保つ。
	# それ以外の行動不能中は入力しない
	if me.state == Fighter.State.BLOCKSTUN or me.state == Fighter.State.PREJUMP:
		return
	if not me.state in [Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.CROUCH]:
		dir = 0
		down = false
		return

	if _react_to_attack(seen, dist):
		return
	if _react_to_projectiles(projectiles):
		return
	if _react_to_jump(seen, opp, dist):
		return

	if _guard_timer > 0:
		_guard_timer -= 1
		dir = -me.facing
		down = _guard_crouch
		return

	_neutral(opp, dist)


# --- 反応 ---

func _try_cancel(opp: Fighter) -> void:
	if not me.attack_has_hit or me.cancel_window <= 0 or _cancel_tried == me.attack_serial:
		return
	_cancel_tried = me.attack_serial
	_cancel_dir = 0
	var chance := 0.0
	if opp.state == Fighter.State.HITSTUN:
		chance = COMBO_CHANCE
	elif opp.state == Fighter.State.BLOCKSTUN:
		chance = 0.3
	if _rng.randf() < chance:
		# 半分は前+必殺技(キャラ①なら対空技)、残りはボタンだけの必殺技にキャンセル
		_cancel_dir = me.facing if _rng.randf() < 0.5 else 0
		dir = _cancel_dir
		down = false
		_press("special")


## 見えた相手の攻撃(打撃)をガードする
func _react_to_attack(seen: Dictionary, dist: float) -> bool:
	if seen["state"] != Fighter.State.ATTACK or seen["serial"] == _reacted_attack:
		return false
	var m: MoveData = me.opponent.character.get_move(seen["attack"])
	if m == null or m.projectile:
		return false
	_reacted_attack = seen["serial"]
	if dist > m.hitbox_offset.x + m.hitbox_size.x / 2.0 + m.advance_speed * 0.4 + 90.0:
		return false
	var guard := m.guard
	if guard == "unblockable":
		# 崩しは見てからではほぼ間に合わないが、たまにジャンプで逃げる
		if _rng.randf() < 0.3:
			_jump(0)
			return true
		return false
	if _rng.randf() < BLOCK_CHANCE:
		_start_guard(guard != "high", 24)
		return true
	return false


## 向かってくる飛び道具をジャンプで避けるかガードする
func _react_to_projectiles(projectiles: Array) -> bool:
	for p: Projectile in projectiles:
		if p.shooter == me or p.is_queued_for_deletion():
			continue
		if signf(me.position.x - p.position.x) != p.direction:
			continue
		var pd := absf(me.position.x - p.position.x)
		var id := p.get_instance_id()
		if pd > PROJECTILE_REACT_DIST or _reacted_projectiles.has(id):
			continue
		_reacted_projectiles[id] = true
		var r := _rng.randf()
		if r < 0.4 and pd > PROJECTILE_JUMP_MIN_DIST:
			_jump(me.facing if _rng.randf() < 0.5 else 0)
			if dir != 0:
				_plan = "jump_in"
			return true
		if r < 0.85:
			_start_guard(true, 30)
			return true
	return false


## 飛び込んでくる相手を対空で落とすか、立ちガードする
func _react_to_jump(seen: Dictionary, opp: Fighter, dist: float) -> bool:
	if not seen["airborne"]:
		_reacted_jump = false
		if _plan == "anti_air":
			_plan = ""
		return false
	if _plan == "anti_air" or _plan == "anti_air_special":
		# 実際の位置を見て、降りてきたところに対空
		var height := me.ground_y - opp.position.y
		dir = 0
		down = false
		if _plan == "anti_air_special":
			if opp.velocity.y > 0.0 and height < AA_SPECIAL_HEIGHT and dist < AA_SPECIAL_DIST:
				# 対空必殺技は 前+必殺技
				dir = me.facing
				_press("special")
				_plan = ""
		elif opp.velocity.y > 0.0 and height < AA_NORMAL_HEIGHT and dist < AA_NORMAL_DIST:
			# 通常技の対空は 2強
			down = true
			_press("heavy")
			_plan = ""
		return true
	if _reacted_jump or dist > 260.0:
		return false
	_reacted_jump = true
	if _rng.randf() < ANTI_AIR_CHANCE:
		# 対空必殺技を持っていれば、半分はそちらで落とす
		var has_special := me.character.has_move("special_forward")
		_plan = "anti_air_special" if has_special and _rng.randf() < 0.5 else "anti_air"
		return true
	_start_guard(false, 40)
	return true


# --- 立ち回り ---

func _neutral(opp: Fighter, dist: float) -> void:
	# 相手がダウン中は近づいて起き上がりを待つ
	if opp.state == Fighter.State.DOWN or opp.state == Fighter.State.WAKEUP:
		dir = me.facing if dist > 90.0 else 0
		down = false
		return

	if _plan_timer > 0:
		_plan_timer -= 1
		_run_plan()
		return

	var r := _rng.randf()
	if dist > MID_RANGE:
		if r < 0.35 and not me.projectile_active:
			_attack("special")
		elif r < 0.8:
			_set_plan("walk_fwd", 20, 40)
		else:
			_set_plan("wait", 10, 25)
	elif dist > CLOSE_RANGE:
		if dist < 160.0 and r < 0.25:
			# 中攻撃が届く間合いなら牽制する
			_attack("stand_medium" if _rng.randf() < 0.5 else "crouch_medium")
		elif r < 0.45:
			_set_plan("walk_fwd", 10, 25)
		elif r < 0.6:
			_jump(me.facing)
			_plan = "jump_in"
		elif r < 0.75 and not me.projectile_active:
			_attack("special")
		elif r < 0.9:
			_set_plan("guard", 15, 30)
		else:
			_set_plan("walk_back", 10, 20)
	else:
		if r < 0.22:
			_attack("stand_light")
		elif r < 0.4:
			_attack("crouch_light")
		elif r < 0.52:
			# 近距離版が出る
			_attack("stand_medium")
		elif r < 0.66 and dist < 90.0:
			_attack("throw")
		elif r < 0.85:
			_set_plan("guard", 12, 25)
			_guard_crouch = _rng.randf() < 0.6
		elif r < 0.93:
			_attack("stand_heavy")
		else:
			_set_plan("walk_back", 8, 16)


func _run_plan() -> void:
	match _plan:
		"walk_fwd":
			dir = me.facing
			down = false
		"walk_back":
			dir = -me.facing
			down = false
		"guard":
			dir = -me.facing
			down = _guard_crouch
		_:
			dir = 0
			down = false


func _set_plan(plan: String, min_frames: int, max_frames: int) -> void:
	_plan = plan
	_plan_timer = _rng.randi_range(min_frames, max_frames)
	if plan == "guard":
		_guard_crouch = _rng.randf() < 0.5
	_run_plan()


# --- 入力ヘルパー ---

func _attack(attack_name: String) -> void:
	dir = 0
	down = attack_name.begins_with("crouch_")
	match attack_name:
		"stand_light", "crouch_light":
			_press("light")
		"stand_medium", "crouch_medium":
			_press("medium")
		"stand_heavy", "crouch_heavy":
			_press("heavy")
		"throw":
			# 投げは弱+中の同時押し
			_press("light")
			_press("medium")
		"special":
			_press("special")
	# 技のあと少し様子を見る
	_plan = "wait"
	_plan_timer = _rng.randi_range(4, 12)


func _jump(direction: int) -> void:
	up = true
	dir = direction
	down = false
	_plan_timer = 0


func _start_guard(crouch: bool, frames: int) -> void:
	_guard_crouch = crouch
	_guard_timer = frames
	_plan = ""
	_plan_timer = 0
	dir = -me.facing
	down = crouch


func _press(action: String) -> void:
	_pressed[action] = true


func _snapshot(f: Fighter) -> Dictionary:
	return {
		"state": f.state,
		"attack": f.current_attack,
		"serial": f.attack_serial,
		"airborne": not f.is_on_ground(),
	}
