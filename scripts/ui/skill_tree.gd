extends Node
## 技能树：圆形图标节点 + 发光连线 + 改键面板（UI v2）

var fid: String
var tree_data: Dictionary
var nodes: Array = []
var buttons := {}
var info: Label
var points_label: Label
var selected: String = ""
var bind_buttons := {}
var bind_hint: Label

func _ready() -> void:
	fid = G.p1_fighter
	tree_data = GameDB.get_skill_tree(fid)
	nodes = tree_data.get("nodes", [])
	UITheme.screen_bg(self, false, Color("#1C1830"), UITheme.C_BG_DEEP)
	UITheme.starfield(self, 22)

	var fd: Dictionary = SaveMgr.fighters.get(fid, {})
	var d: Dictionary = GameDB.get_fighter(fid)
	var title := UITheme.title_label(
		"%s 的技能树（Lv%d）" % [d.get("name", fid), int(fd.get("level", 1))],
		32, UITheme.C_GOLD, UITheme.INK, 8)
	title.position = Vector2(0, 22)
	title.size = Vector2(1280, 48)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)

	points_label = Label.new()
	points_label.position = Vector2(0, 74)
	points_label.size = Vector2(1280, 30)
	points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	points_label.add_theme_font_size_override("font_size", 20)
	points_label.add_theme_color_override("font_color", UITheme.C_GREEN)
	add_child(points_label)

	# 连线：已学段金色，未学暗色
	var lines := Node2D.new()
	add_child(lines)
	var pos_map := _node_positions()
	for n in nodes:
		for req in n.get("requires", []):
			if pos_map.has(n["id"]) and pos_map.has(req):
				var ln := Line2D.new()
				ln.add_point(pos_map[req])
				ln.add_point(pos_map[n["id"]])
				ln.width = 4.0
				var learned: Array = SaveMgr.fighters.get(fid, {}).get("learned", [])
				var both := str(req) in learned and str(n["id"]) in learned
				ln.default_color = Color(1.0, 0.8, 0.3, 0.85) if both else Color(0.32, 0.32, 0.48, 0.8)
				lines.add_child(ln)

	for n in nodes:
		var pos: Vector2 = pos_map.get(n.get("id", ""), Vector2.ZERO)
		var nid := str(n.get("id", ""))
		var b := Button.new()
		b.text = ""
		b.position = pos - Vector2(50, 50)
		b.custom_minimum_size = Vector2(100, 100)
		b.add_theme_stylebox_override("normal", UITheme.node_style(Color(0.16, 0.16, 0.28), Color(0.4, 0.4, 0.6)))
		b.add_theme_stylebox_override("hover", UITheme.node_style(Color(0.22, 0.22, 0.38), UITheme.C_GOLD))
		b.add_theme_stylebox_override("pressed", UITheme.node_style(Color(0.12, 0.12, 0.2), UITheme.C_GOLD))
		b.add_theme_stylebox_override("focus", UITheme.node_style(Color(0.16, 0.16, 0.28), UITheme.C_GOLD))
		var icon_path := str(n.get("icon", ""))
		if icon_path != "" and ResourceLoader.exists(icon_path):
			b.icon = load(icon_path)
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 56)
		b.pressed.connect(func(): _on_node_clicked(nid))
		add_child(b)
		buttons[nid] = b
		# 节点名称
		var lb := Label.new()
		lb.text = str(n.get("name", ""))
		lb.position = Vector2(pos.x - 80, pos.y + 52)
		lb.size = Vector2(160, 24)
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.add_theme_font_size_override("font_size", 14)
		lb.add_theme_color_override("font_color", Color(0.85, 0.85, 0.95))
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(lb)

	info = Label.new()
	info.position = Vector2(80, 560)
	info.size = Vector2(760, 60)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 18)
	info.add_theme_color_override("font_color", Color(0.9, 0.9, 1.0))
	add_child(info)
	var learn := Button.new()
	learn.text = "学习选中技能"
	learn.position = Vector2(440, 630)
	learn.custom_minimum_size = Vector2(240, 52)
	UITheme.style_button(learn, Color(0.16, 0.45, 0.3), UITheme.C_GREEN)
	learn.pressed.connect(_learn_selected)
	add_child(learn)
	var back := Button.new()
	back.text = "返回"
	back.position = Vector2(40, 640)
	UITheme.style_button(back, Color(0.25, 0.25, 0.4), Color(0.5, 0.5, 0.7))
	back.pressed.connect(func(): G.goto_scene("res://scenes/main_menu.tscn"))
	add_child(back)
	_build_keybind_panel()
	_refresh()

## 按键设置：点击按钮后按新键完成绑定（仅电脑端）
func _build_keybind_panel() -> void:
	var panel := Panel.new()
	panel.position = Vector2(880, 120)
	panel.size = Vector2(360, 420)
	panel.add_theme_stylebox_override("panel", UITheme.panel_style())
	add_child(panel)
	var t := Label.new()
	t.text = "按键设置（电脑端）"
	t.position = Vector2(0, 12)
	t.size = Vector2(360, 28)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 18)
	t.add_theme_color_override("font_color", UITheme.C_GOLD)
	panel.add_child(t)
	var defs := [
		["p1_light", "轻击"], ["p1_heavy", "重击"], ["p1_skill1", "技能1"],
		["p1_skill2", "技能2"], ["p1_dash", "冲刺"], ["p1_up", "跳跃"],
	]
	for i in defs.size():
		var act: String = defs[i][0]
		var nm: String = defs[i][1]
		var l := Label.new()
		l.text = nm
		l.position = Vector2(40, 56 + i * 48)
		l.add_theme_font_size_override("font_size", 17)
		panel.add_child(l)
		var b := Button.new()
		b.position = Vector2(180, 48 + i * 48)
		b.custom_minimum_size = Vector2(120, 38)
		UITheme.style_button(b, Color(0.18, 0.2, 0.34), Color(0.45, 0.5, 0.75))
		b.add_theme_font_size_override("font_size", 16)
		b.pressed.connect(func(): _start_rebind(act))
		panel.add_child(b)
		bind_buttons[act] = b
	bind_hint = Label.new()
	bind_hint.position = Vector2(0, 352)
	bind_hint.size = Vector2(360, 50)
	bind_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bind_hint.add_theme_font_size_override("font_size", 13)
	bind_hint.add_theme_color_override("font_color", UITheme.C_BLUE)
	panel.add_child(bind_hint)
	_refresh_binds()

func _start_rebind(act: String) -> void:
	G.waiting_rebind = act
	bind_hint.text = "按下任意键绑定到「" + _bind_name(act) + "」（ESC 取消）…"

func _bind_name(act: String) -> String:
	for d in [["p1_light", "轻击"], ["p1_heavy", "重击"], ["p1_skill1", "技能1"], ["p1_skill2", "技能2"], ["p1_dash", "冲刺"], ["p1_up", "跳跃"]]:
		if d[0] == act:
			return d[1]
	return act

func _unhandled_input(event: InputEvent) -> void:
	if G.waiting_rebind == "":
		return
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE:
			G.waiting_rebind = ""
			bind_hint.text = "已取消"
			return
		G.rebind_action(G.waiting_rebind, event.keycode)
		G.waiting_rebind = ""
		bind_hint.text = "绑定成功！"
		_refresh_binds()

func _refresh_binds() -> void:
	for act in bind_buttons:
		bind_buttons[act].text = G.key_label(act)

func _node_positions() -> Dictionary:
	# 简单分列布局：主线在左，分支往右
	var m := {}
	var col_count := {}
	for i in nodes.size():
		var n: Dictionary = nodes[i]
		var reqs: Array = n.get("requires", [])
		var col := 0
		if not reqs.is_empty():
			var p: Vector2 = m.get(reqs[0], Vector2(200, 360))
			col = int((p.x - 200) / 220.0) + 1
		col_count[col] = int(col_count.get(col, 0)) + 1
		var row := int(col_count[col]) - 1
		m[n.get("id", str(i))] = Vector2(200 + col * 220, 190 + row * 130)
	return m

func _node_by_id(id: String) -> Dictionary:
	for n in nodes:
		if str(n.get("id", "")) == id:
			return n
	return {}

func _on_node_clicked(nid: String) -> void:
	selected = nid
	var n := _node_by_id(nid)
	var fd: Dictionary = SaveMgr.fighters.get(fid, {})
	var learned: Array = fd.get("learned", [])
	var st := "已学习"
	if not nid in learned:
		st = "消耗 %d 技能点" % int(n.get("cost", 1))
	var req_txt := ""
	var missing := _missing_reqs(n)
	if not missing.is_empty():
		req_txt = "\n前置未满足：" + ", ".join(missing)
	info.text = str(n.get("name", "")) + "：" + str(n.get("desc", "")) + "\n[" + st + "]" + req_txt
	_refresh()

func _missing_reqs(n: Dictionary) -> Array:
	var learned: Array = SaveMgr.fighters.get(fid, {}).get("learned", [])
	var miss: Array = []
	for req in n.get("requires", []):
		if not str(req) in learned:
			miss.append(str(req))
	return miss

func _learn_selected() -> void:
	if selected == "":
		info.text = "先点选一个技能节点"
		return
	var n := _node_by_id(selected)
	if n.is_empty():
		return
	var missing := _missing_reqs(n)
	if not missing.is_empty():
		info.text = "前置技能未学习：" + ", ".join(missing)
		return
	var cost := int(n.get("cost", 1))
	if SaveMgr.learn_skill(fid, selected, cost):
		info.text = "已学习 " + str(n.get("name", ""))
	else:
		info.text = "技能点不足（需要 %d）" % cost
	_refresh()

func _refresh() -> void:
	var fd: Dictionary = SaveMgr.fighters.get(fid, {})
	points_label.text = "可用技能点：%d" % int(fd.get("skill_points", 0))
	var learned: Array = fd.get("learned", [])
	for nid in buttons:
		var b: Button = buttons[nid]
		if nid in learned:
			# 已学：绿色发亮
			b.add_theme_stylebox_override("normal", UITheme.node_style(Color(0.12, 0.35, 0.22), UITheme.C_GREEN))
			b.modulate = Color(1, 1, 1)
			b.disabled = false
		else:
			var n := _node_by_id(nid)
			if _missing_reqs(n).is_empty():
				# 可学：金色呼吸提醒
				b.add_theme_stylebox_override("normal", UITheme.node_style(Color(0.32, 0.26, 0.1), UITheme.C_GOLD))
				b.modulate = Color(1, 1, 1)
				var tw := b.create_tween().set_loops()
				tw.tween_property(b, "modulate", Color(1.25, 1.2, 0.9), 0.7)
				tw.tween_property(b, "modulate", Color(1, 1, 1), 0.7)
			else:
				# 锁定：暗灰
				b.add_theme_stylebox_override("normal", UITheme.node_style(Color(0.1, 0.1, 0.14), Color(0.25, 0.25, 0.32)))
				b.modulate = Color(0.5, 0.5, 0.55)
