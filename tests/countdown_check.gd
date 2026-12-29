extends Node
## 开局倒计时验证：3-2-1 期间双方冻结 → 倒计时结束才开打，且用时从开打算起
## 运行：godot --headless --path . res://tests/countdown_check.tscn
## 注：本测试必须 G.autotest = false，否则 arena 会按约定跳过倒计时

var fails := 0
var arena: Node = null

func _ready() -> void:
	print("COUNTDOWN CHECK: start")
	G.autotest = false          # 关键：倒计时只在非 autotest 下启用
	G.mode = "story"
	G.p1_fighter = "naiwa"
	G.p2_fighter = "naiwa"
	G.battle_over = false
	arena = load("res://scenes/battle/arena.tscn").instantiate()
	get_tree().root.add_child.call_deferred(arena)
	get_tree().create_timer(0.4).timeout.connect(_step1)

func _step1() -> void:
	if not is_instance_valid(arena):
		print("FAIL: arena 未加载"); fails += 1; _finish(); return
	var live: bool = arena.get("battle_live")
	var lbl = arena.get("countdown_label")
	var f1 = arena.get("f1")
	var f2 = arena.get("f2")
	print("step1: battle_live=%s (期望 false) / 倒计时标签=%s / f1.frozen=%s f2.frozen=%s"
		% [str(live), "有" if lbl != null else "无", str(f1.frozen), str(f2.frozen)])
	if live:
		print("FAIL: 倒计时中 battle_live 应为 false"); fails += 1
	if lbl == null:
		print("FAIL: 未创建倒计时标签"); fails += 1
	if not f1.frozen or not f2.frozen:
		print("FAIL: 倒计时中双方应被冻结"); fails += 1
	_shot("countdown_3.png")

	# 倒计时中：双方速度归零、状态停在 IDLE（不接收输入/AI）
	for i in 12:
		await get_tree().physics_frame
	print("step2: f1 vx=%.2f state=%d / f2 vx=%.2f state=%d (期望 vx=0, state=IDLE)"
		% [f1.velocity.x, f1.state, f2.velocity.x, f2.state])
	if absf(f1.velocity.x) > 0.01 or absf(f2.velocity.x) > 0.01:
		print("FAIL: 冻结期间角色仍在移动"); fails += 1
	if f2.state != f2.S.IDLE:
		print("FAIL: 冻结期间 AI 不应进入其它状态"); fails += 1

	# 等倒计时走完（起手 0.4s + 冻结观察 ~0.2s，再等 3.0s 足够）
	await get_tree().create_timer(3.0).timeout
	live = arena.get("battle_live")
	print("step3: battle_live=%s (期望 true) / f1.frozen=%s f2.frozen=%s (期望 false)"
		% [str(live), str(f1.frozen), str(f2.frozen)])
	if not live:
		print("FAIL: 倒计时结束后应开打"); fails += 1
	if f1.frozen or f2.frozen:
		print("FAIL: 倒计时结束后应解冻"); fails += 1
	_shot("countdown_fight.png")

	# 开打瞬间重置计时起点：倒计时 3 秒不计入战斗评级用时
	var ms: int = int(arena.get("battle_start_ms"))
	var age: int = Time.get_ticks_msec() - ms
	print("step4: battle_start_ms 距今 %d ms (期望 < 1500)" % age)
	if age > 1500:
		print("FAIL: battle_start_ms 未在开打时重置（倒计时被算进了用时）"); fails += 1
	_finish()

func _shot(name: String) -> void:
	# headless 无渲染器，截图会报 texture_2d_get 错，直接跳过
	if DisplayServer.get_name() == "headless":
		return
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png("user://" + name)
		print("SHOT: " + name)

func _finish() -> void:
	if fails == 0:
		print("COUNTDOWN CHECK: ALL PASS")
	else:
		print("COUNTDOWN CHECK: %d FAILURES" % fails)
	get_tree().quit(1 if fails > 0 else 0)
