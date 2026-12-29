extends Node
## 本地对战结算：显示胜者 + 再来一局 / 返回菜单

func _ready() -> void:
	UITheme.screen_bg(self, false, Color("#20142A"), UITheme.C_BG_DEEP)
	UITheme.rays(self, Vector2(640, 260), 520, Color(1, 0.8, 0.4, 0.06), 16)
	var win_id := G.p1_fighter if G.winner_side == 1 else G.p2_fighter
	var d: Dictionary = GameDB.get_fighter(win_id)
	var win_name := str(d.get("name", win_id))
	if G.mode == "custom" and G.winner_side == 2 and G.custom_name != "":
		win_name = G.custom_name
	var t := UITheme.title_label("玩家%d 获胜！\n%s · %s" % [G.winner_side, win_name, d.get("title", "")],
		48, Color("#FFD34E"), UITheme.INK, 12)
	t.position = Vector2(0, 180)
	t.size = Vector2(1280, 140)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_constant_override("line_spacing", 4)
	add_child(t)
	var tag := UITheme.sticker("WINNER", Color("#E24A3B"), 0.08, 16)
	tag.position = Vector2(96, 196)
	add_child(tag)
	_battle_grade_panel()

## 战斗评级：大号字母 + 用时 + 角色等级
func _battle_grade_panel() -> void:
	if G.last_battle_grade == "":
		return
	var p_lv := int(SaveMgr.fighters.get(G.p1_fighter, {}).get("level", 1))
	var g := Label.new()
	g.text = "评级  %s" % G.last_battle_grade
	g.position = Vector2(0, 330)
	g.size = Vector2(1280, 80)
	g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.add_theme_font_override("font", UITheme.display_font())
	g.add_theme_font_size_override("font_size", 64)
	g.add_theme_color_override("font_color", G.grade_color(G.last_battle_grade))
	g.add_theme_color_override("font_outline_color", UITheme.INK)
	g.add_theme_constant_override("outline_size", 12)
	g.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	g.add_theme_constant_override("shadow_offset_x", 0)
	g.add_theme_constant_override("shadow_offset_y", 5)
	add_child(g)
	var sub := Label.new()
	sub.text = "用时 %s · 角色 Lv%d" % [G.fmt_duration(G.last_battle_seconds), p_lv]
	sub.position = Vector2(0, 410)
	sub.size = Vector2(1280, 30)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 20)
	sub.add_theme_color_override("font_color", Color(0.85, 0.88, 0.95))
	add_child(sub)

	var again := Button.new()
	again.text = "再战一局"
	again.position = Vector2(440, 460)
	again.custom_minimum_size = Vector2(180, 52)
	UITheme.style_button(again, Color("#B23A2E"), Color("#FF8A6B"))
	again.pressed.connect(func():
		if G.mode == "custom":
			G.goto_scene("res://scenes/battle/arena.tscn")  # 重新捏好的对手再战
		else:
			G.start_vs(G.p1_fighter, G.p2_fighter)
			G.goto_scene("res://scenes/battle/arena.tscn"))
	add_child(again)

	var menu := Button.new()
	menu.text = "返回菜单"
	menu.position = Vector2(660, 460)
	menu.custom_minimum_size = Vector2(180, 52)
	UITheme.style_button(menu, Color(0.22, 0.24, 0.34), Color(0.55, 0.58, 0.72))
	menu.pressed.connect(func(): G.goto_scene("res://scenes/main_menu.tscn"))
	add_child(menu)
	# 按 Esc 也能退
	set_process_unhandled_input(true)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
		G.goto_scene("res://scenes/main_menu.tscn")
