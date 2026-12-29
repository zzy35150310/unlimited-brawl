extends Node
## 无尽模式结算：胜→三选一祝福→程序生成下一层；败→挑战结束

func _ready() -> void:
	UITheme.screen_bg(self, false, Color("#241A2E"), UITheme.C_BG_DEEP)
	UITheme.starfield(self, 18)
	UITheme.rays(self, Vector2(640, 260), 500, Color(1, 0.75, 0.4, 0.05), 14)

	var won := G.winner_side == 1
	# ---------------- 极限模式：1 滴血连胜挑战 ----------------
	if G.mode == "extreme":
		var t2 := Label.new()
		t2.position = Vector2(0, 100)
		t2.size = Vector2(1280, 150)
		t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t2.add_theme_font_override("font", UITheme.display_font())
		t2.add_theme_font_size_override("font_size", 44)
		t2.add_theme_color_override("font_outline_color", UITheme.INK)
		t2.add_theme_constant_override("outline_size", 10)
		t2.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
		t2.add_theme_constant_override("shadow_offset_x", 0)
		t2.add_theme_constant_override("shadow_offset_y", 4)
		if won:
			G.extreme_streak += 1
			var best := maxi(int(SaveMgr.progress.get("extreme_best", 0)), G.extreme_streak)
			SaveMgr.progress["extreme_best"] = best
			SaveMgr.save_game()
			var exp2: int = 40 + 20 * G.extreme_streak
			var r2: Dictionary = SaveMgr.award_exp(G.p1_fighter, exp2)
			t2.text = "第 %d 连胜达成！\n获得经验 +%d\n最高纪录 %d 连胜" % [G.extreme_streak, exp2, best]
			if int(r2.get("levels_gained", 0)) > 0:
				t2.text += "\n升级！Lv%d（+%d 技能点）" % [int(r2.get("level", 1)), int(r2.get("points_gained", 0))]
			if G.last_battle_grade != "":
				t2.text += "\n战斗评级 %s · 用时 %s" % [G.last_battle_grade, G.fmt_duration(G.last_battle_seconds)]
			t2.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
			add_child(t2)
			# 换个对手继续
			var next := Button.new()
			next.text = "下一战 · 换对手"
			next.position = Vector2(400, 440)
			next.custom_minimum_size = Vector2(220, 60)
			next.add_theme_font_size_override("font_size", 22)
			UITheme.style_button(next, Color(0.5, 0.22, 0.22), Color(1, 0.6, 0.5))
			next.pressed.connect(func():
				G.roll_extreme_opponent()
				G.goto_scene("res://scenes/battle/arena.tscn"))
			add_child(next)
		else:
			var best2 := maxi(int(SaveMgr.progress.get("extreme_best", 0)), G.extreme_streak)
			SaveMgr.progress["extreme_best"] = best2
			SaveMgr.save_game()
			t2.text = "一刀两断……\n本局连胜 %d · 历史最高 %d" % [G.extreme_streak, best2]
			G.extreme_streak = 0
			t2.add_theme_color_override("font_color", Color(0.9, 0.4, 0.4))
			add_child(t2)
			var again := Button.new()
			again.text = "再来一局"
			again.position = Vector2(430, 440)
			again.custom_minimum_size = Vector2(200, 60)
			again.add_theme_font_size_override("font_size", 22)
			UITheme.style_button(again, Color(0.2, 0.32, 0.5), Color(0.6, 0.8, 1))
			again.pressed.connect(func():
				G.start_extreme()
				G.goto_scene("res://scenes/battle/arena.tscn"))
			add_child(again)
		var menu2 := Button.new()
		menu2.text = "返回菜单"
		menu2.position = Vector2(670, 440)
		menu2.custom_minimum_size = Vector2(180, 60)
		UITheme.style_button(menu2, Color(0.22, 0.24, 0.34), Color(0.55, 0.58, 0.72))
		menu2.pressed.connect(func(): G.goto_scene("res://scenes/main_menu.tscn"))
		add_child(menu2)
		return

	var floor_reached: int = G.endless_floor
	var t := Label.new()
	t.position = Vector2(0, 90)
	t.size = Vector2(1280, 160)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", UITheme.display_font())
	t.add_theme_font_size_override("font_size", 44)
	t.add_theme_color_override("font_outline_color", UITheme.INK)
	t.add_theme_constant_override("outline_size", 10)
	t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	t.add_theme_constant_override("shadow_offset_x", 0)
	t.add_theme_constant_override("shadow_offset_y", 4)

	if won:
		var exp_gain := 15 * floor_reached
		var r: Dictionary = SaveMgr.award_exp(G.p1_fighter, exp_gain)
		if G.endless_player_hp > 0:
			var hp_max: int = _player_hp_max()
			G.endless_player_hp = mini(G.endless_player_hp + int(hp_max * 0.3), hp_max)
		t.text = "第 %d 层 通关！\n获得经验 +%d" % [floor_reached, exp_gain]
		if int(r.get("levels_gained", 0)) > 0:
			t.text += "\n升级！Lv%d（+%d 技能点）" % [int(r.get("level", 1)), int(r.get("points_gained", 0))]
		if G.last_battle_grade != "":
			t.text += "\n战斗评级 %s · 用时 %s" % [G.last_battle_grade, G.fmt_duration(G.last_battle_seconds)]
		t.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
		add_child(t)
		_pick_boon(floor_reached)
	else:
		t.text = "挑战结束\n你止步于第 %d 层" % floor_reached
		t.add_theme_color_override("font_color", Color(0.9, 0.4, 0.4))
		add_child(t)
		SaveMgr.save_endless_run({})  # 挑战失败：清除无尽进度
		# 原先调用的是不存在的 CloudService.upload，会在运行时中断 _ready，
		# 导致下面的“重新挑战 / 返回菜单”按钮根本没被创建（挑战失败后卡死）。
		CloudService.upload_record(str(SaveMgr.settings.get("player_name", "玩家")), floor_reached,
			int(SaveMgr.progress.get("cleared_chapters", 0)), SaveMgr.fighters)
		var retry := Button.new()
		retry.text = "重新挑战"
		retry.position = Vector2(430, 460)
		retry.custom_minimum_size = Vector2(200, 56)
		retry.add_theme_font_size_override("font_size", 20)
		UITheme.style_button(retry, Color("#B23A2E"), Color("#FF8A6B"))
		retry.pressed.connect(func():
			G.start_endless()
			G.goto_scene("res://scenes/battle/arena.tscn"))
		add_child(retry)

	var menu := Button.new()
	menu.text = "返回菜单"
	menu.position = Vector2(670, 460)
	menu.custom_minimum_size = Vector2(180, 56)
	UITheme.style_button(menu, Color(0.22, 0.24, 0.34), Color(0.55, 0.58, 0.72))
	menu.pressed.connect(func(): G.goto_scene("res://scenes/main_menu.tscn"))
	add_child(menu)

# 三选一祝福 + 下一层情报预览
func _pick_boon(cleared_floor: int) -> void:
	var tip := Label.new()
	tip.text = "选择一个祝福（影响后续所有层）"
	tip.position = Vector2(0, 230)
	tip.size = Vector2(1280, 34)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_size_override("font_size", 20)
	tip.add_theme_color_override("font_color", UITheme.C_GOLD)
	add_child(tip)
	# 随机抽 3 个不重复祝福
	var pool := G.ENDLESS_BOONS.duplicate()
	for i in pool.size():
		var j := randi() % pool.size()
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	for k in 3:
		var b: Dictionary = pool[k]
		var card := Button.new()
		card.text = "%s\n%s" % [b["name"], b["desc"]]
		card.position = Vector2(240 + k * 280, 290)
		card.size = Vector2(260, 110)
		card.add_theme_font_size_override("font_size", 18)
		UITheme.style_button(card, Color(0.16, 0.28, 0.4), Color(0.5, 0.75, 0.95))
		card.pressed.connect(func(): _take_boon(b, cleared_floor))
		add_child(card)

func _take_boon(b: Dictionary, cleared_floor: int) -> void:
	G.apply_boon(b)
	var next_floor := cleared_floor + 1
	G.endless_floor = next_floor
	G.endless_preview = G.gen_endless_floor(next_floor)
	# 存档：无尽进度（层/血量/祝福/下一层预览）
	SaveMgr.save_endless_run({
		"fighter": G.p1_fighter, "floor": next_floor,
		"hp": G.endless_player_hp, "buffs": G.endless_buffs,
		"preview": G.endless_preview,
	})
	# 下一层情报条
	for c in get_children():
		if c is Button or c is Label:
			c.queue_free()
	var pv: Dictionary = G.endless_preview
	var foe_d: Dictionary = GameDB.get_fighter(str(pv.get("enemy", "naiwa")))
	var foe_name := str(foe_d.get("name", "???"))
	var info := Label.new()
	info.text = "第 %d 层已生成%s" % [next_floor, " · BOSS 层！" if bool(pv.get("boss", false)) else ""]
	info.position = Vector2(0, 120)
	info.size = Vector2(1280, 44)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 30)
	info.add_theme_color_override("font_color", Color(1, 0.6, 0.45) if bool(pv.get("boss", false)) else UITheme.C_GOLD)
	add_child(info)
	var detail := Label.new()
	detail.text = "对手 %s · %s\n%s" % [foe_name, "Lv" + str(int(pv.get("level", 1))), _mod_text(pv)]
	detail.position = Vector2(0, 200)
	detail.size = Vector2(1280, 140)
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail.add_theme_font_size_override("font_size", 22)
	detail.add_theme_color_override("font_color", Color(0.88, 0.9, 0.98))
	add_child(detail)
	var go := Button.new()
	go.text = "进入第 %d 层" % next_floor
	go.position = Vector2(530, 430)
	go.custom_minimum_size = Vector2(220, 60)
	go.add_theme_font_size_override("font_size", 22)
	UITheme.style_button(go, Color(0.5, 0.22, 0.22), Color(1, 0.6, 0.5))
	go.pressed.connect(func(): G.goto_scene("res://scenes/battle/arena.tscn"))
	add_child(go)
	Sfx.play("confirm")

func _mod_text(pv: Dictionary) -> String:
	var mods: Array = pv.get("mods", [])
	if mods.is_empty():
		return "本层无词条"
	var parts: Array = []
	for m in mods:
		parts.append("%s：%s" % [m["name"], m["desc"]])
	return "\n".join(parts)

func _player_hp_max() -> int:
	var lv := int(SaveMgr.fighters.get(G.p1_fighter, {}).get("level", 1))
	var learned: Array = SaveMgr.fighters.get(G.p1_fighter, {}).get("learned", [])
	var d: Dictionary = GameDB.build_combat_data(G.p1_fighter, lv, learned)
	return int(d.get("stats", {}).get("hp", 100))
