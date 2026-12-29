class_name InputIntent
## 输入意图抽象：玩家/AI 统一输出结构，fighter 只消费 intent

## 返回 {move_x: float(-1~1), jump: bool, light: bool, heavy: bool,
##       skill1: bool, skill2: bool, block: bool, dash: bool}
static func empty() -> Dictionary:
	return {"move_x": 0.0, "jump": false, "light": false, "heavy": false,
		"skill1": false, "skill2": false, "skill3": false, "block": false, "dash": false}

static func from_player(player_index: int) -> Dictionary:
	var p := str(player_index)
	var it := empty()
	it["move_x"] = Input.get_action_strength("p" + p + "_right") - Input.get_action_strength("p" + p + "_left")
	it["jump"] = Input.is_action_just_pressed("p" + p + "_up")
	it["block"] = Input.is_action_pressed("p" + p + "_down")
	it["light"] = Input.is_action_just_pressed("p" + p + "_light")
	it["heavy"] = Input.is_action_just_pressed("p" + p + "_heavy")
	it["skill1"] = Input.is_action_just_pressed("p" + p + "_skill1")
	it["skill2"] = Input.is_action_just_pressed("p" + p + "_skill2")
	it["skill3"] = Input.is_action_just_pressed("p" + p + "_skill3")
	it["dash"] = Input.is_action_just_pressed("p" + p + "_dash")
	# 触屏虚拟输入合并（手机端 P1：摇杆连续量 + 按钮一次性锁存）
	if G.touch_enabled and player_index == 1:
		if absf(G.touch_move_x) > 0.01:
			it["move_x"] = G.touch_move_x
		if G.touch_block:
			it["block"] = true
		for a in ["jump", "light", "heavy", "skill1", "skill2", "skill3", "dash"]:
			if G.touch_consume(a):
				it[a] = true
	return it
