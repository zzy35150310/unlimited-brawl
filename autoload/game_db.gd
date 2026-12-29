extends Node
## JSON 数据中枢：启动时加载 data/ 下全部内容，提供查询

var fighters: Dictionary = {}     # id -> dict
var skills: Dictionary = {}       # id -> dict (nodes)
var chapters: Dictionary = {}     # int -> dict
var chapter_order: Array = []

## 通关章节 → 解锁角色（牢大初始即解锁）
const UNLOCK_BY_CHAPTER := {
	1: "naiwa",
	2: "pangmao",
	3: "zhangxuefeng",
	4: "niulai",
	5: "chouqie",
	6: "jumao",
	7: "feidudu",
	8: "dadajiao",
	9: "zhaolaoshi",
	10: "verity",
	11: "jiakang",
	12: "xmh",
	13: "chayi",
	14: "zhuniu",
}
var arenas: Dictionary = {}       # id -> dict

func _ready() -> void:
	_load_dir("res://data/fighters", fighters)
	_load_dir("res://data/skills", skills)
	_load_dir("res://data/arena", arenas)
	_load_chapters()

func _load_dir(path: String, target: Dictionary) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		push_warning("GameDB: 目录不存在 " + path)
		return
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != "":
		if f.ends_with(".json"):
			var d: Dictionary = _read_json(path + "/" + f)
			var key = d.get("id", f.get_basename())
			target[key] = d
		f = dir.get_next()

func _load_chapters() -> void:
	var dir := DirAccess.open("res://data/story")
	if dir == null:
		return
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != "":
		if f.begins_with("chapter_") and f.ends_with(".json"):
			var d: Dictionary = _read_json("res://data/story/" + f)
			if d.has("id"):
				chapters[int(d["id"])] = d
				chapter_order.append(int(d["id"]))
		f = dir.get_next()
	chapter_order.sort()

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	if txt == "":
		return {}
	var parsed = JSON.parse_string(txt)
	if parsed is Dictionary:
		return parsed
	return {}

# ---- 查询接口 ----

func get_fighter(id: String) -> Dictionary:
	return fighters.get(id, {})

func get_skill_tree(id: String) -> Dictionary:
	return skills.get(id, {"nodes": []})

func get_chapter(n: int) -> Dictionary:
	return chapters.get(n, {})

func exp_need(level: int) -> int:
	return int(80.0 * pow(float(level), 1.3))

## 战斗用最终数值合成：base + 等级成长 + 技能树效果
func build_combat_data(id: String, level: int, learned: Array) -> Dictionary:
	var base: Dictionary = get_fighter(id).duplicate(true)
	if base.is_empty():
		return {}
	var lv := maxi(1, level)
	var growth: Dictionary = base.get("stats", {}).get("growth", {"hp": 5, "atk": 0.03})
	var st: Dictionary = base["stats"]
	st["hp"] = int(st.get("hp", 100)) + int(growth.get("hp", 5)) * (lv - 1)
	st["atk_mul"] = 1.0 + float(growth.get("atk", 0.03)) * (lv - 1)
	# 技能树效果（技能1/大招解锁为角色自带：k1 解锁技能1、k3 解锁技能2，树内为强化）
	learned = learned.duplicate()
	for free_node in ["k1", "k3"]:
		if not free_node in learned:
			learned.append(free_node)
	var unlocked_moves: Array = []
	for nid in learned:
		var node := _find_node(id, nid)
		if node.is_empty():
			continue
		var fx: Dictionary = node.get("effects", {})
		for k in fx.get("stat_mods", {}):
			st[k] = int(st.get(k, 0)) + int(fx["stat_mods"][k])
		for k in fx.get("move_mods", {}):
			var parts: PackedStringArray = String(k).split(".")
			if parts.size() == 2 and base.get("moves", {}).has(parts[0]):
				base["moves"][parts[0]][parts[1]] = base["moves"][parts[0]].get(parts[1], 0) + fx["move_mods"][k]
		if fx.has("unlock_move"):
			unlocked_moves.append(fx["unlock_move"])
	base["unlocked_moves"] = unlocked_moves
	base["learned"] = learned
	return base

func _find_node(fighter_id: String, node_id: String) -> Dictionary:
	for n in get_skill_tree(fighter_id).get("nodes", []):
		if n.get("id", "") == node_id:
			return n
	return {}
