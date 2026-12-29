extends Node
## 战斗压力测试：AI vs AI 多回合，验证伤害系统、KO 流程、无卡死
## 运行：godot --headless --path . res://tests/combat_runner.tscn

var round_index := 0
var total_rounds := 6
var arena: Node = null
var damage_seen := false
var ko_seen := false
var start_hp := {}

func _ready() -> void:
	print("COMBAT RUNNER: start")
	G.autotest = true  # 让 arena 双方都用 AI
	G.mode = "vs"
	_next_round()

func _next_round() -> void:
	round_index += 1
	if round_index > total_rounds:
		_finish()
		return
	# 轮换不同角色对阵
	var roster := GameDB.fighters.keys()
	var a: String = roster[round_index % roster.size()]
	var b: String = roster[(round_index * 3 + 1) % roster.size()]
	G.start_vs(a, b)
	if arena != null and is_instance_valid(arena):
		arena.queue_free()
	arena = load("res://scenes/battle/arena.tscn").instantiate()
	get_tree().root.add_child.call_deferred(arena)
	var tree := get_tree()
	tree.create_timer(6.0).timeout.connect(_check_round)

func _check_round() -> void:
	if not is_instance_valid(arena):
		print("FAIL: 第 %d 回合 arena 未加载" % round_index)
		fails_inc()
		_next_round()
		return
	var f1 = arena.get("f1")
	var f2 = arena.get("f2")
	if f1 == null or f2 == null:
		print("FAIL: 第 %d 回合角色未生成" % round_index)
		fails_inc()
		_next_round()
		return
	var dmg_done: bool = int(f1.hp) < int(f1.hp_max) or int(f2.hp) < int(f2.hp_max)
	if dmg_done:
		damage_seen = true
	if f1.ko_flag or f2.ko_flag:
		ko_seen = true
	else:
		# 显式验证 KO 流程：致命一击后目标必须进入 KO 态
		f2.receive_hit(9999, 100.0, 1, 0.05)
		await get_tree().physics_frame
		await get_tree().physics_frame
		if f2.ko_flag and f2.hp == 0:
			ko_seen = true
			print("回合 %d: KO 流程验证通过" % round_index)
		else:
			print("FAIL: 致命一击后未进入 KO 态")
			fails_inc()
	print("回合 %d: %s(%d/%d) vs %s(%d/%d) 胜者side=%s" % [round_index, f1.fighter_id, f1.hp, f1.hp_max, f2.fighter_id, f2.hp, f2.hp_max, str(arena.get("battle_over"))])
	_next_round()

var _fails := 0
func fails_inc() -> void:
	_fails += 1

func _finish() -> void:
	Engine.time_scale = 1.0
	if not damage_seen:
		print("FAIL: 6 回合内没有任何伤害发生")
		_fails += 1
	if not ko_seen:
		print("FAIL: 6 回合内没有出现 KO")
		_fails += 1
	if _fails == 0:
		print("COMBAT TEST: ALL PASS")
	else:
		print("COMBAT TEST: %d FAILURES" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
