extends Node
## 野生狗奶道具功能验证：窗口显示 / 点击使用 / 10 秒免伤不掉血
## 运行：godot --headless --path . res://tests/dog_milk_check.tscn

var fails := 0
var arena: Node = null

func _ready() -> void:
	print("DOGMILK CHECK: start")
	G.autotest = true  # 防止 KO 后切场景
	G.mode = "story"
	G.p1_fighter = "naiwa"
	G.p2_fighter = "naiwa"
	G.dog_milk_count = 0
	arena = load("res://scenes/battle/arena.tscn").instantiate()
	get_tree().root.add_child.call_deferred(arena)
	get_tree().create_timer(1.0).timeout.connect(_step1)

func _step1() -> void:
	if not is_instance_valid(arena):
		print("FAIL: arena 未加载"); fails += 1; _finish(); return
	var win: Panel = arena.get("dog_milk_panel")
	if win == null:
		print("FAIL: 没有创建野生狗奶窗口节点"); fails += 1; _finish(); return
	print("step1: 初始窗口可见=%s (期望 false)" % str(win.visible))
	if win.visible:
		print("FAIL: 无道具时窗口不应显示"); fails += 1
	# 模拟击杀敌人获得
	G.dog_milk_count = 1
	await get_tree().physics_frame
	await get_tree().physics_frame
	print("step2: 获得后窗口可见=%s (期望 true)" % str(win.visible))
	if not win.visible:
		print("FAIL: 有道具时窗口应显示"); fails += 1
	# 点击使用
	arena._use_dog_milk()
	await get_tree().physics_frame
	var f1 = arena.get("f1")
	print("step3: 使用后库存=%d (期望0), f1.invuln_t=%.2f (期望>0)" % [G.dog_milk_count, f1.invuln_t])
	if G.dog_milk_count != 0:
		print("FAIL: 使用后库存未清零"); fails += 1
	if f1.invuln_t <= 0.0:
		print("FAIL: 使用后未激活免伤"); fails += 1
	# 免伤期间不掉血
	f1.invuln_t = 5.0
	var hp_before: int = f1.hp
	f1.receive_hit(50, 200.0, 1, 0.05)
	await get_tree().physics_frame
	print("step4: 免伤前hp=%d 受击后hp=%d (期望相等)" % [hp_before, f1.hp])
	if f1.hp != hp_before:
		print("FAIL: 免伤期间掉血了"); fails += 1
	# 无免伤对照：应掉血
	f1.invuln_t = 0.0
	var hp2: int = f1.hp
	f1.receive_hit(30, 200.0, 1, 0.05)
	await get_tree().physics_frame
	print("step5: 无免伤前hp=%d 受击后hp=%d (期望下降)" % [hp2, f1.hp])
	if f1.hp >= hp2:
		print("FAIL: 无免伤时未掉血"); fails += 1
	_finish()

func _finish() -> void:
	if fails == 0:
		print("DOGMILK CHECK: ALL PASS")
	else:
		print("DOGMILK CHECK: %d FAILURES" % fails)
	get_tree().quit(1 if fails > 0 else 0)
