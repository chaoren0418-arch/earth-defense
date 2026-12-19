class_name LobbyScreenFmt
extends RefCounted
## 大廳共用的數字格式。


## 倍率：小於 1000 顯示兩位小數，大的用千分位。
static func mult(m: float) -> String:
	if m >= 1000.0:
		return Art.format_number(roundi(m))
	var i18n := UiKit.i18n()
	return i18n.format_decimal(m, 2) if i18n else "%.2f" % m
