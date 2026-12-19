class_name TestBot
extends RefCounted
## 自動測試共用的「機器人玩家」：
## - 移動：追著最前面那隻怪打。
## - 選卡：照優先順序挑，優先升級已持有的卡。

const PICK_PRIORITY: Array[String] = [
	"power", "rapid", "lightning", "crit", "blade", "drone", "burst", "spread", "pierce", "frost",
]


## 每個物理影格呼叫一次。
static func steer(battle) -> void:
	# battle 不寫型別：測試腳本在自動載入單例註冊前就編譯，不能依賴 Battle 類別。
	var front: ChainCell = battle.chain.front_cell()
	if front:
		battle.player.set_target_x(front.position.x)


## 給 Battle.auto_pick 用：回傳要選第幾張。
static func pick(options: Array, levels: Dictionary) -> int:
	var best := 0
	var best_score := -1.0
	for i in options.size():
		var id: String = options[i]
		var rank := PICK_PRIORITY.find(id)
		var score := float(PICK_PRIORITY.size() - rank)
		if int(levels.get(id, 0)) > 0:
			score += 3.0
		if score > best_score:
			best_score = score
			best = i
	return best
