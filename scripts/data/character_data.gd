class_name CharacterData
extends Resource
## キャラクター1体分のデータ。res://characters/ 以下に .tres として置き、
## Godot のインスペクターで編集する。

@export var display_name := ""
@export var max_health := 1000

@export_group("Movement")
@export var walk_speed := 300.0
@export var back_walk_speed := 230.0
## ジャンプの初速(上向きなので負)
@export var jump_velocity := -950.0
@export var jump_forward_speed := 300.0

## 技名 -> MoveData。技名の一覧は MoveData の説明を参照。
@export var moves: Dictionary = {}

## 崩し(guard_break)のフレームとリーチは共通システムなので全キャラ共通。
## キャラの .tres に書いた startup / active / recovery / hitbox_offset / hitbox_size は使わず、この値で上書きする。
## (全体フレーム = 発生 + 持続 + 硬直)
## ダメージやのけぞり・ダウンなど、当てた後の状況はキャラごとに .tres で変える。
const BREAK_STARTUP := 12
const BREAK_ACTIVE := 2
const BREAK_RECOVERY := 25
## 攻撃判定の中心(前向きのとき。足元が原点)と大きさ
const BREAK_HITBOX_OFFSET := Vector2(40, -100)
const BREAK_HITBOX_SIZE := Vector2(30, 70)


func has_move(move_name: String) -> bool:
	return moves.has(move_name) and moves[move_name] != null


func get_move(move_name: String) -> MoveData:
	var m := moves.get(move_name) as MoveData
	if m != null and move_name == "guard_break":
		m.startup = BREAK_STARTUP
		m.active = BREAK_ACTIVE
		m.recovery = BREAK_RECOVERY
		m.hitbox_offset = BREAK_HITBOX_OFFSET
		m.hitbox_size = BREAK_HITBOX_SIZE
	return m
