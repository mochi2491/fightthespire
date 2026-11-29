extends Node2D
## 試合の進行(ラウンド・タイマー・勝敗)と、キャラ同士の当たり判定・押し合いを管理する。

enum Phase { INTRO, FIGHT, ROUND_END, MATCH_END }

## ステージ: キャラの中心が動ける範囲(幅 1300)。画面より広いので、カメラが2人を追う
const STAGE_LEFT := -10.0
const STAGE_RIGHT := 1290.0
## ステージの端の壁から、背景を描く端までの余白
const STAGE_EDGE := 40.0
## カメラ: 固定ズーム(キャラを大きく見せる)。横だけ2人の真ん中を追い、縦は動かない
const CAMERA_ZOOM := 1.25
const VIEW_WIDTH := 1280.0 / CAMERA_ZOOM
const VIEW_HEIGHT := 720.0 / CAMERA_ZOOM
## カメラの縦の位置(地面が画面の下の方に来るように)
const CAMERA_Y := GROUND_Y + 76.0 - VIEW_HEIGHT / 2.0
## 画面の端から、キャラの中心が近づける距離。2人はこれ以上離れられない(画面端が壁になる)
const SCREEN_MARGIN := 40.0
const GROUND_Y := 600.0
const START_X := [440.0, 840.0]
const ROUND_TIME := 99
const WINS_NEEDED := 2
## ヒットストップ/ガードストップ中に攻撃を受けた側が揺れる幅(px)
const HIT_SHAKE := 5.0
const BLOCK_SHAKE := 2.0

## 画面のゆれ(px と フレーム数)。ヒットはヒットストップに比例して強くなる。
const SCREEN_SHAKE_HIT_PER_STOP := 0.6
const SCREEN_SHAKE_BLOCK := 2.0
## ガードさせたときの画面のゆれ。技の強さ(弱 / 中 / 強 / 必殺技)ごと
const SCREEN_SHAKE_BLOCK_BY_STRENGTH := [2.0, 5.0, 8.0, 2.0]
const SCREEN_SHAKE_DOWN := 9.0
const SCREEN_SHAKE_KO := 14.0

## キー配置(physical_keycode なので日本語キーボードでも位置で決まる)
## ボタンの名前: L = light / M = medium / H = heavy / LS = special / HS = system2 / Sy = system1(コードの中の名前)。
## 上の段(U I O)に L・M・H、その下の段(J K L)に LS・HS・Sy を並べる。
const KEYMAP := {
	"p1_left": [KEY_A],
	"p1_right": [KEY_D],
	"p1_up": [KEY_W],
	"p1_down": [KEY_S],
	"p1_light": [KEY_U],
	"p1_medium": [KEY_I],
	"p1_heavy": [KEY_O],
	"p1_system1": [KEY_L],
	"p1_system2": [KEY_K],
	"p1_special": [KEY_J],
}

@onready var p1: Fighter = $Fighters/P1
@onready var p2: Fighter = $Fighters/P2
@onready var hud: Hud = $HUDLayer/HUD
@onready var projectile_layer: Node2D = $Projectiles
@onready var camera: Camera2D = $Camera

var _shake_strength := 0.0
var _shake_frames := 0
var _shake_total := 1
var _shake_rng := RandomNumberGenerator.new()

var projectiles: Array[Projectile] = []
var hit_effects: HitEffects

var phase := Phase.INTRO
var phase_frame := 0
var round_number := 1
var wins := [0, 0]
var time_left := ROUND_TIME
var _time_frames := 0
var message := ""
var sub_message := ""

## コンボ表示の残り時間(コンボが途切れてから消えるまで)
const COMBO_LINGER := 60
## コンボ情報。添字は攻撃側(0: P1, 1: P2)。
var combo_hits := [0, 0]
## コンボ補正。始動補正(1発目の技の starter_scale)とヒット数の補正をかけ算する
## 2発目から1発ごとに減らす割合
const COMBO_SCALE_STEP := 0.1
## ヒット数の補正の下限
const COMBO_SCALE_MIN := 0.3
## 反応で当てた始動(PUNISH・地上から空中の相手に当てた)は始動補正に足す(%)
const REACTION_STARTER_BONUS := 10
## 超必殺技(ゲージを使う技)にかかる補正の下限
const SUPER_SCALE_MIN := 0.5
## 今のコンボの始動補正(反応始動の上乗せ込み、1.0 = 100%)
var combo_starter := [1.0, 1.0]
## 最後に当てた攻撃にかかった補正(トレーニングで表示する)
var combo_scale := [1.0, 1.0]
var combo_damage := [0, 0]
var combo_timer := [0, 0]

## 技の結果を伝える文字(例: ANTI-AIR)。HUD が表示する。
const FEEDBACK_FRAMES := 50
var feedback_text := ""
var feedback_position := Vector2.ZERO
var feedback_color := Color.WHITE
var feedback_timer := 0

# --- トレーニングモード(F3 で切り替え。設定は Tab のメニューで変える) ---
var training := false
## 2P(ダミー)の動き。CPU は対戦用の CPU。
const DUMMY_MODES := ["Stand", "Crouch", "Jump", "CPU"]
const DUMMY_MODE_NAMES := ["立ち", "しゃがみ", "ジャンプし続ける", "CPU"]
const DUMMY_GUARD_NAMES := ["しない", "全部ガード", "1発目を食らったらガード", "ランダム"]
const RESET_POSITION_NAMES := ["真ん中", "左の画面端", "右の画面端"]
var dummy_mode := 0
var dummy_guard := 0
var dummy_after_block := 0
var dummy_on_wakeup := 0
var dummy_wakeup_dir := 0
var loop_playback := false
var show_frame_meter := true
## 位置リセットで置く場所(0 真ん中 / 1 左端 / 2 右端)
var reset_position := 0

# トレーニングメニュー(Tab で開閉。開いている間はゲームが止まる)
enum MenuItem { DUMMY, GUARD, AFTER_BLOCK, WAKEUP, WAKEUP_DIR, RECORD, PLAY, LOOP, METER, HITBOXES, RESET, QUIT }
var menu_open := false
var menu_index := 0

## 録画した入力(TrainingDummy.recording と同じ形)
var recording: Array = []
## 録画中なら録画している RecordPad
var recorder: RecordPad = null
## 再生のために、ダミーの動きが CPU でも一時的に TrainingDummy にしている
var _playback_forced := false

# フレームメーター: 1フレームごとの状態を色で並べる。何かが起きてから両者が動けるようになるまでを1区切りで残す
enum Meter { FREE, AIR, STARTUP, ACTIVE, RECOVERY, HITSTUN, BLOCKSTUN, MOVE, PARRY, DOWN, THROWN }
## 表示できる長さ(フレーム)
const FRAME_METER_MAX := 170
## 両者が動ける状態がこのフレーム数続いたら、区切りを終える(これより短い隙間は同じ区切りに入る)
const FRAME_METER_GAP := 20
var frame_meter := [[], []]
var _meter_live := false
var _meter_idle := 0
## 動ける状態がこのフレーム数続いたら体力を全回復する
const TRAINING_REFILL_FRAMES := 40
var _refill_count := [0, 0]
## 有利フレームの計測(攻撃が当たった/ガードされた瞬間から、両者が動けるようになるまで)
var _fa_active := false
var _fa_attacker: Fighter
var _fa_defender: Fighter
var _fa_frame := 0
var _fa_attacker_free := -1
var _fa_defender_free := -1
var _fa_move := ""
var _fa_blocked := false
var _fa_tech := false
## 当たったフレーム自身は数えない(そのフレームの「動けた」は当たる前のもの)
var _fa_skip := false
## 表示用の結果(例: "P1 stand_light  GUARD  -3F")。advantage は正なら攻撃側有利。
var frame_result := ""

# 投げ抜けの猶予中の崩し(_throw_attacker が null なら無し)
var _throw_attacker: Fighter = null
var _throw_defender: Fighter = null
var _throw_data: MoveData = null
var _throw_frames := 0
## 掴んだとき、相手が技の硬直中か当身中(受付中も)だった。抜けられなければ PUNISH になる
var _throw_punish := false
## 暗転(当身で打撃を取ったとき・超必殺技を出したとき)の残りフレーム。暗転中は弾とタイマーが止まる
var screen_freeze := 0

# --- 効果音(仮) ---
## 同時に鳴らせる数
const SE_VOICES := 8
## 技の強さ(弱 / 中 / 強 / 必殺技)ごとのヒット音とガード音。必殺技は今は強と同じ音
const SE_HIT := ["res://assets/se/hit_light.wav", "res://assets/se/hit_medium.wav", "res://assets/se/hit_heavy.wav", "res://assets/se/hit_heavy.wav"]
## ガード音は1つの音(Audacity で作ったもの)を、強さごとに音の高さと音量を変えて鳴らす
const SE_GUARD := "res://assets/se/guard.wav"
const SE_GUARD_PITCH := [1.15, 1.0, 0.88, 0.88]
const SE_GUARD_DB := [-4.0, 0.0, 2.0, 2.0]
var _se_hit: Array[AudioStream] = []
var _se_guard: AudioStream
var _se_players: Array[AudioStreamPlayer] = []
var _se_next := 0
## このフレームの当たり判定の前に、硬直中だったか(相打ちで先に当たった側の状態が変わる前に取っておく)
var _in_recovery := {}
var frame_advantage := 0


func _ready() -> void:
	camera.zoom = Vector2(CAMERA_ZOOM, CAMERA_ZOOM)
	# ヒットエフェクトはキャラより手前に描く
	hit_effects = HitEffects.new()
	hit_effects.z_index = 10
	add_child(hit_effects)
	_setup_input()
	p1.opponent = p2
	p2.opponent = p1
	for f: Fighter in [p1, p2]:
		f.ground_y = GROUND_Y
		f.stage_left = STAGE_LEFT
		f.stage_right = STAGE_RIGHT
		f.projectile_fired.connect(_on_projectile_fired)
		f.knocked_down.connect(_on_knocked_down)
		f.guard_crushed.connect(_on_guard_crushed)
		f.super_started.connect(_on_super_started)
	hud.main = self
	_setup_se()
	_set_match_cpu()
	_start_round()


func _setup_input() -> void:
	for action: String in KEYMAP:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key: Key in KEYMAP[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_F1:
				Fighter.show_hitboxes = not Fighter.show_hitboxes
			KEY_F3:
				set_training(not training)
			KEY_F4:
				if training and not menu_open:
					reset_training_positions()
			KEY_TAB:
				if training:
					_toggle_menu()
			KEY_ESCAPE:
				get_tree().quit()


func _physics_process(delta: float) -> void:
	if training and menu_open:
		_update_menu()
		hud.queue_redraw()
		return
	phase_frame += 1
	# トレーニング中はラウンドもタイマーも進めない
	match phase if not training else -1:
		Phase.INTRO:
			message = "ROUND %d" % round_number if phase_frame < 60 else "FIGHT!"
			if phase_frame >= 90:
				_set_phase(Phase.FIGHT)
		Phase.FIGHT:
			_time_frames += 1 if screen_freeze == 0 else 0
			if _time_frames >= 60:
				_time_frames = 0
				time_left -= 1
				if time_left <= 0:
					_end_round(true)
		Phase.ROUND_END:
			if phase_frame >= 150:
				if wins[0] >= WINS_NEEDED or wins[1] >= WINS_NEEDED:
					_set_phase(Phase.MATCH_END)
				else:
					round_number += 1
					_start_round()
		Phase.MATCH_END:
			if Input.is_action_just_pressed("ui_accept"):
				wins = [0, 0]
				round_number = 1
				_start_round()

	for f: Fighter in [p1, p2]:
		if f.cpu:
			f.cpu.update(projectiles)
	p1.tick(delta)
	p2.tick(delta)
	if screen_freeze == 0:
		for proj in projectiles:
			proj.tick(delta)
	else:
		screen_freeze -= 1
		queue_redraw()
	_resolve_push()
	_update_camera()
	if phase == Phase.FIGHT:
		_check_hits()
	_cleanup_projectiles()
	hit_effects.tick()
	_update_combo_timers()
	if training:
		_update_training()
	_update_screen_shake()
	if feedback_timer > 0:
		feedback_timer -= 1
	hud.queue_redraw()


func _set_phase(new_phase: Phase) -> void:
	phase = new_phase
	phase_frame = 0
	match phase:
		Phase.INTRO:
			sub_message = ""
		Phase.FIGHT:
			message = ""
			p1.input_enabled = true
			p2.input_enabled = true
		Phase.MATCH_END:
			message = "P%d WINS!" % (1 if wins[0] > wins[1] else 2)
			sub_message = "Press ENTER to rematch"


## 2P を CPU にする/人間に戻す(F2)
## 2P は人が操作しない。対戦では常に CPU が動かす
func _set_match_cpu() -> void:
	p2.cpu = CpuController.new(p2)


func _start_round() -> void:
	_clear_projectiles()
	_clear_throw()
	hit_effects.clear()
	screen_freeze = 0
	combo_hits = [0, 0]
	combo_damage = [0, 0]
	combo_timer = [0, 0]
	_shake_frames = 0
	camera.offset = Vector2.ZERO
	feedback_timer = 0
	p1.reset(Vector2(START_X[0], GROUND_Y), 1)
	p2.reset(Vector2(START_X[1], GROUND_Y), -1)
	# ゲージはラウンドをまたいで持ち越し、試合の最初だけ 0 にする
	if round_number == 1:
		p1.meter = 0.0
		p2.meter = 0.0
	for f: Fighter in [p1, p2]:
		if f.cpu:
			f.cpu.reset()
	time_left = ROUND_TIME
	_time_frames = 0
	_update_camera()
	_set_phase(Phase.INTRO)


func _end_round(time_up: bool) -> void:
	p1.input_enabled = false
	p2.input_enabled = false
	var winner := -1
	if p1.health > p2.health:
		winner = 0
	elif p2.health > p1.health:
		winner = 1
	if winner >= 0:
		wins[winner] += 1
	message = "TIME UP" if time_up else "K.O."
	sub_message = "DRAW" if winner < 0 else "P%d WINS" % (winner + 1)
	_set_phase(Phase.ROUND_END)


## 両者の攻撃判定を先に調べてから適用する(相打ちに対応)。
## 相打ちでは技の強さ(MoveData.strength)が強い方だけが当たる。同じ強さなら両方当たる。
func _check_hits() -> void:
	_in_recovery = {p1: p1.is_in_recovery(), p2: p2.is_in_recovery()}
	_update_throw()
	var hit_p2 := _hits(p1, p2)
	var hit_p1 := _hits(p2, p1)
	# 相打ちでは先に適用した側の攻撃データが消えるので、両方先に取っておく
	var data_p1: MoveData = p1.get_attack_data() if hit_p2 else null
	var data_p2: MoveData = p2.get_attack_data() if hit_p1 else null
	# 当身: 取ったら攻撃は当たらない(相打ちの強さより先に判定する)
	if hit_p2 and _can_parry(p2, p1, data_p1):
		_parry(p1, p2)
		hit_p2 = false
	if hit_p1 and _can_parry(p1, p2, data_p2):
		_parry(p2, p1)
		hit_p1 = false
	if hit_p2 and hit_p1:
		if data_p1.strength > data_p2.strength:
			hit_p1 = false
		elif data_p2.strength > data_p1.strength:
			hit_p2 = false
	if hit_p2 and hit_p1 and _is_throw(data_p1) and _is_throw(data_p2):
		# 崩し同士が同時に当たったら、両方とも投げ抜け
		p1.on_attack_contact()
		p2.on_attack_contact()
		_tech(p1, p2, data_p1)
	elif hit_p2 and hit_p1:
		# 打撃との相打ちでは崩しも投げ抜けの猶予なしでそのまま当たる
		_apply_hit(p1, p2, data_p1)
		_apply_hit(p2, p1, data_p2)
	elif hit_p2:
		_connect(p1, p2, data_p1)
	elif hit_p1:
		_connect(p2, p1, data_p2)
	_check_projectile_hits()
	if not training and (p1.health == 0 or p2.health == 0):
		_end_round(false)


## 当身で取れるか: 取れる時間内で、投げ(ガード不能)でも空中攻撃でもない
func _can_parry(defender: Fighter, attacker: Fighter, data: MoveData) -> bool:
	return defender.is_parrying() and data.guard != "unblockable" and not attacker.attacks_from_air()


## 当身で打撃を取った: 攻撃側の技は当たらなかったことになり(キャンセルもできない)、暗転する。
## 取った側はガード硬直なしで動け、暗転中に押したボタンは暗転明けに出る。
func _parry(attacker: Fighter, defender: Fighter) -> void:
	attacker.attack_has_hit = true
	attacker.cancel_window = 0
	defender.on_parry()
	attacker.apply_stop(Fighter.PARRY_FREEZE)
	defender.apply_stop(Fighter.PARRY_FREEZE)
	screen_freeze = Fighter.PARRY_FREEZE
	_show_feedback("PARRY", defender, Color(0.6, 1.0, 1.0))
	shake_screen(SCREEN_SHAKE_BLOCK, 6)
	queue_redraw()


func _connect(attacker: Fighter, defender: Fighter, data: MoveData) -> void:
	if _is_throw(data):
		_start_throw(attacker, defender, data)
	else:
		_apply_hit(attacker, defender, data)


## 崩し(ガード不能)は投げ扱いで、投げ抜けできる
func _is_throw(data: MoveData) -> bool:
	return data.guard == "unblockable"


## 崩しが当たった: 相手を掴み、投げ抜けの猶予(このフレームを含めて THROW_TECH_FRAMES)を始める。
## 猶予中は攻撃側を止めておき、抜けられなければ猶予の最後のフレームに当たる。
func _start_throw(attacker: Fighter, defender: Fighter, data: MoveData) -> void:
	attacker.on_attack_contact()
	if defender.throw_press_age == 0:
		_tech(attacker, defender, data)
		return
	_throw_punish = defender.is_in_recovery() or defender.state == Fighter.State.PARRY
	defender.grabbed()
	attacker.apply_stop(Fighter.THROW_TECH_FRAMES - 1)
	_throw_attacker = attacker
	_throw_defender = defender
	_throw_data = data
	_throw_frames = 1


func _update_throw() -> void:
	if _throw_attacker == null:
		return
	var a := _throw_attacker
	var d := _throw_defender
	# 猶予中に飛び道具が当たるなどして掴みが崩れたら、投げは無しになる
	if d.state != Fighter.State.GRABBED or a.state != Fighter.State.ATTACK:
		_clear_throw()
		return
	var data := _throw_data
	if d.throw_press_age == 0:
		_clear_throw()
		_tech(a, d, data)
		return
	_throw_frames += 1
	if _throw_frames >= Fighter.THROW_TECH_FRAMES:
		if _throw_punish:
			_in_recovery[d] = true
		_clear_throw()
		_apply_hit(a, d, data)


func _clear_throw() -> void:
	_throw_attacker = null
	_throw_defender = null
	_throw_data = null
	_throw_frames = 0
	_throw_punish = false


## 投げ抜け: 両者が離れて、同じだけ動けなくなる
func _tech(attacker: Fighter, defender: Fighter, data: MoveData) -> void:
	_start_frame_count(attacker, defender, data)
	_fa_tech = true
	var dir := 1 if defender.position.x >= attacker.position.x else -1
	attacker.throw_tech(-dir)
	defender.throw_tech(dir)
	_show_feedback("TECH", defender, Color(0.85, 0.6, 1.0))
	shake_screen(SCREEN_SHAKE_BLOCK, 8)


func _hits(attacker: Fighter, defender: Fighter) -> bool:
	if not attacker.is_hitbox_active():
		return false
	if not defender.can_be_hit_by(attacker.get_attack_data(), attacker.attacks_from_air()):
		return false
	# 投げは体だけ、打撃は伸ばした腕や足にも当たる
	return defender.touched_hurtbox(attacker.get_hitbox(), not _is_throw(attacker.get_attack_data())).has_area()


func _apply_hit(attacker: Fighter, defender: Fighter, data: MoveData) -> void:
	_start_frame_count(attacker, defender, data)
	attacker.on_attack_contact()
	var was_stunned := defender.state == Fighter.State.HITSTUN
	var was_airborne := not defender.is_on_ground()
	var hp_before := defender.health
	var punish: bool = _in_recovery.get(defender, false)
	var reaction: bool = punish or (was_airborne and not attacker.attacks_from_air())
	var damage := _scaled_damage(attacker, data, was_stunned, reaction) + (data.punish_damage if punish else 0)
	# 当たった場所(攻撃判定と食らい判定の重なりの中心)は、ノックバックで動く前に取っておく
	var attack_box := attacker.get_hitbox(data)
	var contact := _contact_point(attack_box, defender.touched_hurtbox(attack_box))
	# めくり: ノックバックは攻撃した側(飛び越えた先)へ引き寄せる向き。攻撃した側の向きと同じになる
	var crossed := _is_cross_up(attacker, defender)
	var hit_dir := attacker.facing
	# 空中の相手に空中攻撃を当てたときは、攻撃した側から離れる向きに飛ばす
	if was_airborne and attacker.attacks_from_air() and absf(defender.position.x - attacker.position.x) > 1.0:
		hit_dir = 1 if defender.position.x > attacker.position.x else -1
	var blocked := defender.take_hit(data, hit_dir, damage, punish)
	if not _is_throw(data):
		hit_effects.spawn(contact, data.strength, hit_dir, blocked)
	_play_contact_se(data, blocked)
	_gain_meter(attacker, defender, data, blocked, hp_before - defender.health)
	# 画面端で下がれない分は攻撃した側が下がる(飛び道具では下がらない)
	defender.corner_push = true
	_fa_blocked = blocked
	if not blocked:
		_register_hit(attacker, was_stunned, hp_before - defender.health)
		if punish:
			_show_punish(defender, data)
		else:
			_show_hit(defender, data, data.air_hit_label if was_airborne else "")
	# めくりの表示(コンボの2発目以降と、PUNISH・GUARD BREAK が出たときは出さない)
	if crossed and not was_stunned and (blocked or not punish) and screen_freeze == 0:
		_show_feedback("CROSS UP", defender, Color(1.0, 0.6, 0.95))
	var stop: int = data.blockstop if blocked else data.hitstop
	if punish and not blocked:
		stop += data.punish_hitstop
	attacker.apply_stop(stop)
	defender.apply_stop(stop, BLOCK_SHAKE if blocked else HIT_SHAKE)
	_shake_for_contact(stop, blocked, data)


func _setup_se() -> void:
	for path: String in SE_HIT:
		_se_hit.append(load(path))
	_se_guard = load(SE_GUARD)
	for i in SE_VOICES:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_se_players.append(player)


func _play_se(stream: AudioStream, pitch := 1.0, volume_db := 0.0) -> void:
	if stream == null or _se_players.is_empty():
		return
	var player := _se_players[_se_next]
	_se_next = (_se_next + 1) % _se_players.size()
	player.stream = stream
	player.pitch_scale = pitch
	player.volume_db = volume_db
	player.play()


## 攻撃が当たった・ガードされたときの音(技の強さで変える)
func _play_contact_se(data: MoveData, blocked: bool) -> void:
	if blocked:
		_play_se(_se_guard, SE_GUARD_PITCH[data.strength], SE_GUARD_DB[data.strength])
	elif data.strength < _se_hit.size():
		_play_se(_se_hit[data.strength])


## 攻撃が当たった(ガードされた)ときのゲージ。当てた側と食らった側の両方が増える
func _gain_meter(attacker: Fighter, defender: Fighter, data: MoveData, blocked: bool, damage: int) -> void:
	if blocked:
		attacker.add_meter(data.damage * Fighter.METER_BLOCK_RATIO)
	else:
		attacker.add_meter(damage * Fighter.METER_HIT_RATIO)
		defender.add_meter(damage * Fighter.METER_DAMAGE_TAKEN_RATIO)


## 相手の硬直中に攻撃を当てた(反撃した)ことを表示する
## 特別なやられになったら、その名前も出す。move は当てた技
func _show_punish(defender: Fighter, move: MoveData) -> void:
	var text := "PUNISH"
	if defender.state != Fighter.State.KO:
		if defender.crumple_frames > 0:
			text = "PUNISH  CRUMPLE"
		elif move.punish_reaction == MoveData.PunishReaction.LAUNCH:
			text = "PUNISH  LAUNCH"
		elif move.punish_reaction == MoveData.PunishReaction.BLOWBACK:
			text = "PUNISH  BLOWBACK"
		elif defender.wakeup_locked:
			text = "PUNISH  HARD KNOCKDOWN"
	_show_feedback(text, defender, Color(1.0, 0.5, 0.2))


## PUNISH でないヒットの表示: 技の文字(ANTI-AIR など)と HARD KNOCKDOWN
func _show_hit(defender: Fighter, move: MoveData, label: String) -> void:
	var hard := move.hard_knockdown and defender.wakeup_locked and defender.state != Fighter.State.KO
	if hard:
		_show_feedback("HARD KNOCKDOWN" if label == "" else label + "  HARD KNOCKDOWN", defender, Color(1.0, 0.5, 0.2))
	elif label != "":
		_show_feedback(label, defender, Color(1.0, 0.85, 0.3))


## めくり: 空中攻撃が、地上の相手を飛び越えて裏から当たった(攻撃した側の向きの後ろに相手がいる)
func _is_cross_up(attacker: Fighter, defender: Fighter) -> bool:
	if not attacker.attacks_from_air() or not defender.is_on_ground():
		return false
	return (defender.position.x - attacker.position.x) * attacker.facing < -1.0


## 当たった場所: 攻撃判定と食らい判定の重なりの中心
func _contact_point(hitbox: Rect2, hurtbox: Rect2) -> Vector2:
	var overlap := hitbox.intersection(hurtbox)
	if overlap.has_area():
		return overlap.get_center()
	# 相打ちでやられ判定が変わったあとなど: 攻撃判定の中心
	return hitbox.get_center()


## コンボ補正をかけたダメージ。当たる前に呼ぶ(ガードされたら使われない)。
## 1発目は補正なしで、その技の始動補正(反応始動なら上乗せ)をこのコンボの倍率として覚える。
## 2発目以降は 始動補正 × ヒット数の補正(1発ごとに COMBO_SCALE_STEP 減る、下限 COMBO_SCALE_MIN)。
## 超必殺技は合計の補正が SUPER_SCALE_MIN を下回らない。
func _scaled_damage(attacker: Fighter, data: MoveData, was_stunned: bool, reaction: bool) -> int:
	var i := 0 if attacker == p1 else 1
	var continuing: bool = was_stunned and combo_hits[i] > 0
	if not continuing:
		combo_starter[i] = (data.starter_scale + (REACTION_STARTER_BONUS if reaction else 0)) / 100.0
		combo_scale[i] = 1.0
		return data.damage
	var nth: int = combo_hits[i] + 1
	var scale: float = combo_starter[i] * maxf(1.0 - COMBO_SCALE_STEP * (nth - 1), COMBO_SCALE_MIN)
	if data.meter_cost > 0:
		scale = maxf(scale, SUPER_SCALE_MIN)
	combo_scale[i] = scale
	if data.damage <= 0:
		return 0
	return maxi(roundi(data.damage * scale), 1)


## ヒットを記録する。相手がのけぞり中に当てたらコンボ継続、そうでなければ1ヒット目から。
func _register_hit(attacker: Fighter, was_stunned: bool, damage: int) -> void:
	var i := 0 if attacker == p1 else 1
	if was_stunned and combo_hits[i] > 0:
		combo_hits[i] += 1
		combo_damage[i] += damage
	else:
		combo_hits[i] = 1
		combo_damage[i] = damage
	combo_timer[i] = COMBO_LINGER


## 相手がのけぞっている間はコンボ表示を維持し、抜けたらカウントダウンして消す
func _update_combo_timers() -> void:
	for i in 2:
		var defender: Fighter = p2 if i == 0 else p1
		var in_combo := defender.state == Fighter.State.HITSTUN or defender.state == Fighter.State.KO
		if combo_hits[i] > 0 and in_combo and combo_timer[i] > 0:
			combo_timer[i] = COMBO_LINGER
		elif combo_timer[i] > 0:
			combo_timer[i] -= 1
			if combo_timer[i] == 0:
				combo_hits[i] = 0
				combo_damage[i] = 0


## 飛び道具同士は相殺、相手に当たったら消える
func _check_projectile_hits() -> void:
	for a in projectiles:
		if not is_instance_valid(a) or a.is_queued_for_deletion():
			continue
		for b in projectiles:
			if a == b or a.shooter == b.shooter or b.is_queued_for_deletion():
				continue
			if a.get_hitbox().intersects(b.get_hitbox()):
				a.queue_free()
				b.queue_free()
				break
		if a.is_queued_for_deletion():
			continue
		var target := a.shooter.opponent
		# 当身で飛び道具を取ったら弾が消える(暗転はしない)
		if target.is_parrying() and a.get_hitbox().intersects(target.get_hurtbox()):
			target.on_parry()
			target.add_meter(Fighter.METER_PARRY_PROJECTILE)
			_show_feedback("PARRY", target, Color(0.6, 1.0, 1.0))
			a.queue_free()
			continue
		if target.touched_hurtbox(a.get_hitbox()).has_area() and target.can_be_hit_by(a.move):
			var was_stunned := target.state == Fighter.State.HITSTUN
			var punish := target.is_in_recovery()
			var hp_before := target.health
			_start_frame_count(a.shooter, target, a.move)
			var reaction := punish or (not target.is_on_ground() and a.shooter.is_on_ground())
			var damage := _scaled_damage(a.shooter, a.move, was_stunned, reaction) + (a.move.punish_damage if punish else 0)
			var contact := _contact_point(a.get_hitbox(), target.touched_hurtbox(a.get_hitbox()))
			var blocked := target.take_hit(a.move, a.direction, damage, punish)
			hit_effects.spawn(contact, a.move.strength, a.direction, blocked)
			_play_contact_se(a.move, blocked)
			target.corner_push = false
			_gain_meter(a.shooter, target, a.move, blocked, hp_before - target.health)
			_fa_blocked = blocked
			if not blocked:
				_register_hit(a.shooter, was_stunned, hp_before - target.health)
				if punish:
					_show_punish(target, a.move)
				else:
					_show_hit(target, a.move, "")
			# 撃った側は止めず、食らった側だけ止める
			var stop: int = a.move.blockstop if blocked else a.move.hitstop
			if punish and not blocked:
				stop += a.move.punish_hitstop
			target.apply_stop(stop, BLOCK_SHAKE if blocked else HIT_SHAKE)
			_shake_for_contact(stop, blocked, a.move)
			a.queue_free()


func _on_projectile_fired(shooter: Fighter, spawn_position: Vector2, direction: int, move: MoveData) -> void:
	var proj := Projectile.new()
	proj.shooter = shooter
	proj.move = move
	proj.direction = direction
	proj.color = shooter.body_color
	proj.position = spawn_position
	projectile_layer.add_child(proj)
	projectiles.append(proj)
	shooter.projectile_active = true


## 画面外に出た弾・消えた弾をリストから外す
func _cleanup_projectiles() -> void:
	for proj: Projectile in projectiles.duplicate():
		# 画面の外に出たら消える
		var view := view_rect()
		var out := proj.position.x < view.position.x - 80.0 or proj.position.x > view.end.x + 80.0
		if out and not proj.is_queued_for_deletion():
			proj.queue_free()
		if proj.is_queued_for_deletion():
			projectiles.erase(proj)
	p1.projectile_active = false
	p2.projectile_active = false
	for proj in projectiles:
		proj.shooter.projectile_active = true


func _clear_projectiles() -> void:
	for proj in projectiles:
		proj.queue_free()
	projectiles.clear()
	p1.projectile_active = false
	p2.projectile_active = false


## 技の結果を、当たった相手の頭上に文字で出す
func _show_feedback(text: String, target: Fighter, color: Color) -> void:
	feedback_text = text
	feedback_position = target.position + Vector2(0, -230)
	feedback_color = color
	feedback_timer = FEEDBACK_FRAMES


# --- 画面のゆれ ---

## 画面をゆらす。すでにもっと強くゆれていれば上書きしない。
func shake_screen(strength: float, frames: int) -> void:
	var current := _shake_strength * float(_shake_frames) / float(_shake_total)
	if strength < current:
		return
	_shake_strength = strength
	_shake_frames = frames
	_shake_total = maxi(frames, 1)


func _shake_for_contact(stop: int, blocked: bool, data: MoveData) -> void:
	# 技に設定があればその値、無ければ(-1)共通の決め方
	var strength: float = data.block_shake if blocked else data.hit_shake
	var frames: int = data.block_shake_frames if blocked else data.hit_shake_frames
	if strength < 0.0:
		strength = SCREEN_SHAKE_BLOCK_BY_STRENGTH[data.strength] if blocked else stop * SCREEN_SHAKE_HIT_PER_STOP
	if frames < 0:
		frames = stop + (2 if blocked else 6)
	if strength > 0.0 and frames > 0:
		shake_screen(strength, frames)


## 超必殺技の暗転: 両者を止め、背景を暗くする(暗転中に押したボタンは先行入力として残る)
func _on_super_started(fighter: Fighter) -> void:
	screen_freeze = maxi(screen_freeze, Fighter.SUPER_FREEZE)
	fighter.apply_stop(Fighter.SUPER_FREEZE)
	fighter.opponent.apply_stop(Fighter.SUPER_FREEZE)
	queue_redraw()


## ガードブレイク: 暗転する(両者・弾・タイマーが止まる)。暗転中に押したボタンは暗転明けに出る
func _on_guard_crushed(fighter: Fighter) -> void:
	screen_freeze = maxi(screen_freeze, Fighter.GUARD_CRUSH_FREEZE)
	fighter.apply_stop(Fighter.GUARD_CRUSH_FREEZE)
	fighter.opponent.apply_stop(Fighter.GUARD_CRUSH_FREEZE)
	queue_redraw()
	_show_feedback("GUARD BREAK", fighter, Color(1.0, 0.45, 0.3))
	shake_screen(SCREEN_SHAKE_DOWN, 16)


func _on_knocked_down(fighter: Fighter) -> void:
	if fighter.state == Fighter.State.KO:
		shake_screen(SCREEN_SHAKE_KO, 24)
	else:
		shake_screen(SCREEN_SHAKE_DOWN, 14)


## カメラをランダムにずらし、時間とともに弱める(HUD はゆれない)
func _update_screen_shake() -> void:
	if _shake_frames <= 0:
		camera.offset = Vector2.ZERO
		return
	_shake_frames -= 1
	var s := _shake_strength * float(_shake_frames) / float(_shake_total)
	camera.offset = Vector2(_shake_rng.randf_range(-s, s), _shake_rng.randf_range(-s, s))


## キャラ同士が重ならないように押し出す
func _resolve_push() -> void:
	if p1.state == Fighter.State.KO or p2.state == Fighter.State.KO:
		return
	# 起き上がりですり抜けている間は押さない
	if p1.is_passing_through() or p2.is_passing_through():
		return
	var dx := p2.position.x - p1.position.x
	var dy := absf(p2.position.y - p1.position.y)
	var min_dist := Fighter.PUSH_WIDTH
	if absf(dx) >= min_dist or dy >= 140.0:
		return
	var dir := signf(dx)
	if dir == 0.0:
		dir = float(p1.facing)
	var overlap := min_dist - absf(dx)
	p1.position.x -= dir * overlap / 2.0
	p2.position.x += dir * overlap / 2.0
	# 壁際では片方だけが押される
	for f: Fighter in [p1, p2]:
		f.position.x = clampf(f.position.x, STAGE_LEFT, STAGE_RIGHT)
	var gap := absf(p2.position.x - p1.position.x)
	if gap < min_dist:
		var fix := min_dist - gap
		if p1.position.x <= STAGE_LEFT + 0.1 or p1.position.x >= STAGE_RIGHT - 0.1:
			p2.position.x += dir * fix
		else:
			p1.position.x -= dir * fix


# --- カメラ ---

## 2人の真ん中を映す(ステージの外は映さない)。2人は画面の外には出られない
func _update_camera() -> void:
	var half := VIEW_WIDTH / 2.0
	var mid := (p1.position.x + p2.position.x) / 2.0
	var cam_x := clampf(mid, STAGE_LEFT - STAGE_EDGE + half, STAGE_RIGHT + STAGE_EDGE - half)
	camera.position = Vector2(cam_x, CAMERA_Y)
	for f: Fighter in [p1, p2]:
		f.position.x = clampf(f.position.x, cam_x - half + SCREEN_MARGIN, cam_x + half - SCREEN_MARGIN)


## 今カメラに映っている範囲(ステージ上の座標)
func view_rect() -> Rect2:
	return Rect2(camera.position - Vector2(VIEW_WIDTH, VIEW_HEIGHT) / 2.0, Vector2(VIEW_WIDTH, VIEW_HEIGHT))


# --- 背景(仮) ---

func _draw() -> void:
	# 画面がゆれても端が見えないよう、画面より少し大きく描く
	var m := 40.0
	var left := STAGE_LEFT - STAGE_EDGE - m
	var width := STAGE_RIGHT - STAGE_LEFT + (STAGE_EDGE + m) * 2.0
	draw_rect(Rect2(left, -m, width, GROUND_Y + m), Color(0.16, 0.18, 0.28))
	draw_rect(Rect2(left, GROUND_Y * 0.55, width, GROUND_Y * 0.45), Color(0.22, 0.2, 0.32))
	draw_rect(Rect2(left, GROUND_Y, width, 720 - GROUND_Y + m), Color(0.32, 0.27, 0.24))
	draw_line(Vector2(left, GROUND_Y), Vector2(left + width, GROUND_Y), Color(0.55, 0.48, 0.4), 3.0)
	# 横に流れているのが分かるよう、背景に目印の柱を立てる。ステージの端は壁
	for i in range(0, 14):
		var x := STAGE_LEFT + i * 100.0
		draw_rect(Rect2(x - 4, GROUND_Y * 0.55, 8, GROUND_Y * 0.45), Color(0.27, 0.25, 0.38))
	for wall_x: float in [STAGE_LEFT - STAGE_EDGE, STAGE_RIGHT + STAGE_EDGE]:
		draw_rect(Rect2(wall_x - 12, 0, 24, GROUND_Y), Color(0.12, 0.11, 0.16))
	# 暗転(背景だけ暗くする。キャラは子ノードなので上に描かれる)
	if screen_freeze > 0:
		draw_rect(Rect2(left, -m, width, 720 + m * 2), Color(0, 0, 0, 0.6))


# --- トレーニングモード ---

func set_training(enabled: bool) -> void:
	_stop_recording()
	_stop_playback()
	menu_open = false
	training = enabled
	for f: Fighter in [p1, p2]:
		f.no_ko = enabled
	frame_result = ""
	_fa_active = false
	wins = [0, 0]
	round_number = 1
	if enabled:
		_apply_dummy()
		reset_training_positions()
		_set_phase(Phase.FIGHT)
	else:
		_set_match_cpu()
		_start_round()


## 位置と体力を戻す。1P が左右を押していれば、ダミーをその方向の画面端に置く。
func reset_training_positions() -> void:
	_clear_projectiles()
	_clear_throw()
	hit_effects.clear()
	screen_freeze = 0
	combo_hits = [0, 0]
	combo_damage = [0, 0]
	combo_timer = [0, 0]
	feedback_timer = 0
	_fa_active = false
	_refill_count = [0, 0]
	var dir := int(signf(Input.get_axis("p1_left", "p1_right")))
	if dir == 0:
		dir = [0, -1, 1][reset_position]
	var x1: float = START_X[0]
	var x2: float = START_X[1]
	if dir > 0:
		x1 = STAGE_RIGHT - 200.0
		x2 = STAGE_RIGHT - 20.0
	elif dir < 0:
		x1 = STAGE_LEFT + 200.0
		x2 = STAGE_LEFT + 20.0
	p1.reset(Vector2(x1, GROUND_Y), 1 if x2 > x1 else -1)
	p2.reset(Vector2(x2, GROUND_Y), -1 if x2 > x1 else 1)
	for f: Fighter in [p1, p2]:
		f.input_enabled = true
		if f.cpu:
			f.cpu.reset()
	frame_meter = [[], []]
	_meter_live = false
	_update_camera()


## ダミーの設定を 2P に反映する
func _apply_dummy() -> void:
	match DUMMY_MODES[dummy_mode]:
		"CPU":
			if not p2.cpu or p2.cpu is TrainingDummy or p2.cpu is RecordPad:
				p2.cpu = CpuController.new(p2)
		_:
			var d := p2.cpu as TrainingDummy
			if d == null:
				d = TrainingDummy.new(p2)
				p2.cpu = d
			d.action = dummy_mode as TrainingDummy.Action
			d.guard = dummy_guard as TrainingDummy.Guard
			d.after_block = dummy_after_block as TrainingDummy.Reversal
			d.on_wakeup = dummy_on_wakeup as TrainingDummy.Reversal
			d.wakeup_dir = dummy_wakeup_dir as TrainingDummy.WakeupDir
			d.recording = recording


func _update_training() -> void:
	if recorder != null and recorder.is_full():
		_stop_recording()
	if _playback_forced and not is_playing_back():
		_playback_forced = false
		_apply_dummy()
	_update_frame_meter()
	# しばらく動ける状態が続いたら体力を戻す
	var calm := [Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.CROUCH, Fighter.State.JUMP, Fighter.State.PREJUMP]
	for i in 2:
		var f: Fighter = p1 if i == 0 else p2
		if f.state in calm and f.hitstop == 0:
			_refill_count[i] += 1
			if _refill_count[i] >= TRAINING_REFILL_FRAMES and f.health < f.max_health:
				f.health = f.max_health
				f.health_changed.emit(f.health, f.max_health)
			# トレーニング中はゲージも満タンに戻す(超必殺技を練習できるように)
			if _refill_count[i] >= TRAINING_REFILL_FRAMES:
				f.meter = Fighter.METER_BAR * Fighter.METER_BARS
		else:
			_refill_count[i] = 0

	# 有利フレーム: 両者が最初に地上で動けたフレームの差
	if not _fa_active:
		return
	if _fa_skip:
		_fa_skip = false
		return
	_fa_frame += 1
	if _fa_attacker_free < 0 and _fa_attacker.actionable:
		_fa_attacker_free = _fa_frame
	if _fa_defender_free < 0 and _fa_defender.actionable:
		_fa_defender_free = _fa_frame
	if _fa_attacker_free >= 0 and _fa_defender_free >= 0:
		_fa_active = false
		frame_advantage = _fa_defender_free - _fa_attacker_free
		frame_result = "P%d %s  %s  %+dF" % [
			1 if _fa_attacker == p1 else 2, _fa_move,
			"TECH" if _fa_tech else ("GUARD" if _fa_blocked else "HIT"), frame_advantage]


## 攻撃が当たった(ガードされた)瞬間から有利フレームを数え始める。
## コンボ中は当たるたびに数え直すので、最後の1発の結果が残る。
func _start_frame_count(attacker: Fighter, defender: Fighter, data: MoveData) -> void:
	if not training:
		return
	_fa_active = true
	_fa_attacker = attacker
	_fa_defender = defender
	_fa_frame = 0
	_fa_skip = true
	_fa_tech = false
	_fa_move = _move_name(attacker, data)
	# 飛び道具が当たる前に撃った側がもう動けていれば、0フレーム目から動ける扱い
	var free_now := attacker.state in [Fighter.State.IDLE, Fighter.State.WALK, Fighter.State.CROUCH] and attacker.hitstop == 0
	_fa_attacker_free = 0 if free_now else -1
	_fa_defender_free = -1


## 画面に出す技の名前(ボタンの名前で書く)
const MOVE_LABELS := {
	"stand_light": "5L", "stand_light_2": "5L(2段目)", "stand_light_3": "5L(3段目)",
	"stand_medium": "5M", "stand_medium_close": "近5M", "stand_heavy": "5H",
	"crouch_light": "2L", "crouch_medium": "2M", "crouch_heavy": "2H", "crouch_sweep": "2Sy",
	"air_light": "jL", "air_medium": "jM", "air_heavy": "jH", "throw": "投げ",
	"special": "LS", "special_forward": "前+LS", "special_down": "下+LS", "special_back": "後ろ+LS",
	"special_heavy": "HS", "special_forward_heavy": "前+HS", "special_down_heavy": "下+HS", "special_back_heavy": "後ろ+HS",
	"super": "LS+HS", "super_forward": "前+LS+HS",
}


func _move_name(fighter: Fighter, data: MoveData) -> String:
	for key: String in fighter.character.moves:
		if fighter.character.moves[key] == data:
			return MOVE_LABELS.get(key, key)
	return "?"


# --- トレーニングメニュー ---

func _toggle_menu() -> void:
	if menu_open:
		menu_open = false
		return
	# 開いたら録画と再生は止める
	_stop_recording()
	_stop_playback()
	menu_open = true


## メニューの項目名と今の値(値の無い項目は "")
func menu_lines() -> Array:
	var has_rec := not recording.is_empty()
	return [
		["ダミーの動き", DUMMY_MODE_NAMES[dummy_mode]],
		["ダミーのガード", DUMMY_GUARD_NAMES[dummy_guard]],
		["ガード後の行動", TrainingDummy.REVERSAL_NAMES[dummy_after_block]],
		["起き上がりの行動", TrainingDummy.REVERSAL_NAMES[dummy_on_wakeup]],
		["起き上がりの方向", TrainingDummy.WAKEUP_DIR_NAMES[dummy_wakeup_dir]],
		["録画する", "1Pのキーでダミーを操作 / Tab で終わる"],
		["再生する", "%.1f 秒" % (recording.size() / 60.0) if has_rec else "録画がありません"],
		["繰り返し再生", "する" if loop_playback else "しない"],
		["フレームメーター", "表示" if show_frame_meter else "非表示"],
		["当たり判定", "表示" if Fighter.show_hitboxes else "非表示"],
		["位置リセット", RESET_POSITION_NAMES[reset_position]],
		["トレーニングを終える", ""],
	]


## 決定で実行する項目(左右では値を変えない)
func menu_is_action(index: int) -> bool:
	return index in [MenuItem.RECORD, MenuItem.PLAY, MenuItem.QUIT]


func _update_menu() -> void:
	var n := MenuItem.size()
	if _menu_pressed("up"):
		menu_index = (menu_index + n - 1) % n
	if _menu_pressed("down"):
		menu_index = (menu_index + 1) % n
	var step := 0
	if _menu_pressed("left"):
		step = -1
	if _menu_pressed("right"):
		step = 1
	var confirm := Input.is_action_just_pressed("p1_light") or Input.is_action_just_pressed("ui_accept")
	if step == 0 and not confirm:
		return
	if step == 0:
		step = 1
	match menu_index:
		MenuItem.DUMMY:
			dummy_mode = posmod(dummy_mode + step, DUMMY_MODES.size())
			_apply_dummy()
		MenuItem.GUARD:
			dummy_guard = posmod(dummy_guard + step, DUMMY_GUARD_NAMES.size())
			_apply_dummy()
		MenuItem.AFTER_BLOCK:
			dummy_after_block = posmod(dummy_after_block + step, TrainingDummy.REVERSAL_NAMES.size())
			_apply_dummy()
		MenuItem.WAKEUP:
			dummy_on_wakeup = posmod(dummy_on_wakeup + step, TrainingDummy.REVERSAL_NAMES.size())
			_apply_dummy()
		MenuItem.WAKEUP_DIR:
			dummy_wakeup_dir = posmod(dummy_wakeup_dir + step, TrainingDummy.WAKEUP_DIR_NAMES.size())
			_apply_dummy()
		MenuItem.LOOP:
			loop_playback = not loop_playback
		MenuItem.METER:
			show_frame_meter = not show_frame_meter
		MenuItem.HITBOXES:
			Fighter.show_hitboxes = not Fighter.show_hitboxes
		MenuItem.RESET:
			if confirm:
				menu_open = false
				reset_training_positions()
			else:
				reset_position = posmod(reset_position + step, RESET_POSITION_NAMES.size())
		MenuItem.RECORD:
			if confirm:
				_start_recording()
		MenuItem.PLAY:
			if confirm and not recording.is_empty():
				_start_playback()
		MenuItem.QUIT:
			if confirm:
				set_training(false)


## メニューの上下左右: 1P のレバーか矢印キー
func _menu_pressed(dir_name: String) -> bool:
	return Input.is_action_just_pressed("p1_" + dir_name) or Input.is_action_just_pressed("ui_" + dir_name)


## 録画を始める: 1P のキーでダミーを操作する(1P 側は動かない)
func _start_recording() -> void:
	menu_open = false
	recorder = RecordPad.new(p2)
	p2.cpu = recorder
	p1.cpu = RecordPad.IdlePad.new(p1)


func _stop_recording() -> void:
	if recorder == null:
		return
	recording = recorder.frames
	recorder = null
	p1.cpu = null
	_apply_dummy()


## 録画を再生する。ダミーの動きが CPU なら、再生の間だけダミーにする
func _start_playback() -> void:
	menu_open = false
	if not p2.cpu is TrainingDummy:
		var d := TrainingDummy.new(p2)
		d.action = TrainingDummy.Action.STAND
		p2.cpu = d
		_playback_forced = true
	var dummy := p2.cpu as TrainingDummy
	dummy.recording = recording
	dummy.start_playback(loop_playback)


func _stop_playback() -> void:
	if p2.cpu is TrainingDummy:
		(p2.cpu as TrainingDummy).stop_playback()
	if _playback_forced:
		_playback_forced = false
		_apply_dummy()


func is_recording() -> bool:
	return recorder != null


func is_playing_back() -> bool:
	return p2.cpu is TrainingDummy and (p2.cpu as TrainingDummy).is_playing()


# --- フレームメーター ---

func _update_frame_meter() -> void:
	# 暗転中と、両者が止まっている(ヒットストップ)フレームは数えない
	if screen_freeze > 0 or (p1.hitstop > 0 and p2.hitstop > 0):
		return
	var c1 := _meter_category(p1)
	var c2 := _meter_category(p2)
	var both_free := c1 <= Meter.AIR and c2 <= Meter.AIR
	if not both_free:
		if not _meter_live:
			frame_meter = [[], []]
			_meter_live = true
		_meter_idle = 0
	elif not _meter_live:
		return
	else:
		_meter_idle += 1
		if _meter_idle >= FRAME_METER_GAP:
			# 区切りを終える。後ろに付いた「両者が動ける」フレームは消す
			_meter_live = false
			for row: Array in frame_meter:
				row.resize(maxi(row.size() - (FRAME_METER_GAP - 1), 0))
			return
	frame_meter[0].append(c1)
	frame_meter[1].append(c2)
	for row: Array in frame_meter:
		if row.size() > FRAME_METER_MAX:
			row.pop_front()


func _meter_category(f: Fighter) -> Meter:
	match f.state:
		Fighter.State.ATTACK:
			var m := f.current_move()
			if m == null:
				return Meter.RECOVERY
			if f.state_frame < m.first_active_frame():
				return Meter.STARTUP
			if f.state_frame <= m.last_active_frame():
				return Meter.ACTIVE
			return Meter.RECOVERY
		Fighter.State.HITSTUN:
			return Meter.HITSTUN
		Fighter.State.BLOCKSTUN:
			return Meter.BLOCKSTUN
		Fighter.State.DASH, Fighter.State.BACKSTEP, Fighter.State.PREJUMP:
			return Meter.MOVE
		Fighter.State.PARRY:
			return Meter.PARRY if f.state_frame < Fighter.PARRY_ACTIVE else Meter.RECOVERY
		Fighter.State.DOWN, Fighter.State.WAKEUP, Fighter.State.KO:
			return Meter.DOWN
		Fighter.State.GRABBED, Fighter.State.TECH:
			return Meter.THROWN
		Fighter.State.JUMP:
			return Meter.AIR
	return Meter.FREE
