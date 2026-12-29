extends Node
## 选角界面 v2：对战式选人（左右立绘面板 + 中央 6x4 网格 + 倒计时 + 键鼠双操作）
## 格子状态：空闲/悬停/选中未锁定/锁定/不可选（见底部反馈表）

const CELL_W := 100
const CELL_H := 118
const COLS := 6

var picking := 1
var pick1 := ""
var ids: Array = []
var cells: Array = []            # {btn, sb, stamp, lock_ic, id}
var sel := {"1": 0, "2": 0}      # 键盘光标索引
var locked := {"1": "", "2": ""} # 已锁定角色
var time_left := 10.0
var cd_label: Label
var status1: Label
var status2: Label
var panel1: Dictionary = {}
var panel2: Dictionary = {}
var pulsing: Array = []          # 处于"选中未锁定"的 cell

func _ready() -> void:
	picking = 1
	pick1 = ""
	locked = {"1": "", "2": ""}
	UITheme.screen_bg(self)
	UITheme.starfield(self, 22)
	# 顶部条：和主菜单同一套视觉
	var topbar := ColorRect.new()
	topbar.position = Vector2(0, 0)
	topbar.size = Vector2(1280, 76)
	topbar.color = Color(0.02, 0.03, 0.06, 0.62)
	topbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(topbar)
	var topline := ColorRect.new()
	topline.position = Vector2(0, 75)
	topline.size = Vector2(1280, 1)
	topline.color = Color(1.0, 0.79, 0.29, 0.3)
	topline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(topline)
	ids = GameDB.fighters.keys()
	# Mj 是引路人 NPC，不可选
	ids = ids.filter(func(x): return not GameDB.fighters[x].get("hidden", false))

	# ---- 顶栏：模式名 / 倒计时 / 规则提示 ----
	var mode_l := Label.new()
	mode_l.position = Vector2(40, 20)
	mode_l.size = Vector2(400, 30)
	mode_l.add_theme_font_override("font", UITheme.display_font())
	mode_l.add_theme_font_size_override("font_size", 22)
	mode_l.add_theme_color_override("font_color", UITheme.C_GOLD)
	mode_l.add_theme_color_override("font_outline_color", UITheme.INK)
	mode_l.add_theme_constant_override("outline_size", 6)
	mode_l.text = _mode_name()
	add_child(mode_l)
	cd_label = Label.new()
	cd_label.position = Vector2(560, 8)
	cd_label.size = Vector2(160, 52)
	cd_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cd_label.add_theme_font_override("font", UITheme.display_font())
	cd_label.add_theme_font_size_override("font_size", 36)
	cd_label.add_theme_color_override("font_color", UITheme.C_GOLD)
	cd_label.add_theme_color_override("font_outline_color", UITheme.INK)
	cd_label.add_theme_constant_override("outline_size", 8)
	add_child(cd_label)
	var rule := Label.new()
	rule.position = Vector2(740, 22)
	rule.size = Vector2(500, 28)
	rule.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rule.add_theme_font_size_override("font_size", 15)
	rule.add_theme_color_override("font_color", Color(0.65, 0.68, 0.8))
	rule.text = "悬停预览 · 确认锁定 · 倒计时结束自动锁定"
	add_child(rule)

	# ---- 左右立绘面板 ----
	panel1 = _build_side_panel(Vector2(24, 96), 1)
	panel2 = _build_side_panel(Vector2(984, 96), 2)

	# ---- 中央角色网格 ----
	var grid := GridContainer.new()
	grid.columns = COLS
	grid.position = Vector2(320, 118)
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	add_child(grid)
	for i in ids.size():
		var id := str(ids[i])
		var c := _build_cell(id)
		grid.add_child(c["btn"])
		cells.append(c)
	# 空格子占位（保持 6 列网格形状）
	for j in range(ids.size(), mini(COLS * 4, COLS * ((ids.size() + COLS - 1) / COLS))):
		var pad := Control.new()
		pad.custom_minimum_size = Vector2(CELL_W, CELL_H)
		grid.add_child(pad)

	# ---- 底部操作提示 ----
	var hint := Label.new()
	hint.position = Vector2(0, 662)
	hint.size = Vector2(1280, 30)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", Color(0.6, 0.63, 0.75))
	if G.mode == "vs":
		hint.text = "1P: A/D 移动 J 确认 S 取消      2P: ←/→ 移动 小键盘1 确认 小键盘2 取消      鼠标点击可直接锁定"
	else:
		hint.text = "A/D 或 ←/→ 移动，J 确认 · 鼠标点击选择"
	add_child(hint)
	var back := Button.new()
	back.text = "返回"
	back.position = Vector2(24, 655)
	back.custom_minimum_size = Vector2(90, 40)
	UITheme.style_button(back, Color(0.25, 0.25, 0.4), Color(0.5, 0.5, 0.7))
	back.pressed.connect(func(): G.goto_scene("res://scenes/main_menu.tscn"))
	add_child(back)

	_refresh_all()
	if G.mode == "vs":
		cd_label.visible = true
	else:
		cd_label.visible = false

func _mode_name() -> String:
	match G.mode:
		"story":
			return "剧情闯关 · 选择主角"
		"vs":
			return "双人对战 · 依次选角"
		"skills":
			return "技能树 · 选择培养角色"
		"endless":
			return "无尽模式 · 选择出战角色"
		"custom":
			return "自定义工坊 · 选择你的角色"
		"extreme":
			return "极限模式 · 1滴血 · 选择出战角色"
		_:
			return "选择角色"

# ---------------- 面板 ----------------

func _build_side_panel(pos: Vector2, player: int) -> Dictionary:
	var panel := Panel.new()
	panel.position = pos
	panel.size = Vector2(272, 546)
	panel.add_theme_stylebox_override("panel", UITheme.panel_style())
	add_child(panel)
	var border_col := _player_color(player)
	var pb := StyleBoxFlat.new()
	pb.bg_color = Color(0.1, 0.1, 0.2, 0.6)
	pb.border_color = border_col
	pb.set_border_width_all(2)
	pb.set_corner_radius_all(12)
	panel.add_theme_stylebox_override("panel", pb)
	# 顶部强调线 + 竖向高光，纯色面板立刻有层次
	var accent := ColorRect.new()
	accent.color = border_col
	accent.position = Vector2(16, 0)
	accent.size = Vector2(240, 3)
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(accent)
	UITheme.sheen(panel, 0.08)
	var portrait := TextureRect.new()
	portrait.position = Vector2(26, 18)
	portrait.size = Vector2(220, 250)
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	panel.add_child(portrait)
	var name_l := Label.new()
	name_l.position = Vector2(0, 282)
	name_l.size = Vector2(272, 34)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.add_theme_font_override("font", UITheme.display_font())
	name_l.add_theme_font_size_override("font_size", 24)
	name_l.add_theme_color_override("font_color", border_col)
	name_l.add_theme_color_override("font_outline_color", UITheme.INK)
	name_l.add_theme_constant_override("outline_size", 6)
	panel.add_child(name_l)
	var title_l := Label.new()
	title_l.position = Vector2(0, 318)
	title_l.size = Vector2(272, 24)
	title_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_l.add_theme_font_size_override("font_size", 14)
	title_l.add_theme_color_override("font_color", Color(0.65, 0.68, 0.8))
	panel.add_child(title_l)
	var status := Label.new()
	status.position = Vector2(0, 352)
	status.size = Vector2(272, 26)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 16)
	status.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	panel.add_child(status)
	var attrs := Label.new()
	attrs.position = Vector2(0, 392)
	attrs.size = Vector2(272, 130)
	attrs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	attrs.add_theme_font_size_override("font_size", 15)
	attrs.add_theme_color_override("font_color", Color(0.75, 0.78, 0.9))
	panel.add_child(attrs)
	var who := Label.new()
	who.text = "1P" if player == 1 else "2P"
	who.position = Vector2(10, 8)
	who.add_theme_font_size_override("font_size", 20)
	who.add_theme_color_override("font_color", border_col)
	panel.add_child(who)
	return {"panel": panel, "portrait": portrait, "name": name_l, "title": title_l,
		"status": status, "attrs": attrs}

func _player_color(player: int) -> Color:
	return Color(1.0, 0.55, 0.25) if player == 1 else Color(0.35, 0.75, 1.0)

func _portrait_tex(id: String) -> Texture2D:
	var d: Dictionary = GameDB.fighters.get(id, {})
	var spr: Dictionary = d.get("sprite", {})
	if spr.has("sheet") and ResourceLoader.exists(str(spr["sheet"])):
		var meta_path: String = String(spr["sheet"]).get_basename() + ".json"
		if FileAccess.file_exists(meta_path):
			var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
			if meta is Dictionary:
				var idle: Dictionary = meta.get("anims", {}).get("idle", {})
				if not idle.is_empty():
					var at := AtlasTexture.new()
					at.atlas = load(str(spr["sheet"]))
					var fw := int(meta.get("frame_w", 200))
					var fh := int(meta.get("frame_h", 200))
					at.region = Rect2(0, int(idle.get("row", 0)) * fh, fw, fh)
					return at
	return null

func _update_panel(player: int, id: String) -> void:
	var p: Dictionary = panel1 if player == 1 else panel2
	var d: Dictionary = GameDB.fighters.get(id, {})
	p["portrait"].texture = _portrait_tex(id)
	p["name"].text = str(d.get("name", id))
	p["title"].text = str(d.get("title", ""))
	var st: Dictionary = d.get("stats", {})
	var cd_scale := 10.0 / (10.0 + maxf(0.0, float(st.get("energy_regen", 8)) - 8.0))
	var cds := {"skill1": 8.0, "skill2": 14.0, "skill3": 20.0}
	var cd_txt := ""
	var mv: Dictionary = d.get("moves", {})
	for sid in ["skill1", "skill2", "skill3"]:
		if mv.has(sid):
			cd_txt += "\n" + str(mv[sid].get("name", sid)) + " 冷却 " + String.num(float(mv[sid].get("cd", cds[sid])) * cd_scale, 1) + "s"
	p["attrs"].text = "HP " + str(int(st.get("hp", 100))) + "\n攻击倍率 " + String.num(float(st.get("atk_mul", 1.0)), 2) + cd_txt
	if locked[str(player)] != "":
		p["status"].text = "已锁定"
		p["status"].add_theme_color_override("font_color", _player_color(player))
	else:
		p["status"].text = "选择中…"
		p["status"].add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))

# ---------------- 格子 ----------------

func _build_cell(id: String) -> Dictionary:
	var d: Dictionary = GameDB.fighters.get(id, {})
	var b := Button.new()
	b.custom_minimum_size = Vector2(CELL_W, CELL_H)
	b.pivot_offset = Vector2(CELL_W / 2.0, CELL_H / 2.0)
	var sb := UITheme.button_style_gradient(
		Color(0.16, 0.18, 0.30), Color(0.07, 0.08, 0.14), Color(1, 1, 1, 0.10), 12)
	sb.set_border_width_all(0)
	b.add_theme_stylebox_override("normal", sb)
	var sb_h := sb.duplicate()
	b.add_theme_stylebox_override("hover", sb_h)
	var sb_p := sb.duplicate()
	b.add_theme_stylebox_override("pressed", sb_p)
	UITheme.sheen(b, 0.10)
	var tex := _portrait_tex(id)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.size = Vector2(CELL_W - 8, 86)
		tr.position = Vector2(4, 4)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tr)
	var nm := Label.new()
	nm.text = str(d.get("name", id))
	nm.position = Vector2(0, 92)
	nm.size = Vector2(CELL_W, 22)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.add_theme_font_override("font", UITheme.display_font())
	nm.add_theme_font_size_override("font_size", 14)
	nm.add_theme_color_override("font_color", UITheme.C_TEXT)
	nm.add_theme_color_override("font_outline_color", UITheme.INK)
	nm.add_theme_constant_override("outline_size", 4)
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(nm)
	var stamp := Label.new()
	stamp.text = ""
	stamp.position = Vector2(14, 30)
	stamp.size = Vector2(CELL_W - 28, 50)
	stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stamp.add_theme_font_size_override("font_size", 42)
	stamp.rotation = -0.3
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(stamp)
	var lock_ic := Label.new()
	lock_ic.text = "🔒"
	lock_ic.position = Vector2(0, 40)
	lock_ic.size = Vector2(CELL_W, 40)
	lock_ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lock_ic.add_theme_font_size_override("font_size", 30)
	lock_ic.visible = false
	lock_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(lock_ic)
	var idx := cells.size()
	b.mouse_entered.connect(func(): _on_hover(idx))
	b.mouse_exited.connect(func(): _on_unhover(idx))
	b.pressed.connect(func(): _on_cell_pressed(idx))
	return {"btn": b, "sb": sb, "stamp": stamp, "lock_ic": lock_ic, "id": id}

func _cell_state(i: int) -> String:
	var id := str(cells[i]["id"])
	# 角色未解锁：灰锁（任何模式都不可选）
	if not SaveMgr.is_char_unlocked(id):
		return "charlocked"
	if G.mode == "vs":
		if locked["1"] == id:
			return "locked1"
		if locked["2"] == id:
			return "locked2"
		if locked["1"] != "" and locked["2"] == "" and picking == 2:
			return "unavailable"  # 已被 1P 锁定的不能再选
	return "idle"

func _refresh_cell(i: int) -> void:
	var c: Dictionary = cells[i]
	var b: Button = c["btn"]
	var sb: StyleBoxFlat = c["sb"]
	var state := _cell_state(i)
	var sel_idx := int(sel[str(picking)])
	var is_sel: bool = i == sel_idx and locked[str(picking)] == ""
	var is_hover := b.has_focus() == false and b.is_hovered()
	b.scale = Vector2.ONE
	c["stamp"].text = ""
	c["stamp"].visible = false
	c["lock_ic"].visible = false
	b.modulate = Color(1, 1, 1)
	sb.set_border_width_all(0)
	match state:
		"locked1", "locked2":
			var pnum := 1 if state == "locked1" else 2
			var col := _player_color(pnum)
			sb.bg_color = Color(0.16, 0.16, 0.3)
			sb.set_border_width_all(4)
			sb.border_color = col
			b.modulate = Color(1.15, 1.15, 1.15)  # 高饱和
			c["stamp"].text = str(pnum) + "P"
			c["stamp"].visible = true
			c["stamp"].add_theme_color_override("font_color", col)
			if i in pulsing:
				pulsing.erase(i)
		"unavailable", "charlocked":
			b.disabled = true
			b.modulate = Color(0.45, 0.45, 0.45)
			c["lock_ic"].visible = true
			if state == "charlocked":
				b.modulate = Color(0.32, 0.32, 0.38)  # 未解锁更暗
			if i in pulsing:
				pulsing.erase(i)
		_:
			b.disabled = false
			sb.bg_color = Color(0.13, 0.14, 0.24)
			if is_sel:
				sb.set_border_width_all(3)
				sb.border_color = _player_color(picking)
				if not i in pulsing:
					pulsing.append(i)
			elif is_hover:
				b.scale = Vector2(1.08, 1.08)
				sb.set_border_width_all(2)
				sb.border_color = _player_color(picking) * Color(1, 1, 1, 0.7)
				b.modulate = Color(1, 1, 1)
				if i in pulsing:
					pulsing.erase(i)
			else:
				b.modulate = Color(0.8, 0.8, 0.8)  # 空闲 80% 亮度
				if i in pulsing:
					pulsing.erase(i)

func _refresh_all() -> void:
	for i in cells.size():
		_refresh_cell(i)
	_update_panels()

func _update_panels() -> void:
	if G.mode == "vs":
		var cur := _cur_id()
		if cur != "":
			_update_panel(picking, cur)
		var other := 2 if picking == 1 else 1
		var oid: String = locked[str(other)]
		if oid != "":
			_update_panel(other, oid)
		else:
			_update_panel_empty(other)
	else:
		_update_panel(1, _cur_id())
		_update_panel_empty(2)

func _update_panel_empty(player: int) -> void:
	var p: Dictionary = panel1 if player == 1 else panel2
	p["portrait"].texture = null
	p["name"].text = "待选择"
	p["title"].text = ""
	p["status"].text = ""
	p["attrs"].text = ""

func _cur_id() -> String:
	var i := int(sel[str(picking)])
	if i >= 0 and i < cells.size():
		return str(cells[i]["id"])
	return ""

# ---------------- 交互 ----------------

func _on_hover(i: int) -> void:
	if _cell_state(i) in ["locked1", "locked2", "unavailable"]:
		return
	sel[str(picking)] = i
	Sfx.play("move")
	_refresh_all()

func _on_unhover(_i: int) -> void:
	_refresh_all()

func _on_cell_pressed(i: int) -> void:
	var state := _cell_state(i)
	if state == "unavailable":
		Sfx.play("error")
		return
	if state in ["locked1", "locked2"]:
		Sfx.play("error")
		return
	if state == "charlocked":
		Sfx.play("error")  # 角色未解锁
		return
	_lock_in(i)

func _lock_in(i: int) -> void:
	var id := str(cells[i]["id"])
	if not SaveMgr.is_char_unlocked(id):
		Sfx.play("error")
		return
	Sfx.play("lock")
	if G.mode != "vs":
		_confirm(id)
		return
	locked[str(picking)] = id
	if picking == 1:
		pick1 = id
		picking = 2
		sel["2"] = _next_free(0)
		time_left = 10.0
		Sfx.play("confirm")
		_refresh_all()
	else:
		locked["2"] = id
		_refresh_all()
		G.start_vs(pick1, id)
		G.goto_scene("res://scenes/battle/arena.tscn")

func _next_free(start: int) -> int:
	for j in range(start, cells.size()):
		if _cell_state(j) == "idle":
			return j
	return mini(start, cells.size() - 1)

func _confirm(id: String) -> void:
	match G.mode:
		"story":
			G.p1_fighter = id
			G.goto_scene("res://scenes/chapter_select.tscn")
		"skills":
			G.p1_fighter = id
			G.goto_scene("res://scenes/skill_tree.tscn")
		"custom":
			G.p1_fighter = id
			G.goto_scene("res://scenes/workshop.tscn")
		"endless":
			G.p1_fighter = id
			# 有同角色存档进度则继续，否则开新跑并记录第 1 层
			var run: Dictionary = SaveMgr.load_endless_run()
			if not run.is_empty() and str(run.get("fighter", "")) == id:
				G.endless_floor = int(run.get("floor", 1))
				G.endless_player_hp = int(run.get("hp", -1))
				G.endless_buffs = run.get("buffs", {})
				G.endless_preview = run.get("preview", {})
				if G.endless_preview.is_empty():
					G.endless_preview = G.gen_endless_floor(G.endless_floor)
			else:
				G.endless_floor = 1
				G.endless_player_hp = -1
				G.endless_buffs = {}
				G.endless_preview = G.gen_endless_floor(1)
				SaveMgr.save_endless_run({
					"fighter": id, "floor": 1, "hp": -1,
					"buffs": {}, "preview": G.endless_preview,
				})
			G.goto_scene("res://scenes/battle/arena.tscn")
		"extreme":
			G.p1_fighter = id
			G.extreme_streak = 0
			G.start_extreme()
			G.goto_scene("res://scenes/battle/arena.tscn")
		"vs":
			pass

func _unhandled_input(event: InputEvent) -> void:
	if G.mode == "vs":
		var left_a := "p1_left" if picking == 1 else "p2_left"
		var right_a := "p1_right" if picking == 1 else "p2_right"
		var ok_a := "p1_light" if picking == 1 else "p2_light"
		var no_a := "p1_heavy" if picking == 1 else "p2_heavy"
		if event.is_action_pressed(left_a):
			_move_sel(-1)
		elif event.is_action_pressed(right_a):
			_move_sel(1)
		elif event.is_action_pressed(ok_a):
			var st := _cell_state(int(sel[str(picking)]))
			if st == "idle":
				_lock_in(int(sel[str(picking)]))
			else:
				Sfx.play("error")
		elif event.is_action_pressed(no_a) and picking == 2 and locked["2"] == "":
			# 取消 1P 锁定，回到 1P
			locked["1"] = ""
			pick1 = ""
			picking = 1
			Sfx.play("move")
			_refresh_all()
	else:
		if event.is_action_pressed("p1_left") or event.is_action_pressed("p2_left"):
			_move_sel(-1)
		elif event.is_action_pressed("p1_right") or event.is_action_pressed("p2_right"):
			_move_sel(1)
		elif event.is_action_pressed("p1_light") or event.is_action_pressed("p2_light") \
				or event.is_action_pressed("ui_confirm"):
			var st := _cell_state(int(sel[str(picking)]))
			if st == "idle":
				Sfx.play("confirm")
				_confirm(_cur_id())

func _move_sel(dir: int) -> void:
	var key := str(picking)
	var i := int(sel[key])
	var n := cells.size()
	for _step in n:
		i = wrapi(i + dir, 0, n)
		if _cell_state(i) == "idle":
			break
	sel[key] = i
	Sfx.play("move")
	_refresh_all()

func _process(delta: float) -> void:
	# 选中脉冲呼吸
	var t := Time.get_ticks_msec() / 1000.0
	var k := (sin(t * 6.0) + 1.0) * 0.5
	for i in pulsing:
		if i < cells.size():
			var c: Dictionary = cells[i]
			if is_instance_valid(c["btn"]):
				var base := _player_color(picking)
				(c["sb"] as StyleBoxFlat).border_color = base.lerp(Color(1, 1, 1), k * 0.5)
	# 倒计时（仅 vs）
	if G.mode == "vs" and locked["2"] == "":
		time_left -= delta
		cd_label.text = str(maxi(0, ceili(time_left)))
		cd_label.add_theme_color_override("font_color",
			UITheme.C_GOLD if time_left > 3.0 else Color(1, 0.35, 0.3))
		if time_left <= 0.0:
			time_left = 10.0
			var i := int(sel[str(picking)])
			if _cell_state(i) != "idle":
				i = _next_free(0)
			_lock_in(i)
