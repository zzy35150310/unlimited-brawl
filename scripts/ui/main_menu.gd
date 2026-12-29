extends Node
## 主菜单：两层结构
## 外层：开始游戏 / 我的存档 / 模组工坊 / 市场 / 排行榜 / 设置
## 内层：剧情 / 无尽 / 双人 / 自定义 / 极限 / 技能树

var _layer := "outer"  # outer / inner
var _root_box: Control
var _title: Label
var _tagline: Label
var _sub_label: Label          # 状态提示（改名成功、购买结果等）
var _hint_label: Label         # 当前菜单项的玩梗说明
var _bubble_label: Label       # 右侧角色台词
var _menu_btns: Array = []
var _menu_idx := 0
var _admin_clicks := 0
var _settings_panel: Panel = null
var _market_panel: Panel = null

# ---------- 支持作者（爱发电 / 支付宝）----------
## 换成你自己的：爱发电主页链接、支付宝收款码图片路径
const SUPPORT_AFDIAN_URL := "https://afdian.com/a/unlimited-brawl"
const SUPPORT_ALIPAY_QR := "res://assets/ui/alipay_qr.png"

# 菜单项 → 一句说明（卡片底部 + 角色气泡）
const MODE_HINTS := {
	"开始游戏": "选人吧，别磨叽。",
	"出战宠物": "带上你的显眼包。",
	"我的存档": "家底都在这儿了。",
	"模组工坊": "一句话，AI 给你整一个。",
	"市场": "网梗币，花就完事了。",
	"排行榜": "看看谁是真正的梗王。",
	"设置": "手感、音量，自己调。",
	"剧情闯关": "一章一个名场面。",
	"无尽模式": "看看你能撑到第几层。",
	"局域网对战": "面对面，别赖网。",
	"本地双人对战": "友尽警告。",
	"自定义工坊": "数值你自己定，别怪别人。",
	"极限模式": "一刀就没了，真的。",
	"乐园模式": "没有规则，就是玩。",
	"技能树": "先把点加满再说。",
	"返回": "回去再想想。",
}

const BUBBLE_LINES := {
	"开始游戏": "别看了，就是你，开打！",
	"出战宠物": "它能打，我作证。",
	"我的存档": "家底都在这儿了。",
	"模组工坊": "整个大活给他们看看。",
	"市场": "这价格，良心。",
	"排行榜": "榜一迟早是我的。",
	"设置": "先调手感，再谈技术。",
	"剧情闯关": "这章我熟。",
	"无尽模式": "我还能再打十层。",
	"局域网对战": "有本事别断网。",
	"本地双人对战": "朋友？打完再说。",
	"自定义工坊": "数值别调太离谱啊。",
	"极限模式": "一刀，真的就一刀。",
	"乐园模式": "今天不卷，随便玩。",
	"技能树": "点满它，冲！",
	"返回": "溜了溜了。",
}

func _ready() -> void:
	Engine.time_scale = 1.0

	# 背景：庙会舞台照片 + 左侧压暗 + 网点 + 暗角
	UITheme.screen_bg(self, true)
	UITheme.rays(self, Vector2(966, 372), 300.0, Color(1.0, 0.82, 0.42, 0.06), 16)
	UITheme.starfield(self, 20)

	_build_top_bar()
	_build_title()
	_build_character_showcase()

	# 菜单卡片
	var card := UITheme.panel_card(self, Rect2(64, 150, 420, 486))
	var card_title := Label.new()
	card_title.text = "节 目 单"
	card_title.position = Vector2(24, 14)
	card_title.add_theme_font_override("font", UITheme.display_font())
	card_title.add_theme_font_size_override("font_size", 17)
	card_title.add_theme_color_override("font_color", UITheme.C_GOLD)
	card.add_child(card_title)
	var card_line := ColorRect.new()
	card_line.color = Color(1, 1, 1, 0.10)
	card_line.position = Vector2(24, 44)
	card_line.size = Vector2(372, 1)
	card.add_child(card_line)

	# 按钮区（手动定位，方便做悬停位移；不能用 VBox，否则 tween 会被布局覆盖）
	_root_box = Control.new()
	_root_box.position = Vector2(80, 208)
	_root_box.size = Vector2(388, 400)
	add_child(_root_box)

	_hint_label = Label.new()
	_hint_label.position = Vector2(84, 610)
	_hint_label.size = Vector2(376, 20)
	_hint_label.add_theme_font_size_override("font_size", 13)
	_hint_label.add_theme_color_override("font_color", Color(0.98, 0.93, 0.78, 0.95))
	_hint_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_hint_label.add_theme_constant_override("outline_size", 3)
	add_child(_hint_label)

	# 状态提示（改名 / 购买 / 联机结果等）
	_sub_label = Label.new()
	_sub_label.position = Vector2(64, 638)
	_sub_label.size = Vector2(620, 26)
	_sub_label.add_theme_font_size_override("font_size", 14)
	_sub_label.add_theme_color_override("font_color", UITheme.C_GOLD)
	add_child(_sub_label)

	_build_outer()
	_build_bottom_hint()

func _build_top_bar() -> void:
	var bar := ColorRect.new()
	bar.position = Vector2(0, 0)
	bar.size = Vector2(1280, 64)
	bar.color = Color(0.02, 0.03, 0.06, 0.72)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var line := ColorRect.new()
	line.position = Vector2(0, 63)
	line.size = Vector2(1280, 1)
	line.color = Color(1.0, 0.79, 0.29, 0.35)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)

	var brand := Label.new()
	brand.text = "选手休息室"
	brand.position = Vector2(24, 18)
	brand.add_theme_font_override("font", UITheme.display_font())
	brand.add_theme_font_size_override("font_size", 16)
	brand.add_theme_color_override("font_color", UITheme.C_TEXT_DIM)
	add_child(brand)

	var save_btn := Button.new()
	save_btn.text = "存档管理"
	save_btn.position = Vector2(846, 14)
	save_btn.custom_minimum_size = Vector2(116, 36)
	save_btn.size = Vector2(116, 36)
	UITheme.style_button(save_btn, Color(0.13, 0.15, 0.24), Color(1, 1, 1, 0.16), 18)
	save_btn.add_theme_font_size_override("font_size", 14)
	save_btn.pressed.connect(_open_save_manage)
	add_child(save_btn)

	var account_label := Label.new()
	var uname: String = CloudService.current_username if CloudService.logged_in else str(SaveMgr.settings.get("player_name", "游客"))
	account_label.text = "👤 " + uname
	account_label.position = Vector2(972, 18)
	account_label.size = Vector2(180, 30)
	account_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	account_label.add_theme_font_size_override("font_size", 15)
	account_label.add_theme_color_override("font_color", Color(0.88, 0.90, 1.0))
	add_child(account_label)

	var rename_btn := Button.new()
	rename_btn.text = "改名"
	rename_btn.position = Vector2(1164, 14)
	rename_btn.custom_minimum_size = Vector2(92, 36)
	rename_btn.size = Vector2(92, 36)
	UITheme.style_button(rename_btn, Color(0.13, 0.15, 0.24), Color(1, 1, 1, 0.16), 20)
	rename_btn.add_theme_font_size_override("font_size", 14)
	rename_btn.pressed.connect(_open_rename)
	add_child(rename_btn)

func _build_title() -> void:
	_title = Label.new()
	_title.text = "无限制全员格斗"
	_title.position = Vector2(64, 26)
	_title.size = Vector2(780, 92)
	_title.add_theme_font_override("font", UITheme.display_font())
	_title.add_theme_font_size_override("font_size", 58)
	_title.add_theme_color_override("font_color", UITheme.C_GOLD)
	_title.add_theme_color_override("font_outline_color", UITheme.INK)
	_title.add_theme_constant_override("outline_size", 14)
	_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_title.add_theme_constant_override("shadow_offset_x", 0)
	_title.add_theme_constant_override("shadow_offset_y", 6)
	_title.rotation = -0.022
	_title.pivot_offset = Vector2(0, 46)
	_title.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_title)
	_title.gui_input.connect(_on_title_input)

	var tw := _title.create_tween().set_loops()
	tw.tween_property(_title, "modulate", Color(1.06, 1.03, 0.96), 1.6)
	tw.tween_property(_title, "modulate", Color(1, 1, 1), 1.6)

	# 胶带条 + 英文副标题
	var tape := ColorRect.new()
	tape.position = Vector2(68, 122)
	tape.size = Vector2(360, 26)
	tape.color = Color(0.02, 0.03, 0.06, 0.72)
	tape.rotation = 0.012
	tape.pivot_offset = Vector2(0, 13)
	tape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tape)

	_tagline = Label.new()
	_tagline.text = "UNLIMITED  ALL-STAR  BRAWL"
	_tagline.position = Vector2(80, 124)
	_tagline.size = Vector2(520, 22)
	_tagline.add_theme_font_override("font", UITheme.spaced_font(5))
	_tagline.add_theme_font_size_override("font_size", 13)
	_tagline.add_theme_color_override("font_color", Color(0.92, 0.94, 1.0, 0.85))
	_tagline.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_tagline.add_theme_constant_override("outline_size", 4)
	_tagline.rotation = 0.012
	_tagline.pivot_offset = Vector2(0, 11)
	add_child(_tagline)

	var st := UITheme.sticker("梗王争霸", UITheme.C_RED, -0.14)
	st.position = Vector2(556, 30)
	add_child(st)
	var st2 := UITheme.sticker("v2.0 宠物版", UITheme.C_BLUE.darkened(0.35), 0.09)
	st2.position = Vector2(1112, 78)
	add_child(st2)

func _build_character_showcase() -> void:
	var holder := Control.new()
	holder.position = Vector2(700, 92)
	holder.size = Vector2(530, 560)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)

	# 暖色光晕
	var glow := TextureRect.new()
	glow.texture = UITheme.radial_texture(Color(1.0, 0.78, 0.36, 0.20), Color(1.0, 0.78, 0.36, 0.0), 512)
	glow.position = Vector2(24, 10)
	glow.size = Vector2(480, 480)
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(glow)
	UITheme.rays(holder, Vector2(264, 280), 260.0, Color(1.0, 0.86, 0.5, 0.08), 18)

	var id := _showcase_id()
	var tex := _idle_frame(id)
	if tex != null:
		var art := TextureRect.new()
		art.texture = tex
		art.position = Vector2(115, 0)
		art.size = Vector2(300, 540)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(art)
		var tw := art.create_tween().set_loops()
		tw.tween_property(art, "position:y", 4.0, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(art, "position:y", -6.0, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# 名字牌
	var d: Dictionary = GameDB.fighters.get(id, {})
	var name_plate := Label.new()
	name_plate.text = "%s  ·  %s" % [d.get("name", id), d.get("title", "")]
	name_plate.position = Vector2(0, 528)
	name_plate.size = Vector2(530, 34)
	name_plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_plate.add_theme_font_override("font", UITheme.display_font())
	name_plate.add_theme_font_size_override("font_size", 22)
	name_plate.add_theme_color_override("font_color", UITheme.C_GOLD)
	name_plate.add_theme_color_override("font_outline_color", UITheme.INK)
	name_plate.add_theme_constant_override("outline_size", 8)
	name_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(name_plate)

	# 气泡
	var bubble := UITheme.bubble("别看了，就是你，开打！", 230)
	bubble.position = Vector2(300, 96)
	holder.add_child(bubble)
	_bubble_label = bubble.get_child(0)

func _build_bottom_hint() -> void:
	var strip := ColorRect.new()
	strip.position = Vector2(0, 664)
	strip.size = Vector2(1280, 56)
	strip.color = Color(0.02, 0.03, 0.06, 0.55)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip)
	var hint := Label.new()
	hint.text = "P1: A/D 移动  W 跳  S 格挡  J 轻  K 重  U/I 技能  L 冲刺\nP2: 方向键 + 小键盘 1/2/4/5/6  ·  菜单 ↑↓/WS + J/回车"
	hint.position = Vector2(0, 670)
	hint.size = Vector2(1280, 44)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.62, 0.65, 0.76))
	add_child(hint)

# ---------- 角色展示 ----------

func _showcase_id() -> String:
	var id := str(G.p1_fighter)
	if id == "" or not GameDB.fighters.has(id) or bool(GameDB.fighters[id].get("hidden", false)):
		id = "naiwa"
	return id

func _idle_frame(id: String) -> Texture2D:
	var d: Dictionary = GameDB.fighters.get(id, {})
	var spr: Dictionary = d.get("sprite", {})
	if not spr.has("sheet"):
		return null
	var sheet := str(spr["sheet"])
	if not ResourceLoader.exists(sheet):
		return null
	var meta_path := sheet.get_basename() + ".json"
	if not FileAccess.file_exists(meta_path):
		return null
	var meta = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	if meta is Dictionary:
		var idle: Dictionary = meta.get("anims", {}).get("idle", {})
		if not idle.is_empty():
			var at := AtlasTexture.new()
			at.atlas = load(sheet)
			var fw := int(meta.get("frame_w", 200))
			var fh := int(meta.get("frame_h", 400))
			at.region = Rect2(0, int(idle.get("row", 0)) * fh, fw, fh)
			return at
	return null

func _update_hint(i: int) -> void:
	if i < 0 or i >= _menu_btns.size():
		return
	var b: Button = _menu_btns[i]
	var key := b.text
	if _hint_label != null:
		_hint_label.text = str(MODE_HINTS.get(key, ""))
	if _bubble_label != null:
		_bubble_label.text = str(BUBBLE_LINES.get(key, "……"))
		var p := _bubble_label.get_parent()
		if p is Control:
			p.pivot_offset = p.size / 2.0
			p.scale = Vector2(0.92, 0.92)
			var tw := p.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(p, "scale", Vector2.ONE, 0.18)

# ---------- 改名 ----------
func _open_rename() -> void:
	var p := Panel.new()
	p.position = Vector2(390, 250)
	p.size = Vector2(500, 200)
	var sb := UITheme.panel_style(Color(0.1, 0.1, 0.18, 0.97))
	sb.border_color = Color(0.5, 0.7, 1.0, 0.8)
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)
	var t := Label.new()
	t.text = "修改昵称"
	t.position = Vector2(0, 15)
	t.size = Vector2(500, 35)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 22)
	t.add_theme_color_override("font_color", Color(0.6, 0.85, 1.0))
	p.add_child(t)
	var input := LineEdit.new()
	input.text = str(SaveMgr.settings.get("player_name", "玩家"))
	input.placeholder_text = "输入新昵称"
	input.position = Vector2(80, 70)
	input.custom_minimum_size = Vector2(340, 40)
	p.add_child(input)
	var confirm := Button.new()
	confirm.text = "确认改名"
	confirm.position = Vector2(80, 130)
	confirm.custom_minimum_size = Vector2(160, 40)
	confirm.pressed.connect(func():
		var new_name := input.text.strip_edges()
		if new_name.length() >= 1:
			SaveMgr.settings["player_name"] = new_name
			SaveMgr.save_game()
			_sub_label.text = "昵称已改为：" + new_name
			p.queue_free()
			Sfx.play("confirm"))
	p.add_child(confirm)
	var cancel := Button.new()
	cancel.text = "取消"
	cancel.position = Vector2(280, 130)
	cancel.custom_minimum_size = Vector2(160, 40)
	cancel.pressed.connect(func(): p.queue_free())
	p.add_child(cancel)

# ---------- 存档管理 ----------
func _open_save_manage() -> void:
	var p := Panel.new()
	p.position = Vector2(340, 130)
	p.size = Vector2(600, 480)
	var sb := UITheme.panel_style(Color(0.1, 0.1, 0.15, 0.97))
	sb.border_color = Color(0.8, 0.7, 0.3, 0.8)
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)
	var t := Label.new()
	t.text = "存档管理"
	t.position = Vector2(0, 12)
	t.size = Vector2(600, 40)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 26)
	t.add_theme_color_override("font_color", UITheme.C_GOLD)
	p.add_child(t)
	var coins: int = int(SaveMgr.settings.get("meme_coins", 0))
	var stage: int = int(SaveMgr.settings.get("level_stage", 1))
	var endless: int = int(SaveMgr.settings.get("endless_floor", 0))
	# 存档价值 = 基础20 + 主线每关5 + 无尽每层2
	var save_value := 20 + stage * 5 + endless * 2
	var price_cap: int = save_value  # 价格上限 = 存档价值
	var info := Label.new()
	info.text = "当前网梗币：%d\n主线：第%d关\n无尽：%d层\n存档估值：%d币（售价上限）" % [
		coins, stage, endless, price_cap,
	]
	info.position = Vector2(60, 70)
	info.add_theme_font_size_override("font_size", 18)
	info.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
	p.add_child(info)
	# 自定义定价
	var price_label := Label.new()
	price_label.text = "设定售价（最高%d币）：" % price_cap
	price_label.position = Vector2(60, 155)
	price_label.add_theme_font_size_override("font_size", 16)
	price_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	p.add_child(price_label)
	var price_input := LineEdit.new()
	price_input.text = str(price_cap)
	price_input.placeholder_text = str(price_cap)
	price_input.position = Vector2(280, 152)
	price_input.custom_minimum_size = Vector2(120, 36)
	p.add_child(price_input)
	# 售卖按钮
	var sell_btn := Button.new()
	sell_btn.text = "售卖存档"
	sell_btn.position = Vector2(60, 200)
	sell_btn.custom_minimum_size = Vector2(480, 44)
	sell_btn.add_theme_color_override("font_color", Color(1.0, 0.6, 0.3))
	sell_btn.pressed.connect(func():
		var price: int = clampi(int(price_input.text), 1, price_cap)
		SaveMgr.settings["meme_coins"] = coins + price
		SaveMgr.settings["level_stage"] = 1
		SaveMgr.settings["endless_floor"] = 0
		SaveMgr.settings["pet_id"] = ""
		SaveMgr.save_game()
		_sub_label.text = "存档已售卖，获得%d网梗币！" % price
		p.queue_free()
		Sfx.play("confirm"))
	p.add_child(sell_btn)
	# 清除存档
	var wipe_btn := Button.new()
	wipe_btn.text = "彻底清除存档"
	wipe_btn.position = Vector2(60, 255)
	wipe_btn.custom_minimum_size = Vector2(480, 44)
	wipe_btn.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
	wipe_btn.pressed.connect(func():
		SaveMgr.reset_all()
		_sub_label.text = "存档已彻底清除"
		p.queue_free())
	p.add_child(wipe_btn)
	var close := Button.new()
	close.text = "关闭"
	close.position = Vector2(210, 340)
	close.custom_minimum_size = Vector2(180, 44)
	close.pressed.connect(func(): p.queue_free())
	p.add_child(close)

# ---------- 外层菜单 ----------
func _build_outer() -> void:
	_clear_box()
	_layer = "outer"
	_title.text = "无限制全员格斗"
	_btn(_root_box, "开始游戏", Color(0.55, 0.2, 0.22), _build_inner)
	_btn(_root_box, "出战宠物", Color(0.3, 0.55, 0.35), _open_pet_select)
	_btn(_root_box, "我的存档", Color(0.2, 0.35, 0.55), _open_save_info)
	_btn(_root_box, "模组工坊", Color(0.35, 0.25, 0.6), _open_mod_workshop)
	_btn(_root_box, "市场", Color(0.4, 0.35, 0.55), _open_market)
	_btn(_root_box, "排行榜", Color(0.2, 0.55, 0.55), _open_leaderboard)
	_btn(_root_box, "设置", Color(0.35, 0.35, 0.4), _open_settings)
	_menu_keys(_root_box)

# ---------- 内层菜单 ----------
func _build_inner() -> void:
	_clear_box()
	_layer = "inner"
	_title.text = "选择模式"
	_btn(_root_box, "剧情闯关", Color(0.55, 0.2, 0.22), func(): _to_select("story"))
	_btn(_root_box, "无尽模式", Color(0.2, 0.35, 0.55), func():
		G.start_endless()
		_to_select("endless"))
	_btn(_root_box, "局域网对战", Color(0.2, 0.45, 0.45), func(): _open_lan())
	# 本地双人对战仅电脑端显示
	if not G.is_mobile_mode:
		_btn(_root_box, "本地双人对战", Color(0.25, 0.4, 0.25), func(): _to_select("vs"))
	_btn(_root_box, "自定义工坊", Color(0.4, 0.35, 0.55), func(): _to_select("custom"))
	_btn(_root_box, "极限模式", Color(0.45, 0.15, 0.15), func(): _to_select("extreme"))
	_btn(_root_box, "乐园模式", Color(0.2, 0.55, 0.35), func(): _to_select("playground"))
	_btn(_root_box, "技能树", Color(0.45, 0.3, 0.55), func(): _to_select("skills"))
	_btn(_root_box, "返回", Color(0.35, 0.35, 0.4), _build_outer)
	_menu_keys(_root_box)

func _clear_box() -> void:
	for c in _root_box.get_children():
		# 必须先 remove_child 再 queue_free：queue_free 是延迟的，
		# 否则紧接着 _btn() 里的 get_child_count() 会把旧按钮也算进去，编号全错。
		_root_box.remove_child(c)
		c.queue_free()
	_menu_btns = []
	_menu_idx = 0

# ---------- 我的存档 ----------
func _open_save_info() -> void:
	var p := Panel.new()
	p.position = Vector2(340, 130)
	p.size = Vector2(600, 480)
	var sb := UITheme.panel_style(Color(0.1, 0.1, 0.18, 0.97))
	sb.border_color = Color(0.3, 0.5, 0.9, 0.85)
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)
	var t := Label.new()
	t.text = "我的存档"
	t.position = Vector2(0, 12)
	t.size = Vector2(600, 40)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 26)
	t.add_theme_color_override("font_color", Color(0.5, 0.8, 1.0))
	p.add_child(t)
	var info := Label.new()
	var coins: int = int(SaveMgr.settings.get("meme_coins", 0))
	info.text = "昵称：%s\n主线进度：第%d关\n无尽最高：%d层\n网梗币：%d" % [
		str(SaveMgr.settings.get("player_name", "玩家")),
		int(SaveMgr.settings.get("level_stage", 1)),
		int(SaveMgr.settings.get("endless_floor", 0)),
		coins,
	]
	info.position = Vector2(60, 70)
	info.add_theme_font_size_override("font_size", 18)
	info.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
	p.add_child(info)
	var close := Button.new()
	close.text = "关闭"
	close.position = Vector2(210, 380)
	close.custom_minimum_size = Vector2(180, 44)
	close.pressed.connect(func(): p.queue_free())
	p.add_child(close)

# ---------- 市场（官方商品 + 玩家寄卖） ----------
const SHOP_ITEMS := [
	{"id": "coin_bag", "name": "网梗币钱袋（+50币）", "price": 0, "desc": "免费领取一次", "icon": ""},
	{"id": "exp_pill", "name": "经验丹（奶蛙+100经验）", "price": 30, "desc": "给奶蛙喂经验", "icon": "res://assets/icons/flat-star.png"},
	{"id": "pet_slot", "name": "出战宠物槽（解锁双人宠物）", "price": 80, "desc": "可同时带两只宠物", "icon": "res://assets/icons/zhuniu.png"},
	{"id": "skin_gold", "name": "金色皮肤（全角色永久）", "price": 150, "desc": "全角色金光闪闪", "icon": "res://assets/icons/lightning-storm.png"},
]

func _open_market() -> void:
	if _market_panel != null and is_instance_valid(_market_panel):
		_market_panel.queue_free()
		_market_panel = null
	var p := Panel.new()
	_market_panel = p
	p.position = Vector2(240, 80)
	p.size = Vector2(800, 560)
	var sb := UITheme.panel_style(Color(0.08, 0.1, 0.15, 0.98))
	sb.border_color = Color(0.6, 0.4, 0.9, 0.8)
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)
	var t := Label.new()
	t.text = "市场"
	t.position = Vector2(0, 10)
	t.size = Vector2(800, 40)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", Color(0.8, 0.6, 1.0))
	p.add_child(t)
	var coin_l := Label.new()
	coin_l.text = "我的网梗币：%d" % int(SaveMgr.settings.get("meme_coins", 0))
	coin_l.position = Vector2(36, 58)
	coin_l.add_theme_font_size_override("font_size", 18)
	coin_l.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
	p.add_child(coin_l)
	var who := Label.new()
	who.text = "离线版：寄卖市场已关闭，官方商品照常买"
	who.position = Vector2(430, 62)
	who.size = Vector2(334, 24)
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	who.add_theme_font_size_override("font_size", 14)
	who.add_theme_color_override("font_color", Color(0.65, 0.72, 0.9))
	p.add_child(who)
	# 打开市场时自动领取寄卖收入
	if CloudService.market_ready():
		CloudService.claim_sales(func(total: int, count: int):
			if total > 0 and is_instance_valid(p):
				SaveMgr.settings["meme_coins"] = int(SaveMgr.settings.get("meme_coins", 0)) + total
				SaveMgr.save_game()
				coin_l.text = "我的网梗币：%d" % int(SaveMgr.settings.get("meme_coins", 0))
				_sub_label.text = "寄卖卖出 %d 件，收入 +%d 币，已自动领取" % [count, total])
	# 内容区：滚动容器 + 纵向排列，列表再长也不会溢出面板
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(30, 100)
	scroll.size = Vector2(740, 392)
	p.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)
	# 官方商品区
	box.add_child(_market_section("官方商品"))
	for item in SHOP_ITEMS:
		var it: Dictionary = item
		var row := _market_row("%s ｜ %d币 ｜ %s" % [str(it["name"]), int(it["price"]), str(it.get("desc", ""))], str(it.get("icon", "")))
		row.pressed.connect(func():
			var cur := int(SaveMgr.settings.get("meme_coins", 0))
			if cur >= int(it["price"]):
				SaveMgr.settings["meme_coins"] = cur - int(it["price"])
				if String(it["id"]) == "coin_bag":
					SaveMgr.settings["meme_coins"] = int(SaveMgr.settings["meme_coins"]) + 50
				SaveMgr.save_game()
				_sub_label.text = "已购买：" + str(it["name"])
				coin_l.text = "我的网梗币：%d" % int(SaveMgr.settings.get("meme_coins", 0))
				Sfx.play("confirm")
			else:
				_sub_label.text = "网梗币不足！")
		box.add_child(row)
	# 玩家模组区（别人挂的寄卖模组）
	box.add_child(_market_section("玩家模组（离线版已关闭寄卖）"))
	var mod_box := VBoxContainer.new()
	mod_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mod_box.add_theme_constant_override("separation", 6)
	box.add_child(mod_box)
	mod_box.add_child(_market_hint("加载中..."))
	# 玩家道具区（别人挂的寄卖道具）
	box.add_child(_market_section("玩家道具（离线版已关闭寄卖）"))
	var list_box := VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 6)
	box.add_child(list_box)
	list_box.add_child(_market_hint("加载中..."))
	CloudService.fetch_listings(func(listings: Array):
		if is_instance_valid(mod_box):
			for c in mod_box.get_children():
				c.queue_free()
		if is_instance_valid(list_box):
			for c in list_box.get_children():
				c.queue_free()
		var shown_mods := 0
		var shown_items := 0
		for l in listings:
			if not (l is Dictionary):
				continue
			var seller_id := str(l.get("seller_account_id", ""))
			# 自己挂的放到下面“我的上架”
			if CloudService.market_ready() and seller_id == CloudService.current_account_id:
				continue
			var lid := str(l.get("id", ""))
			if lid == "":
				continue
			var iid := str(l.get("item_id", ""))
			var iname := str(l.get("item_name", SaveMgr.ITEM_NAMES.get(iid, iid)))
			var lprice := int(l.get("price", 0))
			var seller := str(l.get("seller_name", "???"))
			if str(l.get("kind", "item")) == "mod":
				var payload = l.get("payload", {})
				if payload is String:
					payload = JSON.parse_string(payload)
				if not (payload is Dictionary) or payload.is_empty():
					continue
				var pm: Dictionary = payload
				var mid := str(pm.get("id", iid))
				var mname := str(pm.get("name", iname))
				var eff := SaveMgr.mod_effect_text(pm)
				var mrow2 := _market_row("[模组] %s ｜ %d币 ｜ %s ｜ 卖家：%s" % [mname, lprice, eff, seller], "")
				var mid_c := mid
				var lid_c := lid
				var pm_c: Dictionary = pm.duplicate(true)
				var price_c := lprice
				var seller_c := seller
				mrow2.pressed.connect(func():
					if SaveMgr.has_mod(mid_c):
						_sub_label.text = "你已经拥有这个模组了"
						return
					_confirm_buy_mod(lid_c, pm_c, price_c, seller_c))
				if is_instance_valid(mod_box):
					mod_box.add_child(mrow2)
				shown_mods += 1
			else:
				var lrow := _market_row("%s ｜ %d币 ｜ 卖家：%s" % [iname, lprice, seller], _item_icon(iid))
				var iid_c := iid
				var iname_c := iname
				var lid_i := lid
				var price_i := lprice
				var seller_i := seller
				lrow.pressed.connect(func(): _confirm_buy(lid_i, iid_c, iname_c, price_i, seller_i))
				if is_instance_valid(list_box):
					list_box.add_child(lrow)
				shown_items += 1
		if shown_mods == 0 and is_instance_valid(mod_box):
			mod_box.add_child(_market_hint("暂时没有玩家模组，去模组工坊造一个？"))
		if shown_items == 0 and is_instance_valid(list_box):
			list_box.add_child(_market_hint("暂时没人挂道具，晚点再来看看")))
	# 玩家背包区（挂到市场，或直接卖给系统）
	box.add_child(_market_section("我的背包（点我出售）"))
	var bag_empty := true
	for iid in SaveMgr.ITEM_PRICES.keys():
		var n := SaveMgr.bag_count(iid)
		if n <= 0:
			continue
		bag_empty = false
		var item_id: String = iid
		var brow := _market_row("%s x%d ｜ 系统回收 %d币 ｜ 点我出售" % [SaveMgr.ITEM_NAMES[item_id], n, SaveMgr.ITEM_PRICES[item_id]], _item_icon(item_id))
		brow.pressed.connect(func(): _open_sell_dialog(item_id))
		box.add_child(brow)
	if bag_empty:
		box.add_child(_market_hint("背包空空的——打赢敌人捡到的道具会存到这里"))
	# 我的上架
	box.add_child(_market_section("我的上架"))
	var mine_box := VBoxContainer.new()
	mine_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mine_box.add_theme_constant_override("separation", 6)
	box.add_child(mine_box)
	mine_box.add_child(_market_hint("离线版不开放寄卖"))
	CloudService.fetch_my_listings(func(listings: Array):
		if not is_instance_valid(mine_box):
			return
		for c in mine_box.get_children():
			c.queue_free()
		if not CloudService.market_ready():
			mine_box.add_child(_market_hint("离线版不开放寄卖"))
			return
		if listings.is_empty():
			mine_box.add_child(_market_hint("你还没有挂东西"))
			return
		for l in listings:
			if not (l is Dictionary):
				continue
			var lid := str(l.get("id", ""))
			if lid == "":
				continue
			var iid := str(l.get("item_id", ""))
			var iname := str(l.get("item_name", SaveMgr.ITEM_NAMES.get(iid, iid)))
			var lprice := int(l.get("price", 0))
			var is_mod := str(l.get("kind", "item")) == "mod"
			var payload = l.get("payload", {})
			if payload is String:
				payload = JSON.parse_string(payload)
			var payload_c: Dictionary = payload if payload is Dictionary else {}
			var label := ("[模组] " if is_mod else "") + iname
			var mrow := _market_row("%s ｜ %d币 ｜ 点我下架" % [label, lprice], "" if is_mod else _item_icon(iid))
			var lid_c := lid
			var iid_c := iid
			var iname_c := iname
			var is_mod_c := is_mod
			var payload_cc: Dictionary = payload_c.duplicate(true)
			mrow.pressed.connect(func():
				CloudService.cancel_listing(lid_c, func(ok: bool):
					if ok:
						# 下架要把东西放回去，不能凭空消失
						if is_mod_c:
							SaveMgr.add_mod(payload_cc)
						else:
							SaveMgr.bag_add(iid_c, 1)
						_sub_label.text = "已下架 " + iname_c
						Sfx.play("confirm")
						_open_market()
					else:
						_sub_label.text = "下架失败（网络错误）"))
			mine_box.add_child(mrow))
	var close := Button.new()
	close.text = "关闭"
	close.position = Vector2(310, 500)
	close.custom_minimum_size = Vector2(180, 44)
	close.pressed.connect(func():
		p.queue_free()
		if _market_panel == p:
			_market_panel = null)
	p.add_child(close)

## 出售道具：自己定价挂市场，或直接卖给系统
func _open_sell_dialog(item_id: String) -> void:
	var held := SaveMgr.bag_count(item_id)
	if held <= 0:
		_sub_label.text = "背包里没有这个道具了"
		return
	var host: Node = _market_panel if _market_panel != null and is_instance_valid(_market_panel) else self
	var p := Panel.new()
	p.position = Vector2(200, 150)
	p.size = Vector2(400, 310)
	var sb := UITheme.panel_style(Color(0.08, 0.1, 0.15, 0.99))
	sb.border_color = Color(1.0, 0.79, 0.29, 0.85)
	p.add_theme_stylebox_override("panel", sb)
	host.add_child(p)
	var iname := str(SaveMgr.ITEM_NAMES.get(item_id, item_id))
	var title := Label.new()
	title.text = "出售 " + iname
	title.position = Vector2(0, 12)
	title.size = Vector2(400, 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", UITheme.C_GOLD)
	p.add_child(title)
	var sub := Label.new()
	sub.text = "持有 %d 个 ｜ 系统回收价 %d 币" % [held, int(SaveMgr.ITEM_PRICES.get(item_id, 0))]
	sub.position = Vector2(0, 52)
	sub.size = Vector2(400, 22)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", Color(0.72, 0.76, 0.88))
	p.add_child(sub)
	var price_l := Label.new()
	price_l.text = "挂市场定价（1~999 网梗币）"
	price_l.position = Vector2(60, 88)
	price_l.add_theme_font_size_override("font_size", 14)
	price_l.add_theme_color_override("font_color", Color(0.82, 0.85, 0.95))
	p.add_child(price_l)
	var price_e := LineEdit.new()
	price_e.text = str(int(SaveMgr.ITEM_PRICES.get(item_id, 10)))
	price_e.position = Vector2(60, 112)
	price_e.custom_minimum_size = Vector2(280, 40)
	UITheme.style_line_edit(price_e)
	p.add_child(price_e)
	var status := Label.new()
	status.position = Vector2(0, 158)
	status.size = Vector2(400, 22)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 12)
	status.add_theme_color_override("font_color", Color(1.0, 0.62, 0.5))
	p.add_child(status)
	var list_btn := Button.new()
	list_btn.text = "挂到市场（等别人来买）"
	list_btn.position = Vector2(50, 188)
	list_btn.custom_minimum_size = Vector2(300, 42)
	list_btn.pressed.connect(func():
		var price := int(price_e.text.strip_edges().to_int())
		if price < 1 or price > 999:
			status.text = "定价要在 1~999 之间"
			return
		if not CloudService.market_ready():
			status.text = "离线版不开放寄卖"
			return
		if SaveMgr.bag_count(item_id) <= 0:
			status.text = "背包里已经没有了"
			return
		list_btn.disabled = true
		status.text = "上架中..."
		CloudService.list_item(item_id, iname, price, func(ok: bool, msg: String):
			if ok:
				SaveMgr.bag_take_one(item_id)
				_sub_label.text = "已上架 %s，定价 %d 币" % [iname, price]
				Sfx.play("confirm")
				p.queue_free()
				_open_market()
			else:
				status.text = msg
				list_btn.disabled = false))
	p.add_child(list_btn)
	var quick := Button.new()
	quick.text = "直接卖给系统 +%d 币" % int(SaveMgr.ITEM_PRICES.get(item_id, 0))
	quick.position = Vector2(50, 238)
	quick.custom_minimum_size = Vector2(300, 36)
	quick.pressed.connect(func():
		var got := SaveMgr.bag_sell_one(item_id)
		if got > 0:
			_sub_label.text = "卖出 %s +%d币" % [iname, got]
			Sfx.play("confirm")
		p.queue_free()
		_open_market())
	p.add_child(quick)
	var cancel := Button.new()
	cancel.text = "取消"
	cancel.position = Vector2(130, 278)
	cancel.custom_minimum_size = Vector2(140, 26)
	cancel.flat = true
	cancel.pressed.connect(func(): p.queue_free())
	p.add_child(cancel)

## 买别人的寄卖：先确认，再扣币、进背包
func _confirm_buy(listing_id: String, item_id: String, item_name: String, price: int, seller: String) -> void:
	var host: Node = _market_panel if _market_panel != null and is_instance_valid(_market_panel) else self
	var p := Panel.new()
	p.position = Vector2(200, 190)
	p.size = Vector2(400, 230)
	var sb := UITheme.panel_style(Color(0.08, 0.1, 0.15, 0.99))
	sb.border_color = Color(0.5, 0.85, 0.6, 0.85)
	p.add_theme_stylebox_override("panel", sb)
	host.add_child(p)
	var title := Label.new()
	title.text = "确认购买"
	title.position = Vector2(0, 12)
	title.size = Vector2(400, 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.6, 0.95, 0.7))
	p.add_child(title)
	var info := Label.new()
	info.text = "%s\n卖家：%s\n价格：%d 网梗币" % [item_name, seller, price]
	info.position = Vector2(0, 54)
	info.size = Vector2(400, 72)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 16)
	info.add_theme_color_override("font_color", Color(0.88, 0.9, 0.98))
	p.add_child(info)
	var status := Label.new()
	status.position = Vector2(0, 130)
	status.size = Vector2(400, 22)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 12)
	status.add_theme_color_override("font_color", Color(1.0, 0.62, 0.5))
	p.add_child(status)
	var buy := Button.new()
	buy.text = "买下"
	buy.position = Vector2(60, 160)
	buy.custom_minimum_size = Vector2(130, 42)
	buy.pressed.connect(func():
		if not CloudService.market_ready():
			status.text = "离线版不开放交易"
			return
		if int(SaveMgr.settings.get("meme_coins", 0)) < price:
			status.text = "网梗币不足"
			return
		buy.disabled = true
		status.text = "购买中..."
		CloudService.buy_listing(listing_id, func(ok: bool, msg: String):
			if ok:
				var now := int(SaveMgr.settings.get("meme_coins", 0))
				SaveMgr.settings["meme_coins"] = maxi(0, now - price)
				SaveMgr.save_game()
				SaveMgr.bag_add(item_id, 1)
				_sub_label.text = "买到 %s，已放进背包" % item_name
				Sfx.play("confirm")
				p.queue_free()
				_open_market()
			else:
				status.text = msg
				buy.disabled = false))
	p.add_child(buy)
	var cancel := Button.new()
	cancel.text = "算了"
	cancel.position = Vector2(210, 160)
	cancel.custom_minimum_size = Vector2(130, 42)
	cancel.pressed.connect(func(): p.queue_free())
	p.add_child(cancel)

## 买别人的模组：确认后扣币，模组直接进「我的模组」
func _confirm_buy_mod(listing_id: String, mod: Dictionary, price: int, seller: String) -> void:
	var mid := str(mod.get("id", ""))
	var mname := str(mod.get("name", "模组"))
	var host: Node = _market_panel if _market_panel != null and is_instance_valid(_market_panel) else self
	var p := Panel.new()
	p.position = Vector2(190, 140)
	p.size = Vector2(420, 350)
	var sb := UITheme.panel_style(Color(0.08, 0.1, 0.15, 0.99))
	sb.border_color = Color(0.65, 0.45, 1.0, 0.85)
	p.add_theme_stylebox_override("panel", sb)
	host.add_child(p)
	var title := Label.new()
	title.text = "购买模组"
	title.position = Vector2(0, 12)
	title.size = Vector2(420, 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.78, 0.62, 1.0))
	p.add_child(title)
	var info := Label.new()
	info.text = "%s\n%s\n效果：%s\n卖家：%s ｜ 价格：%d 网梗币" % [
		mname, str(mod.get("desc", "")), SaveMgr.mod_effect_text(mod), seller, price]
	info.position = Vector2(24, 52)
	info.size = Vector2(372, 110)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 15)
	info.add_theme_color_override("font_color", Color(0.88, 0.9, 0.98))
	p.add_child(info)
	var status := Label.new()
	status.position = Vector2(0, 172)
	status.size = Vector2(420, 24)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 12)
	status.add_theme_color_override("font_color", Color(1.0, 0.62, 0.5))
	p.add_child(status)
	var buy := Button.new()
	buy.text = "买下"
	buy.position = Vector2(70, 208)
	buy.custom_minimum_size = Vector2(130, 42)
	buy.pressed.connect(func():
		if not CloudService.market_ready():
			status.text = "离线版不开放交易"
			return
		if SaveMgr.has_mod(mid):
			status.text = "你已经拥有这个模组了"
			return
		if int(SaveMgr.settings.get("meme_coins", 0)) < price:
			status.text = "网梗币不足"
			return
		buy.disabled = true
		status.text = "购买中..."
		CloudService.buy_listing(listing_id, func(ok: bool, msg: String):
			if ok:
				var now := int(SaveMgr.settings.get("meme_coins", 0))
				SaveMgr.settings["meme_coins"] = maxi(0, now - price)
				SaveMgr.save_game()
				var added := SaveMgr.add_mod(mod)
				_sub_label.text = "买到模组「%s」%s" % [mname, "" if added else "（你已拥有）"]
				Sfx.play("confirm")
				p.queue_free()
				_open_market()
			else:
				status.text = msg
				buy.disabled = false))
	UITheme.style_button(buy, Color(0.22, 0.45, 0.3), Color(0.5, 0.9, 0.6, 0.85), 12)
	p.add_child(buy)
	var cancel := Button.new()
	cancel.text = "算了"
	cancel.position = Vector2(220, 208)
	cancel.custom_minimum_size = Vector2(130, 42)
	cancel.pressed.connect(func(): p.queue_free())
	UITheme.style_button(cancel, Color(0.24, 0.24, 0.3), Color(0.5, 0.5, 0.65, 0.7), 12)
	p.add_child(cancel)

func _market_section(text: String) -> Label:
	var l := Label.new()
	l.text = "—— %s ——" % text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(700, 26)
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color(0.7, 0.7, 0.8))
	return l

func _market_hint(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(700, 30)
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color(0.55, 0.55, 0.65))
	return l

func _market_row(text: String, icon_path: String) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(700, 46)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if icon_path != "" and ResourceLoader.exists(icon_path):
		b.icon = load(icon_path)
		b.expand_icon = true
	return b

func _item_icon(item_id: String) -> String:
	match item_id:
		"eyemask": return "res://assets/icons/eyemask.png"
		"red_eyes": return "res://assets/icons/red_eyes.png"
		"red_envelope": return "res://assets/icons/punch-blast.png"
	return "res://assets/icons/wild-dog-milk.png"

# ---------- 模组工坊：AI 生成 / 装备 / 上架 ----------
func _open_mod_workshop() -> void:
	var p := Panel.new()
	p.position = Vector2(240, 80)
	p.size = Vector2(800, 560)
	var sb := UITheme.panel_style(Color(0.09, 0.07, 0.15, 0.985))
	sb.border_color = Color(0.65, 0.45, 1.0, 0.85)
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)
	var t := Label.new()
	t.text = "模组工坊"
	t.position = Vector2(0, 10)
	t.size = Vector2(800, 40)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", UITheme.display_font())
	t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", Color(0.8, 0.62, 1.0))
	p.add_child(t)
	var sub := Label.new()
	sub.text = "一句话点子 → AI 生成带数值的模组 · 最多同时装备 2 个 · 也能挂到市场卖"
	sub.position = Vector2(0, 50)
	sub.size = Vector2(800, 22)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", Color(0.72, 0.7, 0.88))
	p.add_child(sub)
	var coin_l := Label.new()
	coin_l.text = "网梗币：%d" % int(SaveMgr.settings.get("meme_coins", 0))
	coin_l.position = Vector2(620, 54)
	coin_l.size = Vector2(150, 20)
	coin_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	coin_l.add_theme_font_size_override("font_size", 13)
	coin_l.add_theme_color_override("font_color", UITheme.C_GOLD)
	p.add_child(coin_l)

	var gen_btn := Button.new()
	gen_btn.text = "AI 生成模组"
	gen_btn.position = Vector2(36, 86)
	gen_btn.custom_minimum_size = Vector2(190, 42)
	gen_btn.pressed.connect(func(): _open_ai_prompt(p))
	UITheme.style_button(gen_btn, Color(0.38, 0.24, 0.58), Color(0.72, 0.5, 1.0, 0.85), 12)
	p.add_child(gen_btn)
	var set_btn := Button.new()
	set_btn.text = "AI 设置"
	set_btn.position = Vector2(236, 86)
	set_btn.custom_minimum_size = Vector2(120, 42)
	set_btn.pressed.connect(func(): _open_ai_settings(p))
	UITheme.style_button(set_btn, Color(0.2, 0.3, 0.45), Color(0.45, 0.65, 1.0, 0.8), 12)
	p.add_child(set_btn)
	var market_btn := Button.new()
	market_btn.text = "去市场看看"
	market_btn.position = Vector2(366, 86)
	market_btn.custom_minimum_size = Vector2(150, 42)
	market_btn.pressed.connect(func():
		p.queue_free()
		_open_market())
	UITheme.style_button(market_btn, Color(0.24, 0.38, 0.32), Color(0.45, 0.8, 0.6, 0.8), 12)
	p.add_child(market_btn)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(30, 142)
	scroll.size = Vector2(740, 344)
	p.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)

	var eq := SaveMgr.equipped_mod_list()
	box.add_child(_market_section("已装备（%d/2）" % eq.size()))
	if eq.is_empty():
		box.add_child(_market_hint("还没装备模组——点下面的模组就能装备"))
	for m in eq:
		if m is Dictionary:
			box.add_child(_market_hint("★ %s ｜ %s" % [str(m.get("name", "?")), SaveMgr.mod_effect_text(m)]))

	box.add_child(_market_section("我的模组（点名字装备 / 卸下）"))
	var owned := SaveMgr.owned_mods()
	if owned.is_empty():
		box.add_child(_market_hint("还没有模组：用 AI 生成一个，或者去市场买别人的"))
	for m in owned:
		if not (m is Dictionary):
			continue
		var mid := str(m.get("id", ""))
		var mname := str(m.get("name", "模组"))
		var mcopy: Dictionary = m.duplicate(true)
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 6)
		var main_btn := Button.new()
		var star := "★ " if SaveMgr.is_mod_equipped(mid) else "☆ "
		main_btn.text = star + mname + " ｜ " + SaveMgr.mod_effect_text(m)
		main_btn.tooltip_text = str(m.get("desc", ""))
		main_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		main_btn.custom_minimum_size = Vector2(600, 46)
		main_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var mid_c := mid
		var mname_c := mname
		main_btn.pressed.connect(func():
			if SaveMgr.is_mod_equipped(mid_c):
				SaveMgr.toggle_mod_equip(mid_c)
				_sub_label.text = "已卸下「%s」" % mname_c
			elif SaveMgr.toggle_mod_equip(mid_c):
				_sub_label.text = "已装备「%s」" % mname_c
			else:
				_sub_label.text = "装备栏满了（最多 2 个）"
			Sfx.play("confirm")
			if is_instance_valid(p):
				p.queue_free()
			_open_mod_workshop())
		row.add_child(main_btn)
		var sell_btn := Button.new()
		sell_btn.text = "上架"
		sell_btn.custom_minimum_size = Vector2(84, 46)
		sell_btn.pressed.connect(func(): _open_mod_sell_dialog(mcopy, p))
		row.add_child(sell_btn)
		box.add_child(row)

	var foot := _market_hint("模组效果只在你操控的玩家侧生效（剧情 / 无尽 / 自定义工坊）")
	box.add_child(foot)

	var close := Button.new()
	close.text = "关闭"
	close.position = Vector2(310, 500)
	close.custom_minimum_size = Vector2(180, 44)
	close.pressed.connect(func(): p.queue_free())
	UITheme.style_button(close, Color(0.24, 0.24, 0.3), Color(0.5, 0.5, 0.65, 0.7), 12)
	p.add_child(close)

## 上架自己的模组
func _open_mod_sell_dialog(mod: Dictionary, host_panel: Panel) -> void:
	var host: Node = host_panel if host_panel != null and is_instance_valid(host_panel) else self
	var p := Panel.new()
	if host == self:
		p.position = Vector2(200, 150)
	else:
		p.position = Vector2(10, 30)
	p.size = Vector2(420, 330)
	var sb := UITheme.panel_style(Color(0.09, 0.07, 0.15, 0.995))
	sb.border_color = Color(1.0, 0.79, 0.29, 0.85)
	p.add_theme_stylebox_override("panel", sb)
	host.add_child(p)
	var mname := str(mod.get("name", "模组"))
	var title := Label.new()
	title.text = "出售模组"
	title.position = Vector2(0, 12)
	title.size = Vector2(420, 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", UITheme.C_GOLD)
	p.add_child(title)
	var info := Label.new()
	info.text = "%s\n效果：%s\n上架后模组会先从你的库里拿走，卖不掉下架会退回" % [mname, SaveMgr.mod_effect_text(mod)]
	info.position = Vector2(24, 52)
	info.size = Vector2(372, 70)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 14)
	info.add_theme_color_override("font_color", Color(0.82, 0.84, 0.95))
	p.add_child(info)
	var price_e := LineEdit.new()
	price_e.text = "50"
	price_e.position = Vector2(70, 138)
	price_e.custom_minimum_size = Vector2(280, 40)
	UITheme.style_line_edit(price_e)
	p.add_child(price_e)
	var status := Label.new()
	status.position = Vector2(0, 186)
	status.size = Vector2(420, 22)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 12)
	status.add_theme_color_override("font_color", Color(1.0, 0.62, 0.5))
	p.add_child(status)
	var list_btn := Button.new()
	list_btn.text = "挂到市场（等别人来买）"
	list_btn.position = Vector2(60, 216)
	list_btn.custom_minimum_size = Vector2(300, 42)
	list_btn.pressed.connect(func():
		var price := int(price_e.text.strip_edges().to_int())
		if price < 1 or price > 999:
			status.text = "定价要在 1~999 之间"
			return
		if not CloudService.market_ready():
			status.text = "离线版不开放寄卖"
			return
		list_btn.disabled = true
		status.text = "上架中..."
		var mid := str(mod.get("id", ""))
		CloudService.list_mod(mod, price, func(ok: bool, msg: String):
			if ok:
				SaveMgr.remove_mod(mid)
				_sub_label.text = "已上架模组「%s」，定价 %d 币" % [mname, price]
				Sfx.play("confirm")
				p.queue_free()
				if is_instance_valid(host_panel):
					host_panel.queue_free()
				_open_mod_workshop()
			else:
				status.text = msg
				list_btn.disabled = false))
	UITheme.style_button(list_btn, Color(0.4, 0.3, 0.14), Color(1.0, 0.79, 0.29, 0.85), 12)
	p.add_child(list_btn)
	var cancel := Button.new()
	cancel.text = "取消"
	cancel.position = Vector2(140, 274)
	cancel.custom_minimum_size = Vector2(140, 30)
	cancel.flat = true
	cancel.pressed.connect(func(): p.queue_free())
	p.add_child(cancel)

## AI 生成弹窗：输入点子 → 预览 → 收下
func _open_ai_prompt(host_panel: Panel) -> void:
	var host: Node = host_panel if host_panel != null and is_instance_valid(host_panel) else self
	var p := Panel.new()
	if host == self:
		p.position = Vector2(280, 110)
	else:
		p.position = Vector2(34, 24)
	p.size = Vector2(732, 512)
	var sb := UITheme.panel_style(Color(0.07, 0.08, 0.14, 0.998))
	sb.border_color = Color(0.55, 0.75, 1.0, 0.85)
	p.add_theme_stylebox_override("panel", sb)
	host.add_child(p)
	var t := Label.new()
	t.text = "AI 模组生成器"
	t.position = Vector2(0, 10)
	t.size = Vector2(732, 36)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 25)
	t.add_theme_color_override("font_color", Color(0.65, 0.85, 1.0))
	p.add_child(t)
	var sub := Label.new()
	sub.text = "描述会交给服务器生成 · 每人每天有限额，通常 10~40 秒"
	sub.position = Vector2(0, 46)
	sub.size = Vector2(732, 20)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color(0.62, 0.68, 0.82))
	p.add_child(sub)
	var idea := TextEdit.new()
	idea.position = Vector2(30, 82)
	idea.size = Vector2(672, 104)
	idea.placeholder_text = "比如：喝了冰红茶之后攻击变高，但走路变慢"
	idea.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	idea.add_theme_font_size_override("font_size", 16)
	var te_sb := StyleBoxFlat.new()
	te_sb.bg_color = Color(0.05, 0.06, 0.11, 0.96)
	te_sb.border_color = Color(1, 1, 1, 0.14)
	te_sb.set_border_width_all(1)
	te_sb.set_corner_radius_all(10)
	te_sb.content_margin_left = 12
	te_sb.content_margin_right = 12
	te_sb.content_margin_top = 8
	te_sb.content_margin_bottom = 8
	idea.add_theme_stylebox_override("normal", te_sb)
	idea.add_theme_stylebox_override("focus", te_sb)
	idea.add_theme_color_override("font_color", Color(0.92, 0.94, 1.0))
	idea.add_theme_color_override("font_placeholder_color", Color(0.5, 0.55, 0.68))
	p.add_child(idea)
	var status := Label.new()
	status.position = Vector2(30, 196)
	status.size = Vector2(672, 22)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 13)
	status.add_theme_color_override("font_color", Color(0.7, 0.75, 0.9))
	p.add_child(status)
	var pv_name := Label.new()
	pv_name.position = Vector2(30, 232)
	pv_name.size = Vector2(672, 30)
	pv_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv_name.add_theme_font_size_override("font_size", 22)
	pv_name.add_theme_color_override("font_color", UITheme.C_GOLD)
	pv_name.visible = false
	p.add_child(pv_name)
	var pv_desc := Label.new()
	pv_desc.position = Vector2(30, 266)
	pv_desc.size = Vector2(672, 22)
	pv_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv_desc.add_theme_font_size_override("font_size", 15)
	pv_desc.add_theme_color_override("font_color", Color(0.9, 0.92, 1.0))
	pv_desc.visible = false
	p.add_child(pv_desc)
	var pv_eff := Label.new()
	pv_eff.position = Vector2(30, 294)
	pv_eff.size = Vector2(672, 26)
	pv_eff.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv_eff.add_theme_font_size_override("font_size", 15)
	pv_eff.add_theme_color_override("font_color", Color(0.45, 0.9, 0.85))
	pv_eff.visible = false
	p.add_child(pv_eff)
	var state := {"busy": false, "mod": {}}
	var accept := Button.new()
	accept.text = "收下这个模组"
	accept.position = Vector2(254, 356)
	accept.custom_minimum_size = Vector2(200, 46)
	accept.visible = false
	accept.pressed.connect(func():
		var mod = state["mod"]
		if not (mod is Dictionary) or mod.is_empty():
			return
		if SaveMgr.add_mod(mod):
			_sub_label.text = "模组「%s」已入库，去装备它吧" % str(mod.get("name", "?"))
			Sfx.play("confirm")
			p.queue_free()
			if is_instance_valid(host_panel):
				host_panel.queue_free()
			_open_mod_workshop()
		else:
			status.text = "这个模组已经在库里了"
			status.add_theme_color_override("font_color", Color(1.0, 0.65, 0.5)))
	UITheme.style_button(accept, Color(0.22, 0.5, 0.32), Color(0.5, 0.9, 0.6, 0.85), 12)
	p.add_child(accept)
	var gen_btn := Button.new()
	gen_btn.text = "开始生成"
	gen_btn.position = Vector2(30, 356)
	gen_btn.custom_minimum_size = Vector2(210, 46)
	gen_btn.pressed.connect(func():
		if bool(state["busy"]):
			return
		var txt := idea.text.strip_edges()
		if txt == "":
			status.text = "先写一句你的点子"
			status.add_theme_color_override("font_color", Color(1.0, 0.65, 0.5))
			return
		if not ModAI.has_account():
			status.text = "离线版不提供 AI 生成（原账号额度功能已下线）"
			status.add_theme_color_override("font_color", Color(1.0, 0.65, 0.5))
			return
		state["busy"] = true
		gen_btn.disabled = true
		accept.visible = false
		pv_name.visible = false
		pv_desc.visible = false
		pv_eff.visible = false
		status.text = "AI 正在设计模组（通常 10~40 秒，别关窗口）..."
		status.add_theme_color_override("font_color", Color(0.75, 0.8, 0.95))
		ModAI.generate_mod(txt, func(ok: bool, data):
			if not is_instance_valid(p):
				return
			state["busy"] = false
			gen_btn.disabled = false
			if not ok:
				status.text = str(data)
				status.add_theme_color_override("font_color", Color(1.0, 0.62, 0.5))
				return
			var mod: Dictionary = data
			state["mod"] = mod
			pv_name.text = str(mod.get("name", "无名模组"))
			pv_desc.text = str(mod.get("desc", ""))
			pv_eff.text = "效果：" + SaveMgr.mod_effect_text(mod)
			pv_name.visible = true
			pv_desc.visible = true
			pv_eff.visible = true
			accept.visible = true
			gen_btn.text = "重新生成"
			status.text = "生成完成：满意就收下，不满意就再来一次"
			status.add_theme_color_override("font_color", Color(0.6, 0.95, 0.7))
			Sfx.play("confirm")))
	UITheme.style_button(gen_btn, Color(0.28, 0.34, 0.6), Color(0.55, 0.7, 1.0, 0.85), 12)
	p.add_child(gen_btn)
	var close := Button.new()
	close.text = "关闭"
	close.position = Vector2(468, 356)
	close.custom_minimum_size = Vector2(150, 46)
	close.pressed.connect(func(): p.queue_free())
	UITheme.style_button(close, Color(0.24, 0.24, 0.3), Color(0.5, 0.5, 0.65, 0.7), 12)
	p.add_child(close)
	var tip := Label.new()
	tip.text = "提示：AI 生成已随账号系统下线，本地已有模组仍可正常使用。"
	tip.position = Vector2(30, 414)
	tip.size = Vector2(672, 40)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_font_size_override("font_size", 12)
	tip.add_theme_color_override("font_color", Color(0.55, 0.6, 0.72))
	p.add_child(tip)

## AI 设置：服务器代理地址 / 今日额度
func _open_ai_settings(host_panel: Panel) -> void:
	var host: Node = host_panel if host_panel != null and is_instance_valid(host_panel) else self
	var p := Panel.new()
	if host == self:
		p.position = Vector2(310, 150)
	else:
		p.position = Vector2(70, 40)
	p.size = Vector2(660, 430)
	var sb := UITheme.panel_style(Color(0.07, 0.08, 0.14, 0.998))
	sb.border_color = Color(0.55, 0.75, 1.0, 0.85)
	p.add_theme_stylebox_override("panel", sb)
	host.add_child(p)
	var t := Label.new()
	t.text = "AI 设置"
	t.position = Vector2(0, 10)
	t.size = Vector2(660, 36)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 25)
	t.add_theme_color_override("font_color", Color(0.65, 0.85, 1.0))
	p.add_child(t)
	var account := Label.new()
	account.text = "本机玩家：%s（离线版无需登录）" % str(SaveMgr.settings.get("player_name", "玩家"))
	account.position = Vector2(0, 54)
	account.size = Vector2(660, 22)
	account.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	account.add_theme_font_size_override("font_size", 14)
	account.add_theme_color_override("font_color", Color(0.75, 0.82, 0.95))
	p.add_child(account)
	var proxy_l := Label.new()
	proxy_l.text = "服务器地址（留空用官方代理）"
	proxy_l.position = Vector2(32, 92)
	proxy_l.add_theme_font_size_override("font_size", 14)
	p.add_child(proxy_l)
	var proxy_e := LineEdit.new()
	proxy_e.text = str(ModAI.cfg.get("proxy_url", ""))
	proxy_e.placeholder_text = ModAI.DEFAULT_PROXY_URL
	proxy_e.position = Vector2(32, 114)
	proxy_e.custom_minimum_size = Vector2(590, 38)
	UITheme.style_line_edit(proxy_e)
	p.add_child(proxy_e)
	var note := Label.new()
	note.text = "离线版已停用服务器 AI 生成（原账号额度机制一并下线）。"
	note.position = Vector2(32, 164)
	note.size = Vector2(590, 52)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 12)
	note.add_theme_color_override("font_color", Color(0.6, 0.66, 0.8))
	p.add_child(note)
	var status := Label.new()
	status.position = Vector2(0, 232)
	status.size = Vector2(660, 22)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 13)
	status.add_theme_color_override("font_color", Color(0.6, 0.95, 0.7))
	p.add_child(status)
	var save_btn := Button.new()
	save_btn.text = "保存"
	save_btn.position = Vector2(62, 272)
	save_btn.custom_minimum_size = Vector2(140, 42)
	save_btn.pressed.connect(func():
		ModAI.update_config(proxy_e.text)
		proxy_e.text = str(ModAI.cfg.get("proxy_url", ""))
		status.text = "已保存"
		status.add_theme_color_override("font_color", Color(0.6, 0.95, 0.7))
		Sfx.play("confirm"))
	UITheme.style_button(save_btn, Color(0.2, 0.45, 0.3), Color(0.45, 0.85, 0.55, 0.85), 12)
	p.add_child(save_btn)
	var test_btn := Button.new()
	test_btn.text = "测试连接"
	test_btn.position = Vector2(218, 272)
	test_btn.custom_minimum_size = Vector2(140, 42)
	test_btn.pressed.connect(func():
		test_btn.disabled = true
		status.text = "测试中..."
		status.add_theme_color_override("font_color", Color(0.75, 0.8, 0.95))
		ModAI.ping(func(ok: bool, msg: String):
			if not is_instance_valid(p):
				return
			test_btn.disabled = false
			status.text = msg
			status.add_theme_color_override("font_color", Color(0.6, 0.95, 0.7) if ok else Color(1.0, 0.62, 0.5))))
	UITheme.style_button(test_btn, Color(0.24, 0.34, 0.5), Color(0.5, 0.7, 1.0, 0.85), 12)
	p.add_child(test_btn)
	var close := Button.new()
	close.text = "关闭"
	close.position = Vector2(260, 330)
	close.custom_minimum_size = Vector2(140, 34)
	close.pressed.connect(func(): p.queue_free())
	UITheme.style_button(close, Color(0.24, 0.24, 0.3), Color(0.5, 0.5, 0.65, 0.7), 12)
	p.add_child(close)
	# 打开时自动查一次今日额度
	if ModAI.has_account():
		status.text = "正在查询今日额度..."
		status.add_theme_color_override("font_color", Color(0.75, 0.8, 0.95))
		ModAI.ping(func(ok: bool, msg: String):
			if not is_instance_valid(p):
				return
			status.text = msg
			status.add_theme_color_override("font_color", Color(0.6, 0.95, 0.7) if ok else Color(1.0, 0.62, 0.5)))
	else:
		status.text = "离线版不提供 AI 生成"
		status.add_theme_color_override("font_color", Color(1.0, 0.62, 0.5))

# ---------- 宠物选择 ----------
func _char_display_name(cid: String) -> String:
	var fd: Dictionary = GameDB.get_fighter(cid)
	if fd.is_empty():
		return cid
	return str(fd.get("name", cid))

func _open_pet_select() -> void:
	var p := Panel.new()
	p.position = Vector2(240, 80)
	p.size = Vector2(800, 560)
	var sb := UITheme.panel_style(Color(0.08, 0.12, 0.08, 0.98))
	sb.border_color = Color(0.3, 0.8, 0.4, 0.8)
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)
	var t := Label.new()
	t.text = "出战宠物"
	t.position = Vector2(0, 10)
	t.size = Vector2(800, 40)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", Color(0.5, 1.0, 0.6))
	p.add_child(t)
	var hint := Label.new()
	hint.text = "选择一个已解锁角色跟随你战斗（伤害减为30%）"
	hint.position = Vector2(0, 55)
	hint.size = Vector2(800, 30)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", Color(0.6, 0.8, 0.6))
	p.add_child(hint)
	# 已选宠物
	var current_pet: String = str(SaveMgr.settings.get("pet_id", ""))
	var cur_l := Label.new()
	cur_l.text = "当前出战：" + ("无" if current_pet == "" else _char_display_name(current_pet))
	cur_l.position = Vector2(40, 90)
	cur_l.add_theme_font_size_override("font_size", 16)
	cur_l.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
	p.add_child(cur_l)
	# 可选角色列表（滚动容器，避免列表超长压住关闭按钮）
	var unlocked: Array = []
	for cid in SaveMgr.progress.get("unlocked_chars", ["laoda"]):
		if GameDB.fighters.has(str(cid)):
			unlocked.append(str(cid))
	if SaveMgr.admin:
		for cid in GameDB.fighters:
			if cid != "mj" and not cid in unlocked:
				unlocked.append(cid)
	var sc := ScrollContainer.new()
	sc.position = Vector2(40, 130)
	sc.size = Vector2(720, 338)
	p.add_child(sc)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(700, 0)
	sc.add_child(vb)
	for cid in unlocked:
		var row := Button.new()
		var row_sb := StyleBoxFlat.new()
		row_sb.bg_color = Color(0.16, 0.24, 0.16)
		row_sb.set_corner_radius_all(8)
		row_sb.set_content_margin_all(10)
		row.add_theme_stylebox_override("normal", row_sb)
		var is_on := "✓ " if current_pet == cid else ""
		row.text = is_on + _char_display_name(cid)
		row.custom_minimum_size = Vector2(700, 42)
		row.pressed.connect(func():
			SaveMgr.settings["pet_id"] = cid if current_pet != cid else ""
			SaveMgr.save_game()
			p.queue_free()
			_open_pet_select())
		vb.add_child(row)
	if unlocked.is_empty():
		var none_l := Label.new()
		none_l.text = "暂无已解锁角色"
		none_l.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
		vb.add_child(none_l)
	# Verity 宠物说明
	var v_l := Label.new()
	v_l.text = "提示：Verity 亦可作为宠物出战"
	v_l.position = Vector2(40, 476)
	v_l.add_theme_font_size_override("font_size", 13)
	v_l.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	p.add_child(v_l)
	var close := Button.new()
	close.text = "关闭"
	close.position = Vector2(310, 500)
	close.custom_minimum_size = Vector2(180, 44)
	close.pressed.connect(func(): p.queue_free())
	p.add_child(close)

# ---------- 局域网对战 ----------
func _open_lan() -> void:
	var p := Panel.new()
	p.position = Vector2(340, 130)
	p.size = Vector2(600, 480)
	var sb := UITheme.panel_style(Color(0.08, 0.12, 0.15, 0.97))
	sb.border_color = Color(0.3, 0.7, 0.8, 0.85)
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)
	var t := Label.new()
	t.text = "局域网对战"
	t.position = Vector2(0, 12)
	t.size = Vector2(600, 40)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 26)
	t.add_theme_color_override("font_color", Color(0.4, 0.9, 1.0))
	p.add_child(t)
	var info := Label.new()
	info.text = "和朋友连同一个WiFi对战\n"
	info.position = Vector2(60, 70)
	info.add_theme_font_size_override("font_size", 16)
	info.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
	p.add_child(info)
	var host_btn := Button.new()
	host_btn.text = "创建房间（我做主机）"
	host_btn.position = Vector2(60, 130)
	host_btn.custom_minimum_size = Vector2(480, 44)
	host_btn.pressed.connect(func():
		_sub_label.text = "房间已创建，等朋友加入...")
	p.add_child(host_btn)
	var join_ip := LineEdit.new()
	join_ip.placeholder_text = "输入朋友的IP地址"
	join_ip.position = Vector2(60, 190)
	join_ip.custom_minimum_size = Vector2(300, 40)
	p.add_child(join_ip)
	var join_btn := Button.new()
	join_btn.text = "加入房间"
	join_btn.position = Vector2(380, 190)
	join_btn.custom_minimum_size = Vector2(160, 40)
	join_btn.pressed.connect(func():
		if join_ip.text.strip_edges() != "":
			_sub_label.text = "连接到 " + join_ip.text + " ...")
	p.add_child(join_btn)
	var close := Button.new()
	close.text = "关闭"
	close.position = Vector2(210, 380)
	close.custom_minimum_size = Vector2(180, 44)
	close.pressed.connect(func(): p.queue_free())
	p.add_child(close)

# ---------- 设置面板 ----------
## 滑杆轨道样式：深色底 + 主题色已填充段
func _style_setting_slider(s: HSlider, fill: Color) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.14, 0.16, 0.24, 1.0)
	track.set_corner_radius_all(5)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	s.add_theme_stylebox_override("slider", track)
	var bar := StyleBoxFlat.new()
	bar.bg_color = fill
	bar.set_corner_radius_all(5)
	bar.content_margin_top = 6
	bar.content_margin_bottom = 6
	s.add_theme_stylebox_override("grabber_area", bar)
	s.add_theme_stylebox_override("grabber_area_highlight", bar)

func _open_settings() -> void:
	if _settings_panel != null and is_instance_valid(_settings_panel):
		_settings_panel.queue_free()
		_settings_panel = null
		return
	_settings_panel = Panel.new()
	_settings_panel.position = Vector2(340, 70)
	_settings_panel.size = Vector2(600, 580)
	var sb := UITheme.panel_style(Color(0.1, 0.1, 0.18, 0.97))
	sb.border_color = Color(0.8, 0.7, 0.3, 0.8)
	_settings_panel.add_theme_stylebox_override("panel", sb)
	add_child(_settings_panel)
	# 标题左对齐：右上角要腾出来放「邮箱」「支持作者」两个入口。
	# 这两个入口必须待在本地 y<50 的标题行里 —— 子面板从 y=50 起往下覆盖，
	# 放低一点就会被面板挡住，点都点不到（见 tests/support_check.gd 的 step5）。
	var title_l := Label.new()
	title_l.text = "设置"
	title_l.position = Vector2(30, 12)
	title_l.size = Vector2(240, 40)
	title_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title_l.add_theme_font_size_override("font_size", 26)
	title_l.add_theme_color_override("font_color", UITheme.C_GOLD)
	_settings_panel.add_child(title_l)

	# 绑定邮箱入口已随账号系统下线（_open_email_bind 保留但不再挂入口）

	# ---- 手感 / 音量：滑杆自己调 ----
	var vol_label := Label.new()
	vol_label.text = "音量"
	vol_label.position = Vector2(60, 58)
	vol_label.size = Vector2(80, 24)
	vol_label.add_theme_font_size_override("font_size", 16)
	vol_label.add_theme_color_override("font_color", Color(0.88, 0.9, 0.98))
	_settings_panel.add_child(vol_label)

	var vol_slider := HSlider.new()
	vol_slider.min_value = 0
	vol_slider.max_value = 100
	vol_slider.step = 5
	vol_slider.value = roundf(clampf(float(SaveMgr.settings.get("volume", 1.0)), 0.0, 1.0) * 100.0)
	vol_slider.position = Vector2(148, 52)
	vol_slider.custom_minimum_size = Vector2(310, 32)
	_style_setting_slider(vol_slider, UITheme.C_GOLD)
	_settings_panel.add_child(vol_slider)

	var vol_val := Label.new()
	vol_val.text = "%d%%" % int(vol_slider.value)
	vol_val.position = Vector2(466, 58)
	vol_val.size = Vector2(74, 24)
	vol_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vol_val.add_theme_font_size_override("font_size", 16)
	vol_val.add_theme_color_override("font_color", UITheme.C_GOLD)
	_settings_panel.add_child(vol_val)

	vol_slider.value_changed.connect(func(v: float):
		var ratio := v / 100.0
		Sfx.set_volume(ratio)
		SaveMgr.settings["volume"] = ratio
		SaveMgr.save_game()
		vol_val.text = "%d%%" % int(v))
	vol_slider.drag_ended.connect(func(_changed: bool): Sfx.play("confirm"))

	var feel_label := Label.new()
	feel_label.text = "手感"
	feel_label.position = Vector2(60, 96)
	feel_label.size = Vector2(80, 24)
	feel_label.add_theme_font_size_override("font_size", 16)
	feel_label.add_theme_color_override("font_color", Color(0.88, 0.9, 0.98))
	_settings_panel.add_child(feel_label)

	var feel_slider := HSlider.new()
	feel_slider.min_value = 0
	feel_slider.max_value = 150
	feel_slider.step = 5
	feel_slider.value = roundf(clampf(float(SaveMgr.settings.get("feel", 1.0)), 0.0, 1.5) * 100.0)
	feel_slider.position = Vector2(148, 90)
	feel_slider.custom_minimum_size = Vector2(310, 32)
	_style_setting_slider(feel_slider, UITheme.C_RED)
	_settings_panel.add_child(feel_slider)

	var feel_val := Label.new()
	feel_val.text = "%d%%" % int(feel_slider.value)
	feel_val.position = Vector2(466, 96)
	feel_val.size = Vector2(74, 24)
	feel_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	feel_val.add_theme_font_size_override("font_size", 16)
	feel_val.add_theme_color_override("font_color", UITheme.C_RED)
	_settings_panel.add_child(feel_val)

	feel_slider.value_changed.connect(func(v: float):
		SaveMgr.settings["feel"] = v / 100.0
		SaveMgr.save_game()
		feel_val.text = "%d%%" % int(v))
	feel_slider.drag_ended.connect(func(_changed: bool): Sfx.play("hit"))

	var feel_hint := Label.new()
	feel_hint.text = "手感 = 命中顿帧 + 震屏强度，0% 关闭打击感"
	feel_hint.position = Vector2(148, 122)
	feel_hint.size = Vector2(392, 20)
	feel_hint.add_theme_font_size_override("font_size", 12)
	feel_hint.add_theme_color_override("font_color", Color(0.62, 0.66, 0.8))
	_settings_panel.add_child(feel_hint)

	var mbtn := Button.new()
	mbtn.text = "手机模式：" + ("开" if SaveMgr.settings.get("is_mobile_mode", false) else "关")
	mbtn.position = Vector2(60, 152)
	mbtn.custom_minimum_size = Vector2(480, 44)
	mbtn.pressed.connect(func():
		SaveMgr.settings["is_mobile_mode"] = not SaveMgr.settings.get("is_mobile_mode", false)
		G.is_mobile_mode = SaveMgr.settings["is_mobile_mode"]
		SaveMgr.save_game()
		mbtn.text = "手机模式：" + ("开" if G.is_mobile_mode else "关")
		Sfx.play("confirm"))
	_settings_panel.add_child(mbtn)

	var name_edit := LineEdit.new()
	name_edit.text = str(SaveMgr.settings.get("player_name", "玩家"))
	name_edit.placeholder_text = "输入你的昵称"
	name_edit.position = Vector2(60, 207)
	name_edit.custom_minimum_size = Vector2(300, 40)
	name_edit.text_submitted.connect(func(t):
		SaveMgr.settings["player_name"] = t
		SaveMgr.save_game())
	_settings_panel.add_child(name_edit)
	var save_name := Button.new()
	save_name.text = "保存昵称"
	save_name.position = Vector2(380, 207)
	save_name.custom_minimum_size = Vector2(160, 40)
	save_name.pressed.connect(func():
		SaveMgr.settings["player_name"] = name_edit.text
		SaveMgr.save_game())
	_settings_panel.add_child(save_name)

	# 账号改名 / 改密码 已随账号系统下线，这里换成一行说明
	var offline_note := Label.new()
	offline_note.text = "离线版：没有账号、密码、云端存档——昵称和进度只存在这台设备。"
	offline_note.position = Vector2(60, 257)
	offline_note.size = Vector2(480, 80)
	offline_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	offline_note.add_theme_font_size_override("font_size", 13)
	offline_note.add_theme_color_override("font_color", Color(0.62, 0.68, 0.82))
	_settings_panel.add_child(offline_note)

	var wipe := Button.new()
	wipe.text = "清除存档"
	wipe.position = Vector2(60, 404)
	wipe.custom_minimum_size = Vector2(480, 40)
	wipe.pressed.connect(func():
		SaveMgr.reset_all()
		_sub_label.text = "存档已清除")
	_settings_panel.add_child(wipe)

	var about := Button.new()
	about.text = "关于"
	about.position = Vector2(60, 454)
	about.custom_minimum_size = Vector2(480, 40)
	about.pressed.connect(func():
		_sub_label.text = "无限制全员格斗 v2.1 离线版（已去掉登录系统）"
		Sfx.play("confirm"))
	_settings_panel.add_child(about)

	# 支持作者：放标题栏右上角。
	# 必须落在支持面板覆盖范围（相对坐标 -40,50 起、680x560）之外，
	# 否则面板会挡住它，「再点一次收起」就点不到了。
	var support := Button.new()
	support.name = "SupportEntry"
	support.text = "支持作者"
	support.position = Vector2(438, 8)
	support.custom_minimum_size = Vector2(146, 34)
	support.add_theme_font_size_override("font_size", 13)
	support.add_theme_color_override("font_color", Color(1.0, 0.62, 0.78))
	support.pressed.connect(func():
		Sfx.play("confirm")
		_open_support())
	_settings_panel.add_child(support)

	var close := Button.new()
	close.text = "关闭"
	close.position = Vector2(210, 508)
	close.custom_minimum_size = Vector2(180, 44)
	close.pressed.connect(func():
		_settings_panel.queue_free()
		_settings_panel = null)
	_settings_panel.add_child(close)

# ---------- 支持作者 ----------
## 游戏免费无广告，靠打赏活着：爱发电按钮 + 支付宝收款码
## 取设置面板里已打开的子面板
func _sub_panel(nm: String) -> Panel:
	if _settings_panel == null or not is_instance_valid(_settings_panel):
		return null
	var n := _settings_panel.get_node_or_null(nm)
	if n == null or not is_instance_valid(n):
		return null
	return n as Panel

## 关掉设置面板里的其它子面板，保证同时只开一个
func _close_sub_panels(except := "") -> void:
	if _settings_panel == null or not is_instance_valid(_settings_panel):
		return
	for nm in ["SupportPanel", "EmailPanel"]:
		if nm == except:
			continue
		var n := _settings_panel.get_node_or_null(nm)
		if n != null:
			n.queue_free()

func _open_support() -> void:
	if _settings_panel == null or not is_instance_valid(_settings_panel):
		return
	# 再点一次收起
	var ex := _sub_panel("SupportPanel")
	if ex != null:
		ex.queue_free()
		return
	_close_sub_panels("SupportPanel")
	var p := Panel.new()
	p.name = "SupportPanel"
	p.position = Vector2(-40, 50)   # 相对设置面板偏移，刚好在屏幕中央
	p.size = Vector2(680, 560)
	var sb := UITheme.panel_style(Color(0.14, 0.07, 0.13, 0.98))
	sb.border_color = Color(1.0, 0.55, 0.75, 0.85)
	p.add_theme_stylebox_override("panel", sb)
	_settings_panel.add_child(p)

	var t := Label.new()
	t.text = "支持作者"
	t.position = Vector2(0, 12)
	t.size = Vector2(680, 40)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 26)
	t.add_theme_color_override("font_color", Color(1.0, 0.62, 0.78))
	p.add_child(t)

	var hint := Label.new()
	hint.text = "永久免费、无广告、不充钱也能玩到底。觉得有意思，就请作者喝杯奶茶。"
	hint.position = Vector2(0, 54)
	hint.size = Vector2(680, 24)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color(0.82, 0.76, 0.86))
	p.add_child(hint)

	var fd := Button.new()
	fd.text = "爱发电"
	fd.position = Vector2(60, 92)
	fd.custom_minimum_size = Vector2(400, 46)
	fd.add_theme_font_size_override("font_size", 18)
	fd.add_theme_color_override("font_color", Color(1.0, 0.72, 0.85))
	fd.pressed.connect(func():
		Sfx.play("confirm")
		OS.shell_open(SUPPORT_AFDIAN_URL))
	p.add_child(fd)

	var url_l := Label.new()
	url_l.text = SUPPORT_AFDIAN_URL
	url_l.position = Vector2(60, 142)
	url_l.size = Vector2(560, 20)
	url_l.add_theme_font_size_override("font_size", 12)
	url_l.add_theme_color_override("font_color", Color(0.6, 0.62, 0.74))
	p.add_child(url_l)

	var cp := Button.new()
	cp.text = "复制链接"
	cp.position = Vector2(476, 92)
	cp.custom_minimum_size = Vector2(144, 46)
	cp.pressed.connect(func():
		DisplayServer.clipboard_set(SUPPORT_AFDIAN_URL)
		Sfx.play("confirm")
		# 反馈就写在链接这一行上（原来写到主菜单底部的 _sub_label，离视线太远）
		if is_instance_valid(url_l):
			url_l.text = "已复制到剪贴板：" + SUPPORT_AFDIAN_URL
			url_l.add_theme_color_override("font_color", UITheme.C_GREEN))
	p.add_child(cp)

	var or_l := Label.new()
	or_l.text = "—— 或 支付宝扫码 ——"
	or_l.position = Vector2(0, 172)
	or_l.size = Vector2(680, 24)
	or_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	or_l.add_theme_font_size_override("font_size", 14)
	or_l.add_theme_color_override("font_color", Color(0.7, 0.7, 0.8))
	p.add_child(or_l)

	# 收款码：图在就显示，不在就占位（放图后跑一次 --import 即可）
	var frame := UITheme.panel_card(p, Rect2(220, 202, 240, 240), Color(1.0, 0.62, 0.78))
	if ResourceLoader.exists(SUPPORT_ALIPAY_QR):
		var qr := TextureRect.new()
		qr.name = "QRCode"
		qr.texture = load(SUPPORT_ALIPAY_QR)
		qr.position = Vector2(8, 8)
		qr.size = Vector2(224, 224)
		qr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		qr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		frame.add_child(qr)
	else:
		var ph := Label.new()
		ph.name = "QRPlaceholder"
		ph.text = "收款码待放入\nassets/ui/alipay_qr.png"
		ph.position = Vector2(8, 8)
		ph.size = Vector2(224, 224)
		ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ph.add_theme_font_size_override("font_size", 14)
		ph.add_theme_color_override("font_color", Color(0.65, 0.65, 0.75))
		frame.add_child(ph)

	var cap := Label.new()
	cap.text = "支付宝扫码打赏（金额随意，都是心意）"
	cap.position = Vector2(0, 452)
	cap.size = Vector2(680, 24)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_theme_font_size_override("font_size", 13)
	cap.add_theme_color_override("font_color", Color(0.8, 0.8, 0.9))
	p.add_child(cap)

	var close := Button.new()
	close.text = "关闭"
	close.position = Vector2(250, 490)
	close.custom_minimum_size = Vector2(180, 44)
	close.pressed.connect(func():
		Sfx.play("confirm")
		p.queue_free())
	p.add_child(close)

# ---------- 绑定邮箱（可选，不强制）----------
## 全流程走服务端 Edge Function：客户端拿不到 SMTP 密钥，也改不了「已验证」标记。
func _open_email_bind() -> void:
	if _settings_panel == null or not is_instance_valid(_settings_panel):
		return
	var ex := _sub_panel("EmailPanel")
	if ex != null:
		ex.queue_free()
		return
	_close_sub_panels("EmailPanel")

	var p := Panel.new()
	p.name = "EmailPanel"
	p.position = Vector2(-40, 50)   # 与支持面板同位置：在标题行以下，不压住两个入口
	p.size = Vector2(680, 560)
	var sb := UITheme.panel_style(Color(0.07, 0.10, 0.16, 0.98))
	sb.border_color = Color(0.45, 0.72, 1.0, 0.85)
	p.add_theme_stylebox_override("panel", sb)
	_settings_panel.add_child(p)

	var t := Label.new()
	t.text = "绑定邮箱"
	t.position = Vector2(0, 12)
	t.size = Vector2(680, 40)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 26)
	t.add_theme_color_override("font_color", Color(0.6, 0.88, 1.0))
	p.add_child(t)

	var hint := Label.new()
	hint.text = "绑定邮箱是为了以后忘了密码还能找回账号。完全自愿，不绑照样玩。"
	hint.position = Vector2(0, 54)
	hint.size = Vector2(680, 24)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color(0.78, 0.84, 0.94))
	p.add_child(hint)

	var status_l := Label.new()
	status_l.name = "EmailStatus"
	status_l.text = "当前：查询中…"
	status_l.position = Vector2(60, 96)
	status_l.size = Vector2(560, 24)
	status_l.add_theme_font_size_override("font_size", 15)
	status_l.add_theme_color_override("font_color", UITheme.C_GOLD)
	p.add_child(status_l)

	var mail_edit := LineEdit.new()
	mail_edit.name = "EmailInput"
	mail_edit.placeholder_text = "你的邮箱，例如 you@qq.com"
	mail_edit.position = Vector2(60, 136)
	mail_edit.custom_minimum_size = Vector2(380, 42)
	p.add_child(mail_edit)

	var send_btn := Button.new()
	send_btn.name = "SendCode"
	send_btn.text = "发送验证码"
	send_btn.position = Vector2(456, 136)
	send_btn.custom_minimum_size = Vector2(164, 42)
	send_btn.pressed.connect(func():
		_send_email_code(mail_edit.text, send_btn, status_l))
	p.add_child(send_btn)

	var code_edit := LineEdit.new()
	code_edit.name = "CodeInput"
	code_edit.placeholder_text = "6 位验证码"
	code_edit.max_length = 6
	code_edit.position = Vector2(60, 190)
	code_edit.custom_minimum_size = Vector2(200, 42)
	p.add_child(code_edit)

	var bind_btn := Button.new()
	bind_btn.name = "VerifyBind"
	bind_btn.text = "验证并绑定"
	bind_btn.position = Vector2(276, 190)
	bind_btn.custom_minimum_size = Vector2(200, 42)
	bind_btn.pressed.connect(func():
		_verify_email_bind(mail_edit.text, code_edit.text, bind_btn, status_l))
	p.add_child(bind_btn)

	var note := Label.new()
	note.text = "验证码 10 分钟有效，每天最多 10 次。\n服务器只保存你的邮箱本身——不存密码，也不能用邮箱登录。\n换个邮箱重绑：直接填新邮箱走一遍即可。"
	note.position = Vector2(60, 252)
	note.size = Vector2(560, 80)
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", Color(0.62, 0.66, 0.8))
	p.add_child(note)

	var close := Button.new()
	close.text = "关闭"
	close.position = Vector2(250, 490)
	close.custom_minimum_size = Vector2(180, 44)
	close.pressed.connect(func():
		Sfx.play("confirm")
		p.queue_free())
	p.add_child(close)

	_refresh_email_status(status_l)

func _email_tip(l: Label, text: String, ok: bool) -> void:
	if not is_instance_valid(l):
		return
	l.text = text
	l.add_theme_color_override("font_color",
		UITheme.C_GREEN if ok else Color(1.0, 0.52, 0.45))

## 与服务端保持一致的邮箱格式校验（服务端仍是权威，这里只为省掉无谓的网络往返）
const EMAIL_RE := "^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$"

func _email_ok(e: String) -> bool:
	if e == "" or e.length() > 254:
		return false
	var re := RegEx.new()
	if re.compile(EMAIL_RE) != OK:
		return false
	return re.search(e) != null

## 查询并显示当前绑定状态
func _refresh_email_status(status_l: Label) -> void:
	if not CloudService.logged_in:
		_email_tip(status_l, "当前：未登录（离线模式）——登录账号后才能绑定邮箱", false)
		return
	_email_tip(status_l, "当前：查询中…", true)
	CloudService.email_status(func(ok: bool, msg: String, data: Dictionary):
		if not ok:
			_email_tip(status_l, "当前：查询失败 —— " + msg, false)
		elif bool(data.get("bound", false)):
			# 区分「已验证/未验证」：虽然当前唯一的写入路径必为 verified=true，
			# 但状态显示应该如实反映服务端返回值，而不是自行假设。
			var ver := "已验证" if bool(data.get("verified", false)) else "未验证"
			_email_tip(status_l, "当前：已绑定 " + str(data.get("email", "")) + "（" + ver + "）", true)
		else:
			_email_tip(status_l, "当前：未绑定", true))

func _send_email_code(email: String, btn: Button, status_l: Label) -> void:
	var e := email.strip_edges()
	if not _email_ok(e):
		_email_tip(status_l, "邮箱格式不对，检查一下", false)
		return
	if is_instance_valid(btn):
		btn.disabled = true
		btn.text = "发送中…"
	CloudService.email_send_code(e, func(ok: bool, msg: String, _data: Dictionary):
		if is_instance_valid(btn):
			btn.disabled = false
			btn.text = "发送验证码"
		_email_tip(status_l, msg, ok))

func _verify_email_bind(email: String, code: String, btn: Button, status_l: Label) -> void:
	var e := email.strip_edges()
	# 邮箱也要在本地先校验：不然邮箱为空/非法时会白跑一次网络请求，由服务端 400 回来。
	# 与 _send_email_code 保持同一套校验口径。
	if not _email_ok(e):
		_email_tip(status_l, "邮箱格式不对，检查一下", false)
		return
	if code.strip_edges() == "":
		_email_tip(status_l, "先填收到的 6 位验证码", false)
		return
	if is_instance_valid(btn):
		btn.disabled = true
		btn.text = "验证中…"
	CloudService.email_verify(e, code, func(ok: bool, msg: String, _data: Dictionary):
		if is_instance_valid(btn):
			btn.disabled = false
			btn.text = "验证并绑定"
		_email_tip(status_l, msg, ok)
		if ok:
			Sfx.play("confirm")
			if is_instance_valid(_sub_label):
				_sub_label.text = msg
			_refresh_email_status(status_l))

# ---------- 排行榜 ----------
func _open_leaderboard() -> void:
	var lb := Panel.new()
	lb.position = Vector2(240, 80)
	lb.size = Vector2(800, 560)
	var sb := UITheme.panel_style(Color(0.08, 0.1, 0.18, 0.98))
	sb.border_color = Color(0.5, 0.7, 1.0, 0.8)
	lb.add_theme_stylebox_override("panel", sb)
	add_child(lb)
	var tl := Label.new()
	tl.text = "排行榜"
	tl.position = Vector2(0, 10)
	tl.size = Vector2(800, 40)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.add_theme_font_size_override("font_size", 28)
	tl.add_theme_color_override("font_color", Color(0.6, 0.85, 1.0))
	lb.add_child(tl)
	var hint := Label.new()
	hint.text = "加载中..."
	hint.position = Vector2(0, 60)
	hint.size = Vector2(800, 30)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 16)
	lb.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(30, 96)
	scroll.size = Vector2(740, 392)
	lb.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	scroll.add_child(box)
	var close := Button.new()
	close.text = "关闭"
	close.position = Vector2(310, 500)
	close.custom_minimum_size = Vector2(180, 44)
	close.pressed.connect(func(): lb.queue_free())
	lb.add_child(close)
	CloudService.fetch_all(func(records):
		hint.text = "玩家名称 ｜ 无尽层数 ｜ 主线关卡"
		hint.add_theme_color_override("font_color", Color(0.6, 0.7, 0.9))
		var aggregated: Array = CloudService.aggregate(records)
		if aggregated.is_empty():
			box.add_child(_market_hint("暂无排行数据——通关一关后会自动上榜"))
			return
		for i in range(mini(aggregated.size(), 50)):
			var r: Dictionary = aggregated[i]
			var row := Button.new()
			row.text = "%d. %s ｜ 无尽%d层 ｜ 主线%d关" % [i + 1, r["player_name"], r["endless_floor"], r["level_stage"]]
			row.alignment = HORIZONTAL_ALIGNMENT_LEFT
			row.custom_minimum_size = Vector2(720, 38)
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_theme_font_size_override("font_size", 15)
			row.pressed.connect(func(): _show_player_detail(lb, r))
			box.add_child(row))

func _show_player_detail(parent: Node, r: Dictionary) -> void:
	for c in parent.get_children():
		if c.has_meta("detail"):
			c.queue_free()
	var d := Panel.new()
	d.set_meta("detail", true)
	d.position = Vector2(150, 80)
	d.size = Vector2(500, 400)
	var sb := UITheme.panel_style(Color(0.12, 0.15, 0.25, 0.98))
	sb.border_color = Color(1.0, 0.9, 0.5, 0.85)
	d.add_theme_stylebox_override("panel", sb)
	parent.add_child(d)
	var tl := Label.new()
	tl.text = "玩家：" + r["player_name"]
	tl.position = Vector2(0, 10)
	tl.size = Vector2(500, 30)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.add_theme_font_size_override("font_size", 20)
	tl.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	d.add_child(tl)
	var info := Label.new()
	info.text = "无尽最高：%d层\n主线进度：%d关" % [r["endless_floor"], r["level_stage"]]
	info.position = Vector2(30, 50)
	info.add_theme_font_size_override("font_size", 15)
	info.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
	d.add_child(info)
	var cd: Dictionary = r.get("char_data", {})
	var y := 110
	for id in cd:
		var cl := Label.new()
		cl.text = "%s：Lv.%d" % [id, int(cd[id])]
		cl.position = Vector2(40, y)
		cl.add_theme_font_size_override("font_size", 14)
		cl.add_theme_color_override("font_color", Color(0.7, 1.0, 0.8))
		d.add_child(cl)
		y += 26
	if cd.is_empty():
		var el := Label.new()
		el.text = "（无角色等级数据）"
		el.position = Vector2(40, y)
		el.add_theme_font_size_override("font_size", 14)
		d.add_child(el)

# ---------- 键盘导航 ----------
func _on_title_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		_admin_clicks += 1
		if _admin_clicks >= 10:
			_admin_clicks = 0
			SaveMgr.admin = not SaveMgr.admin
			if _sub_label != null:
				_sub_label.text = "管理员模式已开启" if SaveMgr.admin else "管理员模式已关闭"

func _menu_keys(box: Control) -> void:
	_menu_btns = box.get_children()
	_menu_idx = 0
	_mark()

func _mark() -> void:
	for i in _menu_btns.size():
		var b: Button = _menu_btns[i]
		var on := i == _menu_idx
		b.modulate = Color(1.18, 1.14, 1.0) if on else Color(1, 1, 1)
		var tw := b.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "scale", Vector2(1.03, 1.03) if on else Vector2.ONE, 0.10)
	if _menu_idx < _menu_btns.size():
		_update_hint(_menu_idx)

func _unhandled_input(event: InputEvent) -> void:
	var moved := 0
	if event.is_action_pressed("p2_up") or event.is_action_pressed("p1_up"):
		moved = -1
	elif event.is_action_pressed("p2_down") or event.is_action_pressed("p1_down"):
		moved = 1
	elif event.is_action_pressed("p2_light") or event.is_action_pressed("p1_light") \
			or event.is_action_pressed("ui_accept"):
		if not _menu_btns.is_empty():
			(_menu_btns[_menu_idx] as Button).pressed.emit()
		return
	if moved != 0:
		_menu_idx = wrapi(_menu_idx + moved, 0, _menu_btns.size())
		Sfx.play("move")
		_mark()

func _btn(parent: Node, text: String, base: Color, cb: Callable) -> void:
	var idx := parent.get_child_count()
	var b := Button.new()
	b.text = text
	# 手动定位（父节点是普通 Control，不是 VBox），这样悬停位移不会被布局覆盖
	b.position = Vector2(0, idx * 50)
	b.size = Vector2(388, 44)
	b.custom_minimum_size = Vector2(388, 44)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pivot_offset = Vector2(194, 22)
	b.add_theme_font_override("font", UITheme.display_font())
	UITheme.style_button(b, UITheme.C_PANEL_HI, Color(1, 1, 1, 0.12), 54)
	b.add_theme_font_size_override("font_size", 18)

	# 两位编号：节目单的感觉
	var num := Label.new()
	num.text = "%02d" % (idx + 1)
	num.position = Vector2(18, 0)
	num.size = Vector2(30, 44)
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	num.add_theme_font_override("font", UITheme.display_font())
	num.add_theme_font_size_override("font_size", 14)
	num.add_theme_color_override("font_color", Color(1, 1, 1, 0.30))
	num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(num)

	# 左侧斜切强调条：每项一个颜色，悬停时长出来
	var bar := ColorRect.new()
	bar.position = Vector2(0, 9)
	bar.size = Vector2(4, 26)
	bar.color = base.lightened(0.12)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(bar)

	b.mouse_entered.connect(func():
		Sfx.play("move")
		_menu_idx = idx
		_mark()
		var tw := b.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "position:x", 6.0, 0.10)
		tw.parallel().tween_property(bar, "size:x", 8.0, 0.10)
		tw.parallel().tween_property(num, "modulate", Color(1.5, 1.4, 1.2), 0.10))
	b.mouse_exited.connect(func():
		var tw := b.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "position:x", 0.0, 0.12)
		tw.parallel().tween_property(bar, "size:x", 4.0, 0.12)
		tw.parallel().tween_property(num, "modulate", Color.WHITE, 0.12))
	b.pressed.connect(cb)
	parent.add_child(b)

func _to_select(mode: String) -> void:
	G.mode = mode
	G.goto_scene("res://scenes/fighter_select.tscn")
