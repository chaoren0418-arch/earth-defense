class_name TestBot
extends RefCounted
## 自動測試共用的「機器人玩家」：
## - 移動：追著最危險（最接近防線）的怪打；正上方被岩石擋住時，改打下一隻打得到的。
## - 選卡：照優先順序挑，優先升級已持有的卡，稀有度越高分數越高；專屬卡優先。

const PICK_PRIORITY: Array[String] = [
	"power", "rapid", "critdmg", "crit", "lightning", "elite", "blade", "drone", "area",
	"burst", "spread", "pierce", "frost", "warp", "velocity",
]
## 不會被岩石擋的武器（磁軌砲穿過岩石、電弧與迫擊砲與軌道雷射不走直線）。
const IGNORES_ROCKS: Array[String] = ["railgun", "arc", "mortar", "orbital"]


## 每個物理影格呼叫一次。
static func steer(battle) -> void:
	# battle 不寫型別：測試腳本在自動載入單例註冊前就編譯，不能依賴 Battle 類別。
	var chain = battle.chain
	var player = battle.player
	var weapon: String = player.weapon_id
	var list: Array = chain.cells_from_front()
	if list.is_empty():
		return
	if chain.rocks.is_empty() or IGNORES_ROCKS.has(weapon):
		player.set_target_x(list[0].position.x)
		return
	for c in list:
		if not chain.line_blocked(c.position.x, GameConfig.PLAYER_Y - 80.0, c.position.y, 14.0):
			player.set_target_x(c.position.x)
			return
	player.set_target_x(list[0].position.x)


## 給 Battle.auto_pick 用：options 是 [{"id", "rarity"}]，回傳要選第幾張。
static func pick(options: Array, levels: Dictionary) -> int:
	var best := 0
	var best_score := -1.0
	for i in options.size():
		var id: String = options[i]["id"]
		var rarity: String = options[i]["rarity"]
		var score := 0.0
		if SkillDB.is_signature(id):
			score = 30.0
		else:
			var rank := PICK_PRIORITY.find(id)
			score = float(PICK_PRIORITY.size() - rank)
		var wl: Dictionary = levels.get(String(options[i].get("weapon", "")), levels)
		if int(wl.get(id, 0)) > 0:
			score += 3.0
		score += 2.5 * SkillDB.RARITIES.find(rarity)
		if score > best_score:
			best_score = score
			best = i
	return best
