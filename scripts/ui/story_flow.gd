extends Node
## 剧情流程 v2：引路人提示条（无对话）→ 直接战斗 → 结算
## 从自身进入=G待战斗；从 arena 返回=G.battle_over=true 处理结果

var ch: Dictionary
var levels: Array = []
var on_dialogue_done: Callable = Callable()

func _ready() -> void:
	Engine.time_scale = 1.0
	ch = GameDB.get_chapter(G.current_chapter)
	levels = ch.get("levels", [])
	UITheme.screen_bg(self, true)
	UITheme.starfield(self, 16)
	if G.battle_over:
		G.battle_over = false
		if G.story_won:
			_on_won()
		else:
			_on_lost()
	else:
		_play_intro()

func _level() -> Dictionary:
	if G.current_level < levels.size():
		return levels[G.current_level]
	return {}

func _goto_arena() -> void:
	G.battle_over = false
	G.goto_scene("res://scenes/battle/arena.tscn")

# ---------------- 战前：引路人提示条（点击跳过 / 自动开打） ----------------

func _play_intro() -> void:
	var lv := _level()
	# 对手名
	var foe := str(lv.get("enemy", ""))
	var foe_name := foe
	if GameDB.get_fighter(foe).has("name"):
		foe_name = String(GameDB.get_fighter(foe)["name"])
	var first := G.current_chapter == 1 and G.current_level == 0
	var tips: Array = []
	if first:
		tips = [
			"移动 A/D，跳 W，格挡 S（举盾时按攻击=举盾抽人）",
			"轻击 J，重击 K，冲刺 L —— 打赢我，就算出师！",
		]
	else:
		tips = ["对手是 %s，别留手，上！" % foe_name]
	# 横幅
	var banner := Panel.new()
	banner.position = Vector2(240, 200)
	banner.size = Vector2(800, 240)
	banner.add_theme_stylebox_override("panel", UITheme.panel_style())
	add_child(banner)
	# 引路人 Mj 立绘（倒挂小蜘蛛侠）
	if ResourceLoader.exists("res://assets/ui/mj_guide.png"):
		var mj := TextureRect.new()
		mj.texture = load("res://assets/ui/mj_guide.png")
		mj.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mj.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mj.size = Vector2(130, 220)
		mj.position = Vector2(14, 12)
		mj.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner.add_child(mj)
	var who := Label.new()
	who.text = "引路人 · Mj"
	who.position = Vector2(150, 20)
	who.size = Vector2(630, 34)
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	who.add_theme_font_size_override("font_size", 24)
	who.add_theme_color_override("font_color", UITheme.C_BLUE)
	banner.add_child(who)
	var main := Label.new()
	if first:
		main.text = "我是 Mj，你的引路人。来，用我练手！"
	else:
		main.text = "第 %d 章 · 对手 %s" % [G.current_chapter + 1, foe_name]
	main.position = Vector2(150, 62)
	main.size = Vector2(630, 40)
	main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main.add_theme_font_size_override("font_size", 26)
	main.add_theme_color_override("font_color", UITheme.C_GOLD)
	banner.add_child(main)
	for i in tips.size():
		var l := Label.new()
		l.text = tips[i]
		l.position = Vector2(150, 118 + i * 34)
		l.size = Vector2(630, 30)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 17)
		l.add_theme_color_override("font_color", Color(0.85, 0.85, 0.95))
		banner.add_child(l)
	var go := Label.new()
	go.text = "点击任意处 / 空格 —— 直接开打"
	go.position = Vector2(150, 196)
	go.size = Vector2(630, 28)
	go.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	go.add_theme_font_size_override("font_size", 15)
	go.add_theme_color_override("font_color", Color(0.6, 0.75, 0.9))
	banner.add_child(go)
	# 自动 4 秒后开打（回调式，不 await 场景方法）
	var tree := get_tree()
	tree.create_timer(4.0).timeout.connect(func():
		if is_instance_valid(self) and is_inside_tree():
			_goto_arena())
	skip_intro = true

var skip_intro := false

func _unhandled_input(event: InputEvent) -> void:
	if not skip_intro or G.battle_over:
		return
	var confirm := false
	if event is InputEventKey and event.pressed and (event.keycode == KEY_SPACE or event.keycode == KEY_ENTER):
		confirm = true
	if event is InputEventMouseButton and event.pressed:
		confirm = true
	if confirm:
		skip_intro = false
		_goto_arena()

# ---------------- 战后 ----------------

func _on_won() -> void:
	var lv := _level()
	var first_clear: bool = not (str(G.current_chapter) + "_" + str(G.current_level) in SaveMgr.progress["cleared_levels"])
	var base_exp := int(lv.get("reward", {}).get("exp", 60))
	var exp_gain := int(base_exp * 1.5) if first_clear else base_exp
	var res: Dictionary = SaveMgr.award_exp(G.p1_fighter, exp_gain)
	SaveMgr.mark_cleared(G.current_chapter, G.current_level)
	if G.current_level + 1 < levels.size():
		SaveMgr.unlock_level(G.current_chapter, G.current_level + 1)
	var panel := _result_panel("胜利！")
	_show_grade_and_rewards(panel, exp_gain, res)
	var next := Button.new()
	if G.current_level + 1 < levels.size():
		next.text = "下一关"
		next.pressed.connect(func():
			G.current_level += 1
			G.goto_scene("res://scenes/story/story_flow.tscn"))
	else:
		next.text = "章节通关！"
		if int(SaveMgr.progress.get("cleared_chapters", 0)) < G.current_chapter:
			SaveMgr.progress["cleared_chapters"] = G.current_chapter
		SaveMgr.save_game()
		# 通关解锁角色
		if GameDB.UNLOCK_BY_CHAPTER.has(G.current_chapter):
			var uid: String = str(GameDB.UNLOCK_BY_CHAPTER[G.current_chapter])
			if not SaveMgr.is_char_unlocked(uid):
				SaveMgr.unlock_char(uid)
				var uname := str(GameDB.get_fighter(uid).get("name", uid))
				var unlock_l := Label.new()
				unlock_l.text = "🎉 解锁新角色：%s（可在选角界面出战）" % uname
				unlock_l.position = Vector2(0, 470)
				unlock_l.size = Vector2(1280, 40)
				unlock_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				unlock_l.add_theme_font_size_override("font_size", 24)
				unlock_l.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
				add_child(unlock_l)
		next.pressed.connect(func(): G.goto_scene("res://scenes/chapter_select.tscn"))
	next.position = Vector2(550, 560)
	next.custom_minimum_size = Vector2(180, 52)
	UITheme.style_button(next, Color(0.16, 0.45, 0.3), UITheme.C_GREEN)
	add_child(next)

func _on_lost() -> void:
	var panel := _result_panel("败北……")
	var retry := Button.new()
	retry.text = "再次挑战"
	retry.position = Vector2(440, 480)
	retry.custom_minimum_size = Vector2(180, 52)
	UITheme.style_button(retry, Color(0.55, 0.25, 0.22), Color(1, 0.6, 0.5))
	retry.pressed.connect(func(): _goto_arena())
	add_child(retry)
	var quit := Button.new()
	quit.text = "撤退"
	quit.position = Vector2(660, 480)
	quit.custom_minimum_size = Vector2(180, 52)
	UITheme.style_button(quit, Color(0.25, 0.25, 0.4), Color(0.5, 0.5, 0.7))
	quit.pressed.connect(func(): G.goto_scene("res://scenes/chapter_select.tscn"))
	add_child(quit)

func _result_panel(title_text: String) -> Panel:
	var panel := Panel.new()
	panel.position = Vector2(340, 90)
	panel.size = Vector2(600, 520)
	panel.add_theme_stylebox_override("panel", UITheme.panel_style())
	add_child(panel)
	var t := Label.new()
	t.text = title_text
	t.position = Vector2(0, 20)
	t.size = Vector2(600, 44)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", UITheme.display_font())
	t.add_theme_font_size_override("font_size", 32)
	t.add_theme_color_override("font_color", UITheme.C_GOLD)
	t.add_theme_color_override("font_outline_color", UITheme.INK)
	t.add_theme_constant_override("outline_size", 8)
	panel.add_child(t)
	panel.name = "ResultPanel"
	return panel

## 大号评级 + 奖励列表
func _show_grade_and_rewards(panel: Panel, exp_gain: int, res: Dictionary) -> void:
	var grade: String = G.last_battle_grade
	var p_lv := int(SaveMgr.fighters.get(G.p1_fighter, {}).get("level", 1))

	# 大号评级字母
	if grade != "":
		var g := Label.new()
		g.text = grade
		g.position = Vector2(0, 70)
		g.size = Vector2(600, 110)
		g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		g.add_theme_font_override("font", UITheme.display_font())
		g.add_theme_font_size_override("font_size", 96)
		g.add_theme_color_override("font_color", G.grade_color(grade))
		g.add_theme_color_override("font_outline_color", UITheme.INK)
		g.add_theme_constant_override("outline_size", 14)
		g.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		g.add_theme_constant_override("shadow_offset_x", 0)
		g.add_theme_constant_override("shadow_offset_y", 6)
		panel.add_child(g)
		# 用时
		var sub := Label.new()
		sub.text = "用时 %s · 角色 Lv%d" % [G.fmt_duration(G.last_battle_seconds), p_lv]
		sub.position = Vector2(0, 182)
		sub.size = Vector2(600, 26)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.add_theme_font_size_override("font_size", 16)
		sub.add_theme_color_override("font_color", Color(0.75, 0.8, 0.9))
		panel.add_child(sub)

	# 奖励列表（真实贴图图标 + 文字，不用表情符号）
	var rewards_y := 225
	var rewards := []
	rewards.append(["res://assets/icons/flat-star.png", "获得经验  " + str(exp_gain)])
	if int(res.get("levels", 0)) > 0:
		rewards.append(["res://assets/icons/lightning-storm.png", "升级！+" + str(int(res["levels"])) + " 级  ·  +" + str(int(res["points"])) + " 技能点"])
	# 战利品（这局打到的都进背包，可在市场出售）
	if G.dog_milk_count > 0:
		rewards.append(["res://assets/icons/wild-dog-milk.png", "野生狗奶  x" + str(G.dog_milk_count)])
	if G.eyemask_count > 0:
		rewards.append(["res://assets/icons/eyemask.png", "蛋小黑眼罩  x" + str(G.eyemask_count)])
	if G.red_eyes_count > 0:
		rewards.append(["res://assets/icons/red_eyes.png", "红眼  x" + str(G.red_eyes_count)])
	if G.red_envelope_count > 0:
		rewards.append(["res://assets/icons/punch-blast.png", "红包  x" + str(G.red_envelope_count)])

	for i in rewards.size():
		var r := HBoxContainer.new()
		r.position = Vector2(60, rewards_y + i * 36)
		r.size = Vector2(560, 32)
		r.alignment = BoxContainer.ALIGNMENT_CENTER
		r.add_theme_constant_override("separation", 10)
		var icon_path: String = rewards[i][0]
		if ResourceLoader.exists(icon_path):
			var ic := TextureRect.new()
			ic.texture = load(icon_path)
			ic.custom_minimum_size = Vector2(26, 26)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			r.add_child(ic)
		var txt := Label.new()
		txt.text = str(rewards[i][1])
		txt.add_theme_font_size_override("font_size", 18)
		txt.add_theme_color_override("font_color", Color(0.9, 0.92, 0.98))
		r.add_child(txt)
		panel.add_child(r)
