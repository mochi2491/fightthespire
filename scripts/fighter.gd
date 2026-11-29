class_name Fighter
extends Node2D
## 格闘ゲームのキャラクター1体。
## 物理・入力・攻撃をフレーム単位(60fps)で処理する。
## 処理順を揃えるため、main.gd が毎物理フレーム tick() を呼ぶ。
## 技や移動の性能は character (CharacterData) から読む。

signal health_changed(current: int, max_value: int)
## 飛び道具を出すタイミングで発行。main.gd が弾を生成する。
signal projectile_fired(shooter: Fighter, spawn_position: Vector2, direction: int, move: MoveData)
## ダウン(またはKO)で地面に倒れた瞬間に発行
signal knocked_down(fighter: Fighter)
## ガードブレイクされた瞬間に発行
signal guard_crushed(fighter: Fighter)
## 超必殺技を出した瞬間に発行(main.gd が暗転させる)
signal super_started(fighter: Fighter)

enum State {IDLE, WALK, CROUCH, JUMP, ATTACK, HITSTUN, BLOCKSTUN, KO, DOWN, WAKEUP, PREJUMP, GRABBED, TECH, DASH, BACKSTEP, PARRY}

# --- 全キャラ共通の値 ---
const GRAVITY := 2600.0
## 自分でジャンプしている間の重力。鋭く飛ばすため普通の重力より強い。
## (ダウンや空中で食らって浮いたときは GRAVITY のまま)
## 滞空時間は 2 × ジャンプの初速 ÷ 重力 なので、初速も同じ倍率で上げてある。
const JUMP_GRAVITY := 3900.0
## ジャンプの移行フレーム(踏み込み)。この間は地上扱いで、ガードも攻撃もできない。
## 投げ無敵(崩しが当たらない)だが、打撃は食らう。
## ジャンプの方向は踏み切る瞬間のレバー入力で決まる。
const PREJUMP_FRAMES := 4
const FRICTION := 2000.0
## 食らい判定(足元が原点)
const HURTBOX := Rect2(-30, -182, 60, 182)
const CROUCH_HURTBOX := Rect2(-32, -112, 64, 112)
## 押し合い判定の幅
const PUSH_WIDTH := 60.0
## ダウン: 倒れている時間と起き上がりにかかる時間(どちらも無敵)。
## 起き上がりが終わったフレームから、当たるようになると同時に動ける。
const DOWN_FRAMES := 40
const WAKEUP_FRAMES := 16
## 起き上がって動けるようになったフレームから、投げが当たらないフレーム数
const WAKEUP_THROW_INVULN := 2
## 移動起き上がり: 起き上がり始めるときに前か後ろを入れていると、その方向に動きながら起き上がる。
## 時間と無敵はその場起き上がりと同じ。出だしが一番速く、だんだん減速する
const WAKEUP_ROLL_SPEED := 750.0
## 前に起き上がるとき、相手との距離(中心どうし)がこれ以内なら、相手をすり抜けて位置が入れ替わる
const WAKEUP_SWAP_RANGE := 120.0
## ダウン攻撃で浮く高さ(初速)
const KNOCKDOWN_LAUNCH := -450.0
## 必殺技キャンセル: 攻撃が当たってから(ガードされてから)キャンセルできるフレーム数
const CANCEL_WINDOW := 14
## 先行入力の猶予(フレーム)。動けるようになる 5F 前までに押したボタンは、動けた瞬間に技が出る。
## 必殺技キャンセルも同じ猶予で受け付ける。ヒットストップ中は猶予が減らない。
## 方向(しゃがみ技か、どの必殺技か)は、押したときではなく技が出るときのレバーで決まる。
const INPUT_BUFFER := 5
## 先行入力を受け付けるボタン
const BUFFERED_BUTTONS := ["light", "medium", "heavy", "special", "system1", "system2"]
## 当身(前+Sy。全キャラ共通、ゲージは使わない)。発生 1F(押したフレームから取れる)で PARRY_ACTIVE の間、
## 地上の打撃(上段・中段・下段)と飛び道具を取る。空中攻撃と投げは取れない。
## 取ったらすぐ動けるようになる(ガード硬直が無い)。打撃を取ったときは PARRY_FREEZE の間暗転し、
## その間に押したボタンは先行入力として残る。空振りすると PARRY_RECOVERY の間動けない。
const PARRY_ACTIVE := 4
const PARRY_RECOVERY := 30
const PARRY_FREEZE := 30
## 超必殺技(LS+HS。同時押しの猶予は投げと同じ)。ニュートラルで super、前で super_forward。
## 出した瞬間に SUPER_FREEZE の間暗転する(発生は暗転のあとから数える)。
## ゲージが足りないときは普通の必殺技が出る。
const SUPER_FREEZE := 30
## 投げは弱と中の同時押し。2つをこのフレーム数以内に押すと投げになる(投げ抜けも同じ)。
## 片方が先に出始めても、出始めのこのフレーム数以内なら投げに切り替わる。
const THROW_INPUT_FRAMES := 2
## 強版の必殺技の技名に付ける文字(例: special_forward_heavy)。HSで出す
const STRONG_SUFFIX := "_heavy"
## 5Mを押したとき、相手との距離(中心どうし)がこれ以内なら近距離版(stand_medium_close)が出る
const CLOSE_MEDIUM_RANGE := 100.0
## 5Lの追撃: ヒットかガードしたあと(必殺技キャンセルと同じ受付時間)にLを押すと次の段が出る
const LIGHT_CHAIN := {"stand_light": "stand_light_2", "stand_light_2": "stand_light_3"}
## 当たるかガードされたあと、下を押したままLを押すと同じ技でキャンセルできる技(2Lの連打)
const RAPID_CANCEL := ["crouch_light"]
## 連打で出せる回数(最初の1発を含む)
const RAPID_CANCEL_MAX := 3
## 投げに切り替えられる技(弱・中の通常技の出始め)
const THROW_CONVERTIBLE := ["stand_light", "crouch_light", "stand_medium", "stand_medium_close", "crouch_medium"]
## ステップ(全キャラ共通): 同じ方向を DASH_TAP_WINDOW 以内に2回入れる。前なら前ステップ、後ろならバックステップ。
## 途中で止められず、無敵は無い。
const DASH_TAP_WINDOW := 12
const DASH_FRAMES := 18
## 前ステップは最初の DASH_WINDUP フレームは動かず(溜め)、そこから一気に大きく進んで(DASH_SPEED)減速し、
## 最後のフレームまで少しずつ進み続ける(止まって待つ時間が無く、着いた瞬間に動ける見た目にするため)。約 137 進む。
## 溜めのあとの速さ = DASH_SPEED × (DASH_GLIDE + (1 - DASH_GLIDE) × (1 - 溜めのあとの経過 / 残りのフレーム) ^ DASH_EASE_POWER)
const DASH_WINDUP := 3
const DASH_SPEED := 1550.0
const DASH_EASE_POWER := 3.0
## 終わり際も進み続ける速さ(踏み出しの速さに対する割合)
const DASH_GLIDE := 0.1
## 前ステップの残像を出すフレーム数
const DASH_TRAIL_FRAMES := 10
const BACKSTEP_FRAMES := 22
## バックステップも前ステップと同じく、踏み出しが一番速く BACKSTEP_MOVE_FRAMES かけて減速する(約 120 下がる)
const BACKSTEP_MOVE_FRAMES := 11
const BACKSTEP_SPEED := 1200.0
## 前ステップ中に押したボタンの先行入力の猶予。前ステップが終わる 8F 前までに押せば、終わった瞬間に出る
const DASH_INPUT_BUFFER := 8
## 起き上がり中の先行入力の猶予(ボタンとステップ)。起き上がりが終わる 10F 前までに押せば、動けた瞬間に出る
const WAKEUP_INPUT_BUFFER := 10
## 投げ抜け: 崩しが当たったフレームを含めて THROW_TECH_FRAMES の間に崩しボタンを押すと抜けられる。
## 当たる前に押した分(先行入力)は数えない。
const THROW_TECH_FRAMES := 3
## 投げ抜けしたあと、両者が離れて動けないフレーム数と、離れる速さ
const TECH_RECOVERY := 16
## ガード耐久値。GUARD_SEGMENTS 個に分かれていて、ガードブレイクされると全回復するが、
## 1つ失って最大値が減る(最後の1つは残る)。ラウンドごとに全部戻る。
const GUARD_SEGMENTS := 4
const GUARD_SEGMENT_SIZE := 250
## 最後にガードしてから回復が始まるまでのフレーム数と、1フレームの回復量
const GUARD_REGEN_DELAY := 60
const GUARD_REGEN_PER_FRAME := 5
## ガードブレイクされたときののけぞり
const GUARD_CRUSH_STUN := 60
## ガードブレイクしたときの暗転
const GUARD_CRUSH_FREEZE := 30
## ゲージ(攻守で共有する1本)。METER_BAR ごとに区切られ、最大 METER_BARS 本。ラウンドをまたいで持ち越す。
const METER_BAR := 100.0
const METER_BARS := 3
## 前に歩いている間、1F に増える量
const METER_WALK_GAIN := 0.25
## 攻撃を当てた / ガードさせた / 食らったときに増える量(ダメージに対する割合。ガードさせたときは技のダメージに対して)
const METER_HIT_RATIO := 0.1
const METER_BLOCK_RATIO := 0.05
const METER_DAMAGE_TAKEN_RATIO := 0.1
## 当身で飛び道具を取ったとき(1発ごと)
const METER_PARRY_PROJECTILE := 20.0
## ガードさせたときのノックバック(ガードバック)の倍率。技の強さ(弱 / 中 / 強 / 必殺技)ごと
const BLOCK_PUSH_SCALE := [0.7, 1.0, 1.3, 0.7]
const TECH_PUSH := 840.0

## F1キーで当たり判定を表示する
static var show_hitboxes := false

@export var player_id := 1
@export var body_color := Color(0.3, 0.55, 0.95)
@export var character: CharacterData

var max_health := 1000
var health := 1000
var velocity := Vector2.ZERO
var facing := 1
var state: State = State.IDLE
var state_frame := 0
var current_attack := ""
var attack_has_hit := false
## しゃがみ姿勢か(食らい判定と描画が変わる)
var crouched := false
## 着地したらダウンする(ダウン攻撃や空中で食らったとき)
var knockdown_pending := false
## 起き上がる方向(0 = その場、1 = 右、-1 = 左)
var _wakeup_dir := 0
## 次の起き上がりはその場だけ(MoveData.hard_knockdown の技か、punish_no_roll の技のパニッシュでダウンした)。起き上がり始めたら消える
var wakeup_locked := false
## 起き上がった直後の投げ無敵の残り(0 なら無し)
var _throw_invuln := 0
## 移動起き上がりで相手をすり抜けて、位置を入れ替える
var _wakeup_swap := false
## 膝崩れ(パニッシュの特別なやられ)の長さ。0 なら膝崩れではない。のけぞりが終わるとダウンする
var crumple_frames := 0
var stun_frames := 0
## 残りのヒットストップ/ガードストップ(0になるまで動かない)
var hitstop := 0
## ストップ中の揺れ幅(攻撃を受けた側だけ揺らす)
var _shake := 0.0
var input_enabled := false
var opponent: Fighter
## 自分の飛び道具が画面に残っているか(main.gd が管理)。1発ずつしか撃てない。
var projectile_active := false
## CPU が操作するときに設定する(null ならキーボード入力)
var cpu: CpuController = null
## 今の連打(2Lの連打)で何発目か
var _rapid_count := 0
## 攻撃を出すたびに増える番号(CPU が「同じ攻撃に二度反応しない」ために使う)
var attack_serial := 0
## 0より大きい間は必殺技キャンセルできる(on_attack_contact で開く)
var cancel_window := 0
## トレーニングモード用: 体力が0になってもKOしない
var no_ko := false
## このフレームに地上で自由に動けたか(有利フレームの計測に使う)
var actionable := false
## 崩しボタンを押してから何フレームたったか(0 ならこのフレームに押した)。投げ抜けの判定に使う。
var throw_press_age := 99
## L・Mを押してから何フレームたったか(投げの同時押しの判定に使う)
var _press_age := {"light": 99, "medium": 99, "special": 99, "system2": 99}
## ステップの2回入力の判定
var _prev_dir := 0
var _tap_dir := 0
var _tap_timer := 0
## 2回入力できたステップの向き(-1 / 1、0 なら無し)と、その先行入力の残り
var _step_request := 0
var _step_timer := 0
## 残っているガード耐久値の区切りの数と、今の耐久値
var guard_segments := GUARD_SEGMENTS
var guard_value := GUARD_SEGMENTS * GUARD_SEGMENT_SIZE
## 0 になるまでガード耐久値は回復しない
var _guard_regen_wait := 0
## ゲージ(0 〜 METER_BAR × METER_BARS)。reset() では戻さない(ラウンドをまたいで持ち越す)
var meter := 0.0
## 画面端: 相手の打撃で端に押し付けられたら、下がれなかった分を相手(攻撃した側)が下がる。
## 飛び道具で押されたときは false(撃った側は下がらない)。main.gd が設定する。
var corner_push := false
## 相手が画面端にいたために下がる速さ。どの状態でも動き、FRICTION で減っていく
var _pushback := 0.0
## 自分でジャンプしている間(着地するか食らうまで)は JUMP_GRAVITY を使う
var _jumping := false
## 飛び上がる技で着地してからの残りの硬直(-1 ならまだ着地していない)
var _rise_landing_left := -1

## ボタン名 -> 先行入力の残りフレーム
var _buffer := {}
var _cancel_flash := 0

var ground_y := 600.0
var stage_left := 0.0
var stage_right := 1280.0

var _prefix := ""


func _ready() -> void:
	_prefix = "p%d_" % player_id
	assert(character != null, "Fighter に CharacterData が設定されていません")
	max_health = character.max_health
	health = max_health


func reset(start_position: Vector2, start_facing: int) -> void:
	position = start_position
	velocity = Vector2.ZERO
	facing = start_facing
	max_health = character.max_health
	health = max_health
	stun_frames = 0
	hitstop = 0
	_shake = 0.0
	current_attack = ""
	attack_has_hit = false
	crouched = false
	cancel_window = 0
	knockdown_pending = false
	crumple_frames = 0
	wakeup_locked = false
	_throw_invuln = 0
	_buffer.clear()
	throw_press_age = 99
	_press_age = {"light": 99, "medium": 99, "special": 99, "system2": 99}
	_prev_dir = 0
	_tap_timer = 0
	_step_request = 0
	_step_timer = 0
	guard_segments = GUARD_SEGMENTS
	guard_value = guard_max()
	_guard_regen_wait = 0
	corner_push = false
	_pushback = 0.0
	_jumping = false
	_cancel_flash = 0
	input_enabled = false
	_set_state(State.IDLE)
	health_changed.emit(health, max_health)
	queue_redraw()


func tick(delta: float) -> void:
	actionable = false
	for button: String in BUFFERED_BUTTONS:
		if _just_pressed(button):
			# 押したフレームを含めて INPUT_BUFFER 先のフレームまで有効(このフレームの終わりに1減る)
			_buffer[button] = _buffer_frames() + 1
	_update_throw_input()
	if hitstop > 0:
		hitstop -= 1
		if hitstop == 0:
			_shake = 0.0
		queue_redraw()
		return
	state_frame += 1
	_throw_invuln = maxi(_throw_invuln - 1, 0)
	_regen_guard()
	_update_taps()
	match state:
		State.IDLE, State.WALK, State.CROUCH:
			actionable = true
			_update_ground()
		State.JUMP:
			_update_air()
		State.ATTACK:
			_update_attack()
		State.HITSTUN, State.BLOCKSTUN, State.TECH:
			stun_frames -= 1
			if stun_frames <= 0 and crumple_frames > 0:
				# 膝崩れが終わったら、その場に倒れてダウン
				crumple_frames = 0
				crouched = false
				velocity.x = 0.0
				_set_state(State.DOWN)
				knocked_down.emit(self)
			elif stun_frames <= 0 and is_on_ground() and not knockdown_pending:
				# 硬直が終わったフレームから動ける(起き上がりと同じ)
				_to_neutral()
				actionable = true
				_update_ground()
		State.PARRY:
			if state_frame >= PARRY_ACTIVE + PARRY_RECOVERY:
				_to_neutral()
				actionable = true
				_update_ground()
		State.DASH:
			if state_frame < DASH_WINDUP:
				velocity.x = 0.0
			else:
				var t := float(state_frame - DASH_WINDUP) / (DASH_FRAMES - DASH_WINDUP)
				velocity.x = facing * DASH_SPEED * (DASH_GLIDE + (1.0 - DASH_GLIDE) * pow(maxf(1.0 - t, 0.0), DASH_EASE_POWER))
			if state_frame >= DASH_FRAMES:
				_to_neutral()
				actionable = true
				_update_ground()
		State.BACKSTEP:
			velocity.x = -facing * BACKSTEP_SPEED * maxf(1.0 - float(state_frame) / BACKSTEP_MOVE_FRAMES, 0.0)
			if state_frame >= BACKSTEP_FRAMES:
				_to_neutral()
				actionable = true
				_update_ground()
		State.GRABBED:
			# 崩しで掴まれている。投げ抜けするか投げられるかは main.gd が決める
			pass
		State.PREJUMP:
			if state_frame >= PREJUMP_FRAMES:
				velocity = Vector2(_input_dir() * character.jump_forward_speed, character.jump_velocity)
				_jumping = true
				_set_state(State.JUMP)
		State.DOWN:
			if state_frame >= DOWN_FRAMES:
				_set_state(State.WAKEUP)
				_wakeup_dir = 0 if wakeup_locked else _move_dir()
				wakeup_locked = false
				_wakeup_swap = _can_wakeup_swap()
				velocity.x = _wakeup_roll_speed()
		State.WAKEUP:
			velocity.x = _wakeup_roll_speed()
			if state_frame >= WAKEUP_FRAMES:
				# 起き上がりが終わったフレームから動ける(無敵が切れるのと同時)。
				# 動けないのに当たるフレームがあると、そこに崩しを重ねられて確定してしまう。
				_throw_invuln = WAKEUP_THROW_INVULN
				# 位置が入れ替わっていたら、最初のフレームの行動から相手の方を向く
				_face_opponent()
				_to_neutral()
				actionable = true
				_update_ground()
	_apply_physics(delta)
	# めくりをガードしたあとも正しい方向でガードできるように、ガード硬直中も相手の方を向く
	if state == State.IDLE or state == State.WALK or state == State.CROUCH or state == State.BLOCKSTUN:
		_face_opponent()
	for button: String in _buffer.keys():
		_buffer[button] -= 1
		if _buffer[button] <= 0:
			_buffer.erase(button)
	if _cancel_flash > 0:
		_cancel_flash -= 1
	queue_redraw()


# --- 状態ごとの更新 ---

func _update_ground() -> void:
	var dir := _move_dir()
	var down := _input_down()
	if _buffered("super"):
		_consume("super")
		var sup := _resolve_super(null)
		if sup != "":
			_start_super(sup)
			return
		# ゲージが足りなければ普通の必殺技
		var fallback := _resolve_special()
		if fallback != "":
			_start_attack(fallback)
			return
	# LSで弱版、HSで強版
	for button: String in ["special", "system2"]:
		if _buffered(button):
			var special := _resolve_special(button == "system2")
			if special != "":
				_consume(button)
				_start_attack(special)
				return
	if _buffered("throw") and character.has_move("throw"):
		_consume("throw")
		_start_attack("throw")
		return
	# 当身は前+Sy。Sy だけでは出ない(前は出る瞬間のレバー。先行入力の猶予の間に前を入れれば出る)
	# 足払いは下+Sy。斜め前下でも足払いが出る(必殺技の方向と同じで、下を優先する)
	if _buffered("system1") and down and character.has_move("crouch_sweep"):
		_consume("system1")
		_start_attack("crouch_sweep")
		return
	if _buffered("system1") and _input_dir() == facing:
		_consume("system1")
		_start_parry()
		return
	if _buffered("light"):
		_consume("light")
		_start_attack("crouch_light" if down else "stand_light")
		return
	if _buffered("medium"):
		_consume("medium")
		_start_attack("crouch_medium" if down else _stand_medium_name())
		return
	if _buffered("heavy"):
		_consume("heavy")
		_start_attack("crouch_heavy" if down else "stand_heavy")
		return
	if _step_request != 0:
		var forward := _step_request == facing
		_step_request = 0
		_start_step(forward)
		return
	if _input_up():
		crouched = false
		velocity.x = 0.0
		_set_state(State.PREJUMP)
		return
	if down:
		velocity.x = 0.0
		crouched = true
		if state != State.CROUCH:
			_set_state(State.CROUCH)
		return
	crouched = false
	if dir == 0:
		velocity.x = 0.0
		if state != State.IDLE:
			_set_state(State.IDLE)
	else:
		velocity.x = dir * (character.walk_speed if dir == facing else character.back_walk_speed)
		if dir == facing:
			add_meter(METER_WALK_GAIN)
		if state != State.WALK:
			_set_state(State.WALK)


func _update_air() -> void:
	if _buffered("light"):
		_consume("light")
		_start_attack("air_light")
	elif _buffered("medium"):
		_consume("medium")
		_start_attack("air_medium")
	elif _buffered("heavy"):
		_consume("heavy")
		_start_attack("air_heavy")


func _update_attack() -> void:
	var m := current_move()
	# 弱(中)が出始めたところで中(弱)も押されたら、投げに切り替える
	if _buffered("throw") and state_frame <= THROW_INPUT_FRAMES and current_attack in THROW_CONVERTIBLE 			and is_on_ground() and character.has_move("throw"):
		_consume("throw")
		_start_attack("throw")
		return
	# 必殺技が出始めたところでHSも押されたら、超必殺技に切り替える
	if _buffered("super") and state_frame <= THROW_INPUT_FRAMES and current_attack.begins_with("special"):
		var sup0 := _resolve_super(null)
		if sup0 != "":
			_consume("super")
			_start_super(sup0)
			return
	if cancel_window > 0:
		cancel_window -= 1
		if _buffered("super"):
			var sup := _resolve_super(m)
			if sup != "":
				_consume("super")
				_cancel_flash = 10
				_start_super(sup)
				return
		for button: String in ["special", "system2"]:
			if m.cancelable and _buffered(button):
				var special := _resolve_special(button == "system2")
				if special != "":
					_consume(button)
					_cancel_flash = 10
					_start_attack(special)
					return
		# 5Lの追撃
		var next: String = LIGHT_CHAIN.get(current_attack, "")
		if next != "" and _buffered("light") and character.has_move(next):
			_consume("light")
			_start_attack(next)
			return
		# 2Lの連打
		if current_attack in RAPID_CANCEL and _rapid_count < RAPID_CANCEL_MAX and _buffered("light") and _input_down():
			_consume("light")
			var count := _rapid_count
			_start_attack(current_attack)
			_rapid_count = count + 1
			return
	# 突進技: 出始め(advance_with_hitbox なら攻撃判定が出てから)〜判定持続の間は前に進む
	if m.advance_speed != 0.0 and is_on_ground():
		velocity.x = facing * m.advance_speed if m.is_advancing_at(state_frame) else 0.0
	if m.close_in and is_on_ground():
		velocity.x = _close_in_speed(m)
	if m.projectile and state_frame == maxi(m.first_active_frame(), 1):
		var spawn := position + Vector2(m.projectile_offset.x * facing, m.projectile_offset.y)
		projectile_fired.emit(self, spawn, facing, m)
	# 飛び上がる技: 攻撃判定が出るフレームに飛び上がり、着地して landing_recovery たったら動ける
	if m.rise_velocity > 0.0:
		if state_frame == m.first_active_frame() and is_on_ground():
			velocity = Vector2(facing * m.rise_forward, -m.rise_velocity)
			_jumping = true
		elif not is_on_ground() and velocity.y >= 0.0:
			# 前に進むのは上がっている間だけ。下りは真下に降りる
			velocity.x = 0.0
		if _rise_landing_left < 0:
			return
		_rise_landing_left -= 1
		if _rise_landing_left <= 0:
			current_attack = ""
			_to_neutral()
			actionable = true
			_update_ground()
		return
	if state_frame >= m.total_frames():
		current_attack = ""
		if is_on_ground():
			# 硬直が終わったフレームから動ける(のけぞりや起き上がりと同じ)
			_to_neutral()
			actionable = true
			_update_ground()
		else:
			_set_state(State.JUMP)


## 密着するまで前に詰める速さ。攻撃判定が出るフレームまでに詰め切り、判定が出ている間は離れないように付いていく
func _close_in_speed(m: MoveData) -> float:
	if opponent == null or state_frame > m.last_active_frame():
		return 0.0
	var gap := (opponent.position.x - position.x) * facing - PUSH_WIDTH
	if gap <= 0.0:
		return 0.0
	var frames := maxi(m.first_active_frame() - state_frame + 1, 1)
	return facing * gap / frames * 60.0


## 5M: 相手が近ければ近距離版
func _stand_medium_name() -> String:
	if opponent != null and character.has_move("stand_medium_close") 			and absf(opponent.position.x - position.x) <= CLOSE_MEDIUM_RANGE:
		return "stand_medium_close"
	return "stand_medium"


## LS+HS(+方向)から出す超必殺技を決める。出せなければ "" を返す。
## from は今出している技(キャンセルで出すとき)。キャンセル元が超必殺技の super_cancel_from に合うか調べる。
func _resolve_super(from: MoveData) -> String:
	var move_name := "super"
	if _input_dir() == facing and character.has_move("super_forward"):
		move_name = "super_forward"
	if not character.has_move(move_name):
		return ""
	var m := character.get_move(move_name)
	if meter < m.meter_cost * METER_BAR:
		return ""
	if m.projectile and projectile_active:
		return ""
	if from != null:
		var from_special := current_attack.begins_with("special")
		if current_attack.begins_with("super"):
			return ""
		if m.super_cancel_from == 0 and (from_special or not from.cancelable):
			return ""
		if m.super_cancel_from == 1 and not from_special:
			return ""
	return move_name


func _start_super(move_name: String) -> void:
	add_meter(-character.get_move(move_name).meter_cost * METER_BAR)
	_start_attack(move_name)
	super_started.emit(self)


func _start_parry() -> void:
	# 起き上がった直後の投げ無敵は、当身を出すと無くなる(起き上がりの当身は投げに負ける)
	_throw_invuln = 0
	crouched = false
	velocity.x = 0.0
	_set_state(State.PARRY)


## 硬直中か: 技の攻撃判定が終わったあと(当たった・ガードされた・取られたあとも含む)か、当身の空振り。
## ここに攻撃を当てると「PUNISH」(硬直に反撃した)と表示する
func is_in_recovery() -> bool:
	match state:
		State.ATTACK:
			var m := current_move()
			return m != null and (attack_has_hit or state_frame > m.last_active_frame())
		State.PARRY:
			return not is_parrying()
	return false


## 当身で攻撃を取れる状態か(押したフレームから PARRY_ACTIVE の間)
func is_parrying() -> bool:
	return state == State.PARRY and state_frame < PARRY_ACTIVE


## 当身で攻撃を取った。ガード硬直は無く、次のフレームから動ける
func on_parry() -> void:
	crouched = _input_down()
	_set_state(State.CROUCH if crouched else State.IDLE)
	queue_redraw()


func _start_step(forward: bool) -> void:
	crouched = false
	if forward:
		velocity.x = 0.0  # 最初は溜めで動かない
		_set_state(State.DASH)
	else:
		velocity.x = -facing * BACKSTEP_SPEED
		_set_state(State.BACKSTEP)


## 前に起き上がるとき、近くの相手と位置を入れ替えられるか(相手の後ろがステージの端で入れないなら入れ替わらない)
func _can_wakeup_swap() -> bool:
	if _wakeup_dir == 0 or opponent == null:
		return false
	var dx := (opponent.position.x - position.x) * _wakeup_dir
	if dx <= 0.0 or dx > WAKEUP_SWAP_RANGE:
		return false
	var target := _wakeup_swap_target()
	return target >= stage_left and target <= stage_right


## 入れ替わった先の位置(相手のすぐ後ろ)
func _wakeup_swap_target() -> float:
	return opponent.position.x + _wakeup_dir * (PUSH_WIDTH + 4.0)


## すり抜けている間は、押し合いをしない
func is_passing_through() -> bool:
	return state == State.WAKEUP and _wakeup_swap


## 移動起き上がりの速さ。出だしが一番速く、だんだん減速する。
## 入れ替わるときは相手の後ろまで動く。入れ替わらないときは、相手に触れたらそこで止まる
func _wakeup_roll_speed() -> float:
	if _wakeup_dir == 0:
		return 0.0
	if _wakeup_swap:
		# 残りの距離を、残りのフレームで減速しながら詰める(相手が動いても後ろに着く)
		var left := WAKEUP_FRAMES - state_frame
		if left <= 0:
			return 0.0
		var remain := (_wakeup_swap_target() - position.x) * _wakeup_dir
		return _wakeup_dir * maxf(remain, 0.0) * 2.0 / (left + 1) * 60.0
	var speed := WAKEUP_ROLL_SPEED * maxf(1.0 - float(state_frame) / WAKEUP_FRAMES, 0.0)
	if opponent != null and absf(opponent.position.y - position.y) < 140.0:
		var dx := (opponent.position.x - position.x) * _wakeup_dir
		if dx > 0.0:
			speed = minf(speed, maxf(dx - PUSH_WIDTH, 0.0) * 60.0)
	return _wakeup_dir * speed


## 今押したボタンの先行入力の猶予(前ステップ中と起き上がり中は長い)
func _buffer_frames() -> int:
	if state == State.WAKEUP:
		return WAKEUP_INPUT_BUFFER
	return DASH_INPUT_BUFFER if state == State.DASH else INPUT_BUFFER


## 弱と中が THROW_INPUT_FRAMES 以内に押されたら、投げのボタンが押されたことにする。
## このときは弱・中の先行入力を消す(弱や中が出ないように)。
## 超必殺技(LS+HS)も同じ仕組みで、"super" が押されたことにする。
func _update_throw_input() -> void:
	for b: String in _press_age.keys():
		_press_age[b] = 0 if _just_pressed(b) else mini(_press_age[b] + 1, 99)
	if _pair_pressed("light", "medium"):
		throw_press_age = 0
		_buffer["throw"] = _buffer_frames() + 1
		_buffer.erase("light")
		_buffer.erase("medium")
		_press_age["light"] = 99
		_press_age["medium"] = 99
	else:
		throw_press_age = mini(throw_press_age + 1, 99)
	if _pair_pressed("special", "system2"):
		_buffer["super"] = _buffer_frames() + 1
		_buffer.erase("special")
		_buffer.erase("system2")
		_press_age["special"] = 99
		_press_age["system2"] = 99


## 2つ目のボタンが押されたフレームで、もう片方が THROW_INPUT_FRAMES 以内に押されていたか
func _pair_pressed(a: String, b: String) -> bool:
	var x: int = _press_age[a]
	var y: int = _press_age[b]
	return (x == 0 and y < THROW_INPUT_FRAMES) or (y == 0 and x < THROW_INPUT_FRAMES)


## 同じ方向を2回入れたらステップの入力にする(動けるようになる INPUT_BUFFER 前まで受け付ける)
func _update_taps() -> void:
	var d := _move_dir()
	if _tap_timer > 0:
		_tap_timer -= 1
	if _step_timer > 0:
		_step_timer -= 1
		if _step_timer == 0:
			_step_request = 0
	if d != 0 and d != _prev_dir:
		if d == _tap_dir and _tap_timer > 0:
			_step_request = d
			_step_timer = (WAKEUP_INPUT_BUFFER if state == State.WAKEUP else INPUT_BUFFER) + 1
			_tap_timer = 0
		else:
			_tap_dir = d
			_tap_timer = DASH_TAP_WINDOW
	_prev_dir = d


## LS+方向から、出す必殺技の名前を決める。出せなければ "" を返す。
## 方向は 下 > 前 > 後ろ の順に優先し、そのキャラに無い技ならボタンだけの必殺技になる。
## strong なら強版(技名の後ろに _heavy が付いた技)。キャラに強版が無ければ弱版が出る。
func _resolve_special(strong := false) -> String:
	var dir := _input_dir()
	var move_name := "special"
	if _input_down() and character.has_move("special_down"):
		move_name = "special_down"
	elif dir == facing and character.has_move("special_forward"):
		move_name = "special_forward"
	elif dir == -facing and character.has_move("special_back"):
		move_name = "special_back"
	if strong and character.has_move(move_name + STRONG_SUFFIX):
		move_name += STRONG_SUFFIX
	if not character.has_move(move_name):
		return ""
	if character.get_move(move_name).projectile and projectile_active:
		return ""
	return move_name


func _start_attack(attack_name: String) -> void:
	if not character.has_move(attack_name):
		return
	current_attack = attack_name
	attack_serial += 1
	_rise_landing_left = -1
	_rapid_count = 1
	attack_has_hit = false
	cancel_window = 0
	crouched = attack_name.begins_with("crouch_")
	if is_on_ground():
		velocity.x = 0.0
	_set_state(State.ATTACK)


## 地上で行動可能な状態に戻る(下を押していればしゃがみ)
func _to_neutral() -> void:
	crouched = _input_down()
	_set_state(State.CROUCH if crouched else State.IDLE)


func _apply_physics(delta: float) -> void:
	var was_airborne := not is_on_ground()
	if was_airborne or velocity.y < 0.0:
		velocity.y += (JUMP_GRAVITY if _jumping else GRAVITY) * delta
	position += velocity * delta
	if position.y >= ground_y:
		position.y = ground_y
		velocity.y = 0.0
		if was_airborne:
			_on_land()
	var advancing := state == State.ATTACK and current_move() != null and current_move().advance_speed != 0.0
	if is_on_ground() and not advancing and state in [State.ATTACK, State.HITSTUN, State.BLOCKSTUN, State.KO, State.DOWN, State.GRABBED, State.TECH]:
		velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
	# 画面端に押し付けられたぶんのノックバックは、攻撃した側が下がる
	if _pushback != 0.0:
		position.x += _pushback * delta
		_pushback = move_toward(_pushback, 0.0, FRICTION * delta)
	var pressed_to_wall := (position.x <= stage_left and velocity.x < 0.0) or (position.x >= stage_right and velocity.x > 0.0)
	if pressed_to_wall and corner_push and state in [State.HITSTUN, State.BLOCKSTUN] and is_on_ground() 			and opponent != null and opponent.is_on_ground():
		opponent._pushback = -velocity.x
		velocity.x = 0.0
	position.x = clampf(position.x, stage_left, stage_right)


func _on_land() -> void:
	_jumping = false
	match state:
		State.ATTACK:
			velocity.x = 0.0
			var m := current_move()
			if m != null and m.rise_velocity > 0.0:
				# 飛び上がる技は着地の硬直に入る
				_rise_landing_left = m.landing_recovery
			elif current_attack.begins_with("air_"):
				# 空中攻撃は着地でキャンセル
				current_attack = ""
				_to_neutral()
			# 空中でキャンセルして出した必殺技・超必殺技は、着地してもそのまま続く
		State.JUMP:
			current_attack = ""
			velocity.x = 0.0
			_to_neutral()
		State.HITSTUN:
			if knockdown_pending:
				knockdown_pending = false
				crouched = false
				_set_state(State.DOWN)
				knocked_down.emit(self)
		State.KO:
			knocked_down.emit(self)


func _set_state(new_state: State) -> void:
	state = new_state
	state_frame = 0


func _face_opponent() -> void:
	if opponent == null:
		return
	var dx := opponent.position.x - position.x
	if absf(dx) > 1.0:
		facing = 1 if dx > 0.0 else -1


# --- 入力 ---

## キーで操作できるか(2P にはキーを割り当てていない)
func _has_keys() -> bool:
	return player_id == 1


func _input_dir() -> int:
	if not input_enabled:
		return 0
	if cpu:
		return cpu.dir
	if not _has_keys():
		return 0
	return int(signf(Input.get_axis(_prefix + "left", _prefix + "right")))


## 歩きとステップに使うレバー(その場でガードしているダミーは 0)
func _move_dir() -> int:
	return 0 if cpu and cpu.guard_only else _input_dir()


func _input_down() -> bool:
	if not input_enabled:
		return false
	if cpu:
		return cpu.down
	if not _has_keys():
		return false
	return Input.is_action_pressed(_prefix + "down")


func _input_up() -> bool:
	if not input_enabled:
		return false
	if cpu:
		return cpu.up
	if not _has_keys():
		return false
	return Input.is_action_pressed(_prefix + "up")


## 先行入力の猶予内に押されているか
func _buffered(button: String) -> bool:
	return _buffer.has(button)


## 技を出したら先行入力を使い切る(同じ1回の入力で2回技が出ないように)
func _consume(button: String) -> void:
	_buffer.erase(button)


func _just_pressed(action: String) -> bool:
	if not input_enabled:
		return false
	if cpu:
		return cpu.just_pressed(action)
	if not _has_keys():
		return false
	return Input.is_action_just_pressed(_prefix + action)


# --- 判定(main.gd から使う) ---

func is_on_ground() -> bool:
	return position.y >= ground_y - 0.5


## 今出している技のデータ(攻撃中でなければ null)
func current_move() -> MoveData:
	if current_attack == "":
		return null
	return character.get_move(current_attack)


## ガードの方向(相手と逆)。めくりに対応するため、向きではなく今の相手の位置で決める
func _away_dir() -> int:
	if opponent == null or absf(opponent.position.x - position.x) <= 1.0:
		return -facing
	return -1 if opponent.position.x > position.x else 1


## 相手と逆方向を押していればガード(地上のみ)。
## guard が "low" ならしゃがみガード、"high" なら立ちガードが必要。
func is_blocking(guard := "mid") -> bool:
	if guard == "unblockable":
		return false
	if not is_on_ground():
		return false
	if not state in [State.IDLE, State.WALK, State.CROUCH, State.BLOCKSTUN]:
		return false
	if _input_dir() != _away_dir():
		return false
	var down := _input_down()
	if guard == "low" and not down:
		return false
	if guard == "high" and down:
		return false
	return true


func is_hitbox_active() -> bool:
	if state != State.ATTACK or attack_has_hit:
		return false
	var m := current_move()
	if m == null or m.projectile:
		return false
	return m.is_active_at(state_frame)


## 空中攻撃として扱うか(空中にいて、空中の通常技を出しているか何もしていない)。
## 飛び上がる技や空中でキャンセルした必殺技は、地上の技として扱う(当身で取れる・空中攻撃への無敵が効かない)
func attacks_from_air() -> bool:
	if is_on_ground():
		return false
	return state != State.ATTACK or current_attack.begins_with("air_")


## 技が終わって動けるようになるまでの残りフレーム(技を出していなければ 0)。飛び上がる技は着地までの見込みを含む
func attack_frames_left() -> int:
	if state != State.ATTACK:
		return 0
	var m := current_move()
	if m == null:
		return 0
	if m.rise_velocity > 0.0:
		if _rise_landing_left >= 0:
			return _rise_landing_left + hitstop
		var air := 0
		if is_on_ground():
			# まだ飛び上がっていない: 飛び上がるまで + 滞空
			air = m.first_active_frame() - state_frame + int(ceil(2.0 * m.rise_velocity / JUMP_GRAVITY * 60.0))
		else:
			# 落ちるまでの見込み
			var g := JUMP_GRAVITY if _jumping else GRAVITY
			var h := ground_y - position.y
			var vy := velocity.y
			air = int(ceil((vy + sqrt(vy * vy + 2.0 * g * h)) / g * 60.0))
		return air + m.landing_recovery + hitstop
	return m.total_frames() - state_frame + hitstop


## 今、空中攻撃に対して無敵か(対空技の出始めなど)
func is_air_invulnerable() -> bool:
	if state != State.ATTACK:
		return false
	var m := current_move()
	return m != null and m.is_air_invulnerable_at(state_frame)


func get_attack_data() -> MoveData:
	return current_move()


## m を省くと今の技。相打ちで技が消えたあとでも、m を渡せば攻撃判定が分かる
func get_hitbox(m: MoveData = null) -> Rect2:
	var r := _local_hitbox(m if m != null else current_move())
	r.position += position
	return r


## 体のやられ判定と、攻撃中に伸ばした腕や足のやられ判定。攻撃はこのどれかに当たればヒットする。
## 投げ(limbs = false)は体だけを見る
func get_hurtboxes(limbs := true) -> Array[Rect2]:
	var boxes: Array[Rect2] = [get_hurtbox()]
	if limbs and _has_limb_hurtbox():
		var arm := _local_arm(current_move())
		boxes.append(Rect2(arm.position + position, arm.size))
	return boxes


## hitbox に触れているやられ判定(触れていなければ大きさ 0)。複数に触れていれば重なりの大きい方
func touched_hurtbox(hitbox: Rect2, limbs := true) -> Rect2:
	var best := Rect2()
	var best_area := 0.0
	for box: Rect2 in get_hurtboxes(limbs):
		var area := hitbox.intersection(box).get_area()
		if area > best_area:
			best_area = area
			best = box
	return best


## 伸ばした腕や足にやられ判定があるか(攻撃判定が出てから技が終わるまで。出始めには無い)
func _has_limb_hurtbox() -> bool:
	if state != State.ATTACK:
		return false
	var m := current_move()
	return m != null and m.limb_hurtbox and not m.projectile and state_frame >= m.first_active_frame()


## 攻撃の腕や足の形(体からの相対)。判定が出ている間は攻撃判定の先まで伸び、硬直中は少し引く
func _local_arm(m: MoveData) -> Rect2:
	var hb := _local_hitbox(m)
	var far := m.hitbox_offset.x + m.hitbox_size.x / 2.0
	var extent := 0.3
	if state_frame > m.last_active_frame():
		extent = 0.6
	elif state_frame >= m.first_active_frame():
		extent = 1.0
	# 投げは判定通りの形(判定が出ている間は攻撃判定とぴったり同じ。前後は手前に引いた形)
	if current_attack == "throw":
		var w := m.hitbox_size.x * extent
		var near := m.hitbox_offset.x - m.hitbox_size.x / 2.0
		return Rect2(Vector2(near if facing > 0 else -near - w, hb.position.y), Vector2(w, hb.size.y))
	var reach := 20.0 + (far - 20.0) * extent
	# めくり判定のある技は、後ろにも足を伸ばす
	var back := maxf(m.hitbox_size.x / 2.0 - m.hitbox_offset.x, 0.0) * extent
	return Rect2(Vector2(-back if facing > 0 else -reach, hb.position.y), Vector2(reach + back, hb.size.y))


## やられ判定の表示(F1)
func _draw_hurtboxes() -> void:
	for box: Rect2 in get_hurtboxes():
		draw_rect(Rect2(box.position - position, box.size), Color(0, 1, 0, 0.8), false, 2.0)


func get_hurtbox() -> Rect2:
	var box := _local_hurtbox()
	return Rect2(box.position + position, box.size)


func _local_hurtbox() -> Rect2:
	# 膝崩れでは、見た目と一緒に低くなっていく
	if crumple_frames > 0 and state == State.HITSTUN:
		var top := lerpf(HURTBOX.position.y, CROUCH_HURTBOX.position.y, _crumple_ratio())
		return Rect2(HURTBOX.position.x, top, HURTBOX.size.x, -top)
	return CROUCH_HURTBOX if crouched else HURTBOX


## この攻撃を受けうる状態か。
## 崩し(ground_only)は空中・踏み込み中・のけぞり中・ガード硬直中・投げ抜け中の相手には当たらない。
## from_air は攻撃した側が空中にいるか(空中攻撃への無敵の判定に使う)。
func can_be_hit_by(move: MoveData, from_air := false) -> bool:
	# KO・ダウン中・起き上がり中は無敵
	if state == State.KO or state == State.DOWN or state == State.WAKEUP:
		return false
	if from_air and is_air_invulnerable():
		return false
	if _throw_invuln > 0 and move.guard == "unblockable":
		return false
	if move.ground_only:
		if not is_on_ground() or state in [State.PREJUMP, State.HITSTUN, State.BLOCKSTUN, State.GRABBED, State.TECH]:
			return false
	return true


## ヒットストップ/ガードストップをかける。shake は攻撃を受けた側の揺れ幅(px)。
func apply_stop(frames: int, shake := 0.0) -> void:
	if frames <= 0:
		return
	if frames >= hitstop:
		_shake = shake
	hitstop = maxi(hitstop, frames)


## 自分の攻撃が相手に当たった(ガードされた)ときに main.gd から呼ばれる
func on_attack_contact() -> void:
	attack_has_hit = true
	cancel_window = CANCEL_WINDOW


func add_meter(amount: float) -> void:
	meter = clampf(meter + amount, 0.0, METER_BAR * METER_BARS)


## 今のガード耐久値の最大値(残っている区切りの分)
func guard_max() -> int:
	return guard_segments * GUARD_SEGMENT_SIZE


func _regen_guard() -> void:
	if _guard_regen_wait > 0:
		_guard_regen_wait -= 1
	elif state != State.BLOCKSTUN:
		guard_value = mini(guard_value + GUARD_REGEN_PER_FRAME, guard_max())


## 崩しで掴まれた(投げ抜けの猶予中)。main.gd から呼ばれる
func grabbed() -> void:
	current_attack = ""
	cancel_window = 0
	crouched = false
	velocity = Vector2.ZERO
	_set_state(State.GRABBED)
	queue_redraw()


## 投げ抜けした(崩し同士の相打ちも含む)。push_dir の向きに離れ、少しの間動けない。
func throw_tech(push_dir: int) -> void:
	current_attack = ""
	cancel_window = 0
	crouched = false
	hitstop = 0
	_shake = 0.0
	_buffer.erase("throw")
	_set_state(State.TECH)
	stun_frames = TECH_RECOVERY
	velocity = Vector2(push_dir * TECH_PUSH, 0.0)
	queue_redraw()


## 攻撃を受ける。ガードしたら true を返す。damage はコンボ補正をかけたダメージ(-1 なら技のダメージ)。
## punish ならパニッシュ(硬直中に食らった)で、技に設定された特別なやられになる。
func take_hit(move: MoveData, from_dir: int, damage := -1, punish := false) -> bool:
	if state == State.KO:
		return false
	var crushed := false
	if is_blocking(move.guard):
		guard_value -= move.get_guard_damage()
		_guard_regen_wait = GUARD_REGEN_DELAY
		if guard_value <= 0:
			# ガードブレイク: ガードできずに長くのけぞる。耐久値は全回復するが区切りを1つ失う
			crushed = true
			guard_segments = maxi(guard_segments - 1, 1)
			guard_value = guard_max()
	if is_blocking(move.guard) and not crushed:
		crouched = _input_down()
		_set_state(State.BLOCKSTUN)
		stun_frames = move.blockstun
		var push := move.block_knockback
		if push < 0.0:
			push = move.knockback * BLOCK_PUSH_SCALE[move.strength]
		velocity.x = from_dir * push
		queue_redraw()
		return true
	_jumping = false
	crumple_frames = 0
	# ガードブレイクした攻撃はダメージ無し(のけぞりだけ)
	if not crushed:
		health = maxi(health - (move.damage if damage < 0 else damage), 0)
		health_changed.emit(health, max_health)
	current_attack = ""
	cancel_window = 0
	if health == 0 and not no_ko:
		crouched = false
		_set_state(State.KO)
		velocity = Vector2(from_dir * 450.0, -650.0)
	elif crushed:
		crouched = false
		_set_state(State.HITSTUN)
		stun_frames = GUARD_CRUSH_STUN
		velocity.x = from_dir * move.knockback * 0.7
	else:
		_set_state(State.HITSTUN)
		stun_frames = move.hitstun
		velocity.x = from_dir * move.knockback
		if not is_on_ground():
			# 空中で食らったら着地でダウン
			knockdown_pending = true
			velocity.y = -400.0
		elif move.knockdown:
			knockdown_pending = true
			crouched = false
			velocity.y = KNOCKDOWN_LAUNCH
		if move.hard_knockdown and knockdown_pending:
			wakeup_locked = true
		if punish:
			_apply_punish_reaction(move, from_dir)
	if crushed:
		guard_crushed.emit(self)
	queue_redraw()
	return false


## パニッシュの特別なやられ(MoveData の Punish の設定)。普段のやられを上書きする
func _apply_punish_reaction(move: MoveData, from_dir: int) -> void:
	if move.punish_no_roll:
		wakeup_locked = true
	if move.punish_knockback >= 0.0:
		velocity.x = from_dir * move.punish_knockback
	match move.punish_reaction:
		MoveData.PunishReaction.CRUMPLE:
			if is_on_ground():
				crouched = false
				knockdown_pending = false
				velocity.y = 0.0
				stun_frames = move.punish_stun
				crumple_frames = move.punish_stun
		MoveData.PunishReaction.LAUNCH:
			crouched = false
			knockdown_pending = true
			velocity.y = -move.punish_launch
		MoveData.PunishReaction.BLOWBACK:
			crouched = false
			knockdown_pending = true
			velocity.y = KNOCKDOWN_LAUNCH
			if move.punish_knockback < 0.0:
				velocity.x = from_dir * move.knockback * 2.0


## 膝崩れの進み具合(0 = 立っている、1 = 崩れ切った)
func _crumple_ratio() -> float:
	if crumple_frames <= 0 or state != State.HITSTUN:
		return 0.0
	return clampf(1.0 - float(stun_frames) / crumple_frames, 0.0, 1.0)


## 地上を突進している(前に進む必殺技・超必殺技で、飛び上がらない技の、攻撃判定が終わるまで)。
## 前に進む通常技には突進の見た目を付けない
func _is_rushing() -> bool:
	if state != State.ATTACK or not (current_attack.begins_with("special") or current_attack.begins_with("super")):
		return false
	var m := current_move()
	return m != null and m.advance_speed > 0.0 and m.rise_velocity <= 0.0 and state_frame <= m.last_active_frame() and is_on_ground()


## 突進の見た目: 前傾した体、前に突き出した肩、後ろの残像と風の線
func _draw_rush(col: Color) -> void:
	var m := current_move()
	var f := float(facing)
	# 出始めは低く構え、判定が出ると一番前に倒れ込む
	var lean := 0.6 if state_frame < m.first_active_frame() else 1.0
	var top_x := f * 34.0 * lean
	var body_pts := PackedVector2Array([
		Vector2(-30, 0), Vector2(30, 0),
		Vector2(30 + top_x, -118), Vector2(-30 + top_x, -118),
	])
	# 残像(後ろに3つ、だんだん薄く)と風の線は、進んでいる間だけ
	var moving := m.is_advancing_at(state_frame)
	for k: int in range(3 if moving else 0, 0, -1):
		var back := -f * (26.0 * k)
		var ghost := PackedVector2Array()
		for pt in body_pts:
			ghost.append(pt + Vector2(back, 0))
		draw_colored_polygon(ghost, Color(body_color, 0.14 * (4 - k) / 3.0))
	# 風の線
	for i in (4 if moving else 0):
		var y := -24.0 - i * 26.0
		var length := 50.0 + 18.0 * ((state_frame + i * 3) % 4)
		var x0 := -f * (40.0 + 12.0 * (i % 2))
		draw_line(Vector2(x0, y), Vector2(x0 - f * length, y), Color(1, 1, 1, 0.45), 3.0)
	# 体と頭(頭は前に下げる)
	draw_colored_polygon(body_pts, col)
	var head := Vector2(top_x + f * 4.0, -142)
	draw_circle(head, 22, col)
	draw_circle(head + Vector2(10 * f, -4), 4, Color.BLACK)
	# 前に突き出した肩(攻撃判定の高さ)
	var hb := _local_hitbox(m)
	var shoulder_len := (24.0 if state_frame < m.first_active_frame() else 44.0)
	var front := f * (30.0 + top_x * f * 0.6)
	var shoulder := Rect2(Vector2(minf(front, front + f * shoulder_len), hb.position.y), Vector2(shoulder_len, hb.size.y))
	draw_rect(shoulder, col.darkened(0.25))
	if state_frame >= m.first_active_frame():
		# 当たる部分を光らせる
		draw_rect(shoulder.grow(3), Color(1.0, 0.9, 0.5, 0.7), false, 3.0)


func _local_hitbox(m: MoveData) -> Rect2:
	var center := Vector2(m.hitbox_offset.x * facing, m.hitbox_offset.y)
	return Rect2(center - m.hitbox_size / 2.0, m.hitbox_size)


# --- 描画(仮の図形。後でスプライトに差し替える) ---

func _draw() -> void:
	# ストップ中は左右に小刻みに揺らす
	if hitstop > 0 and _shake > 0.0:
		draw_set_transform(Vector2(_shake if hitstop % 2 == 0 else -_shake, 0.0))
	var col := body_color
	match state:
		State.HITSTUN:
			col = Color.WHITE if posmod(state_frame, 6) < 3 else body_color
		State.BLOCKSTUN:
			col = body_color.lightened(0.35)
		State.KO:
			col = body_color.darkened(0.45)
		State.GRABBED:
			col = body_color.lerp(Color(0.75, 0.3, 1.0), 0.5)
		State.TECH:
			col = body_color.lightened(0.5)
		State.PARRY:
			# 受付中は明るく、空振りの硬直中はくすませる
			col = body_color.lightened(0.45) if is_parrying() else body_color.lerp(Color(0.35, 0.35, 0.4), 0.6)

	# 影
	var ground_local := ground_y - position.y
	draw_rect(Rect2(-40, ground_local - 4, 80, 8), Color(0, 0, 0, 0.25))

	if (state == State.KO or state == State.DOWN) and is_on_ground():
		draw_rect(Rect2(-70, -40, 140, 40), col)
		draw_circle(Vector2(-facing * 90, -22), 22, col)
		return

	# 起き上がり: 寝た姿勢からしゃがみ姿勢へ。無敵なので点滅させる
	if state == State.WAKEUP:
		var t := float(state_frame) / WAKEUP_FRAMES
		var h := lerpf(40.0, 90.0, t)
		var w := lerpf(110.0, 64.0, t)
		var c := Color(col, 0.55 if posmod(state_frame, 4) < 2 else 0.9)
		draw_rect(Rect2(-w / 2.0, -h, w, h), c)
		draw_circle(Vector2(lerpf(-facing * 70.0, 0.0, t), -h - 20.0 * t), 22, c)
		return

	# ステップの踏み出し: 動いてきた側に残像を残す(前ステップは後ろ、バックステップは前)
	# 前ステップは溜めのあと、大きく動き出してから残像を出す
	var step_move := DASH_TRAIL_FRAMES if state == State.DASH else BACKSTEP_MOVE_FRAMES
	var step_frame := state_frame - (DASH_WINDUP if state == State.DASH else 0)
	if (state == State.DASH or state == State.BACKSTEP) and step_frame >= 0 and step_frame < step_move:
		var fade := 1.0 - float(step_frame) / step_move
		var trail := -facing if state == State.DASH else facing
		for k in 2:
			var offset := trail * (24.0 + 22.0 * k)
			draw_rect(Rect2(offset - 30, -140, 60, 140), Color(body_color, 0.28 * fade / (k + 1)))

	# 突進技: 前に倒れ込んだ姿勢で肩からぶつかる。後ろに残像と風の線を出す
	if _is_rushing():
		_draw_rush(col)
		if show_hitboxes:
			_draw_hurtboxes()
			if is_hitbox_active():
				draw_rect(_local_hitbox(current_move()), Color(1, 0, 0, 0.9), false, 2.0)
		return

	# 体と頭(踏み込み中は少し縮む)
	var body := Rect2(-30, -140, 60, 140)
	if crouched:
		body = Rect2(-32, -90, 64, 90)
	elif state == State.PREJUMP:
		body = Rect2(-34, -118, 68, 118)
	elif crumple_frames > 0 and state == State.HITSTUN:
		var h := lerpf(140.0, 70.0, _crumple_ratio())
		body = Rect2(-30, -h, 60, h)
	draw_rect(body, col)
	draw_circle(Vector2(0, body.position.y - 20), 22, col)
	draw_circle(Vector2(10 * facing, body.position.y - 24), 4, Color.BLACK)

	# 当身の受付中: 水色の太い縁取りと、前に構えた光の弧
	if is_parrying():
		draw_rect(body.grow(6), Color(0.5, 1.0, 1.0, 0.95), false, 5.0)
		var center := Vector2(facing * 38.0, body.position.y + body.size.y * 0.45)
		# 前向きの半円(右向きなら上→右→下、左向きなら下→左→上)
		var start := -PI / 2.0 if facing > 0 else PI / 2.0
		draw_arc(center, 48.0, start, start + PI, 24, Color(0.6, 1.0, 1.0, 0.9), 6.0)

	# 空中攻撃への無敵中は金色の縁取り
	if is_air_invulnerable():
		draw_rect(body.grow(4), Color(1.0, 0.85, 0.3, 0.9), false, 3.0)

	# ガード
	if state == State.BLOCKSTUN or (state != State.ATTACK and is_blocking("low" if crouched else "high")):
		var shield_x := 30.0 if facing > 0 else -42.0
		var shield := Rect2(shield_x, -100, 12, 85) if crouched else Rect2(shield_x, -150, 12, 90)
		draw_rect(shield, Color(0.85, 0.95, 1.0, 0.85))

	# 攻撃の腕(しゃがみ攻撃は足)
	var m := current_move()
	if state == State.ATTACK and m != null:
		var arm := _local_arm(m)
		var reach := arm.end.x if facing > 0 else -arm.position.x
		draw_rect(arm, col.darkened(0.25))
		# 飛び道具の溜め
		if m.projectile and state_frame < m.first_active_frame():
			var t := float(state_frame) / maxi(m.first_active_frame(), 1)
			draw_circle(Vector2(facing * reach, m.hitbox_offset.y), 6.0 + 12.0 * t, Color(body_color.lightened(0.5), 0.8))

	# 必殺技キャンセルの発光
	if _cancel_flash > 0:
		var r := 30.0 + (10 - _cancel_flash) * 9.0
		draw_arc(Vector2(0, -100), r, 0.0, TAU, 32, Color(1, 1, 0.6, _cancel_flash / 10.0), 4.0)

	if show_hitboxes:
		_draw_hurtboxes()
		if is_hitbox_active():
			draw_rect(_local_hitbox(m), Color(1, 0, 0, 0.9), false, 2.0)
