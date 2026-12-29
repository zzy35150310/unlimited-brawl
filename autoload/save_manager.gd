extends Node
## 存档：user://unlimited_brawl_save.json
## 铁律：JSON 往返键变字符串/int 变 float，读档必须逐项还原

const SAVE_PATH := "user://unlimited_brawl_save.json"

var progress: Dictionary = {
	"cleared_chapters": 0,          # 已通关的章节号（0=未通第一章）
	"unlocked_levels": [],          # ["1_0","1_1",...] 已解锁的 章节_关 索引
	"cleared_levels": [],
	"unlocked_chars": ["laoda"],    # 已解锁角色（牢大=初始角色）
}
var fighters: Dictionary = {}       # id -> {level, exp, skill_points, learned}
var settings: Dictionary = {"volume": 1.0, "feel": 1.0, "is_mobile_mode": false, "player_name": "玩家", "owned_mods": [], "equipped_mods": []}
var admin := false                  # 管理员模式：标题连点 10 次开关（全角色/全关卡）

func _ready() -> void:
	# 每个角色初始化养成条目
	for id in ["naiwa", "pangmao", "zhangxuefeng", "laoda", "dadajiao", "niulai", "feidudu", "jumao", "chouqie"]:
		if not fighters.has(id):
			fighters[id] = _fresh_fighter()
	load_game()

func _fresh_fighter() -> Dictionary:
	return {"level": 1, "exp": 0, "skill_points": 0, "learned": []}

func is_level_unlocked(chapter: int, level: int) -> bool:
	if admin:
		return true
	if chapter == 1 and level == 0:
		return true
	return String(progress.get("unlocked_levels", [])).is_empty() == false and \
		str(chapter) + "_" + str(level) in progress["unlocked_levels"]

func unlock_level(chapter: int, level: int) -> void:
	var key := str(chapter) + "_" + str(level)
	if not key in progress["unlocked_levels"]:
		progress["unlocked_levels"].append(key)

func mark_cleared(chapter: int, level: int) -> void:
	var key := str(chapter) + "_" + str(level)
	if not key in progress["cleared_levels"]:
		progress["cleared_levels"].append(key)
	# 每通一关都上报排行榜（20秒独立冷却，autotest 不上报）
	if not G.autotest:
		CloudService.upload_record(str(settings.get("player_name", "玩家")), int(settings.get("endless_floor", 0)), int(progress["cleared_levels"].size()), fighters.get("naiwa", {}))

## 返回升到几级、得了几点（结算用）
func award_exp(fighter_id: String, exp_gain: int) -> Dictionary:
	var fd: Dictionary = fighters.get(fighter_id, _fresh_fighter())
	fd["exp"] = int(fd.get("exp", 0)) + exp_gain
	var levels_gained := 0
	var points_gained := 0
	while int(fd["exp"]) >= GameDB.exp_need(int(fd["level"])):
		fd["exp"] = int(fd["exp"]) - GameDB.exp_need(int(fd["level"]))
		fd["level"] = int(fd["level"]) + 1
		fd["skill_points"] = int(fd.get("skill_points", 0)) + 1
		levels_gained += 1
		points_gained += 1
	fighters[fighter_id] = fd
	save_game()
	# 升级后触发云端排行榜上传（带独立冷却）
	CloudService.upload_record(str(settings.get("player_name", "玩家")), int(settings.get("endless_floor", 0)), int(progress.get("cleared_levels", []).size()), fighters.get(fighter_id, {}))
	return {"levels": levels_gained, "points": points_gained}

# ---------- 持久背包：局内战利品 → 可在市场出售 ----------
const ITEM_PRICES := {
	"dog_milk": 12,
	"eyemask": 15,
	"red_eyes": 18,
	"red_envelope": 25,
}
const ITEM_NAMES := {
	"dog_milk": "野生狗奶",
	"eyemask": "蛋小黑眼罩",
	"red_eyes": "红眼",
	"red_envelope": "红包",
}

func bag_add(id: String, n: int) -> void:
	var bag: Dictionary = settings.get("bag", {})
	bag[id] = int(bag.get(id, 0)) + n
	settings["bag"] = bag
	save_game()

func bag_count(id: String) -> int:
	return int(settings.get("bag", {}).get(id, 0))

## 从背包拿掉一个道具（上架寄卖用），成功返回 true
func bag_take_one(id: String) -> bool:
	var bag: Dictionary = settings.get("bag", {})
	var n := int(bag.get(id, 0))
	if n <= 0:
		return false
	bag[id] = n - 1
	settings["bag"] = bag
	save_game()
	return true

## 出售一个道具，返回获得的网梗币（0=没有该道具）
func bag_sell_one(id: String) -> int:
	var bag: Dictionary = settings.get("bag", {})
	var n := int(bag.get(id, 0))
	if n <= 0:
		return 0
	bag[id] = n - 1
	settings["bag"] = bag
	var earn := int(ITEM_PRICES.get(id, 5))
	settings["meme_coins"] = int(settings.get("meme_coins", 0)) + earn
	save_game()
	return earn

# ---------- 玩家模组：AI 生成 / 市场买卖 / 装备生效 ----------
func owned_mods() -> Array:
	var a = settings.get("owned_mods", [])
	return a if a is Array else []

func has_mod(id: String) -> bool:
	for m in owned_mods():
		if m is Dictionary and str(m.get("id", "")) == id:
			return true
	return false

func get_mod(id: String) -> Dictionary:
	for m in owned_mods():
		if m is Dictionary and str(m.get("id", "")) == id:
			return m
	return {}

func add_mod(mod: Dictionary) -> bool:
	var id := str(mod.get("id", ""))
	if id == "" or has_mod(id):
		return false
	var arr: Array = owned_mods().duplicate()
	arr.append(mod.duplicate(true))
	settings["owned_mods"] = arr
	save_game()
	return true

func remove_mod(id: String) -> void:
	var arr: Array = []
	for m in owned_mods():
		if m is Dictionary and str(m.get("id", "")) != id:
			arr.append(m)
	settings["owned_mods"] = arr
	var eq := _equipped_ids()
	eq.erase(id)
	settings["equipped_mods"] = eq
	save_game()

func is_mod_equipped(id: String) -> bool:
	return id in _equipped_ids()

## 装备/卸下。最多同时装备 2 个；装备栏满了返回 false
func toggle_mod_equip(id: String) -> bool:
	if not has_mod(id):
		return false
	var eq := _equipped_ids()
	if id in eq:
		eq.erase(id)
		settings["equipped_mods"] = eq
		save_game()
		return true
	if eq.size() >= 2:
		return false
	eq.append(id)
	settings["equipped_mods"] = eq
	save_game()
	return true

func equipped_mod_list() -> Array:
	var out: Array = []
	for id in _equipped_ids():
		var m := get_mod(str(id))
		if not m.is_empty():
			out.append(m)
	return out

## 把已装备模组的效果套到战斗数据上（只改玩家的 fdata）
func apply_equipped_mods(fdata: Dictionary) -> void:
	if not (fdata.get("stats") is Dictionary):
		return
	var st: Dictionary = fdata["stats"]
	for m in equipped_mod_list():
		var e = m.get("effects", {})
		if not (e is Dictionary):
			continue
		var hp_mul := clampf(_f(e.get("hp_mul", 1.0), 1.0), 0.5, 2.0)
		var atk_mul := clampf(_f(e.get("atk_mul", 1.0), 1.0), 0.5, 2.0)
		var walk_mul := clampf(_f(e.get("walk_mul", 1.0), 1.0), 0.7, 1.5)
		var regen := clampf(_f(e.get("energy_regen", 0.0), 0.0), -5.0, 10.0)
		var jump_mul := clampf(_f(e.get("jump_mul", 1.0), 1.0), 0.8, 1.25)
		st["hp"] = maxi(1, int(round(float(st.get("hp", 100)) * hp_mul)))
		st["atk_mul"] = float(st.get("atk_mul", 1.0)) * atk_mul
		st["walk"] = float(st.get("walk", 130)) * walk_mul
		st["energy_regen"] = float(st.get("energy_regen", 8)) + regen
		st["jump_v"] = float(st.get("jump_v", -480)) * jump_mul
	fdata["stats"] = st

## 一句话效果说明，例如「血量+20% · 攻击-10% · 能量回复+3/s」
func mod_effect_text(mod: Dictionary) -> String:
	var e = mod.get("effects", {})
	if not (e is Dictionary):
		return "无效果"
	var parts := PackedStringArray()
	var hp := _f(e.get("hp_mul", 1.0), 1.0)
	if absf(hp - 1.0) >= 0.005:
		parts.append("血量" + _pct_text(hp))
	var atk := _f(e.get("atk_mul", 1.0), 1.0)
	if absf(atk - 1.0) >= 0.005:
		parts.append("攻击" + _pct_text(atk))
	var walk := _f(e.get("walk_mul", 1.0), 1.0)
	if absf(walk - 1.0) >= 0.005:
		parts.append("移速" + _pct_text(walk))
	var jump := _f(e.get("jump_mul", 1.0), 1.0)
	if absf(jump - 1.0) >= 0.005:
		parts.append("跳跃" + _pct_text(jump))
	var er := int(round(_f(e.get("energy_regen", 0.0), 0.0)))
	if er != 0:
		parts.append("能量回复" + (("+%d/s" % er) if er > 0 else ("%d/s" % er)))
	return "无效果" if parts.is_empty() else " · ".join(parts)

func _pct_text(v: float) -> String:
	var n := int(round((v - 1.0) * 100.0))
	return ("+%d%%" % n) if n > 0 else ("%d%%" % n)

func _equipped_ids() -> Array:
	var eq = settings.get("equipped_mods", [])
	return eq.duplicate() if eq is Array else []

func _clean_effects(e: Dictionary) -> Dictionary:
	return {
		"hp_mul": clampf(_f(e.get("hp_mul", 1.0), 1.0), 0.5, 2.0),
		"atk_mul": clampf(_f(e.get("atk_mul", 1.0), 1.0), 0.5, 2.0),
		"walk_mul": clampf(_f(e.get("walk_mul", 1.0), 1.0), 0.7, 1.5),
		"energy_regen": clampf(_f(e.get("energy_regen", 0.0), 0.0), -5.0, 10.0),
		"jump_mul": clampf(_f(e.get("jump_mul", 1.0), 1.0), 0.8, 1.25),
	}

func _f(v, default: float) -> float:
	if v is float or v is int:
		return float(v)
	if v is String and v.is_valid_float():
		return float(v)
	return default

# ---------- Verity 道具：打败第10章 Verity 获得 ----------
# 与背包道具不同：不在「物品界面(背包)」显示，只在战斗「技能界面」多一个按钮
func has_verity() -> bool:
	return bool(settings.get("has_verity", false))

## 获得 Verity 道具（已拥有则不重复写盘），返回是否本次新获得
func grant_verity() -> bool:
	if has_verity():
		return false
	settings["has_verity"] = true
	save_game()
	return true

func learn_skill(fighter_id: String, node_id: String, cost: int) -> bool:
	var fd: Dictionary = fighters.get(fighter_id, {})
	if fd.is_empty() or int(fd.get("skill_points", 0)) < cost:
		return false
	if node_id in fd.get("learned", []):
		return false
	fd["skill_points"] = int(fd["skill_points"]) - cost
	fd["learned"].append(node_id)
	fighters[fighter_id] = fd
	save_game()
	return true

func save_game() -> void:
	if G.autotest:
		return
	var data := {
		"meta": {"version": 1},
		"progress": {
			"cleared_chapters": int(progress.get("cleared_chapters", 0)),
			"unlocked_levels": progress.get("unlocked_levels", []),
			"cleared_levels": progress.get("cleared_levels", []),
			"unlocked_chars": progress.get("unlocked_chars", ["laoda"]),
		},
		"fighters": fighters,
		"settings": settings,
	}
	var f := FileAccess.open(SAVE_PATH + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	# 原子替换
	var dir := DirAccess.open("user://")
	if dir != null and dir.file_exists("unlimited_brawl_save.json.tmp"):
		if dir.file_exists("unlimited_brawl_save.json"):
			DirAccess.remove_absolute(SAVE_PATH)
		DirAccess.rename_absolute(SAVE_PATH + ".tmp", SAVE_PATH)

func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var txt := FileAccess.get_file_as_string(SAVE_PATH)
	var parsed = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return
	# 逐项还原（int()）
	var prog: Dictionary = parsed.get("progress", {})
	progress["cleared_chapters"] = int(prog.get("cleared_chapters", 0))
	progress["unlocked_levels"] = []
	for k in prog.get("unlocked_levels", []):
		progress["unlocked_levels"].append(str(k))
	progress["cleared_levels"] = []
	for k in prog.get("cleared_levels", []):
		progress["cleared_levels"].append(str(k))
	var fs: Dictionary = parsed.get("fighters", {})
	for id in fs:
		var fd: Dictionary = fs[id]
		fighters[str(id)] = {
			"level": int(fd.get("level", 1)),
			"exp": int(fd.get("exp", 0)),
			"skill_points": int(fd.get("skill_points", 0)),
			"learned": [],
		}
		for nid in fd.get("learned", []):
			fighters[str(id)]["learned"].append(str(nid))
	var st: Dictionary = parsed.get("settings", {})
	settings["volume"] = float(st.get("volume", 1.0))
	settings["feel"] = float(st.get("feel", 1.0))
	settings["is_mobile_mode"] = bool(st.get("is_mobile_mode", false))
	settings["player_name"] = str(st.get("player_name", "玩家"))
	# 玩家模组：只认带 id 和 effects 的条目，数值重新夹紧，防止旧档/改档搞出离谱数据
	settings["owned_mods"] = []
	var om = st.get("owned_mods", [])
	if om is Array:
		for m in om:
			if not (m is Dictionary) or str(m.get("id", "")) == "":
				continue
			if not (m.get("effects") is Dictionary):
				continue
			settings["owned_mods"].append({
				"id": str(m.get("id", "")),
				"name": str(m.get("name", "模组")).substr(0, 16),
				"desc": str(m.get("desc", "")).substr(0, 60),
				"effects": _clean_effects(m.get("effects", {})),
				"author": str(m.get("author", "")),
				"created_at": str(m.get("created_at", "")),
				"prompt": str(m.get("prompt", "")).substr(0, 200),
			})
	settings["equipped_mods"] = []
	var eq = st.get("equipped_mods", [])
	if eq is Array:
		for id in eq:
			var sid := str(id)
			if sid == "" or sid in settings["equipped_mods"]:
				continue
			if settings["equipped_mods"].size() >= 2:
				break
			if has_mod(sid):
				settings["equipped_mods"].append(sid)
	G.is_mobile_mode = settings["is_mobile_mode"]
	# 角色解锁（旧档兼容：无该 key 时按已通关章节补发）
	if not prog.has("unlocked_chars"):
		progress["unlocked_chars"] = ["laoda"]
		var cc := int(prog.get("cleared_chapters", 0))
		for cid in GameDB.UNLOCK_BY_CHAPTER:
			if int(cid) <= cc:
				progress["unlocked_chars"].append(str(GameDB.UNLOCK_BY_CHAPTER[cid]))
	else:
		progress["unlocked_chars"] = []
		for k in prog.get("unlocked_chars", []):
			progress["unlocked_chars"].append(str(k))

# ---------------- 角色解锁 ----------------

func is_char_unlocked(id: String) -> bool:
	if admin:
		return true
	if not progress.has("unlocked_chars"):
		return true
	return id in progress["unlocked_chars"]

func unlock_char(id: String) -> void:
	if not progress.has("unlocked_chars"):
		progress["unlocked_chars"] = ["laoda"]
	if not id in progress["unlocked_chars"]:
		progress["unlocked_chars"].append(id)
		save_game()

func reset_all() -> void:
	progress = {"cleared_chapters": 0, "unlocked_levels": [], "cleared_levels": [], "unlocked_chars": ["laoda"]}
	for id in fighters:
		fighters[id] = _fresh_fighter()
	save_game()

# ---------------- 无尽模式进度存档 ----------------

## run 为空 = 清除进度（挑战失败/重新开始）
func save_endless_run(run: Dictionary) -> void:
	if run.is_empty():
		progress.erase("endless_run")
	else:
		progress["endless_run"] = run
	save_game()

func load_endless_run() -> Dictionary:
	var r = progress.get("endless_run", {})
	return r if r is Dictionary else {}
