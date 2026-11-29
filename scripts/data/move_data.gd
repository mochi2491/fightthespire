class_name MoveData
extends Resource
## 技1つ分のデータ。フレーム数は60fps基準。
## キャラごとの CharacterData.moves に、技名をキーにして登録する。
##
## 技名(キー)の一覧:
##   stand_light / stand_medium / stand_heavy / crouch_light / crouch_medium / crouch_heavy / crouch_sweep(下+Sy の足払い)
##   stand_light_2 / stand_light_3(5Lの追撃) / stand_medium_close(近距離の5M)
##   air_light / air_medium / air_heavy / throw
##   special(必殺技) / special_forward(前+LS) / special_down(下+LS) / special_back(後ろ+LS)
##   強版はそれぞれの後ろに _heavy(HSで出す。例: special_forward_heavy)。無ければ弱版が出る
##   super(超必殺技: LS+HS) / super_forward(前+LS+HS)

## punish_reaction の値
enum PunishReaction { NONE, CRUMPLE, LAUNCH, BLOWBACK }

@export_group("Frames")
## throw の startup / active / recovery と hitbox_offset / hitbox_size は全キャラ共通(CharacterData.THROW_*)で、ここの値は使わない。
## 発生: 技を出したフレームを 1F 目と数えて、何 F 目に攻撃判定が出るか。
## (一般的な格闘ゲームと同じ数え方。+4F 有利なら発生 4F の技がつながる)
@export var startup := 4
## 攻撃判定が出ているフレーム数
@export var active := 3
## 判定が消えてから動けるようになるまでのフレーム数(全体フレーム = 発生 + 持続 + 硬直 - 1)
@export var recovery := 9

@export_group("On Hit / Block")
@export var damage := 60
## のけぞり時間
@export var hitstun := 15
## ガード硬直
@export var blockstun := 9
## ヒットバック(当たった相手が下がる速さ)
@export var knockback := 260.0
## ガードバック(ガードした相手が下がる速さ)。-1 ならヒットバックから決まる(弱 0.7 / 中 1.0 / 強 1.3 / 必殺技 0.7 倍)
@export var block_knockback := -1.0
## ヒット時に両者が止まるフレーム数
@export var hitstop := 7
## ガード時に両者が止まるフレーム数
@export var blockstop := 4
## mid: 立ち・しゃがみどちらでもガード可 / low: しゃがみガードのみ / high: 立ちガードのみ / unblockable: ガード不能
@export_enum("mid", "low", "high", "unblockable") var guard := "mid"
## 技の強さ。攻撃判定どうしが同じフレームに相手に当たった(相打ち)とき、強い方だけが当たる。
## 必殺技 > 強 > 中 > 弱。同じ強さなら両方当たる。
@export_enum("Light", "Medium", "Heavy", "Special") var strength: int = 0
## ガードされたときに相手のガード耐久値を削る量。-1 なら技の強さで決まる(弱50 / 中80 / 強120 / 必殺技150)
@export var guard_damage := -1
## 始動補正(%)。この技がコンボの1発目のとき、2発目以降のダメージにかける倍率。技ごとに決める
@export var starter_scale := 100
## 当たると相手を浮かせてダウンさせる(空中の相手に当てた攻撃は常にダウン)
@export var knockdown := false
## true なら、この技でダウンした相手は、次の起き上がりで移動できない(その場起き上がりだけ)
@export var hard_knockdown := false
## 当たった(ガードされた)後に必殺技でキャンセルできる
@export var cancelable := false
## 地上の、踏み込み中・のけぞり中・ガード硬直中でない相手にだけ当たる(崩し用)
@export var ground_only := false

@export_group("Hitbox")
## 攻撃判定の中心(足元からの相対。x は前方向が正)
@export var hitbox_offset := Vector2(60, -125)
@export var hitbox_size := Vector2(70, 24)

## 攻撃判定が出ている間と硬直中、伸ばした腕や足にもやられ判定が付く(false なら体だけ)
@export var limb_hurtbox := true

@export_group("Movement")
## 発生〜判定持続の間、前に進む速さ(突進技用)
@export var advance_speed := 0.0
## true なら、攻撃判定が出てから前に進む(出始めはその場で溜める)。false なら出始めから進む
@export var advance_with_hitbox := false
## 相手に密着するまで前に詰める技(5Lの2・3段目など)。攻撃判定が出るフレームに密着するように、距離に合わせて速さが変わる
@export var close_in := false
## 飛び上がる技(対空必殺技など)。攻撃判定が出るフレームに、この速さで上に飛び上がる(0 なら飛ばない)。
## 飛び上がる技は硬直(recovery)を使わず、着地してから landing_recovery の間動けない
@export var rise_velocity := 0.0
## 飛び上がるときの前に進む速さ(上がっている間だけ。下りは真下に降りる)
@export var rise_forward := 0.0
## 飛び上がる技の着地の硬直(フレーム)
@export var landing_recovery := 0

@export_group("Invincibility")
## 空中攻撃に対して無敵になるフレームの範囲(state_frame の値、両端を含む)。
## 終わりが 0 なら無敵なし。
@export var air_invuln_start := 0
@export var air_invuln_end := 0

@export_group("Projectile")
## true なら本体に攻撃判定はなく、startup 経過時に弾を撃つ。
## 弾が当たったときは、この技のダメージやのけぞりの値を使う。
@export var projectile := false
@export var projectile_speed := 520.0
@export var projectile_size := Vector2(44, 32)
## 弾の発射位置(足元からの相対。x は前方向が正)
@export var projectile_offset := Vector2(70, -110)

@export_group("Super")
## 超必殺技で使うゲージの本数(超必殺技以外は 0)
@export var meter_cost := 0
## 超必殺技をキャンセルで出せる技。Normal: 必殺技キャンセルできる通常技から / Special: 必殺技から
@export_enum("Normal", "Special") var super_cancel_from := 0

@export_group("Screen Shake")
## 当たったときの画面の揺れの幅(px)。-1 ならヒットストップから決まる(ヒットストップ × 0.6)。0 なら揺れない
@export var hit_shake := -1.0
## 当たったときに画面が揺れる長さ(フレーム)。-1 ならヒットストップ + 6
@export var hit_shake_frames := -1
## ガードされたときの画面の揺れの幅(px)。-1 なら技の強さで決まる(弱 2 / 中 5 / 強 8 / 必殺技 2)。0 なら揺れない
@export var block_shake := -1.0
## ガードされたときに画面が揺れる長さ(フレーム)。-1 ならガードストップ + 2
@export var block_shake_frames := -1

@export_group("Punish")
## パニッシュ(相手の硬直中に当てた)ときの特別なやられ。None なら普段と同じ。
## Crumple: 膝から崩れ、punish_stun の間追撃でき、そのあとダウン(地上の相手だけ。空中の相手には普段と同じ)
## Launch: punish_launch の速さで打ち上げ、着地でダウン / Blowback: 横に大きく吹き飛ばしてダウン
@export_enum("None", "Crumple", "Launch", "Blowback") var punish_reaction: int = 0
## Crumple で崩れ落ちるまでの時間(フレーム)
@export var punish_stun := 50
## Launch で打ち上げる速さ(上向き)
@export var punish_launch := 1000.0
## パニッシュのときのノックバック(横の速さ)。-1 なら技のノックバックと同じ(Blowback なら 2 倍)
@export var punish_knockback := -1.0
## パニッシュのときに足すダメージ
@export var punish_damage := 0
## パニッシュのときに足すヒットストップ(フレーム)
@export var punish_hitstop := 0
## true なら、パニッシュしたときだけ hard_knockdown と同じになる
@export var punish_no_roll := false

@export_group("Feedback")
## 空中の相手に当たったときに表示する文字(例: ANTI-AIR)。空なら表示しない。
@export var air_hit_label := ""


## 全体フレーム(発生のフレームは持続の1F目でもあるので 1 引く)
func total_frames() -> int:
	return startup + active + recovery - 1


## 攻撃判定が出る最初と最後の state_frame(技を出したフレームが 0)
func first_active_frame() -> int:
	return startup - 1


func last_active_frame() -> int:
	return startup + active - 2


## 前に進む技で、今進んでいるフレームか
func is_advancing_at(frame: int) -> bool:
	return frame <= last_active_frame() and (not advance_with_hitbox or frame >= first_active_frame())


func is_active_at(frame: int) -> bool:
	return frame >= first_active_frame() and frame <= last_active_frame()


## ガードされたときに削るガード耐久値
func get_guard_damage() -> int:
	if guard_damage >= 0:
		return guard_damage
	return [50, 80, 120, 150][strength]


func is_air_invulnerable_at(frame: int) -> bool:
	return air_invuln_end > 0 and frame >= air_invuln_start and frame <= air_invuln_end
