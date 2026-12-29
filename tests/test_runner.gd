extends Node
## headless 测试入口：godot --headless --path . res://tests/test_runner.tscn

var fails := 0

func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FAIL: " + msg)

func _ready() -> void:
	await get_tree().process_frame
	_test_data()
	_test_combat_build()
	_test_exp_and_save()
	_test_story()
	if fails == 0:
		print("ALL PASS")
	else:
		print("%d FAILURES" % fails)
	get_tree().quit(1 if fails > 0 else 0)

func _test_data() -> void:
	var selectable: Array = []
	for id in GameDB.fighters:
		if not GameDB.fighters[id].get("hidden", false):
			selectable.append(id)
	check(selectable.size() == 14, "应有14个可选角色，实际 %d" % selectable.size())
	check(GameDB.fighters.has("mj"), "引路人 Mj 应存在")
	check(SaveMgr.is_char_unlocked("laoda"), "牢大应初始解锁")
	# 解锁逻辑无痕验证（临时 id，测完还原）
	check(not SaveMgr.is_char_unlocked("__t__"), "未解锁角色应不可选")
	SaveMgr.unlock_char("__t__")
	check(SaveMgr.is_char_unlocked("__t__"), "解锁后应可选")
	SaveMgr.progress["unlocked_chars"].erase("__t__")
	check(GameDB.skills.size() == 9, "应有9棵技能树，实际 %d" % GameDB.skills.size())
	check(GameDB.chapter_order.size() == 20, "应有20章，实际 %d" % GameDB.chapter_order.size())
	for id in GameDB.fighters:
		var f: Dictionary = GameDB.fighters[id]
		check(f.get("moves", {}).size() >= 2, id + " 应有基础招式")
		check(int(f.get("stats", {}).get("hp", 0)) > 0, id + " HP非法")
	for id in ["naiwa", "pangmao", "zhangxuefeng", "laoda"]:
		check(GameDB.skills.has(id), id + " 缺技能树")

func _test_combat_build() -> void:
	var base: Dictionary = GameDB.build_combat_data("naiwa", 1, [])
	var lv5: Dictionary = GameDB.build_combat_data("naiwa", 5, [])
	check(int(lv5["stats"]["hp"]) == int(base["stats"]["hp"]) + int(base["stats"]["growth"]["hp"]) * 4, "等级成长HP不符")
	# k1: skill1.dmg +6（k1 现为自带，与空列表结果一致）；k2: hp+25；k3: 解锁 skill2
	var raw_json: Dictionary = GameDB.get_fighter("naiwa")
	var sk: Dictionary = GameDB.build_combat_data("naiwa", 1, ["k1", "k2", "k3"])
	check(int(sk["moves"]["skill1"]["dmg"]) == int(raw_json["moves"]["skill1"]["dmg"]) + 6, "k1 应+6技能1伤害")
	check(int(sk["stats"]["hp"]) == int(base["stats"]["hp"]) + 25, "k2 应+25HP")
	check("skill2" in sk["unlocked_moves"], "k3 应解锁 skill2")
	# 技能1/大招现为角色自带（k1/k3 自动送），未学也解锁
	var raw: Dictionary = GameDB.build_combat_data("naiwa", 1, [])
	check("skill2" in raw["unlocked_moves"], "skill2 角色自带解锁")
	check("k1" in raw["learned"] and "k3" in raw["learned"], "k1/k3 自带")

func _test_exp_and_save() -> void:
	# 重置 naiwa 养成状态，保证测试幂等
	SaveMgr.fighters["naiwa"] = {"level": 1, "exp": 0, "skill_points": 0, "learned": []}
	# exp 曲线
	check(GameDB.exp_need(1) == 80, "1级需80经验")
	check(GameDB.exp_need(3) > GameDB.exp_need(2), "经验曲线应递增")
	# 升级给技能点
	var fd: Dictionary = SaveMgr.fighters.get("naiwa", {})
	var old_lv := int(fd.get("level", 1))
	var old_pts := int(fd.get("skill_points", 0))
	var res: Dictionary = SaveMgr.award_exp("naiwa", 200)
	check(int(res["levels"]) >= 1, "200经验应升级")
	check(int(SaveMgr.fighters["naiwa"]["skill_points"]) > old_pts, "升级应得技能点")
	check(int(SaveMgr.fighters["naiwa"]["level"]) > old_lv, "等级应提升")
	# 存档往返
	SaveMgr.save_game()
	var lv_before := int(SaveMgr.fighters["naiwa"]["level"])
	var pts_before := int(SaveMgr.fighters["naiwa"]["skill_points"])
	SaveMgr.load_game()
	check(int(SaveMgr.fighters["naiwa"]["level"]) == lv_before, "存档往返 level 不一致")
	check(int(SaveMgr.fighters["naiwa"]["skill_points"]) == pts_before, "存档往返 skill_points 不一致")
	# 学习技能
	var learn_ok: bool = SaveMgr.learn_skill("naiwa", "k1", 1)
	check(learn_ok, "学习技能应成功")
	check("k1" in SaveMgr.fighters["naiwa"]["learned"], "learned 应含 k1")
	check(not SaveMgr.learn_skill("naiwa", "k1", 1), "重复学习应失败")

func _test_story() -> void:
	for n in GameDB.chapter_order:
		var ch: Dictionary = GameDB.get_chapter(n)
		check(ch.get("levels", []).size() == 3, "第%d章应有3关" % n)
		for lv in ch["levels"]:
			var enemy: String = lv.get("enemy", "")
			check(GameDB.fighters.has(enemy), "第%d章敌人 %s 不存在" % [n, enemy])
			check(int(lv.get("reward", {}).get("exp", 0)) > 0, "第%d章奖励经验缺失" % n)
