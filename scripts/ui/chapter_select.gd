extends Node
## 章节选择：简洁关卡制 + 现代游戏UI风格

func _ready() -> void:
	UITheme.screen_bg(self, false, Color("#1A2038"), UITheme.C_BG_DEEP)
	UITheme.starfield(self, 18)

	var title := UITheme.title_label("选择关卡", 44, UITheme.C_GOLD, UITheme.INK, 10)
	title.position = Vector2(0, 26)
	title.size = Vector2(1280, 64)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)
	var tape := UITheme.sticker("选关", UITheme.C_RED, -0.10, 16)
	tape.position = Vector2(84, 40)
	add_child(tape)

	var subtitle := Label.new()
	subtitle.text = "当前进度：第 %d 关" % int(SaveMgr.progress.get("cleared_chapters", 0) + 1)
	subtitle.position = Vector2(0, 92)
	subtitle.size = Vector2(1280, 28)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 16)
	subtitle.add_theme_color_override("font_color", UITheme.C_TEXT_DIM)
	add_child(subtitle)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(80, 140)
	scroll.size = Vector2(1120, 500)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 20)
	scroll.add_child(grid)

	var level_colors = [
		Color(0.2, 0.5, 0.3), Color(0.2, 0.5, 0.3), Color(0.2, 0.5, 0.3),
		Color(0.2, 0.45, 0.5), Color(0.2, 0.45, 0.5), Color(0.2, 0.45, 0.5),
		Color(0.3, 0.35, 0.6), Color(0.3, 0.35, 0.6), Color(0.3, 0.35, 0.6),
		Color(0.5, 0.25, 0.5), Color(0.5, 0.25, 0.5), Color(0.5, 0.25, 0.5),
		Color(0.6, 0.25, 0.3), Color(0.6, 0.25, 0.3), Color(0.6, 0.25, 0.3),
	]
	var level_borders = [
		UITheme.C_GREEN, UITheme.C_GREEN, UITheme.C_GREEN,
		UITheme.C_BLUE, UITheme.C_BLUE, UITheme.C_BLUE,
		Color(0.5, 0.5, 1.0), Color(0.5, 0.5, 1.0), Color(0.5, 0.5, 1.0),
		UITheme.C_PURPLE, UITheme.C_PURPLE, UITheme.C_PURPLE,
		UITheme.C_RED, UITheme.C_RED, UITheme.C_RED,
	]

	for i in range(GameDB.chapter_order.size()):
		var n: int = GameDB.chapter_order[i]
		var unlocked: bool = SaveMgr.admin or int(SaveMgr.progress.get("cleared_chapters", 0)) >= int(n) - 1
		var cleared: bool = int(SaveMgr.progress.get("cleared_chapters", 0)) >= int(n)

		var b := Button.new()
		var check_mark := "✓ " if cleared else ""
		b.text = check_mark + "第%d关" % int(n) + ("" if unlocked else " 🔒")
		b.custom_minimum_size = Vector2(250, 100)
		b.add_theme_font_size_override("font_size", 24)
		b.disabled = not unlocked

		var color_idx: int = clampi(i, 0, level_colors.size() - 1)
		if unlocked:
			UITheme.style_button(b, level_colors[color_idx], level_borders[color_idx])
		else:
			b.modulate = Color(0.4, 0.4, 0.45)

		var cn := int(n)
		b.pressed.connect(func():
			G.start_story(cn, 0)
			G.goto_scene("res://scenes/story/story_flow.tscn"))
		grid.add_child(b)

	var info := Label.new()
	info.text = "通关关卡解锁新角色 · 胜利获得经验提升等级"
	info.position = Vector2(0, 655)
	info.size = Vector2(1280, 30)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 14)
	info.add_theme_color_override("font_color", UITheme.C_TEXT_DIM)
	add_child(info)

	var back := Button.new()
	back.text = "← 返回主菜单"
	back.position = Vector2(40, 650)
	back.custom_minimum_size = Vector2(160, 44)
	UITheme.style_button(back, Color(0.3, 0.3, 0.38), Color(0.5, 0.5, 0.6))
	back.pressed.connect(func(): G.goto_scene("res://scenes/main_menu.tscn"))
	add_child(back)
