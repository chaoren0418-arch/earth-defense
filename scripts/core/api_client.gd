class_name ApiClient
extends Node
## 呼叫遊戲伺服器 REST API 的小工具。每次請求建立一個 HTTPRequest，用完就移除。
## 回傳 {"ok": bool, "status": int, "data": Dictionary, "network_error": bool}。

var base_url := ""
var token := ""
var timeout_sec := 8.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## GET 只讀資料，網路斷掉時自動再試一次（手機網路常常一瞬間斷線）。
func get_json(path: String) -> Dictionary:
	var res := await _send(HTTPClient.METHOD_GET, path, null)
	if res["network_error"]:
		await get_tree().create_timer(0.6, true, false, true).timeout
		res = await _send(HTTPClient.METHOD_GET, path, null)
	return res


func post_json(path: String, body: Dictionary) -> Dictionary:
	return await _send(HTTPClient.METHOD_POST, path, body)


func put_json(path: String, body: Dictionary) -> Dictionary:
	return await _send(HTTPClient.METHOD_PUT, path, body)


## 下載檔案（語言包）。回傳 {"ok": bool, "status": int, "bytes": PackedByteArray}。
func get_bytes(path: String) -> Dictionary:
	return await _send(HTTPClient.METHOD_GET, path, null, false)


func _send(method: int, path: String, body, parse_json := true) -> Dictionary:
	if base_url == "":
		return {"ok": false, "status": 0, "data": {}, "bytes": PackedByteArray(), "network_error": true}
	var http := HTTPRequest.new()
	# 逾時用真實時間自己算：HTTPRequest 內建的 timeout 用遊戲時間，
	# 在固定影格的自動測試裡會瞬間到期。
	http.timeout = 0.0
	http.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(http)
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	if token != "":
		headers.append("Authorization: Bearer " + token)
	var payload := "" if body == null else JSON.stringify(body)
	var err := http.request(base_url.trim_suffix("/") + path, headers, method, payload)
	if err != OK:
		http.queue_free()
		return {"ok": false, "status": 0, "data": {}, "bytes": PackedByteArray(), "network_error": true}
	var state := {"done": false, "res": []}
	http.request_completed.connect(func(r: int, code: int, hdrs: PackedStringArray, b: PackedByteArray) -> void:
		state["done"] = true
		state["res"] = [r, code, hdrs, b])
	var start := Time.get_ticks_msec()
	while not state["done"]:
		await get_tree().process_frame
		if Time.get_ticks_msec() - start > int(timeout_sec * 1000.0):
			http.cancel_request()
			state["res"] = [HTTPRequest.RESULT_TIMEOUT, 0, PackedStringArray(), PackedByteArray()]
			break
	var res: Array = state["res"]
	http.queue_free()
	var result: int = res[0]
	var status: int = res[1]
	var raw: PackedByteArray = res[3]
	var data = null
	if parse_json and raw.size() > 0 and raw.size() < 1_000_000:
		data = JSON.parse_string(raw.get_string_from_utf8())
	if typeof(data) != TYPE_DICTIONARY:
		data = {}
	return {
		"ok": result == HTTPRequest.RESULT_SUCCESS and status >= 200 and status < 300,
		"status": status,
		"data": data,
		"bytes": raw,
		"network_error": result != HTTPRequest.RESULT_SUCCESS,
	}
