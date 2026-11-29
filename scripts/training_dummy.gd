class_name TrainingDummy
extends CpuController
## トレーニングモードの相手(ダミー)。決まった動きを繰り返し、設定に応じてガードする。
## CPU と同じく「レバーとボタンの入力」を作って Fighter に渡す。
## - ガード後・起き上がりに決めた行動(リバーサル)を、動けるようになった最初のフレームに出す。
## - 録画した入力を再生する(1回だけ / 繰り返し)。

enum Action { STAND, CROUCH, JUMP }
enum Guard { NONE, ALL, AFTER_HIT, RANDOM }
## 起き上がる方向。メニューの並び順と同じ
enum WakeupDir { STAY, BACK, FORWARD, RANDOM }
const WAKEUP_DIR_NAMES := ["その場", "後ろ", "前", "ランダム"]
## ガード後・起き上がりに出す行動。メニューの並び順と同じ
enum Reversal { NONE, PARRY, STAND_LIGHT, CROUCH_LIGHT, THROW, SPECIAL_FORWARD, SUPER_FORWARD, JUMP, BACKSTEP, RECORDING }
const REVERSAL_NAMES := ["なし", "当身", "5L", "2L", "投げ", "前+LS", "3本版超必殺技", "ジャンプ", "バックステップ", "録画を再生"]

## ガードし始める飛び道具との距離
## (早くから後ろを押すと後ろに歩いて間合いが変わるので、当たる直前だけ押す)
const PROJECTILE_GUARD_DIST := 120.0
## 「1発目を食らったらガード」で、行動可能になってからガードを続けるフレーム数
const AFTER_HIT_GUARD_FRAMES := 30

var action := Action.STAND
var guard := Guard.NONE
var after_block := Reversal.NONE
var on_wakeup := Reversal.NONE
var wakeup_dir := WakeupDir.STAY
## 録画した入力(main.gd が持つものを共有する)。1フレーム = {"d": 向きに対する前後(1 = 前), "dn": 下, "u": 上, "p": 押したボタン}
var recording: Array = []

var _after_hit_timer := 0
## 今のダウンで起き上がる方向(1 = 前、-1 = 後ろ、0 = その場)。ダウンするたびに決める
var _roll := 0
var _roll_decided := false
## ランダムガード: 攻撃(相手の技 / 飛び道具)ごとに、ガードするかを半々で決めて覚えておく
const RANDOM_GUARD_CHANCE := 0.5
var _random_choice := {}
## 再生中の位置(-1 なら再生していない)
var _play_index := -1
var _play_loop := false


func reset() -> void:
	super.reset()
	_after_hit_timer = 0
	_play_index = -1
	_random_choice.clear()
	_roll_decided = false


func is_playing() -> bool:
	return _play_index >= 0


func start_playback(loop: bool) -> void:
	if recording.is_empty():
		return
	_play_index = 0
	_play_loop = loop


func stop_playback() -> void:
	_play_index = -1


func update(projectiles: Array) -> void:
	_pressed.clear()
	dir = 0
	guard_only = false
	up = false
	down = action == Action.CROUCH

	if is_playing():
		_play_frame()
		return

	# 食らっている間と、行動可能になってしばらくは「1発目以降」のガードを有効にする
	if me.state in [Fighter.State.HITSTUN, Fighter.State.DOWN, Fighter.State.WAKEUP, Fighter.State.BLOCKSTUN]:
		_after_hit_timer = AFTER_HIT_GUARD_FRAMES
	elif _after_hit_timer > 0:
		_after_hit_timer -= 1

	if me.state == Fighter.State.DOWN:
		_hold_wakeup_dir()
		return
	_roll_decided = false

	if _try_reversal():
		return

	if _should_guard() and _threatened(projectiles) and _random_allows(projectiles):
		# その場でガードする(後ろに歩くと間合いが変わってしまう)
		dir = -me.facing
		guard_only = true
		var opp_move := me.opponent.current_move()
		if opp_move != null and opp_move.guard == "low":
			down = true
		elif opp_move != null and opp_move.guard == "high":
			down = false
		return

	if action == Action.JUMP:
		up = true


## ダウン中: 起き上がる方向にレバーを入れておく
func _hold_wakeup_dir() -> void:
	if not _roll_decided:
		_roll_decided = true
		match wakeup_dir:
			WakeupDir.BACK:
				_roll = -1
			WakeupDir.FORWARD:
				_roll = 1
			WakeupDir.RANDOM:
				_roll = _rng.randi_range(-1, 1)
			_:
				_roll = 0
	dir = _roll * (1 if me.opponent.position.x > me.position.x else -1)


func _play_frame() -> void:
	var f: Dictionary = recording[_play_index]
	dir = int(f["d"]) * me.facing
	down = f["dn"]
	up = f["u"]
	for b: String in f["p"]:
		_press(b)
	_play_index += 1
	if _play_index >= recording.size():
		_play_index = 0 if _play_loop else -1


## 動けるようになるまでのフレーム数(この update の次の tick で動けるなら 1)。近くなければ 0
func _frames_until_free() -> int:
	if me.state == Fighter.State.BLOCKSTUN and me.hitstop == 0 and me.is_on_ground():
		return me.stun_frames
	if me.state == Fighter.State.WAKEUP:
		return Fighter.WAKEUP_FRAMES - me.state_frame
	return 0


## ガード後・起き上がりの行動。入力の最後のフレームが、動けるようになった最初のフレームに重なるように入れる
func _try_reversal() -> bool:
	var kind := Reversal.NONE
	if me.state == Fighter.State.BLOCKSTUN:
		kind = after_block
	elif me.state == Fighter.State.WAKEUP:
		kind = on_wakeup
	if kind == Reversal.NONE:
		return false
	var left := _frames_until_free()
	if left <= 0:
		return false
	var frames := _reversal_frames(kind)
	if left > frames.size():
		return false
	var f: Dictionary = frames[frames.size() - left]
	if f.get("play", false):
		start_playback(false)
		return true
	# 起き上がりで位置が入れ替わることがあるので、向きではなく相手のいる方を前とする
	dir = int(f.get("d", 0)) * (1 if me.opponent.position.x > me.position.x else -1)
	down = f.get("dn", false)
	up = f.get("u", false)
	for b: String in f.get("p", []):
		_press(b)
	if kind == Reversal.SUPER_FORWARD:
		# トレーニングなので、ゲージが無くても出せるように満タンにする
		me.meter = Fighter.METER_BAR * Fighter.METER_BARS
	return true


func _reversal_frames(kind: Reversal) -> Array:
	match kind:
		Reversal.PARRY:
			return [{"d": 1, "p": ["system1"]}]
		Reversal.STAND_LIGHT:
			return [{"p": ["light"]}]
		Reversal.CROUCH_LIGHT:
			return [{"dn": true, "p": ["light"]}]
		Reversal.THROW:
			return [{"p": ["light", "medium"]}]
		Reversal.SPECIAL_FORWARD:
			return [{"d": 1, "p": ["special"]}]
		Reversal.SUPER_FORWARD:
			return [{"d": 1, "p": ["special", "system2"]}]
		Reversal.JUMP:
			return [{"u": true}]
		Reversal.BACKSTEP:
			# 後ろ・離す・後ろ(最後の後ろが動けるフレームに重なる)
			return [{"d": 0}, {"d": -1}, {"d": 0}, {"d": -1}]
		Reversal.RECORDING:
			return [{"play": true}] if not recording.is_empty() else []
	return []


func _should_guard() -> bool:
	match guard:
		Guard.ALL, Guard.RANDOM:
			return true
		Guard.AFTER_HIT:
			return _after_hit_timer > 0
	return false


## ランダムガードのとき、今迫っている攻撃をガードすると決めたか(ランダム以外は常に true)。
## 相手の技は技ごと(attack_serial)、飛び道具は弾ごとに一度だけ決める
func _random_allows(projectiles: Array) -> bool:
	if guard != Guard.RANDOM:
		return true
	var opp := me.opponent
	var keys: Array = []
	if opp.state == Fighter.State.ATTACK:
		keys.append("m%d" % opp.attack_serial)
	for p: Projectile in projectiles:
		if is_instance_valid(p) and p.shooter != me:
			keys.append("p%d" % p.get_instance_id())
	if keys.is_empty():
		# ガード硬直中で、相手が次の技を出していない: そのままガードを続ける
		return true
	var allow := false
	for k: String in keys:
		if not _random_choice.has(k):
			_random_choice[k] = _rng.randf() < RANDOM_GUARD_CHANCE
		allow = allow or _random_choice[k]
	# 古い記録は捨てる
	if _random_choice.size() > 32:
		_random_choice.clear()
	return allow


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
