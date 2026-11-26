class_name Fighter
extends Node2D
## 格闘ゲームのキャラクター1体。
## 物理・入力・攻撃をフレーム単位(60fps)で処理する。
## 処理順を揃えるため、main.gd が毎物理フレーム tick() を呼ぶ。

signal health_changed(current: int, max_value: int)
## 飛び道具を出すタイミングで発行。main.gd が弾を生成する。
signal projectile_fired(shooter: Fighter, spawn_position: Vector2, direction: int)
## ダウン(またはKO)で地面に倒れた瞬間に発行
signal knocked_down(fighter: Fighter)

enum State { IDLE, WALK, CROUCH, JUMP, ATTACK, HITSTUN, BLOCKSTUN, KO, DOWN, WAKEUP, PREJUMP }

const GRAVITY := 2600.0
const WALK_SPEED := 300.0
const BACK_WALK_SPEED := 230.0
const JUMP_VELOCITY := -950.0
const JUMP_FORWARD_SPEED := 300.0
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

## 攻撃データ。フレーム数は60fps基準。
## startup: 発生まで / active: 判定持続 / recovery: 硬直
## guard: "mid" 立ち・しゃがみどちらでもガード可 / "low" しゃがみガードのみ / "high" 立ちガードのみ
## cancelable: 当たった(ガードされた)後に必殺技でキャンセルできる
## knockdown: 当たると相手を浮かせてダウンさせる(空中の相手に当てた攻撃は常にダウン)
## hitstop: ヒット時に両者が止まるフレーム数 / blockstop: ガード時に両者が止まるフレーム数
const ATTACKS := {
	"light": {
		"startup": 4, "active": 3, "recovery": 9,
		"damage": 60, "hitstun": 15, "blockstun": 9,
		"knockback": 260.0, "hitstop": 7, "blockstop": 4, "guard": "mid",
		"cancelable": true,
		# 高めなので、しゃがんだ相手には当たらない
		"offset": Vector2(60, -125), "size": Vector2(70, 24),
	},
	"heavy": {
		"startup": 10, "active": 4, "recovery": 20,
		"damage": 140, "hitstun": 22, "blockstun": 14,
		"knockback": 480.0, "hitstop": 11, "blockstop": 7, "guard": "mid",
		"cancelable": true,
		"offset": Vector2(70, -90), "size": Vector2(90, 36),
	},
	"crouch_light": {
		"startup": 4, "active": 3, "recovery": 9,
		"damage": 50, "hitstun": 14, "blockstun": 8,
		"knockback": 220.0, "hitstop": 7, "blockstop": 4, "guard": "low",
		"cancelable": true,
		"offset": Vector2(58, -25), "size": Vector2(70, 22),
	},
	"crouch_heavy": {
		"startup": 9, "active": 4, "recovery": 22,
		"damage": 120, "hitstun": 20, "blockstun": 13,
		"knockback": 400.0, "hitstop": 10, "blockstop": 6, "guard": "low",
		"cancelable": true, "knockdown": true,
		"offset": Vector2(75, -15), "size": Vector2(100, 26),
	},
	# 空中攻撃は斜め下に判定が出る。しゃがみガードできない(中段)。
	"air_light": {
		"startup": 5, "active": 6, "recovery": 6,
		"damage": 60, "hitstun": 15, "blockstun": 9,
		"knockback": 240.0, "hitstop": 7, "blockstop": 4, "guard": "high",
		"offset": Vector2(45, -30), "size": Vector2(60, 40),
	},
	"air_heavy": {
		"startup": 8, "active": 6, "recovery": 10,
		"damage": 130, "hitstun": 20, "blockstun": 13,
		"knockback": 380.0, "hitstop": 10, "blockstop": 6, "guard": "high",
		"offset": Vector2(55, -10), "size": Vector2(80, 50),
	},
	# 崩し: リーチが短いガード不能攻撃(投げの代わり)。
	# 地上で、のけぞり・ガード硬直中でない相手にだけ当たる。外すと隙が大きい。
	"guard_break": {
		"startup": 7, "active": 2, "recovery": 25,
		"damage": 100, "hitstun": 24, "blockstun": 0,
		"knockback": 380.0, "hitstop": 12, "blockstop": 0, "guard": "unblockable",
		"ground_only": true, "knockdown": true,
		"offset": Vector2(45, -100), "size": Vector2(36, 70),
	},
	# 必殺技: 飛び道具。startup 経過時に弾を発射する(本体に攻撃判定はない)。
	# offset/size は腕の描画用。
	"special": {
		"startup": 12, "active": 0, "recovery": 28, "projectile": true,
		"offset": Vector2(45, -110), "size": Vector2(30, 30),
	},
}

## ダウン: 倒れている時間と起き上がりにかかる時間(どちらも無敵)
const DOWN_FRAMES := 40
const WAKEUP_FRAMES := 16
## ダウン攻撃で浮く高さ(初速)
const KNOCKDOWN_LAUNCH := -450.0

## 必殺技キャンセル: 攻撃が当たってから(ガードされてから)キャンセルできるフレーム数
const CANCEL_WINDOW := 14
## 必殺技ボタンの先行入力を受け付けるフレーム数(ヒットストップ中の入力も拾う)
const SPECIAL_BUFFER := 8

## 飛び道具の発射位置(足元からの相対)
const PROJECTILE_SPAWN := Vector2(70, -110)

## F1キーで当たり判定を表示する
static var show_hitboxes := false

@export var player_id := 1
@export var body_color := Color(0.3, 0.55, 0.95)
@export var max_health := 1000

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
## 攻撃を出すたびに増える番号(CPU が「同じ攻撃に二度反応しない」ために使う)
var attack_serial := 0
## 0より大きい間は必殺技キャンセルできる(on_attack_contact で開く)
var cancel_window := 0

var _special_buffer := 0
var _cancel_flash := 0

var ground_y := 600.0
var stage_left := 0.0
var stage_right := 1280.0

var _prefix := ""


func _ready() -> void:
	_prefix = "p%d_" % player_id
	health = max_health


func reset(start_position: Vector2, start_facing: int) -> void:
	position = start_position
	velocity = Vector2.ZERO
	facing = start_facing
	health = max_health
	stun_frames = 0
	hitstop = 0
	_shake = 0.0
	current_attack = ""
	attack_has_hit = false
	crouched = false
	cancel_window = 0
	knockdown_pending = false
	_special_buffer = 0
	_cancel_flash = 0
	input_enabled = false
	_set_state(State.IDLE)
	health_changed.emit(health, max_health)
	queue_redraw()


func tick(delta: float) -> void:
	if _just_pressed("special"):
		_special_buffer = SPECIAL_BUFFER
	if hitstop > 0:
		hitstop -= 1
		if hitstop == 0:
			_shake = 0.0
		queue_redraw()
		return
	state_frame += 1
	match state:
		State.IDLE, State.WALK, State.CROUCH:
			_update_ground()
		State.JUMP:
			_update_air()
		State.ATTACK:
			_update_attack()
		State.HITSTUN, State.BLOCKSTUN:
			stun_frames -= 1
			if stun_frames <= 0 and is_on_ground() and not knockdown_pending:
				_to_neutral()
		State.PREJUMP:
			if state_frame >= PREJUMP_FRAMES:
				velocity = Vector2(_input_dir() * JUMP_FORWARD_SPEED, JUMP_VELOCITY)
				_set_state(State.JUMP)
		State.DOWN:
			if state_frame >= DOWN_FRAMES:
				_set_state(State.WAKEUP)
		State.WAKEUP:
			if state_frame >= WAKEUP_FRAMES:
				_to_neutral()
	_apply_physics(delta)
	if state == State.IDLE or state == State.WALK or state == State.CROUCH:
		_face_opponent()
	if _special_buffer > 0:
		_special_buffer -= 1
	if _cancel_flash > 0:
		_cancel_flash -= 1
	queue_redraw()


# --- 状態ごとの更新 ---

func _update_ground() -> void:
	var dir := _input_dir()
	var down := _input_down()
	if _just_pressed("special") and not projectile_active:
		_start_attack("special")
		return
	if _just_pressed("break"):
		_start_attack("guard_break")
		return
	if _just_pressed("light"):
		_start_attack("crouch_light" if down else "light")
		return
	if _just_pressed("heavy"):
		_start_attack("crouch_heavy" if down else "heavy")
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
		velocity.x = dir * (WALK_SPEED if dir == facing else BACK_WALK_SPEED)
		if state != State.WALK:
			_set_state(State.WALK)


func _update_air() -> void:
	if _just_pressed("light"):
		_start_attack("air_light")
	elif _just_pressed("heavy"):
		_start_attack("air_heavy")


func _update_attack() -> void:
	var d: Dictionary = ATTACKS[current_attack]
	if cancel_window > 0:
		cancel_window -= 1
		if d.get("cancelable", false) and _special_buffer > 0 and not projectile_active:
			_special_buffer = 0
			_cancel_flash = 10
			_start_attack("special")
			return
	var total: int = d["startup"] + d["active"] + d["recovery"]
	if d.get("projectile", false) and state_frame == int(d["startup"]) + 1:
		var spawn := position + Vector2(PROJECTILE_SPAWN.x * facing, PROJECTILE_SPAWN.y)
		projectile_fired.emit(self, spawn, facing)
	if state_frame >= total:
		current_attack = ""
		if is_on_ground():
			_to_neutral()
		else:
			_set_state(State.JUMP)


func _start_attack(attack_name: String) -> void:
	current_attack = attack_name
	attack_serial += 1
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
		velocity.y += GRAVITY * delta
	position += velocity * delta
	if position.y >= ground_y:
		position.y = ground_y
		velocity.y = 0.0
		if was_airborne:
			_on_land()
	if is_on_ground() and state in [State.ATTACK, State.HITSTUN, State.BLOCKSTUN, State.KO, State.DOWN]:
		velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
	position.x = clampf(position.x, stage_left, stage_right)


func _on_land() -> void:
	match state:
		State.JUMP, State.ATTACK:
			# 空中攻撃は着地でキャンセル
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

func _input_dir() -> int:
	if not input_enabled:
		return 0
	if cpu:
		return cpu.dir
	return int(signf(Input.get_axis(_prefix + "left", _prefix + "right")))


func _input_down() -> bool:
	if not input_enabled:
		return false
	if cpu:
		return cpu.down
	return Input.is_action_pressed(_prefix + "down")


func _input_up() -> bool:
	if not input_enabled:
		return false
	if cpu:
		return cpu.up
	return Input.is_action_pressed(_prefix + "up")


func _just_pressed(action: String) -> bool:
	if not input_enabled:
		return false
	if cpu:
		return cpu.just_pressed(action)
	return Input.is_action_just_pressed(_prefix + action)


# --- 判定(main.gd から使う) ---

func is_on_ground() -> bool:
	return position.y >= ground_y - 0.5


## 相手と逆方向を押していればガード(地上のみ)。
## guard が "low" ならしゃがみガード、"high" なら立ちガードが必要。
func is_blocking(guard := "mid") -> bool:
	if guard == "unblockable":
		return false
	if not is_on_ground():
		return false
	if not state in [State.IDLE, State.WALK, State.CROUCH, State.BLOCKSTUN]:
		return false
	if _input_dir() != -facing:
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
	var d: Dictionary = ATTACKS[current_attack]
	if d.get("projectile", false):
		return false
	var startup: int = d["startup"]
	var active: int = d["active"]
	return state_frame > startup and state_frame <= startup + active


func get_attack_data() -> Dictionary:
	return ATTACKS[current_attack]


func get_hitbox() -> Rect2:
	var r := _local_hitbox(ATTACKS[current_attack])
	r.position += position
	return r


func get_hurtbox() -> Rect2:
	var box := _local_hurtbox()
	return Rect2(box.position + position, box.size)


func _local_hurtbox() -> Rect2:
	return CROUCH_HURTBOX if crouched else HURTBOX


## この攻撃を受けうる状態か。
## 崩し(ground_only)は空中・踏み込み中・のけぞり中・ガード硬直中の相手には当たらない。
func can_be_hit_by(data: Dictionary) -> bool:
	# KO・ダウン中・起き上がり中は無敵
	if state == State.KO or state == State.DOWN or state == State.WAKEUP:
		return false
	if data.get("ground_only", false):
		if not is_on_ground() or state in [State.PREJUMP, State.HITSTUN, State.BLOCKSTUN]:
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


## 攻撃を受ける。ガードしたら true を返す。
func take_hit(data: Dictionary, from_dir: int) -> bool:
	if state == State.KO:
		return false
	var knockback: float = data["knockback"]
	var guard: String = data["guard"]
	if is_blocking(guard):
		crouched = _input_down()
		_set_state(State.BLOCKSTUN)
		stun_frames = data["blockstun"]
		velocity.x = from_dir * knockback * 0.7
		queue_redraw()
		return true
	var damage: int = data["damage"]
	health = maxi(health - damage, 0)
	health_changed.emit(health, max_health)
	current_attack = ""
	cancel_window = 0
	if health == 0:
		crouched = false
		_set_state(State.KO)
		velocity = Vector2(from_dir * 450.0, -650.0)
	else:
		_set_state(State.HITSTUN)
		stun_frames = data["hitstun"]
		velocity.x = from_dir * knockback
		if not is_on_ground():
			# 空中で食らったら着地でダウン
			knockdown_pending = true
			velocity.y = -400.0
		elif data.get("knockdown", false):
			knockdown_pending = true
			crouched = false
			velocity.y = KNOCKDOWN_LAUNCH
	queue_redraw()
	return false


func _local_hitbox(d: Dictionary) -> Rect2:
	var offset: Vector2 = d["offset"]
	var size: Vector2 = d["size"]
	var center := Vector2(offset.x * facing, offset.y)
	return Rect2(center - size / 2.0, size)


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

	# 体と頭(踏み込み中は少し縮む)
	var body := Rect2(-30, -140, 60, 140)
	if crouched:
		body = Rect2(-32, -90, 64, 90)
	elif state == State.PREJUMP:
		body = Rect2(-34, -118, 68, 118)
	draw_rect(body, col)
	draw_circle(Vector2(0, body.position.y - 20), 22, col)
	draw_circle(Vector2(10 * facing, body.position.y - 24), 4, Color.BLACK)

	# ガード
	if state == State.BLOCKSTUN or (state != State.ATTACK and is_blocking("low" if crouched else "high")):
		var shield_x := 30.0 if facing > 0 else -42.0
		var shield := Rect2(shield_x, -100, 12, 85) if crouched else Rect2(shield_x, -150, 12, 90)
		draw_rect(shield, Color(0.85, 0.95, 1.0, 0.85))

	# 攻撃の腕(しゃがみ攻撃は足)
	if state == State.ATTACK and current_attack != "":
		var d: Dictionary = ATTACKS[current_attack]
		var startup: int = d["startup"]
		var active: int = d["active"]
		var hb := _local_hitbox(d)
		var offset: Vector2 = d["offset"]
		var size: Vector2 = d["size"]
		var far := offset.x + size.x / 2.0
		var extent := 0.3
		if state_frame > startup + active:
			extent = 0.6
		elif state_frame > startup:
			extent = 1.0
		var reach := 20.0 + (far - 20.0) * extent
		var arm := Rect2(Vector2(minf(0.0, facing * reach), hb.position.y), Vector2(reach, hb.size.y))
		draw_rect(arm, col.darkened(0.25))
		# 崩しは手を紫に光らせて見分けやすくする
		if current_attack == "guard_break":
			var hand_x := facing * reach
			var glow := 0.5 if state_frame <= startup else 1.0
			draw_circle(Vector2(hand_x, offset.y), 16.0, Color(0.75, 0.3, 1.0, 0.45 * glow))
			draw_circle(Vector2(hand_x, offset.y), 9.0, Color(0.9, 0.6, 1.0, glow))
		# 飛び道具の溜め
		if d.get("projectile", false) and state_frame <= startup:
			var t := float(state_frame) / startup
			draw_circle(Vector2(facing * reach, offset.y), 6.0 + 12.0 * t, Color(body_color.lightened(0.5), 0.8))

	# 必殺技キャンセルの発光
	if _cancel_flash > 0:
		var r := 30.0 + (10 - _cancel_flash) * 9.0
		draw_arc(Vector2(0, -100), r, 0.0, TAU, 32, Color(1, 1, 0.6, _cancel_flash / 10.0), 4.0)

	if show_hitboxes:
		draw_rect(_local_hurtbox(), Color(0, 1, 0, 0.8), false, 2.0)
		if is_hitbox_active():
			draw_rect(_local_hitbox(ATTACKS[current_attack]), Color(1, 0, 0, 0.9), false, 2.0)
