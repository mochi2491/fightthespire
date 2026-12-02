class_name CpuController
extends RefCounted
## CPU の操作。人間と同じく「レバーとボタンの入力」を作って Fighter に渡す。
## main.gd が毎物理フレーム、Fighter.tick() の前に update() を呼ぶ。
##
## 方針: 人間らしく勝ちに来る(強さは1段階)。当身は使わない。
## - 相手の動きは REACTION_FRAMES 前のものしか見えない(人間の反応速度の再現)。
##   ただし、自分がガードした・当てたといった「手に伝わる」ことはすぐ分かる。
## - 反撃: 相手の硬直に、間に合う技の中から一番ダメージの取れる技を入れる(ガードしたあと・空振りを見たあと)。
## - 攻め: 当たったら確認してコンボ、ガードされたら止める。有利なら固め、不利ならガード。
## - 起き攻め: 起き上がりに下段・中段・投げを重ねる。
## - 守り: 見えた攻撃を上下ガード、投げ抜け、ガード耐久値が少なければガードを避けて逃げる。

## 反応の遅さ(フレーム)
const REACTION_FRAMES := 14
## 見えた攻撃をガードする確率と、上下を正しく選べる確率
const BLOCK_CHANCE := 0.75
const HEIGHT_READ_CHANCE := 0.8
## 飛んできた相手を対空で落とそうとする確率
const ANTI_AIR_CHANCE := 0.6
## 確定反撃を入れる確率(ガードしたあと / 空振りを見たあと)
const PUNISH_CHANCE := 0.85
const WHIFF_PUNISH_CHANCE := 0.55
## ヒット確認に成功する確率(失敗すると追撃・キャンセルしない)
const CONFIRM_CHANCE := 0.85
## 掴まれたときに投げ抜けする確率
const TECH_CHANCE := 0.4
## ゲージがあるとき、コンボの締めに超必殺技を使う確率
const SUPER_CHANCE := 0.7
## 立ち回りの牽制を、届く距離なら足払い(下+Sy)にする確率
const SWEEP_POKE_CHANCE := 0.3
## 置き牽制: 技が届かない距離から、相手が歩いてくるのを読んで先に技を置く確率(判断するたびに)。
## 届かなければ空振りになり、相手は差し返せる
const SPACING_POKE_CHANCE := 0.2
## 置き牽制に使う技は、今の距離に「あと少しで届く」もの(届く距離 + この値までの距離で使う)
const SPACING_POKE_MARGIN := 70.0
## 置き牽制に使う技: [技名, ボタン, しゃがむか]
const SPACING_POKE_OPTIONS := [
	["stand_medium", "medium", false],
	["crouch_medium", "medium", true],
	["stand_heavy", "heavy", false],
	["crouch_sweep", "system1", true],
]
## 起き攻めで、相手が後ろに起き上がると読んで前ステップで追いかける確率
const OKI_CHASE_CHANCE := 0.4
## 追いかける前ステップを始めるタイミング(相手が起き上がり始める何フレーム前か。入力の3フレームを含む)
const OKI_CHASE_LEAD := 8
## 後ろに起き上がったのが見えたあと、これより離れていたら前ステップで追う
const OKI_LATE_CHASE_DIST := 100.0
## 起き上がりで後ろ / 前に移動する確率(残りはその場)。
## 後ろが画面端に近くて下がれないときは、後ろの分も前にする
const WAKEUP_BACK_CHANCE := 0.3
const WAKEUP_FORWARD_CHANCE := 0.25
## 後ろの壁までこれより近ければ、後ろには下がれないとみなす
const WAKEUP_WALL_DIST := 60.0
## ガード耐久値がこの割合より少ないと、近くで攻められたときにガードを避けて逃げようとする
const GUARD_LOW_RATIO := 0.35
## 飛び道具に反応する距離と、ジャンプで避けられる最短距離
const PROJECTILE_REACT_DIST := 260.0
const PROJECTILE_JUMP_MIN_DIST := 150.0

const CLOSE_RANGE := 120.0
const MID_RANGE := 380.0

# ジャンプの軌道に合わせた判断の値(相手との距離は中心どうし、高さは足元から)
## 飛び込み: 降りながらこの距離まで近づいたらjHを出す
const JUMP_IN_ATTACK_DIST := 140.0
## 対空必殺技(前+LS)を出す、降りてくる相手の高さと距離
const AA_SPECIAL_HEIGHT := 270.0
const AA_SPECIAL_DIST := 140.0
## 強版の対空必殺技(前+HS)を出す高さと距離。発生が遅いぶん早めに出す
const AA_STRONG_HEIGHT := 270.0
const AA_STRONG_DIST := 140.0
## 通常技の対空(2H)を出す、降りてくる相手の高さと距離
const AA_NORMAL_HEIGHT := 250.0
const AA_NORMAL_DIST := 170.0

## 確定反撃の候補: [技名, ボタン, 方向(1 = 前), しゃがむか, 見込みダメージ(コンボ込みのおおよそ)]
const PUNISH_OPTIONS := [
	["stand_light", "light", 0, false, 190],
	["crouch_medium", "medium", 0, true, 160],
	["stand_heavy", "heavy", 0, false, 180],
	["special_forward", "special", 1, false, 140],
	["special_forward_heavy", "system2", 1, false, 180],
	["crouch_sweep", "system1", 0, true, 120],
	["crouch_light", "light", 0, true, 50],
]
## 相手の食らい判定の半分の幅(届くかの判定に使う)
const OPP_HALF_WIDTH := 30.0

# Fighter が読む入力
var dir := 0
## true なら dir はガードにだけ使い、歩きやステップには使わない(トレーニングのダミーがその場でガードするため)
var guard_only := false
var down := false
var up := false

var me: Fighter

var _pressed := {}
var _history: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
## 1フレームずつの入力の予定(ステップの2回入力など)。空でなければこれを優先する
var _macro: Array[Dictionary] = []
var _plan := ""
var _plan_timer := 0
var _guard_timer := 0
var _guard_crouch := false
var _reacted_attack := -1
var _reacted_jump := false
var _reacted_projectiles := {}
## 自分の攻撃(attack_serial)ごとに、追撃・キャンセルの判断を済ませたか
var _followup_serial := -1
## 2Lを2Lでキャンセルした回数(今の連打で)
var _rapid_count := 0
## 技を出したときのレバー(キャンセルで出す必殺技の方向は技が出るまで押し続ける)
var _hold_dir := 0
var _hold_down := false
var _hold_serial := -1
## 対空必殺技を強版で出すか
var _aa_strong := false
## 掴まれたときに投げ抜けするか決めたか
var _tech_decided := false
## 起き上がる方向(相手に対して 1 = 前、-1 = 後ろ、0 = その場)。ダウンするたびに決める
var _wakeup_choice := 0
var _wakeup_decided := false
## 起き攻めで追いかけると決めたか。相手がダウンするたびに決める
var _oki_decided := false
var _oki_chase := false
## 直前に自分の攻撃がガードされたときの技(動けるようになったら攻め続けるか守るか決める)
var _blocked_move := ""
## 直前にガードした相手の攻撃(動けるようになった瞬間に反撃を狙う)
var _just_blocked := false


func _init(fighter: Fighter) -> void:
	me = fighter
	_rng.randomize()


func reset() -> void:
	dir = 0
	down = false
	up = false
	_pressed.clear()
	_history.clear()
	_macro.clear()
	_plan = ""
	_plan_timer = 0
	_guard_timer = 0
	_reacted_attack = -1
	_reacted_jump = false
	_reacted_projectiles.clear()
	_rapid_count = 0
	_followup_serial = -1
	_hold_serial = -1
	_tech_decided = false
	_wakeup_decided = false
	_oki_decided = false
	_blocked_move = ""
	_just_blocked = false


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

	if me.state != Fighter.State.GRABBED:
		_tech_decided = false
	if me.state == Fighter.State.BLOCKSTUN:
		_just_blocked = true
	if opp.state != Fighter.State.DOWN and opp.state != Fighter.State.WAKEUP:
		_oki_decided = false
	if me.state == Fighter.State.DOWN:
		_while_down(opp)
		return
	_wakeup_decided = false

	# 予定した入力(ステップなど)があれば、それを1フレーム分進める
	if not _macro.is_empty():
		_run_macro()
		return

	match me.state:
		Fighter.State.ATTACK:
			if me.current_attack != "crouch_light":
				_rapid_count = 0
			_while_attacking(opp)
			return
		Fighter.State.GRABBED:
			_while_grabbed()
			return
		Fighter.State.JUMP:
			_while_jumping(dist)
			return
		Fighter.State.BLOCKSTUN:
			# ガードを続け、硬直が終わる直前に反撃を先行入力する
			if me.stun_frames + me.hitstop <= 2:
				_try_punish(opp, dist, true)
			return
		Fighter.State.PREJUMP, Fighter.State.DASH, Fighter.State.BACKSTEP:
			return
		Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.CROUCH:
			pass
		_:
			dir = 0
			down = false
			return

	# --- ここからは自由に動けるとき ---
	var after_block := _just_blocked
	_just_blocked = false
	var blocked_move := _blocked_move
	_blocked_move = ""

	# 1. 反撃: ガードした直後、または相手の空振り(硬直)が見えたとき
	if after_block and _try_punish(opp, dist, true):
		return
	if seen["recovery"] and _try_punish(opp, dist, false):
		return
	# 2. 守り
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
	# 3. 自分の攻撃がガードされたあと: 有利なら攻め続け、不利ならガード
	if blocked_move != "" and dist < CLOSE_RANGE:
		if _after_own_block(blocked_move, dist):
			return
	# 4. 相手がダウン中: 起き攻め
	if opp.state == Fighter.State.DOWN or opp.state == Fighter.State.WAKEUP:
		_okizeme(seen, opp, dist)
		return
	# 5. 立ち回り
	_neutral(opp, dist)


# --- 状態ごと ---

## 攻撃中: 当たったら確認して追撃・キャンセル、ガードされたら止める
func _while_attacking(opp: Fighter) -> void:
	# 技を出したときのレバーを押し続ける。キャンセルを入れたら、次の技が出るまでそのレバーを押す
	if _hold_serial == me.attack_serial or _hold_serial == me.attack_serial + 1:
		dir = _hold_dir
		down = _hold_down
	else:
		dir = 0
	if not me.attack_has_hit or _followup_serial == me.attack_serial:
		return
	if opp.state != Fighter.State.HITSTUN and opp.state != Fighter.State.BLOCKSTUN:
		return
	_followup_serial = me.attack_serial
	var hit := opp.state == Fighter.State.HITSTUN
	if not hit:
		_blocked_move = me.current_attack
	var confirmed := hit and _rng.randf() < CONFIRM_CHANCE
	match me.current_attack:
		"stand_light":
			# 2段目はガードされても -3F なので、ガードでも半分は出す
			if hit or _rng.randf() < 0.5:
				_press("light")
		"stand_light_2":
			# 3段目はガードされると確定反撃なので、当たったのを確認できたときだけ
			if confirmed:
				if _rng.randf() < 0.5:
					_cancel_special(1, true)
				else:
					_press("light")
		"crouch_light":
			# 2Lを刻んで確認する(3発まで)。当たっていたら 1〜2 回刻んでから必殺技、ガードされたら半分は1回だけ刻む
			if confirmed and _rapid_count >= 1 + _rng.randi() % 2:
				_rapid_count = 0
				if not _try_cancel_super(false):
					_cancel_special(1, true)
			elif (hit and _rapid_count < Fighter.RAPID_CANCEL_MAX - 1) or (not hit and _rapid_count == 0 and _rng.randf() < 0.5):
				_rapid_count += 1
				_hold_dir = 0
				_hold_down = true
				_hold_serial = me.attack_serial + 1
				dir = 0
				down = true
				_press("light")
		"crouch_medium", "stand_medium_close", "stand_heavy":
			if confirmed:
				if not _try_cancel_super(false):
					# 締め: 2Mからは突進技(後ろ+LS。運んでダウンを取り、起き攻めに行く)。
					# それ以外は半分ずつ、突進技か強版の対空必殺技(ダメージが大きい)。
					# 突進技はガードされると確定反撃なので、当たったのを確認したときだけ出す
					if me.current_attack == "crouch_medium" or _rng.randf() < 0.5:
						_cancel_special(-1)
					else:
						_cancel_special(1, true)
		"special_forward", "special_forward_heavy":
			if confirmed:
				_try_cancel_super(true)


## 掴まれた: 確率で投げ抜けする(L+M)
func _while_grabbed() -> void:
	if _tech_decided:
		return
	_tech_decided = true
	if _rng.randf() < TECH_CHANCE:
		_press("light")
		_press("medium")


## ダウン中: どちらに起き上がるか決めて、起き上がるときにレバーを入れておく
func _while_down(opp: Fighter) -> void:
	_macro.clear()
	down = false
	var toward := 1 if opp.position.x > me.position.x else -1
	if not _wakeup_decided:
		_wakeup_decided = true
		_wakeup_choice = 0
		var r := _rng.randf()
		if r < WAKEUP_FORWARD_CHANCE:
			_wakeup_choice = 1
		elif r < WAKEUP_FORWARD_CHANCE + WAKEUP_BACK_CHANCE:
			var room := me.position.x - me.stage_left if toward > 0 else me.stage_right - me.position.x
			_wakeup_choice = 1 if room < WAKEUP_WALL_DIST else -1
	dir = _wakeup_choice * toward


## ジャンプ中: 飛び込みなら降りながら近づいたところでjH
func _while_jumping(dist: float) -> void:
	if _plan == "jump_in" and me.velocity.y > 0.0 and dist < JUMP_IN_ATTACK_DIST:
		_press("heavy")
		_plan = ""


# --- 反撃 ---

## 相手の硬直に間に合う技の中から、一番ダメージの取れる技を出す。
## from_block は自分がガードした直後(手に伝わるので確実に分かる)。そうでなければ空振りを見てから。
func _try_punish(opp: Fighter, dist: float, from_block: bool) -> bool:
	if not opp.is_in_recovery() or not opp.is_on_ground():
		return false
	if _rng.randf() > (PUNISH_CHANCE if from_block else WHIFF_PUNISH_CHANCE):
		return false
	var left := _recovery_left(opp)
	# 自分が動けるまでのフレーム(ガード硬直中ならその残り)
	var wait := me.hitstop
	if me.state == Fighter.State.BLOCKSTUN:
		wait += me.stun_frames
	var best: Array = []
	var best_damage := -1
	for option: Array in PUNISH_OPTIONS:
		var m := me.character.get_move(option[0])
		if m == null:
			continue
		if wait + m.startup > left:
			continue
		if _reach(m) < dist:
			continue
		var damage: int = option[4]
		if option[0] == "crouch_medium" and me.meter >= Fighter.METER_BAR:
			damage += 150
		if damage > best_damage:
			best_damage = damage
			best = option
	if best.is_empty():
		return false
	_do_move(best[1], best[2], best[3])
	return true


## 相手の硬直の残り(フレーム)
func _recovery_left(opp: Fighter) -> int:
	if opp.state == Fighter.State.ATTACK:
		return opp.attack_frames_left()
	if opp.state == Fighter.State.PARRY:
		return Fighter.PARRY_ACTIVE + Fighter.PARRY_RECOVERY - opp.state_frame + opp.hitstop
	return 0


## 技が届く距離(中心どうし)。前に進む技はそのぶん長い
func _reach(m: MoveData) -> float:
	var reach := m.hitbox_offset.x + m.hitbox_size.x / 2.0 + OPP_HALF_WIDTH
	if m.advance_speed > 0.0:
		# 飛び上がる技は、地上を進むのは飛び上がるまで
		var frames := m.first_active_frame() if m.rise_velocity > 0.0 else m.startup + m.active
		if m.advance_with_hitbox:
			frames = m.active
		reach += m.advance_speed * frames / 60.0
	if m.projectile:
		reach = 2000.0
	return reach


# --- 守り ---

## 見えた相手の攻撃(打撃)をガードする。ガード耐久値が少なければ逃げる
func _react_to_attack(seen: Dictionary, dist: float) -> bool:
	if seen["state"] != Fighter.State.ATTACK or seen["serial"] == _reacted_attack:
		return false
	var m: MoveData = me.opponent.character.get_move(seen["attack"])
	if m == null or m.projectile:
		return false
	_reacted_attack = seen["serial"]
	if dist > _reach(m) + 90.0:
		return false
	var guard := m.guard
	if guard == "unblockable":
		# 投げは見てからでは間に合わないが、たまにバックステップで逃げる
		if _rng.randf() < 0.25:
			_step(false)
			return true
		return false
	if _guard_is_low() and dist < CLOSE_RANGE and _rng.randf() < 0.5:
		_step(false)
		return true
	if _rng.randf() < BLOCK_CHANCE:
		var crouch := guard != "high"
		if guard == "mid":
			crouch = _rng.randf() < 0.5
		elif _rng.randf() > HEIGHT_READ_CHANCE:
			crouch = not crouch
		_start_guard(crouch, 20)
		return true
	return false


func _guard_is_low() -> bool:
	return me.guard_value <= me.guard_max() * GUARD_LOW_RATIO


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
		if r < 0.45 and pd > PROJECTILE_JUMP_MIN_DIST:
			_jump(me.facing if _rng.randf() < 0.6 else 0)
			if dir != 0:
				_plan = "jump_in"
			return true
		if r < 0.9:
			_start_guard(true, 30)
			return true
	return false


## 飛び込んでくる相手を対空で落とすか、立ちガードする
func _react_to_jump(seen: Dictionary, opp: Fighter, dist: float) -> bool:
	if not seen["airborne"]:
		_reacted_jump = false
		if _plan.begins_with("anti_air"):
			_plan = ""
		return false
	if _plan.begins_with("anti_air"):
		# 実際の位置を見て、降りてきたところに対空
		var height := me.ground_y - opp.position.y
		dir = 0
		down = false
		if _plan == "anti_air_special" and _aa_strong:
			if opp.velocity.y > 0.0 and height < AA_STRONG_HEIGHT and dist < AA_STRONG_DIST:
				dir = me.facing
				_press("system2")
				_plan = ""
		elif _plan == "anti_air_special" or _plan == "anti_air_super":
			if opp.velocity.y > 0.0 and height < AA_SPECIAL_HEIGHT and dist < AA_SPECIAL_DIST:
				dir = me.facing
				_press("special")
				if _plan == "anti_air_super":
					_press("system2")
				_plan = ""
		elif opp.velocity.y > 0.0 and height < AA_NORMAL_HEIGHT and dist < AA_NORMAL_DIST:
			# 通常技の対空は 2H
			down = true
			_press("heavy")
			_plan = ""
		return true
	if _reacted_jump or dist > 300.0:
		return false
	_reacted_jump = true
	if _rng.randf() < ANTI_AIR_CHANCE:
		if me.meter >= Fighter.METER_BAR * 3 and me.character.has_move("super_forward") and _rng.randf() < 0.5:
			_plan = "anti_air_super"
		elif me.character.has_move("special_forward") and _rng.randf() < 0.5:
			_plan = "anti_air_special"
			# 強版(発生は遅いが判定が大きく、ダメージも大きい)を半分の確率で使う
			_aa_strong = me.character.has_move("special_forward_heavy") and _rng.randf() < 0.5
		else:
			_plan = "anti_air"
		return true
	_start_guard(false, 40)
	return true


# --- 攻め ---

## 自分の攻撃がガードされて動けるようになった: 有利な技なら固めを続け、不利ならガードする
func _after_own_block(move_name: String, dist: float) -> bool:
	var m := me.character.get_move(move_name)
	if m == null:
		return false
	# ガード後の有利・不利(おおよそ): ガード硬直 - (持続の残り + 硬直)
	var advantage := m.blockstun - (m.active - 1 + m.recovery) - 1
	if advantage >= 0:
		_pressure(dist)
		return true
	if _rng.randf() < 0.7:
		_start_guard(_rng.randf() < 0.5, 12)
		return true
	return false


## 近距離で攻める(有利なとき)。近距離5M・5L・下段・投げ・様子見
func _pressure(dist: float) -> void:
	var r := _rng.randf()
	if r < 0.3:
		_do_move("medium", 0, false)  # 近ければ近距離5M
	elif r < 0.5:
		_do_move("light", 0, false)
	elif r < 0.65:
		_do_move("light", 0, true)
	elif r < 0.85 and dist < 90.0:
		_throw()
	else:
		_set_plan("guard", 8, 16)


## 起き攻め: 近づいて、起き上がりの瞬間に技が当たるように重ねる(下段・中段・投げ)か、様子を見る
func _okizeme(seen: Dictionary, opp: Fighter, dist: float) -> void:
	if opp.state == Fighter.State.DOWN and _plan.begins_with("oki"):
		_plan = ""
	if not _oki_decided:
		_oki_decided = true
		# 移動起き上がりできない相手なら、追いかけを読む必要がない
		_oki_chase = not opp.wakeup_locked and _rng.randf() < OKI_CHASE_CHANCE
	if _oki_chase and opp.state == Fighter.State.DOWN:
		# 後ろに起き上がると読んで、起き上がる直前に前ステップを入れる
		# (その場なら密着で止まり、最速の技を重ねる)
		if Fighter.DOWN_FRAMES - opp.state_frame == OKI_CHASE_LEAD and dist < 170.0:
			_step(true)
			return
	elif _oki_chase and opp.state == Fighter.State.WAKEUP and dist <= 85.0 and not _plan.begins_with("oki"):
		# 追いついた: 間に合う速い技か投げを重ねるか、様子を見る
		_plan = "oki_done"
		var pick := _rng.randf()
		if pick < 0.5:
			_do_move("light", 0, true)
			_plan = "oki_done"
		elif pick < 0.8:
			_throw()
			_plan = "oki_done"
		else:
			_start_guard(_rng.randf() < 0.5, 20)
		return
	elif seen["roll_away"] and dist > OKI_LATE_CHASE_DIST:
		# 後ろに起き上がったのが見えた: 重ねるのは間に合わないので、前ステップで追って攻めを続ける
		_step(true)
		return
	if dist > 85.0:
		dir = me.facing
		down = false
		return
	dir = 0
	down = false
	if opp.state != Fighter.State.WAKEUP:
		if _plan_timer > 0:
			_plan_timer -= 1
		return
	if _plan == "oki_done":
		return
	var left := Fighter.WAKEUP_FRAMES - opp.state_frame
	var r := _rng.randf()
	if _plan != "oki":
		_plan = "oki"
		_plan_timer = 0
		# 何を重ねるかを先に決める
		if r < 0.35:
			_plan_timer = 1  # 2M(下段)
		elif r < 0.65:
			_plan_timer = 2  # 近距離5M(中段)
		elif r < 0.9:
			_plan_timer = 3  # 投げ
		else:
			_plan_timer = 4  # 様子見(ガード)
	var choice := _plan_timer
	var startup := 6
	match choice:
		1:
			startup = me.character.get_move("crouch_medium").startup
		2:
			startup = me.character.get_move("stand_medium_close").startup if me.character.has_move("stand_medium_close") else 7
		3:
			# 起き上がった直後の投げ無敵が切れたフレームに当てる
			startup = CharacterData.THROW_STARTUP - Fighter.WAKEUP_THROW_INVULN
		4:
			_plan = "oki_done"
			_start_guard(_rng.randf() < 0.5, 20)
			return
	# 起き上がりの最初のフレームに判定が出るように押す
	if left <= startup:
		_plan = "oki_done"
		match choice:
			1:
				_do_move("medium", 0, true)
			2:
				_do_move("medium", 0, false)
			3:
				_throw()


# --- 立ち回り ---

func _neutral(opp: Fighter, dist: float) -> void:
	if _plan_timer > 0 and not _plan.begins_with("oki"):
		_plan_timer -= 1
		_run_plan()
		return
	_plan = ""

	var r := _rng.randf()
	if dist > MID_RANGE:
		if r < 0.3 and not me.projectile_active:
			_do_move("system2" if _rng.randf() < 0.5 else "special", 0, false)
		elif r < 0.55:
			_step(true)
		elif r < 0.85:
			_set_plan("walk_fwd", 15, 35)
		else:
			_set_plan("wait", 10, 25)
	elif dist > CLOSE_RANGE:
		var poke_reach := _reach(me.character.get_move("stand_medium"))
		if dist < poke_reach and r < 0.25:
			_poke(dist, _rng.randf() < 0.5)
		elif r < SPACING_POKE_CHANCE and _spacing_poke(dist):
			pass
		elif r < 0.4:
			_step(true)
		elif r < 0.5:
			_jump(me.facing)
			_plan = "jump_in"
		elif r < 0.6 and dist > 250.0 and not me.projectile_active:
			_do_move("system2" if _rng.randf() < 0.5 else "special", 0, false)
		elif r < 0.72:
			_set_plan("walk_fwd", 8, 20)
		elif r < 0.88:
			_set_plan("guard", 12, 25)
		elif r < 0.94:
			_step(false)
		else:
			_set_plan("walk_back", 8, 16)
	else:
		if _guard_is_low() and r < 0.4:
			_step(false)
		elif r < 0.2:
			_do_move("light", 0, false)
		elif r < 0.32:
			_do_move("light", 0, true)
		elif r < 0.45:
			_poke(dist, false)
		elif r < 0.55 and dist < 90.0:
			_throw()
		elif r < 0.8:
			_set_plan("guard", 10, 22)
		elif r < 0.88:
			_step(false)
		else:
			_set_plan("walk_back", 6, 14)


## 牽制: 5M か 2M。足払いが届くなら、ときどき足払い
func _poke(dist: float, crouch: bool) -> void:
	var sweep := me.character.get_move("crouch_sweep")
	if sweep != null and dist < _reach(sweep) and _rng.randf() < SWEEP_POKE_CHANCE:
		_do_move("system1", 0, true)
	else:
		_do_move("medium", 0, crouch)


## 置き牽制: 今の距離では届かないが、相手が少し歩いてくれば届く技を出す(届かなければ空振り)。
## 出せる技が無ければ false
func _spacing_poke(dist: float) -> bool:
	var options: Array = []
	for option: Array in SPACING_POKE_OPTIONS:
		var m := me.character.get_move(option[0])
		if m == null:
			continue
		var reach := _reach(m)
		if reach < dist and dist < reach + SPACING_POKE_MARGIN:
			options.append(option)
	if options.is_empty():
		return false
	var pick: Array = options[_rng.randi_range(0, options.size() - 1)]
	_do_move(pick[1], 0, pick[2])
	return true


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

## 技を出す。direction は 1 なら前、-1 なら後ろ。しゃがみ技は crouch。
## 方向は技が出るまで押し続ける(キャンセルで出す必殺技は、ヒットストップが終わってから出るため)
func _do_move(button: String, direction: int, crouch: bool) -> void:
	dir = direction * me.facing
	down = crouch
	_hold_dir = dir
	_hold_down = crouch
	_hold_serial = me.attack_serial + 1
	_press(button)
	# 技のあと少し様子を見る
	_plan = "wait"
	_plan_timer = _rng.randi_range(4, 12)


## 攻撃中のキャンセル: 必殺技(direction 1 = 前、-1 = 後ろ)。strong なら強版(HS)
func _cancel_special(direction: int, strong := false) -> void:
	_hold_dir = direction * me.facing
	_hold_down = false
	_hold_serial = me.attack_serial + 1
	dir = _hold_dir
	down = false
	_press("system2" if strong else "special")


## 攻撃中のキャンセル: 超必殺技。forward なら3本版。ゲージが無ければ false
func _try_cancel_super(forward: bool) -> bool:
	var move_name := "super_forward" if forward else "super"
	if not me.character.has_move(move_name):
		return false
	var m := me.character.get_move(move_name)
	if me.meter < m.meter_cost * Fighter.METER_BAR or _rng.randf() > SUPER_CHANCE:
		return false
	if m.projectile and me.projectile_active:
		return false
	_hold_dir = me.facing if forward else 0
	_hold_down = false
	_hold_serial = me.attack_serial + 1
	dir = _hold_dir
	down = false
	_press("special")
	_press("system2")
	return true


func _throw() -> void:
	dir = 0
	down = false
	_press("light")
	_press("medium")
	_plan = "wait"
	_plan_timer = _rng.randi_range(4, 10)


## ステップ(前を2回 / 後ろを2回)をフレームごとの入力として予定する
func _step(forward: bool) -> void:
	var d := me.facing if forward else -me.facing
	_macro = [{"dir": d}, {"dir": 0}, {"dir": d}, {"dir": 0}]
	if me._prev_dir == d:
		# その方向に歩いている途中なら、一度離してから2回入れる
		_macro.push_front({"dir": 0})
	_plan = "wait"
	_plan_timer = _rng.randi_range(2, 8)
	_run_macro()


func _run_macro() -> void:
	var step: Dictionary = _macro.pop_front()
	dir = step.get("dir", 0)
	down = step.get("down", false)
	for b: String in step.get("press", []):
		_press(b)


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
		"recovery": f.is_in_recovery(),
		# 起き上がりで、こちらから離れる方向に動いているか
		"roll_away": f.state == Fighter.State.WAKEUP and f._wakeup_dir != 0 and not f._wakeup_swap and f._wakeup_dir == int(signf(f.position.x - me.position.x)),
	}
