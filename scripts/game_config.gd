class_name GameConfig
extends RefCounted
## 全域共用的常數：畫面尺寸、玩家位置、碰撞層與技能上限。

## 遊戲版本（登入畫面和設定頁顯示；Android 匯出的 version_name 也要一起改）。
const VERSION := "0.13.10"

const SCREEN_SIZE := Vector2(1080, 1920)

## 玩家固定在畫面下方的這條水平線上，只能左右移動。
const PLAYER_Y := 1720.0
const PLAYER_MIN_X := 80.0
const PLAYER_MAX_X := 1000.0

## 怪物鏈的路徑範圍（蛇行的第一排到最後一排，以及終點）。
const PATH_TOP_Y := 240.0
const PATH_BOTTOM_Y := 1380.0
## 鏈頭走到這裡就是防線失守，直接輸。
const PATH_END_Y := 1580.0
const PATH_SIDE_MARGIN := 30.0

## 物理碰撞層（對應 project.godot 的 layer_names）。
const LAYER_ENEMIES := 2
const LAYER_PLAYER_ATTACKS := 4

## 一局最多同時持有的技能種類數。
const MAX_SKILLS := 6
