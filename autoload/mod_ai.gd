extends Node
## AI 模组生成服务（服务器代理版）
## 客户端不持有 OpenRouter 密钥：请求先发到 Supabase Edge Function「mod-ai」，
## 由服务器验证账号、扣减每日额度，再用服务器上的密钥调用 OpenRouter。
## 这样所有人共用一份免费额度，但每个账号单独计数。

const CONFIG_PATH := "user://mod_ai.json"
## 官方代理地址；本机留空时走这里。联调时可在「AI 设置」里填本地地址覆盖。
const DEFAULT_PROXY_URL := "https://rkgoxszfhfbdmsulpmmk.supabase.co/functions/v1/mod-ai"

const EFFECT_RANGES := {
	"hp_mul": [0.5, 2.0],
	"atk_mul": [0.5, 2.0],
	"walk_mul": [0.7, 1.5],
	"energy_regen": [-5.0, 10.0],
	"jump_mul": [0.8, 1.25],
}

var cfg: Dictionary = {}

func _ready() -> void:
	load_config()

func load_config() -> void:
	cfg = {"proxy_url": ""}
	if FileAccess.file_exists(CONFIG_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
		if parsed is Dictionary and parsed.has("proxy_url"):
			cfg["proxy_url"] = str(parsed["proxy_url"])

func save_config() -> void:
	var f := FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(cfg, "  "))
	f.close()

## 保存设置：只保留可选的代理地址覆盖
func update_config(proxy_url: String) -> void:
	cfg["proxy_url"] = proxy_url.strip_edges()
	save_config()

func proxy_url() -> String:
	var u := str(cfg.get("proxy_url", "")).strip_edges()
	return u if u != "" else DEFAULT_PROXY_URL

## 生成请求需要登录账号：服务器靠账号扣每日额度
func has_account() -> bool:
	return CloudService.logged_in \
		and CloudService.current_username != "" \
		and CloudService.current_password_hash != ""

func _auth_headers() -> Array:
	return [
		"Content-Type: application/json",
		"X-Brawl-User: " + CloudService.current_username.uri_encode(),
		"X-Brawl-Token: " + CloudService.current_password_hash,
		"X-Title: UnlimitedBrawl",
	]

## 生成模组。回调 (ok: bool, mod_or_error)
func generate_mod(prompt: String, cb: Callable) -> void:
	var idea := prompt.strip_edges()
	if idea == "":
		cb.call(false, "先写点想法")
		return
	if idea.length() > 200:
		idea = idea.substr(0, 200)
	if not has_account():
		cb.call(false, "先登录账号才能用 AI 生成（每人每天有额度）")
		return
	# 只把点子发给服务器：提示词、JSON Schema、模型都由服务器决定
	var body := JSON.stringify({"prompt": idea})
	var http := HTTPRequest.new()
	http.timeout = 120.0
	add_child(http)
	http.request(proxy_url(), _auth_headers(), HTTPClient.METHOD_POST, body)
	http.request_completed.connect(func(_result: int, code: int, _h: Array, resp: PackedByteArray):
		http.queue_free()
		if code != 200:
			cb.call(false, _http_error(code, resp.get_string_from_utf8()))
			return
		var parsed = JSON.parse_string(resp.get_string_from_utf8())
		if not (parsed is Dictionary):
			cb.call(false, "AI 返回了看不懂的内容，再试一次")
			return
		var choices = parsed.get("choices", [])
		if not (choices is Array) or choices.is_empty():
			cb.call(false, "AI 没有返回结果，再试一次")
			return
		var msg = choices[0].get("message", {})
		if not (msg is Dictionary):
			cb.call(false, "AI 返回格式异常")
			return
		var content = msg.get("content", null)
		if content == null or str(content).strip_edges() == "":
			cb.call(false, "AI 思考太久没来得及回答，再试一次")
			return
		var raw := _parse_json_text(str(content))
		var mod := _sanitize(raw, idea)
		if mod.is_empty():
			cb.call(false, "AI 没给出有效的模组数值，换个说法再试")
			return
		cb.call(true, mod))

## 测试服务器与账号，并查询今日剩余额度
func ping(cb: Callable) -> void:
	if not has_account():
		cb.call(false, "先登录账号")
		return
	var http := HTTPRequest.new()
	http.timeout = 20.0
	add_child(http)
	http.request(proxy_url(), _auth_headers(), HTTPClient.METHOD_POST, JSON.stringify({"ping": true}))
	http.request_completed.connect(func(_r: int, code: int, _h: Array, resp: PackedByteArray):
		http.queue_free()
		if code != 200:
			cb.call(false, _http_error(code, resp.get_string_from_utf8()))
			return
		var parsed = JSON.parse_string(resp.get_string_from_utf8())
		if not (parsed is Dictionary):
			cb.call(true, "连接成功（额度未知）")
			return
		var left := int(parsed.get("remaining", -1))
		var limit := int(parsed.get("limit", -1))
		if left >= 0 and limit > 0:
			cb.call(true, "连接成功 · 今日还剩 %d 次（每人每天 %d 次）" % [left, limit])
		elif left >= 0:
			cb.call(true, "连接成功 · 今日还剩 %d 次" % left)
		else:
			cb.call(true, "连接成功"))

func _parse_json_text(s: String) -> Dictionary:
	var t := s.strip_edges()
	if t.begins_with("```"):
		var nl := t.find("\n")
		if nl >= 0:
			t = t.substr(nl + 1)
		if t.ends_with("```"):
			t = t.substr(0, t.length() - 3)
	t = t.strip_edges()
	var parsed = JSON.parse_string(t)
	if parsed is Dictionary:
		if parsed.has("mod") and parsed["mod"] is Dictionary:
			return parsed["mod"]
		return parsed
	return {}

func _sanitize(raw: Dictionary, prompt: String) -> Dictionary:
	if raw.is_empty():
		return {}
	var nm := str(raw.get("name", "")).strip_edges()
	var ds := str(raw.get("desc", "")).strip_edges()
	if nm == "" or ds == "":
		return {}
	nm = nm.substr(0, 16)
	ds = ds.substr(0, 60)
	var ef = raw.get("effects", {})
	if not (ef is Dictionary):
		return {}
	var out := {}
	var changed := false
	for k in EFFECT_RANGES:
		var r: Array = EFFECT_RANGES[k]
		var default := 1.0 if k != "energy_regen" else 0.0
		var v := clampf(_to_float(ef.get(k, default), default), float(r[0]), float(r[1]))
		v = snappedf(v, 0.05)
		out[k] = v
		if absf(v - default) >= 0.049:
			changed = true
	if not changed:
		return {}
	return {
		"id": "mod_%d_%d" % [Time.get_ticks_usec(), randi() % 100000],
		"name": nm,
		"desc": ds,
		"effects": out,
		"author": str(SaveMgr.settings.get("player_name", "玩家")),
		"created_at": Time.get_datetime_string_from_system(),
		"prompt": prompt,
	}

func _to_float(v, default: float) -> float:
	if v is float or v is int:
		return float(v)
	if v is String and v.is_valid_float():
		return float(v)
	return default

func _http_error(code: int, body: String) -> String:
	var detail := ""
	var parsed = JSON.parse_string(body)
	if parsed is Dictionary:
		var err = parsed.get("error", {})
		if err is Dictionary:
			detail = str(err.get("message", "")).strip_edges().substr(0, 80)
	var base := ""
	match code:
		401:
			base = "登录状态失效，请重新登录"
		402:
			base = "服务器额度不足，等额度恢复或联系服主"
		403:
			base = "这个账号暂时不能使用 AI 生成"
		404:
			base = "AI 服务器还没部署（404），先去 Supabase 部署 mod-ai 函数"
		429:
			base = "今天的 AI 额度用完了，明天再来"
		_:
			base = "AI 请求失败（HTTP %d）" % code
	if detail != "" and not base.contains(detail):
		base += "（" + detail + "）"
	return base
