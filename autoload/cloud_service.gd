extends Node
## 云服务（离线版）：账号/登录/云存档/寄卖市场 全部下线，
## 只保留「匿名排行榜」：读取全服成绩 + 上报本机成绩（不需要账号）。

const SUPA_URL := "https://rkgoxszfhfbdmsulpmmk.supabase.co"
const SUPA_KEY := "sb_publishable_54qdkIPzCUXigCk637rmxg_dNfyqZhz"

# 兼容老界面用的状态位：永远是"未登录"，因为已经没有账号系统了
var logged_in: bool = false
var current_username: String = ""
var current_account_id: String = ""
var current_password_hash: String = ""

var _last_record_ms: int = -20000

func _headers() -> Array:
	return [
		"apikey: " + SUPA_KEY,
		"Authorization: Bearer " + SUPA_KEY,
		"Content-Type: application/json",
	]

# ---------- 账号：已移除，只留兼容空壳 ----------
func register(_username: String, _password: String, cb: Callable) -> void:
	cb.call(false, "离线版没有账号系统，直接开打就行")

func login(_username: String, _password: String, cb: Callable) -> void:
	cb.call(false, "离线版没有账号系统，直接开打就行")

func fetch_save(cb: Callable) -> void:
	cb.call({})

func upload_save(_level_stage: int, _endless_floor: int, _char_data: Dictionary, _nickname: String) -> void:
	pass

func rename_account(_new_name: String, cb: Callable) -> void:
	cb.call(false, "离线版没有账号系统")

func change_password(_old_pw: String, _new_pw: String, cb: Callable) -> void:
	cb.call(false, "离线版没有账号系统")

# ---------- 邮箱绑定：已移除 ----------
func email_status(cb: Callable) -> void:
	cb.call(false, "离线版没有账号系统", {})

func email_send_code(_email: String, cb: Callable) -> void:
	cb.call(false, "离线版没有账号系统", {})

func email_verify(_email: String, _code: String, cb: Callable) -> void:
	cb.call(false, "离线版没有账号系统", {})

# ---------- 排行榜（匿名，唯一保留的联网功能） ----------
func upload_record(name: String, endless_floor: int, level_stage: int, char_data: Dictionary) -> void:
	# 独立冷却，避免短时间内重复上报
	var now := Time.get_ticks_msec()
	if now - _last_record_ms < 20000:
		return
	_last_record_ms = now
	var body := JSON.stringify({
		"player_name": name,
		"endless_floor": endless_floor,
		"level_stage": level_stage,
		"char_data": JSON.stringify(char_data),
		"timestamp": Time.get_datetime_string_from_system(),
	})
	var http := HTTPRequest.new()
	add_child(http)
	http.request(SUPA_URL + "/rest/v1/records", _headers() + ["Prefer: return=minimal"], HTTPClient.METHOD_POST, body)
	http.request_completed.connect(func(_r, code, _h, b):
		print("RECORD_UPLOAD: code=", code, " body=", b.get_string_from_utf8().left(200))
		http.queue_free())

func fetch_all(cb: Callable) -> void:
	var http := HTTPRequest.new()
	http.timeout = 10.0
	add_child(http)
	http.request(SUPA_URL + "/rest/v1/records?select=*&order=endless_floor.desc&limit=100", _headers(), HTTPClient.METHOD_GET)
	http.request_completed.connect(func(_r, code, _h, body):
		http.queue_free()
		if code != 200:
			cb.call([])
			return
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		cb.call(parsed if parsed is Array else []))

## 安全取整数：非数字（Dictionary/Array/null 等）一律返回 0，绝不抛异常
static func _num(v) -> int:
	if v is int:
		return v
	if v is float:
		return int(v)
	if v is String:
		return int(v) if v.is_valid_int() else 0
	return 0

## 归一化 char_data（历史数据有两种形态），返回 {显示名: 等级}：
##   形态A 单角色扁平：{"exp":8092,"learned":[],"level":87,...}   → {"等级": 87}
##   形态B 多角色嵌套：{"chouqie":{"level":1,...},"feidudu":{...}} → {"chouqie": 1, ...}
static func _char_levels(raw) -> Dictionary:
	var d = raw
	if d is String:
		d = JSON.parse_string(d)
	if not (d is Dictionary):
		return {}
	var out := {}
	if d.has("level"):
		out["等级"] = _num(d.get("level"))
		return out
	for k in d:
		var v = d[k]
		if v is Dictionary and v.has("level"):
			out[str(k)] = _num(v.get("level"))
	return out

static func aggregate(records: Array) -> Array:
	var best := {}
	for r in records:
		if not (r is Dictionary):
			continue
		var pname := str(r.get("player_name", "?"))
		var ef := _num(r.get("endless_floor", 0))
		var ls := _num(r.get("level_stage", 0))
		if not best.has(pname):
			best[pname] = {"player_name": pname, "endless_floor": ef, "level_stage": ls, "char_data": {}}
		var b: Dictionary = best[pname]
		if ef > int(b["endless_floor"]):
			b["endless_floor"] = ef
		if ls > int(b["level_stage"]):
			b["level_stage"] = ls
		var old_cd: Dictionary = b["char_data"]
		var levels := _char_levels(r.get("char_data", "{}"))
		for cid in levels:
			if not old_cd.has(cid) or int(levels[cid]) > int(old_cd.get(cid, 0)):
				old_cd[cid] = int(levels[cid])
	var out: Array = best.values()
	out.sort_custom(func(a, b):
		var ea := int(a.get("endless_floor", 0))
		var eb := int(b.get("endless_floor", 0))
		if ea != eb:
			return ea > eb
		return int(a.get("level_stage", 0)) > int(b.get("level_stage", 0)))
	return out

# ---------- 寄卖市场：随账号系统一起下线 ----------
func market_ready() -> bool:
	return false

func fetch_listings(cb: Callable) -> void:
	cb.call([])

func fetch_my_listings(cb: Callable) -> void:
	cb.call([])

func list_item(_item_id: String, _item_name: String, _price: int, cb: Callable) -> void:
	cb.call(false, "离线版不开放寄卖")

func list_mod(_mod: Dictionary, _price: int, cb: Callable) -> void:
	cb.call(false, "离线版不开放寄卖")

func buy_listing(_listing_id: String, cb: Callable) -> void:
	cb.call(false, "离线版不开放交易")

func cancel_listing(_listing_id: String, cb: Callable) -> void:
	cb.call(false, "离线版不开放寄卖")

func claim_sales(cb: Callable) -> void:
	cb.call(0, 0)
