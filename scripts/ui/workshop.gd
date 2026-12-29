extends Node
## 自定义工坊：捏对手（选角色+改数值+起名），保存预设，开打
## 流程：主菜单 → 选角(custom=选自己) → 工坊 → arena(mode=custom)

var foe_id := "laoda"
var foe_name := ""
var sliders := {}     # key -> HSlider
var val_labels := {}  # key -> Label
var foe_cards := {}

const KEYS := [
	{"k": "hp", "label": "对手血量", "min": 30.0, "max": 800.0, "step": 10.0, "def": 140.0},
	{"k": "atk", "label": "对手攻击倍率", "min": 0.3, "max": 4.0, "step": 0.1, "def": 1.0},
	{"k": "ai", "label": "对手 AI 凶狠度", "min": 0.1, "max": 1.0, "step": 0.05, "def": 0.6},
	{"k": "regen", "label": "对手能量回复/s", "min": 0.0, "max": 30.0, "step": 1.0, "def": 8.0},
	{"k": "p_hp", "label": "你的血量加成 %", "min": 50.0, "max": 300.0, "step": 10.0, "def": 100.0},
	{"k": "p_atk", "label": "你的攻击倍率", "min": 0.5, "max": 3.0, "step": 0.1, "def": 1.0},
]

func _ready() -> void:
	Engine.time_scale = 1.0
	UITheme.screen_bg(self, false, Color("#1A1C34"), UITheme.C_BG_DEEP)
	UITheme.starfield(self, 18)

	var title := UITheme.title_label("自定义工坊 · 造一个你想打的对手", 30, UITheme.C_GOLD, UITheme.INK, 8)
	title.position = Vector2(0, 14)
	title.size = Vector2(1280, 44)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)

	# 左：对手选择（4 卡）
	var sel_panel := _panel(Vector2(30, 76), Vector2(430, 300))
	var sel_title := _label("选对手", 18, UITheme.C_GOLD)
	sel_title.position = Vector2(50, 88)
	add_child(sel_title)
	var ids := GameDB.fighters.keys()
	# Mj 是引路人 NPC，不可选；未解锁角色也不进工坊对手池
	ids = ids.filter(func(x): return not GameDB.fighters[x].get("hidden", false) and SaveMgr.is_char_unlocked(str(x)))
	# 角色多了以后固定高度放不下，改成可滚动网格，避免卡片盖住下方的名字/按钮
	var foe_scroll := ScrollContainer.new()
	foe_scroll.position = Vector2(42, 118)
	foe_scroll.size = Vector2(406, 248)
	foe_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(foe_scroll)
	var foe_grid := GridContainer.new()
	foe_grid.columns = 2
	foe_grid.add_theme_constant_override("h_separation", 10)
	foe_grid.add_theme_constant_override("v_separation", 8)
	foe_scroll.add_child(foe_grid)
	for i in ids.size():
		var id := str(ids[i])
		var d: Dictionary = GameDB.fighters[id]
		var card := Button.new()
		card.text = str(d.get("name", id))
		card.custom_minimum_size = Vector2(190, 92)
		UITheme.style_button(card, Color(0.16, 0.18, 0.3), Color(0.4, 0.5, 0.8))
		card.add_theme_font_size_override("font_size", 20)
		card.pressed.connect(func(): _pick_foe(id))
		foe_grid.add_child(card)
		foe_cards[id] = card
	# 对手立绘
	var portrait := TextureRect.new()
	portrait.name = "Portrait"
	portrait.position = Vector2(300, 390)
	portrait.size = Vector2(150, 160)
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(portrait)

	# 右：滑条面板
	_panel(Vector2(480, 76), Vector2(500, 560))
	var sy := 96.0
	for kd in KEYS:
		var lab := _label(kd["label"], 16, Color(0.85, 0.87, 0.95))
		lab.position = Vector2(500, sy)
		add_child(lab)
		var val := _label(str(kd["def"]), 16, UITheme.C_GOLD)
		val.position = Vector2(890, sy)
		val.size = Vector2(70, 24)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		add_child(val)
		var sl := HSlider.new()
		sl.position = Vector2(500, sy + 28)
		sl.size = Vector2(460, 20)
		sl.min_value = kd["min"]
		sl.max_value = kd["max"]
		sl.step = kd["step"]
		sl.value = kd["def"]
		sl.add_theme_stylebox_override("slider", _slider_bg())
		sl.add_theme_icon_override("grabber", _knob_icon(Color(1, 0.8, 0.35)))
		sl.add_theme_icon_override("grabber_highlight", _knob_icon(Color(1, 0.95, 0.6)))
		sl.value_changed.connect(func(_v): val.text = _fmt(sl.value))
		add_child(sl)
		sliders[kd["k"]] = sl
		val_labels[kd["k"]] = val
		sy += 88.0

	# 左下：名字 + 按钮
	var name_lab := _label("给对手起个名号", 16, Color(0.85, 0.87, 0.95))
	name_lab.position = Vector2(50, 390)
	add_child(name_lab)
	var name_edit := LineEdit.new()
	name_edit.name = "NameEdit"
	name_edit.position = Vector2(50, 420)
	name_edit.size = Vector2(240, 44)
	name_edit.placeholder_text = "自定义对手"
	name_edit.add_theme_font_size_override("font_size", 18)
	add_child(name_edit)

	var save := Button.new()
	save.text = "保存配置"
	save.position = Vector2(50, 490)
	save.custom_minimum_size = Vector2(115, 48)
	UITheme.style_button(save, Color(0.2, 0.4, 0.3), UITheme.C_GREEN)
	save.pressed.connect(_save_cfg)
	add_child(save)
	var fight := Button.new()
	fight.text = "开打！"
	fight.position = Vector2(175, 490)
	fight.custom_minimum_size = Vector2(115, 48)
	UITheme.style_button(fight, Color(0.55, 0.2, 0.22), Color(1, 0.55, 0.45))
	fight.pressed.connect(_fight)
	add_child(fight)
	var tip := _label("配置会自动存档 · 回车快速开打", 13, Color(0.55, 0.58, 0.7))
	tip.position = Vector2(50, 545)
	tip.size = Vector2(300, 24)
	add_child(tip)

	var back := Button.new()
	back.text = "返回"
	back.position = Vector2(24, 655)
	back.custom_minimum_size = Vector2(90, 40)
	UITheme.style_button(back, Color(0.25, 0.25, 0.4), Color(0.5, 0.5, 0.7))
	back.pressed.connect(func(): G.goto_scene("res://scenes/main_menu.tscn"))
	add_child(back)

	_load_cfg()

func _panel(pos: Vector2, size: Vector2) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = size
	p.add_theme_stylebox_override("panel", UITheme.panel_style())
	add_child(p)
	return p

func _label(txt: String, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l

func _fmt(v: float) -> String:
	if absf(v - roundf(v)) < 0.01:
		return str(int(round(v)))
	return String.num(v, 1)

func _slider_bg() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.25, 0.27, 0.4)
	sb.set_corner_radius_all(6)
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

func _knob_icon(col: Color) -> ImageTexture:
	var img := Image.create(22, 22, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 22:
		for x in 22:
			if Vector2(x - 11, y - 11).length() <= 9.5:
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)

func _pick_foe(id: String) -> void:
	foe_id = id
	var d: Dictionary = GameDB.fighters[id]
	var pt: TextureRect = get_node("Portrait")
	var spr: Dictionary = d.get("sprite", {})
	pt.texture = null
	if spr.has("sheet") and ResourceLoader.exists(str(spr["sheet"])):
		var meta_path: String = String(spr["sheet"]).get_basename() + ".json"
		if FileAccess.file_exists(meta_path):
			var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
			if meta is Dictionary:
				var idle: Dictionary = meta.get("anims", {}).get("idle", {})
				var at := AtlasTexture.new()
				at.atlas = load(str(spr["sheet"]))
				var fh := int(meta.get("frame_h", 200))
				at.region = Rect2(0, int(idle.get("row", 0)) * fh, int(meta.get("frame_w", 200)), fh)
				pt.texture = at
	for cid in foe_cards:
		(foe_cards[cid] as Button).modulate = Color(1.3, 1.25, 1.0) if cid == id else Color(1, 1, 1)
	Sfx.play("move")

func _collect() -> Dictionary:
	var cfg := {"foe": foe_id}
	for kd in KEYS:
		cfg[kd["k"]] = sliders[kd["k"]].value
	var ne: LineEdit = get_node("NameEdit")
	cfg["name"] = ne.text
	return cfg

func _apply(cfg: Dictionary) -> void:
	if cfg.is_empty():
		return
	foe_id = str(cfg.get("foe", "laoda"))
	for kd in KEYS:
		if cfg.has(kd["k"]):
			sliders[kd["k"]].value = float(cfg[kd["k"]])
	var ne: LineEdit = get_node("NameEdit")
	ne.text = str(cfg.get("name", ""))
	_pick_foe(foe_id)

func _load_cfg() -> void:
	var saved: Dictionary = SaveMgr.progress.get("custom", {})
	_apply(saved)
	if foe_cards.is_empty() or not foe_cards.has(foe_id):
		foe_id = "laoda"
	_pick_foe(foe_id)

func _save_cfg() -> void:
	SaveMgr.progress["custom"] = _collect()
	SaveMgr.save_game()
	Sfx.play("confirm")

func _fight() -> void:
	var cfg := _collect()
	G.custom_cfg = cfg
	G.custom_name = str(cfg.get("name", "")) if str(cfg.get("name", "")) != "" else "自定义对手"
	G.p2_fighter = str(cfg.get("foe", foe_id))
	G.mode = "custom"
	G.goto_scene("res://scenes/battle/arena.tscn")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ENTER:
		_fight()
