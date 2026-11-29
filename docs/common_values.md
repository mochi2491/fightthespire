# 全キャラ共通の設定値

仕組み(システム)ではなく、**数値として全キャラで同じにしている値**の一覧。仕組みの説明は [共通システム](systems.md)、なぜそうしたかは [設計メモ](design.md) を参照。

- 値はコードの定数で持っていて、キャラの .tres では変えられない。変えるときは「場所」の定数を書き換える。
- 時間の単位はフレーム(1F = 1/60 秒)、距離と速さの単位はピクセル(速さは 1 秒あたり)。
- 発生・全体フレームの数え方は一般的な格闘ゲームと同じ(技を出したフレームが 1F 目。設計メモ「フレームの数え方」)。
- (仮) は遊びながら調整する前提の値。

## 投げ

| 項目 | 値 | 場所 |
|---|---|---|
| 発生 | 5F | `CharacterData.THROW_STARTUP` |
| 持続 | 2F | `CharacterData.THROW_ACTIVE` |
| 硬直 | 25F(全体 31F) | `CharacterData.THROW_RECOVERY` |
| 判定の位置(中心。前向き、足元が原点) | (40, -100) | `CharacterData.THROW_HITBOX_OFFSET` |
| 判定の大きさ | 30 × 70 | `CharacterData.THROW_HITBOX_SIZE` |
| 同時押しの猶予(L+M) | 2F | `Fighter.THROW_INPUT_FRAMES` |
| 弱・中の出始めから投げに切り替わる猶予 | 2F | `Fighter.THROW_INPUT_FRAMES` |
| 投げ抜けの猶予(掴まれたフレームを含む) | 3F | `Fighter.THROW_TECH_FRAMES` |
| 投げ抜け後に動けない時間 | 16F(五分) | `Fighter.TECH_RECOVERY` |
| 投げ抜け後に離れる速さ | 840 | `Fighter.TECH_PUSH` |

ダメージ・のけぞり・ダウンなど、当てた後の状況はキャラごとに .tres で決める。

## 入力

| 項目 | 値 | 場所 |
|---|---|---|
| 先行入力の猶予 | 5F | `Fighter.INPUT_BUFFER` |
| 前ステップ中に押したボタンの先行入力の猶予 | 8F | `Fighter.DASH_INPUT_BUFFER` |
| 起き上がり中の先行入力の猶予(ボタンとステップ) | 10F | `Fighter.WAKEUP_INPUT_BUFFER` |
| 必殺技キャンセル・5Lの追撃・2Lの連打の受付(当たってから) | 14F | `Fighter.CANCEL_WINDOW` |
| ステップの2回入力の猶予 | 12F | `Fighter.DASH_TAP_WINDOW` |
| 2Lの連打で出せる回数(最初の1発を含む) | 3 | `Fighter.RAPID_CANCEL_MAX` |
| 近距離の5Mが出る距離(中心どうし) | 100 以内 | `Fighter.CLOSE_MEDIUM_RANGE` |

## ステップ(仮)

| 項目 | 値 | 場所 |
|---|---|---|
| 前ステップの全体 | 18F | `Fighter.DASH_FRAMES` |
| 前ステップで動くフレーム | 最初の 3F は溜めで動かず、そこから一気に大きく進んで減速し、最後まで少しずつ進む(止まって待つ時間は無い) | `Fighter.DASH_WINDUP` / `Fighter.DASH_EASE_POWER` / `Fighter.DASH_GLIDE` |
| 前ステップの速さ | 溜めのあと 1550 → 終わり際 155(約 138 進む) | `Fighter.DASH_SPEED` |
| バックステップの全体 | 22F | `Fighter.BACKSTEP_FRAMES` |
| バックステップで動くフレーム | 最初の 11F(踏み出しが一番速く、だんだん減速して止まる) | `Fighter.BACKSTEP_MOVE_FRAMES` |
| バックステップの速さ | 踏み出し 1200 → 0(約 120 下がる) | `Fighter.BACKSTEP_SPEED` |
| 無敵 | なし | ― |

## ガード耐久値・ガードブレイク(仮)

| 項目 | 値 | 場所 |
|---|---|---|
| 区切りの数 | 4 | `Fighter.GUARD_SEGMENTS` |
| 区切り1つの量 | 250(最大 1000) | `Fighter.GUARD_SEGMENT_SIZE` |
| 削る量(技の `guard_damage` が -1 のとき) | 弱 50 / 中 80 / 強 120 / 必殺技 150 | `MoveData.get_guard_damage()` |
| 回復が始まるまで(最後にガードしてから) | 60F | `Fighter.GUARD_REGEN_DELAY` |
| 回復の速さ | 1F に 5 | `Fighter.GUARD_REGEN_PER_FRAME` |
| ガードブレイクされたときののけぞり | 60F | `Fighter.GUARD_CRUSH_STUN` |
| ガードブレイクしたときの暗転 | 30F | `Fighter.GUARD_CRUSH_FREEZE` |
| ガードブレイクした攻撃のダメージ | 0 | `Fighter.take_hit()` |

## 超必殺技(仮)

| 項目 | 値 | 場所 |
|---|---|---|
| 入力 | LS+HS(同時押しの猶予 2F) | `Fighter.THROW_INPUT_FRAMES` |
| 出したときの暗転 | 30F | `Fighter.SUPER_FREEZE` |
| 使うゲージ | 1本版 1本 / 3本版 3本 | 技ごとの `MoveData.meter_cost` |

## 当身(仮)

| 項目 | 値 | 場所 |
|---|---|---|
| 発生 | 1F(押したフレームから取れる) | ― |
| 取れる時間 | 4F | `Fighter.PARRY_ACTIVE` |
| 空振りしたときの硬直 | 30F(全体 34F) | `Fighter.PARRY_RECOVERY` |
| 打撃を取ったときの暗転 | 30F | `Fighter.PARRY_FREEZE` |
| ゲージ | 使わない | ― |

## ゲージ(仮)

| 項目 | 値 | 場所 |
|---|---|---|
| 1本の量 | 100 | `Fighter.METER_BAR` |
| 本数 | 3(最大 300) | `Fighter.METER_BARS` |
| 前に歩いたとき | 1F に 0.25(1 秒で 15) | `Fighter.METER_WALK_GAIN` |
| 攻撃を当てたとき | 与えたダメージの 1/10 | `Fighter.METER_HIT_RATIO` |
| 攻撃をガードさせたとき | 技のダメージの 1/20 | `Fighter.METER_BLOCK_RATIO` |
| 攻撃を食らったとき | 受けたダメージの 1/10 | `Fighter.METER_DAMAGE_TAKEN_RATIO` |
| 当身で飛び道具を取ったとき(仮) | 20 | `Fighter.METER_PARRY_PROJECTILE` |
| 試合開始時 | 0(ラウンドをまたいで持ち越す) | `main.gd` の `_start_round()` |

## コンボ補正(仮)

| 項目 | 値 | 場所 |
|---|---|---|
| 1発目 | 補正なし(100%) | ― |
| 始動補正 | 技ごと(2発目以降にかかる) | 技ごとの `MoveData.starter_scale` |
| 反応始動(PUNISH・地上から空中の相手に当てた)の上乗せ | 始動補正 +10% | `main.gd` の `REACTION_STARTER_BONUS` |
| ヒット数の補正 | 2発目から1発ごとに -10% | `main.gd` の `COMBO_SCALE_STEP` |
| ヒット数の補正の下限 | 30% | `main.gd` の `COMBO_SCALE_MIN` |
| 超必殺技にかかる補正の下限 | 50% | `main.gd` の `SUPER_SCALE_MIN` |

## ダウン・起き上がり

| 項目 | 値 | 場所 |
|---|---|---|
| 倒れている時間(無敵) | 40F | `Fighter.DOWN_FRAMES` |
| 起き上がりにかかる時間(無敵) | 16F | `Fighter.WAKEUP_FRAMES` |
| 起き上がった直後の投げ無敵 | 2F(動けるようになったフレームから) | `Fighter.WAKEUP_THROW_INVULN` |
| 移動起き上がりの速さ(仮) | 出だし 750 → 0(約 106 動く) | `Fighter.WAKEUP_ROLL_SPEED` |
| 前に起き上がって位置が入れ替わる距離(中心どうし。仮) | 120 以内 | `Fighter.WAKEUP_SWAP_RANGE` |
| ダウン攻撃で浮く初速(上向き) | 450 | `Fighter.KNOCKDOWN_LAUNCH` |
| 空中で食らったときに浮く初速(上向き) | 400 | `Fighter.take_hit()` |
| KO で飛ぶ初速 | 横 450 / 上 650 | `Fighter.take_hit()` |

## ジャンプ・物理

| 項目 | 値 | 場所 |
|---|---|---|
| フレームレート | 60F / 秒 | プロジェクト設定 |
| 重力(ダウン・空中で食らって浮いたとき) | 2600 | `Fighter.GRAVITY` |
| 自分でジャンプしている間の重力(鋭く飛ぶため強い) | 3900 | `Fighter.JUMP_GRAVITY` |
| ジャンプの踏み込み(地上扱い。投げ無敵) | 4F | `Fighter.PREJUMP_FRAMES` |
| 地上の摩擦(ノックバックなどが弱まる速さ) | 2000 | `Fighter.FRICTION` |
| ガードバック(技の `block_knockback` が -1 のとき) | ヒットバック(技の `knockback`)の 弱 0.7 / 中 1.0 / 強 1.3 / 必殺技 0.7 倍 | `Fighter.BLOCK_PUSH_SCALE` |
| ガードさせたときの画面のゆれ(技の `block_shake` が -1 のとき) | 弱 2 / 中 5 / 強 8 / 必殺技 2 | `main.gd` の `SCREEN_SHAKE_BLOCK_BY_STRENGTH` |
| 当てたときの画面のゆれ(技の `hit_shake` が -1 のとき) | ヒットストップ × 0.6 | `main.gd` の `SCREEN_SHAKE_HIT_PER_STOP` |

## 体の大きさ

| 項目 | 値 | 場所 |
|---|---|---|
| 立ちの食らい判定(足元が原点) | 幅 60 × 高さ 182 | `Fighter.HURTBOX` |
| しゃがみの食らい判定 | 幅 64 × 高さ 112 | `Fighter.CROUCH_HURTBOX` |
| 押し合い判定の幅 | 60 | `Fighter.PUSH_WIDTH` |

## 試合

| 項目 | 値 | 場所 |
|---|---|---|
| ラウンドの時間 | 99 秒 | `main.gd` の `ROUND_TIME` |
| 勝ちに必要なラウンド数 | 2 | `main.gd` の `WINS_NEEDED` |
| ステージの広さ(キャラの中心が動ける範囲) | x = -10 〜 1290(幅 1300。画面より広い) | `main.gd` の `STAGE_LEFT` / `STAGE_RIGHT` |
| カメラのズーム | 1.25 倍(固定。映る範囲は幅 1024) | `main.gd` の `CAMERA_ZOOM` |
| 2人が離れられる距離 | 944 まで(画面端が壁になる) | `main.gd` の `SCREEN_MARGIN` |
| 開始位置 | x = 440 / 840(400 離れる) | `main.gd` の `START_X` |
| 飛び道具 | 画面に1発まで | `Fighter.projectile_active` |

## キャラごとに決める値(共通ではないもの)

参考までに、ここに無い値はキャラごとに .tres で決める。

- 体力(`max_health`)、歩きの速さ、ジャンプの初速(`jump_velocity`。滞空時間 = 2 × 初速 ÷ `JUMP_GRAVITY`)と前後の速さ
- 投げ以外の技の数値すべて(発生・持続・硬直・ダメージ・のけぞり・ガード硬直・判定・ガード削り量・始動補正など)
- 投げのダメージと、当てた後の状況
