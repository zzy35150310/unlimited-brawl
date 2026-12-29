extends Node2D
## 对战主场景：场地 + 双角色 + HUD + hitstop/震屏 + KO 流程

const FLOOR_Y := 580.0
const ARENA_L := 120.0
const ARENA_R := 1160.0

var f1: Fighter
var f2: Fighter
var f_pet: Fighter = null   # 出战宠物（跟随玩家的第三方角色，伤害 30%）
var battle_over := false
var hitstop_t := 0.0
var shake_t := 0.0
var shake_amt := 0.0
var camera: Camera2D
var hud: CanvasLayer
var bars := {}
var ko_label: Label
var result_info := {}
# 背包系统
var backpack_btn: Button
var backpack_panel: Panel
var backpack_open: bool = false
const ITEMS := [
	{"id": "dog_milk", "name": "野生狗奶", "icon": "res://assets/icons/wild-dog-milk.png", "desc": "10秒免伤"},
	{"id": "eyemask", "name": "蛋小黑眼罩", "icon": "res://assets/icons/eyemask.png", "desc": "关对手小黑屋3秒"},
	{"id": "red_eyes", "name": "红眼", "icon": "res://assets/icons/red_eyes.png", "desc": "5秒速攻×2伤"},
	{"id": "red_envelope", "name": "红包", "icon": "res://assets/icons/red_envelope.png", "desc": "喂猪妞解无敌"},
]
var invuln_label: Label
var battle_start_ms: int = 0
# ---- 开局倒计时：3 - 2 - 1 - 开始战斗！----
const COUNTDOWN_FROM := 3          # 倒数秒数（0 = 关闭倒计时）
var battle_live: bool = true       # false = 倒计时中，战斗尚未开始
var countdown_t: float = 0.0
var countdown_label: Label = null
var _countdown_shown: int = -1

func _ready() -> void:
	battle_start_ms = Time.get_ticks_msec()
	G.last_battle_grade = ""
	G.last_battle_seconds = -1.0
	_build_arena()
	_spawn_fighters()
	_spawn_pet()
	_build_hud()
	camera = Camera2D.new()
	camera.position = Vector2(640, 360)
	add_child(camera)
	camera.make_current()
	_start_countdown()

# ---------------- 开局倒计时 ----------------

## 开局倒计时 3 → 2 → 1 → 开始战斗！倒计时期间双方（含宠物）完全冻结
func _start_countdown() -> void:
	if G.autotest or COUNTDOWN_FROM <= 0:
		return  # 自动测试直接开打，避免干扰巡检截图
	battle_live = false
	countdown_t = float(COUNTDOWN_FROM)
	_countdown_shown = -1
	_set_fighters_frozen(true)
	_build_countdown_ui()

func _build_countdown_ui() -> void:
	countdown_label = Label.new()
	countdown_label.position = Vector2(0, 200)
	countdown_label.size = Vector2(1280, 260)
	countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	countdown_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	countdown_label.add_theme_constant_override("shadow_offset_x", 5)
	countdown_label.add_theme_constant_override("shadow_offset_y", 5)
	countdown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(countdown_label)
	_show_countdown_number(COUNTDOWN_FROM)
	_countdown_shown = COUNTDOWN_FROM

func _set_fighters_frozen(v: bool) -> void:
	for f in [f1, f2, f_pet]:
		if f != null and is_instance_valid(f):
			f.frozen = v

func _tick_countdown(delta: float) -> void:
	countdown_t -= delta
	var n := clampi(int(ceil(countdown_t)), 0, COUNTDOWN_FROM)
	if n != _countdown_shown:
		_countdown_shown = n
		_show_countdown_number(n)
	if countdown_t <= 0.0:
		# 正式开打：解除冻结，并从这一刻起算战斗用时（倒计时不计入评级）
		battle_live = true
		battle_start_ms = Time.get_ticks_msec()
		_set_fighters_frozen(false)

func _show_countdown_number(n: int) -> void:
	if countdown_label == null:
		return
	countdown_label.pivot_offset = countdown_label.size * 0.5
	if n > 0:
		countdown_label.text = str(n)
		countdown_label.add_theme_font_size_override("font_size", 160)
		countdown_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
		countdown_label.scale = Vector2(1.6, 1.6)
		var tw := create_tween()
		tw.tween_property(countdown_label, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		Sfx.play("confirm")
	else:
		# 最后一拍：闪一下再淡出销毁
		countdown_label.text = "开始战斗！"
		countdown_label.add_theme_font_size_override("font_size", 110)
		countdown_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.5))
		countdown_label.scale = Vector2(1.35, 1.35)
		var lbl := countdown_label
		countdown_label = null
		var tw2 := create_tween()
		tw2.tween_property(lbl, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw2.tween_interval(0.5)
		tw2.tween_property(lbl, "modulate:a", 0.0, 0.5)
		tw2.tween_callback(lbl.queue_free)

func _build_arena() -> void:
	# 背景（照片级比武场地，压暗突出角色）
	var bg := TextureRect.new()
	if ResourceLoader.exists("res://assets/bg/arena_bg.jpg"):
		bg.texture = load("res://assets/bg/arena_bg.jpg")
		bg.stretch_mode = TextureRect.STRETCH_SCALE
	else:
		var fallback := ColorRect.new()
		fallback.size = Vector2(1280, 720)
		fallback.color = Color(0.12, 0.13, 0.22)
		fallback.z_index = -10
		add_child(fallback)
	bg.size = Vector2(1280, 720)
	bg.z_index = -10
	bg.modulate = Color(0.82, 0.82, 0.88)
	add_child(bg)
	# 地板
	var floor_body := StaticBody2D.new()
	floor_body.collision_layer = 1
	var fcs := CollisionShape2D.new()
	var fshape := RectangleShape2D.new()
	fshape.size = Vector2(1280, 60)
	fcs.shape = fshape
	fcs.position = Vector2(640, FLOOR_Y + 30)
	floor_body.add_child(fcs)
	var frect := ColorRect.new()
	frect.position = Vector2(0, FLOOR_Y)
	frect.size = Vector2(1280, 720 - FLOOR_Y)
	frect.color = Color(0.1, 0.08, 0.06, 0.45)
	frect.z_index = -1
	add_child(frect)
	var floor_top := ColorRect.new()
	floor_top.position = Vector2(0, FLOOR_Y)
	floor_top.size = Vector2(1280, 4)
	floor_top.color = Color(0.35, 0.28, 0.2, 0.6)
	floor_top.z_index = -1
	add_child(floor_top)
	add_child(floor_body)

func _circle(pos: Vector2, r: float, col: Color, z: int) -> Node2D:
	var n := Node2D.new()
	n.position = pos
	n.z_index = z
	n.set_script(load("res://scripts/ui/circle_draw.gd"))
	n.radius = r
	n.color = col
	return n

func _spawn_fighters() -> void:
	var ids := [G.p1_fighter, G.p2_fighter]
	var sides := [1, 2]
	var players := [1, 2]
	if G.mode == "story" or G.mode == "custom" or G.mode == "endless" or G.mode == "extreme":
		players = [1, 0]  # 敌人是 AI
	if G.autotest:
		players = [0, 0]  # 自动测试：双方都由 AI 驱动
	for i in 2:
		var lv := 1
		var learned: Array = []
		var fdata: Dictionary
		if G.mode == "endless" and i == 1:
			fdata = _endless_enemy_data()
		elif G.mode == "story" and i == 1:
			var lvl: Dictionary = _current_level()
			var eid: String = lvl.get("enemy", "naiwa")
			fdata = GameDB.get_fighter(eid).duplicate(true)
			# BOSS 随章节变强
			var boost := int(lvl.get("enemy_hp_boost", 0))
			fdata["stats"]["hp"] = int(fdata["stats"].get("hp", 100)) + boost
			fdata["boss_unlock"] = true
			# BOSS 体型（enemy_scale，默认1）
			var esc := float(lvl.get("enemy_scale", 1.0))
			if esc != 1.0:
				fdata["sprite_scale"] = float(fdata.get("sprite", {}).get("scale", 0.85)) * esc
			if eid in ["pangmao", "zhangxuefeng", "laoda"]:
				fdata["boss_unlock"] = true
		else:
			if (G.mode == "story" or G.mode == "extreme") and i == 0:
				var fd: Dictionary = SaveMgr.fighters.get(G.p1_fighter, {})
				lv = int(fd.get("level", 1))
				learned = fd.get("learned", [])
			fdata = GameDB.build_combat_data(ids[i], lv, learned)
			# 对战模式双方全技能可用；剧情/无尽玩家靠技能树解锁
			if G.mode in ["vs", "custom"]:
				fdata["boss_unlock"] = true
			# 自定义工坊：套用玩家捏的数值
			if G.mode == "custom" and not G.custom_cfg.is_empty():
				var cfg: Dictionary = G.custom_cfg
				var st2: Dictionary = fdata["stats"]
				if i == 1:
					st2["hp"] = int(cfg.get("hp", st2.get("hp", 100)))
					st2["atk_mul"] = float(cfg.get("atk", 1.0))
					st2["energy_regen"] = int(cfg.get("regen", 8))
					if G.custom_name != "":
						fdata["name"] = G.custom_name
				else:
					st2["hp"] = int(int(st2.get("hp", 100)) * float(cfg.get("p_hp", 100)) / 100.0)
					st2["atk_mul"] = float(cfg.get("p_atk", 1.0))
		# 无尽模式：祝福强化玩家（层间累积）
		if G.mode == "endless" and i == 0 and not G.endless_buffs.is_empty():
			var bf: Dictionary = G.endless_buffs
			var pst: Dictionary = fdata["stats"]
			pst["hp"] = int(int(pst.get("hp", 100)) + int(bf.get("hp_add", 0)))
			pst["atk_mul"] = float(pst.get("atk_mul", 1.0)) * float(bf.get("atk", 1.0))
			pst["walk"] = float(pst.get("walk", 130)) * float(bf.get("move", 1.0))
			pst["energy_regen"] = float(pst.get("energy_regen", 8)) + float(bf.get("regen", 0.0))
		# 已装备模组：只作用于单人模式里的玩家（1P）
		if i == 0 and not G.autotest and G.mode in ["story", "endless", "custom"]:
			SaveMgr.apply_equipped_mods(fdata)
		# 极限模式：双方 1 滴血，技能封印（只有移动/冲刺/攻击/护盾）
		if G.mode == "extreme":
			fdata["stats"]["hp"] = 1
			fdata["moves"].erase("skill1")
			fdata["moves"].erase("skill2")
			fdata["moves"].erase("skill3")
		var f := Fighter.new()
		f.setup(fdata, sides[i], players[i])
		f.position = Vector2(420 if i == 0 else 860, FLOOR_Y)
		add_child(f)
		# 无尽模式：玩家血量层间继承
		if G.mode == "endless" and i == 0 and G.endless_player_hp > 0:
			f.hp = mini(G.endless_player_hp, f.hp_max)
			f.hp_changed.emit(f.hp, f.hp_max)
		if players[i] == 0:
			var ai_p: Dictionary = {"aggression": 0.6, "reaction": 0.6, "block_chance": 0.3, "skill_chance": 0.3}
			if G.mode == "custom" and i == 1 and not G.custom_cfg.is_empty():
				var agg := float(G.custom_cfg.get("ai", 0.6))
				ai_p = {"aggression": agg, "reaction": agg, "block_chance": agg * 0.5, "skill_chance": agg * 0.5}
			elif G.mode == "story" and i == 1:
				ai_p = _current_level().get("ai", {})
			elif G.mode == "extreme" and i == 1:
				ai_p = {"aggression": 0.75, "reaction": 0.75, "block_chance": 0.4, "skill_chance": 0.0}
			elif G.mode == "endless" and i == 1:
				# 层数越深 AI 越凶
				var fl := float(G.endless_floor)
				ai_p = {
					"aggression": minf(0.95, 0.55 + fl * 0.02),
					"reaction": minf(0.95, 0.55 + fl * 0.02),
					"block_chance": minf(0.7, 0.25 + fl * 0.015),
					"skill_chance": minf(0.7, 0.25 + fl * 0.015),
				}
			f.ai.setup_ai(ai_p)
		f.hp_changed.connect(_on_hp_changed.bind(i))
		f.died.connect(_on_died.bind(i))
		f.hit_connected.connect(func(_d):
			Sfx.play_hit()
			var foe := get_foe(f)
			if foe != null:
				_spawn_hit_spark(foe))
		f.shield_changed.connect(_on_shield_changed.bind(i))
		f.healed.connect(_on_healed.bind(i))
		if G.autotest:
			print("ARENA: spawned ", f.fighter_id, " ai=", f.ai != null)
		if i == 0:
			f1 = f
		else:
			f2 = f
	if G.autotest:
		print("ARENA: ready complete")
	# 牢大镜像对局：对手（P2 侧牢大）冰红茶护盾解除，伤害降 0.5
	if f1 != null and f2 != null and f1.fighter_id == "laoda" and f2.fighter_id == "laoda":
		f2.shield = 0
		f2.shield_max = 0
		f2.atk_mul = maxf(0.1, f2.atk_mul - 0.5)
		f2.shield_changed.emit(f2.shield, f2.shield_max)

	# Verity 特殊机制：30 秒内不攻击他直接 S 胜；一旦打他就变身狂暴
	if f2 != null and f2.fighter_id == "verity" and not G.autotest:
		_verity_timer = 0.0
		_verity_attacked = false
		_float_text(f2.global_position + Vector2(0, -120), "别打我……可以吗？", Color(1, 0.9, 0.5))

	# 甲亢哥：玩家放技能时他旋转飞天，召唤田一名；不放技能就正常死
	if f2 != null and f2.fighter_id == "jiakang" and not G.autotest:
		_jk_transformed = false

	# 四凤小熊猫：诡异音频持续扣血，4 秒不杀就爆 20 分身（15 假 5 真）
	if f2 != null and f2.fighter_id == "xmh" and not G.autotest:
		_xmh_timer = 0.0
		_xmh_cloned = false
		_float_text(f2.global_position + Vector2(0, -120), "诡异音频……持续掉血！", Color(0.6, 1, 0.8))

	# 来杯好茶：被攻击后变身唱歌，吸收伤害反弹
	if f2 != null and f2.fighter_id == "chayi" and not G.autotest:
		_cy_transformed = false
		_cy_charge = 0

	# 猪妞：开局无敌，喂红包后才放下警惕
	if f2 != null and f2.fighter_id == "zhuniu" and not G.autotest:
		_zl_vulnerable = false
		f2.invuln_t = 9999.0
		_float_text(f2.global_position + Vector2(0, -120), "打不动我？先给个红包~", Color(1, 0.8, 0.4))

var _verity_timer: float = -1.0
var _verity_attacked: bool = false
var _verity_transformed: bool = false
var _jk_transformed: bool = false
var _xmh_timer: float = -1.0
var _xmh_cloned: bool = false
var _cy_transformed: bool = false
var _cy_charge: int = 0
var _zl_vulnerable: bool = false

func _current_level() -> Dictionary:
	var ch: Dictionary = GameDB.get_chapter(G.current_chapter)
	var levels: Array = ch.get("levels", [])
	if G.current_level < levels.size():
		return levels[G.current_level]
	return {}

## 无尽模式：程序生成敌人（G.endless_preview 由 gen_endless_floor 产出）
func _endless_enemy_data() -> Dictionary:
	var pv: Dictionary = G.endless_preview
	if pv.is_empty():
		pv = G.gen_endless_floor(G.endless_floor)
		G.endless_preview = pv
	var eid: String = str(pv.get("enemy", "naiwa"))
	var d: Dictionary = GameDB.get_fighter(eid).duplicate(true)
	var st: Dictionary = d["stats"]
	var base_hp := int(st.get("hp", 100))
	st["hp"] = maxi(20, int(float(base_hp) * float(pv.get("hp_mul", 1.0))))
	st["atk_mul"] = 1.0 + float(pv.get("atk_extra", 0.0))
	# 随机词条
	for m in pv.get("mods", []):
		if m.has("hp"):
			st["hp"] = maxi(20, int(float(st["hp"]) * float(m["hp"])))
		if m.has("atk"):
			st["atk_mul"] = float(st["atk_mul"]) * float(m["atk"])
		if m.has("walk"):
			st["walk"] = float(st.get("walk", 130)) * float(m["walk"])
		if m.has("regen"):
			st["energy_regen"] = float(st.get("energy_regen", 8)) + float(m["regen"])
	d["boss_unlock"] = bool(pv.get("boss", false))
	# 无尽敌人技能全开（技能1/大招都可用）
	d["learned"] = ["k1", "k3"]
	d["unlocked_moves"] = ["skill2"]
	d["_endless_ai"] = {
		"aggression": float(pv.get("ai", 0.6)),
		"reaction": float(pv.get("ai", 0.6)),
		"block_chance": minf(0.8, float(pv.get("ai", 0.6)) * 0.5 + _mod_sum(pv, "block") * 0.5),
		"skill_chance": minf(0.85, float(pv.get("ai", 0.6)) * 0.5 + _mod_sum(pv, "skill") * 0.5),
	}
	return d

func _mod_sum(pv: Dictionary, key: String) -> float:
	var s := 0.0
	for m in pv.get("mods", []):
		if m.has(key):
			s += float(m[key])
	return s

## 出战宠物：跟随玩家、AI 自动攻击敌人的第三方角色（伤害降为 30%）
func _spawn_pet() -> void:
	if G.autotest or G.mode == "vs" or f1 == null:
		return
	var pid: String = str(SaveMgr.settings.get("pet_id", ""))
	if pid == "" or not GameDB.fighters.has(pid):
		return
	var fd: Dictionary = SaveMgr.fighters.get(pid, {})
	var lv := int(fd.get("level", 1))
	var learned: Array = fd.get("learned", [])
	var fdata: Dictionary = GameDB.build_combat_data(pid, lv, learned)
	var pet := Fighter.new()
	pet.setup(fdata, 1, 0)  # side=1：与玩家同阵营；player_index=0：AI 驱动
	pet.position = Vector2(clampf(f1.global_position.x - f1.facing * 70.0, ARENA_L, ARENA_R), FLOOR_Y)
	pet.atk_mul *= 0.3            # 宠物伤害降为 30%
	pet.hp_max = maxi(1, int(pet.hp_max * 0.6))
	pet.hp = pet.hp_max
	add_child(pet)
	if pet.ai != null:
		pet.ai.setup_ai({"aggression": 0.7, "reaction": 0.6, "block_chance": 0.2, "skill_chance": 0.35, "mistake_rate": 0.15})
	pet.hit_connected.connect(func(_d):
		Sfx.play_hit()
		var foe := get_foe(pet)
		if foe != null:
			_spawn_hit_spark(foe))
	pet.died.connect(_on_pet_died)
	f_pet = pet

## 宠物阵亡：只播死亡特效，不结束战斗
func _on_pet_died() -> void:
	if f_pet != null and is_instance_valid(f_pet):
		_spawn_death_fx(f_pet)
	f_pet = null

func get_foe(f: Fighter) -> Fighter:
	if f == f_pet and f_pet != null:
		return f2  # 宠物的目标是敌人
	if f == f1:
		return f2
	return f1

# ---------------- HUD ----------------

func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	for i in 2:
		var left := i == 0
		var panel := Panel.new()
		panel.position = Vector2(30, 24) if left else Vector2(650, 24)
		panel.size = Vector2(600, 64)
		# 斜切圆角框 + 金色描边：综艺节目的“选手名牌”感
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.03, 0.04, 0.08, 0.82)
		sb.border_color = Color(1.0, 0.79, 0.29, 0.62)
		sb.set_border_width_all(2)
		sb.corner_radius_top_left = 14
		sb.corner_radius_top_right = 14
		sb.corner_radius_bottom_left = 5
		sb.corner_radius_bottom_right = 5
		sb.skew = Vector2(0.10 if left else -0.10, 0)
		sb.shadow_color = Color(0, 0, 0, 0.55)
		sb.shadow_size = 8
		sb.shadow_offset = Vector2(0, 4)
		panel.add_theme_stylebox_override("panel", sb)
		hud.add_child(panel)
		UITheme.sheen(panel, 0.07)
		# 底部阵营色条：1P 红 / 2P 青
		var accent := ColorRect.new()
		accent.color = Color("#E24A3B") if left else Color("#4FD1E0")
		accent.position = Vector2(20, 56)
		accent.size = Vector2(560, 3)
		accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(accent)
		var hpb := ProgressBar.new()
		hpb.position = Vector2(12, 10)
		hpb.size = Vector2(576, 26)
		hpb.max_value = 100
		hpb.show_percentage = false
		_style_bar(hpb, Color(0.07, 0.08, 0.13, 0.92), Color(0.9, 0.25, 0.25))
		panel.add_child(hpb)
		# 小号 P1/P2 角标
		var tag := Label.new()
		tag.text = "1P" if left else "2P"
		tag.position = Vector2(16, 38) if left else Vector2(558, 38)
		tag.size = Vector2(28, 20)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT
		tag.add_theme_font_override("font", UITheme.display_font())
		tag.add_theme_font_size_override("font_size", 13)
		tag.add_theme_color_override("font_color", Color("#FFC94A"))
		tag.add_theme_color_override("font_outline_color", UITheme.INK)
		tag.add_theme_constant_override("outline_size", 4)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(tag)
		var nm := Label.new()
		nm.position = Vector2(400, 38)
		nm.add_theme_font_override("font", UITheme.display_font())
		nm.add_theme_font_size_override("font_size", 15)
		nm.add_theme_color_override("font_color", UITheme.C_TEXT)
		nm.add_theme_color_override("font_outline_color", UITheme.INK)
		nm.add_theme_constant_override("outline_size", 5)
		nm.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		nm.add_theme_constant_override("shadow_offset_x", 0)
		nm.add_theme_constant_override("shadow_offset_y", 2)
		panel.add_child(nm)
		bars[i] = {"hp": hpb, "name": nm, "panel": panel}
	_init_bar(0, f1, true)
	_init_bar(1, f2, false)
	# 漫画式 KO 大字：粗描边 + 弹入
	ko_label = Label.new()
	ko_label.text = ""
	ko_label.position = Vector2(490, 248)
	ko_label.size = Vector2(300, 150)
	ko_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ko_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ko_label.add_theme_font_override("font", UITheme.display_font())
	ko_label.add_theme_font_size_override("font_size", 96)
	ko_label.add_theme_color_override("font_color", Color("#FFD34E"))
	ko_label.add_theme_color_override("font_outline_color", UITheme.INK)
	ko_label.add_theme_constant_override("outline_size", 16)
	ko_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	ko_label.add_theme_constant_override("shadow_offset_x", 0)
	ko_label.add_theme_constant_override("shadow_offset_y", 8)
	ko_label.pivot_offset = ko_label.size / 2.0
	ko_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(ko_label)
	if G.mode == "endless":
		# 无尽层数：顶部中央的贴纸
		var is_boss: bool = G.endless_floor % 5 == 0
		var fl_text := ("第 %d 层 · BOSS" % G.endless_floor) if is_boss else ("第 %d 层" % G.endless_floor)
		var fl := UITheme.sticker(fl_text, Color("#E24A3B") if is_boss else Color("#26304F"), -0.05, 20)
		fl.position = Vector2((1280.0 - fl.size.x) / 2.0, 94)
		hud.add_child(fl)
	# 触屏设备或用户开启手机模式：虚拟摇杆+技能按钮
	if OS.has_feature("android") or DisplayServer.is_touchscreen_available() or G.is_mobile_mode:
		G.touch_enabled = true
		var ts = load("res://scripts/ui/touch_controls.gd")
		if ts != null:
			var tc = ts.new()
			hud.add_child(tc)
			tc.set_player(f1)
			G.touch_controls_ref = tc
	_build_backpack()
	_build_invuln_label()

func _build_backpack() -> void:
	# 右上角背包按钮（往下移方便手机点）
	backpack_btn = Button.new()
	backpack_btn.text = "背包"
	backpack_btn.position = Vector2(1130, 80)
	backpack_btn.size = Vector2(130, 56)
	UITheme.style_button(backpack_btn, Color("#2B3558"), Color(1.0, 0.79, 0.29, 0.85))
	backpack_btn.pressed.connect(_toggle_backpack)
	hud.add_child(backpack_btn)
	# 背包面板（默认隐藏，位置下移）
	backpack_panel = Panel.new()
	backpack_panel.position = Vector2(830, 150)
	backpack_panel.size = Vector2(430, 300)
	# 注意：_refresh_backpack 会清空所有子节点，所以样式只挂在面板自身
	var sb2 := UITheme.panel_style(Color(0.06, 0.07, 0.12, 0.97))
	sb2.border_color = Color(1.0, 0.79, 0.29, 0.7)
	backpack_panel.add_theme_stylebox_override("panel", sb2)
	backpack_panel.visible = false
	hud.add_child(backpack_panel)
	_refresh_backpack()

func _toggle_backpack() -> void:
	backpack_open = not backpack_open
	backpack_panel.visible = backpack_open and not battle_over
	if backpack_open:
		_refresh_backpack()

func _refresh_backpack() -> void:
	if backpack_panel == null:
		return
	# 清空旧子节点
	for c in backpack_panel.get_children():
		c.queue_free()
	var total := 0
	for item in ITEMS:
		var cnt := _item_count(item.id)
		total += cnt
	# 标题
	var title := Label.new()
	title.text = "背包 (共%d个)" % total
	title.position = Vector2(0, 8)
	title.size = Vector2(430, 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UITheme.display_font())
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(1.0, 0.9, 0.4))
	title.add_theme_color_override("font_outline_color", UITheme.INK)
	title.add_theme_constant_override("outline_size", 5)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backpack_panel.add_child(title)
	# 道具格子
	var y := 50
	for item in ITEMS:
		var cnt := _item_count(item.id)
		var cell := Panel.new()
		cell.position = Vector2(10, y)
		cell.size = Vector2(410, 55)
		var cs := StyleBoxFlat.new()
		cs.bg_color = Color(0.15, 0.18, 0.28, 0.9) if cnt > 0 else Color(0.08, 0.08, 0.12, 0.7)
		cs.set_corner_radius_all(6)
		cell.add_theme_stylebox_override("panel", cs)
		cell.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		backpack_panel.add_child(cell)
		# 图标
		if ResourceLoader.exists(item.icon):
			var ic := TextureRect.new()
			ic.texture = load(item.icon)
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.position = Vector2(5, 3)
			ic.size = Vector2(48, 48)
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(ic)
		# 名称
		var nm := Label.new()
		nm.text = item.name
		nm.position = Vector2(60, 7)
		nm.add_theme_font_size_override("font_size", 16)
		nm.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0) if cnt > 0 else Color(0.4, 0.4, 0.5))
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(nm)
		# 描述
		var ds := Label.new()
		ds.text = item.desc
		ds.position = Vector2(60, 30)
		ds.add_theme_font_size_override("font_size", 12)
		ds.add_theme_color_override("font_color", Color(0.6, 0.75, 0.9))
		ds.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(ds)
		# 数量
		var ct := Label.new()
		ct.text = "x%d" % cnt if cnt > 0 else "空"
		ct.position = Vector2(340, 15)
		ct.add_theme_font_size_override("font_size", 20)
		ct.add_theme_color_override("font_color", Color(1.0, 0.9, 0.4) if cnt > 0 else Color(0.4, 0.4, 0.5))
		ct.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(ct)
		# 点击使用
		if cnt > 0:
			var item_id: String = item.id
			cell.gui_input.connect(func(ev):
				if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
					_use_item(item_id)
				elif ev is InputEventScreenTouch and ev.pressed:
					_use_item(item_id))
		y += 55

func _item_count(id: String) -> int:
	match id:
		"dog_milk": return G.dog_milk_count
		"eyemask": return G.eyemask_count
		"red_eyes": return G.red_eyes_count
		"red_envelope": return G.red_envelope_count
	return 0

func _use_item(id: String) -> void:
	if f1 == null or f1.ko_flag or battle_over or not battle_live:
		return
	match id:
		"dog_milk":
			if G.dog_milk_count <= 0: return
			G.dog_milk_count -= 1
			f1.activate_invuln(10.0)
			_float_text(f1.global_position + Vector2(0, -120), "野生狗奶！10秒免伤", Color(0.5, 0.9, 1.0))
		"eyemask":
			if G.eyemask_count <= 0 or f2 == null or f2.ko_flag: return
			G.eyemask_count -= 1
			f2.trapped_t = 3.0
			_float_text(f2.global_position + Vector2(0, -140), "关进小黑屋！3秒", Color(0.6, 1.0, 0.9))
		"red_eyes":
			if G.red_eyes_count <= 0: return
			G.red_eyes_count -= 1
			f1.activate_red_eyes()
			_float_text(f1.global_position + Vector2(0, -140), "红眼爆发！5秒速杀！", Color(1.0, 0.5, 0.5))
		"red_envelope":
			if G.red_envelope_count <= 0: return
			G.red_envelope_count -= 1
			# 喂猪妞：如果敌人是猪妞，解除无敌
			if f2 != null and f2.fighter_id == "zhuniu":
				f2.invuln_t = 0.0
				_float_text(f2.global_position + Vector2(0, -140), "猪妞放下了警惕！", Color(1.0, 0.9, 0.3))
			else:
				_float_text(f1.global_position + Vector2(0, -140), "红包留着以后用", Color(0.8, 0.8, 0.8))
	Sfx.play("confirm")
	_refresh_backpack()

func _build_invuln_label() -> void:
	invuln_label = Label.new()
	invuln_label.position = Vector2(30, 86)
	invuln_label.size = Vector2(600, 22)
	invuln_label.add_theme_font_size_override("font_size", 15)
	invuln_label.add_theme_color_override("font_color", Color(0.6, 0.9, 1.0))
	invuln_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	invuln_label.add_theme_constant_override("shadow_offset_x", 1)
	invuln_label.add_theme_constant_override("shadow_offset_y", 1)
	invuln_label.visible = false
	hud.add_child(invuln_label)

func _init_bar(i: int, f: Fighter, left: bool) -> void:
	var b: Dictionary = bars[i]
	b["hp"].max_value = f.hp_max
	b["hp"].value = f.hp
	b["name"].text = f.display_name + ("  Lv" + str(SaveMgr.fighters.get(f.fighter_id, {}).get("level", 1)) if (G.mode != "vs" and i == 0) else "")
	if G.mode == "endless" and i == 0:
		b["name"].text += "（挑战者）"
	# 1P 名字靠右、2P 名字靠左，左右镜像对称
	b["name"].position = Vector2(400, 38) if left else Vector2(24, 38)
	if not left:
		b["hp"].fill_mode = ProgressBar.FILL_END_TO_BEGIN
	if f.shield_max > 0:
		_add_shield_bar(i, f)

func _on_hp_changed(hp: int, hp_max: int, i: int) -> void:
	bars[i]["hp"].max_value = hp_max
	bars[i]["hp"].value = hp

# ---------------- 护盾 / 回血 / 死亡特效 ----------------

func _add_shield_bar(i: int, f: Fighter) -> void:
	var sb := ProgressBar.new()
	sb.position = Vector2(12, 0)
	sb.size = Vector2(576, 9)
	sb.max_value = f.shield_max
	sb.value = f.shield
	sb.show_percentage = false
	# 2P 的护盾条也向中间扣
	sb.fill_mode = bars[i]["hp"].fill_mode
	# 冰红茶主题：茶棕色渐变填充（不再用蓝色，避免和能量条混淆）
	var sbg := StyleBoxFlat.new()
	sbg.bg_color = Color(0.07, 0.08, 0.13, 0.92)
	sbg.set_corner_radius_all(4)
	sbg.border_color = Color(0, 0, 0, 0.5)
	sbg.set_border_width_all(1)
	sb.add_theme_stylebox_override("background", sbg)
	sb.add_theme_stylebox_override("fill", _gradient_fill(
		PackedColorArray([Color("#FFCF6B"), Color("#E0872F"), Color("#8C4A1C")]),
		PackedFloat32Array([0.0, 0.5, 1.0])))
	bars[i]["panel"].add_child(sb)
	bars[i]["shield"] = sb
	# 条内文字：标明这是冰红茶护盾
	var lab := Label.new()
	lab.text = "冰红茶护盾"
	lab.position = Vector2(12, -2)
	lab.size = Vector2(576, 14)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.add_theme_font_size_override("font_size", 9)
	lab.add_theme_color_override("font_color", Color(1, 0.9, 0.8))
	lab.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	lab.add_theme_constant_override("shadow_offset_x", 1)
	lab.add_theme_constant_override("shadow_offset_y", 1)
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars[i]["panel"].add_child(lab)

## 竖向渐变填充条（StyleBoxTexture + GradientTexture2D）。
## 纹理只有 1×64，margins=0 保证整条被拉伸，不会出现 9-slice 的断层。
func _gradient_fill(colors: PackedColorArray, offsets: PackedFloat32Array) -> StyleBoxTexture:
	var g := Gradient.new()
	g.offsets = offsets
	g.colors = colors
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 1
	tex.height = 64
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.set_texture_margin_all(0)
	return sb

func _style_bar(bar: ProgressBar, bg_col: Color, fill_col: Color) -> void:
	## 暗槽 + 圆角描边，填充改为真实的“亮红→橙→暗红”渐变
	var bg := StyleBoxFlat.new()
	bg.bg_color = bg_col
	bg.set_corner_radius_all(8)
	bg.border_color = Color(0, 0, 0, 0.6)
	bg.set_border_width_all(2)
	bg.shadow_color = Color(0, 0, 0, 0.35)
	bg.shadow_size = 3
	var top := fill_col.lerp(Color("#FFB15C"), 0.45).lightened(0.12)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", _gradient_fill(
		PackedColorArray([top, fill_col, fill_col.darkened(0.35)]),
		PackedFloat32Array([0.0, 0.45, 1.0])))

func _on_shield_changed(shield: int, shield_max: int, i: int) -> void:
	if bars[i].has("shield"):
		bars[i]["shield"].value = shield

func _on_healed(amount: int, heal_name: String, i: int) -> void:
	var f := f1 if i == 0 else f2
	if f == null:
		return
	_float_text(f.global_position + Vector2(0, -80), "%s +%d" % [heal_name, amount], Color(0.4, 1.0, 0.5))
	# 饮料瓶图标浮现（冰红茶/雪碧）
	var icon_path: String = str(f.data.get("auto_heal", {}).get("icon", ""))
	if icon_path != "" and ResourceLoader.exists(icon_path):
		var ic := TextureRect.new()
		ic.texture = load(icon_path)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.size = Vector2(44, 76)
		ic.position = f.global_position + Vector2(-22, -170)
		ic.z_index = 45
		add_child(ic)
		var tw := create_tween()
		tw.tween_property(ic, "position:y", ic.position.y - 40.0, 1.3)
		tw.parallel().tween_property(ic, "modulate:a", 0.0, 1.3)
		tw.tween_callback(ic.queue_free)
	# 回血绿光粒子
	var p := CPUParticles2D.new()
	p.position = f.global_position + Vector2(0, -40)
	p.amount = 16
	p.one_shot = true
	p.explosiveness = 0.9
	p.lifetime = 0.9
	p.direction = Vector2(0, -1)
	p.spread = 50.0
	p.gravity = Vector2(0, -180)
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 150.0
	p.scale_amount_min = 2.5
	p.scale_amount_max = 5.0
	p.color = Color(0.45, 1.0, 0.55)
	p.z_index = 40
	add_child(p)
	p.emitting = true
	var tree := get_tree()
	tree.create_timer(1.5).timeout.connect(func():
		if is_instance_valid(p):
			p.queue_free())

## 命中火花
func _spawn_hit_spark(f: Fighter) -> void:
	var p := CPUParticles2D.new()
	p.position = f.global_position + Vector2(0, -34)
	p.amount = 12
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = 0.35
	p.spread = 180.0
	p.gravity = Vector2(0, 500)
	p.initial_velocity_min = 140.0
	p.initial_velocity_max = 320.0
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.5
	p.color = Color(1.0, 0.8, 0.3)
	p.z_index = 40
	add_child(p)
	p.emitting = true
	var tree := get_tree()
	tree.create_timer(0.8).timeout.connect(func():
		if is_instance_valid(p):
			p.queue_free())

func _float_text(pos: Vector2, txt: String, col: Color) -> void:
	var l := Label.new()
	l.text = txt
	l.position = pos + Vector2(-60, 0)
	l.size = Vector2(120, 30)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", col)
	l.z_index = 50
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "position:y", l.position.y - 50.0, 1.1)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 1.1)
	tw.tween_callback(l.queue_free)

func _spawn_death_fx(f: Fighter) -> void:
	var ec = f.data.get("element_color", [0.9, 0.9, 0.9])
	var col: Color = Color(ec[0], ec[1], ec[2]) if ec is Array else ec
	var p := CPUParticles2D.new()
	p.position = f.global_position + Vector2(0, -30)
	p.amount = 30
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = 0.9
	p.direction = Vector2(0, -1)
	p.spread = 70.0
	p.gravity = Vector2(0, 900)
	p.initial_velocity_min = 160.0
	p.initial_velocity_max = 380.0
	p.scale_amount_min = 3.0
	p.scale_amount_max = 6.0
	p.color = col
	p.z_index = 40
	add_child(p)
	p.emitting = true
	var tree := get_tree()
	tree.create_timer(1.6).timeout.connect(func():
		if is_instance_valid(p):
			p.queue_free())

# ---------------- 命中表现 ----------------

func on_impact(hitstop: float, dmg: int) -> void:
	# 手感滑杆：0% = 关闭打击感（无顿帧、无震屏）；100% = 原始手感
	var feel := clampf(float(SaveMgr.settings.get("feel", 1.0)), 0.0, 2.0)
	if feel <= 0.001:
		return
	hitstop_t = maxf(hitstop_t, hitstop * feel)
	shake_t = 0.15
	shake_amt = (3.0 + dmg * 0.15) * feel
	Engine.time_scale = 0.05
	var tree := get_tree()
	tree.create_timer(maxf(0.01, hitstop * feel), true, false, true).timeout.connect(func():
		Engine.time_scale = 1.0)

func _process(delta: float) -> void:
	if shake_t > 0.0:
		shake_t -= delta
		camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake_amt
	else:
		camera.offset = Vector2.ZERO

func _physics_process(_delta: float) -> void:
	# 倒计时中：只推进倒计时，战斗逻辑与特殊角色机制全部不启动
	if not battle_live:
		_tick_countdown(_delta)
		return
	if f1 != null and f2 != null and not battle_over:
		f1.face_toward(f2.global_position.x)
		f2.face_toward(f1.global_position.x)
		# 边界
		for f in [f1, f2]:
			f.position.x = clampf(f.position.x, ARENA_L, ARENA_R)
		# 出战宠物：面向敌人并限制在场地内
		if f_pet != null and is_instance_valid(f_pet) and not f_pet.ko_flag:
			f_pet.face_toward(f2.global_position.x)
			f_pet.position.x = clampf(f_pet.position.x, ARENA_L, ARENA_R)
		# Verity 特殊机制
		if _verity_timer >= 0.0:
			_verity_timer += _delta
			# 检测玩家是否打中了 Verity
			if not _verity_attacked and f2.hp < f2.hp_max - 1:
				_verity_attacked = true
				_verity_transform()
			# 30 秒不攻击 → 直接 S 胜
			if _verity_timer >= 30.0 and not _verity_attacked:
				_verity_win()
		# 甲亢哥：玩家放技能时旋转飞天召唤田一名
		if not _jk_transformed and f2.fighter_id == "jiakang" and f1.state == f1.S.SKILL:
			_jk_transformed = true
			_jk_transform()
		# 四凤小熊猫：音频持续扣血，4 秒后爆分身
		if _xmh_timer >= 0.0 and not f2.ko_flag:
			_xmh_timer += _delta
			# 每秒扣 5 血
			if _xmh_timer > 0.0 and int(_xmh_timer * 2.0) != int((_xmh_timer - _delta) * 2.0):
				f1.hp = maxi(1, f1.hp - 5)
				f1.emit_signal("hp_changed", f1.hp, f1.hp_max)
			if _xmh_timer >= 4.0 and not _xmh_cloned:
				_xmh_cloned = true
				_xmh_clones()
		# 来杯好茶：被打后变身唱歌，吸收伤害反弹
		if not _cy_transformed and f2.fighter_id == "chayi" and f2.hp < f2.hp_max - 1:
			_cy_transformed = true
			_cy_charge = f2.hp_max - f2.hp  # 吸收已受伤害
			f2.modulate = Color(0.8, 0.7, 1.2)
			_float_text(f2.global_position + Vector2(0, -140), "来杯好茶摇一摇~", Color(0.8, 0.6, 1.0))
			_float_text(f2.global_position + Vector2(0, -180), "吸收 %d 点伤害！" % _cy_charge, Color(0.7, 0.9, 1.0))
		# 猪妞：无敌时扣血就说"那咋了"并回满
		if f2.fighter_id == "zhuniu" and not _zl_vulnerable:
			if f2.hp < f2.hp_max:
				f2.hp = f2.hp_max
				f2.emit_signal("hp_changed", f2.hp, f2.hp_max)
				_float_text(f2.global_position + Vector2(0, -140), "那咋了？", Color(1, 0.7, 0.3))
			f2.invuln_t = 9999.0
	# 野生狗奶：窗口可见性随库存/战斗状态刷新，免伤倒计时实时显示
		if backpack_panel != null and backpack_panel.visible:
			_refresh_backpack()
	if invuln_label != null:
		if f1 != null and f1.invuln_t > 0.0 and not battle_over:
			invuln_label.text = "野生狗奶免伤中  %.0f 秒" % ceil(f1.invuln_t)
			invuln_label.visible = true
		else:
			invuln_label.visible = false

## Verity 变身：被打后警告→30秒后怪物形态高速追杀
func _verity_transform() -> void:
	_verity_transformed = true
	_verity_timer = -1.0
	if f2 != null:
		f2.modulate = Color(0.6, 0.4, 0.2)
		f2.atk_mul *= 1.8
		f2.speed *= 1.3
	_float_text(f2.global_position + Vector2(0, -140), "……你打了我？", Color(1, 0.3, 0.3))
	_float_text(f2.global_position + Vector2(0, -180), "30秒后会有人来偷你的红肠。", Color(1, 0.2, 0.2))
	# 30秒后怪物形态暴走
	var tree := get_tree()
	tree.create_timer(30.0).timeout.connect(func():
		if not is_instance_valid(self) or battle_over:
			return
		if f2 != null and not f2.ko_flag:
			f2.modulate = Color(0.3, 0.2, 0.1)
			f2.atk_mul *= 2.5
			f2.speed *= 2.0
			_float_text(f2.global_position + Vector2(0, -160), "它来了……", Color(1, 0, 0)))

## 四凤小熊猫：爆 20 分身（15 假 + 5 真，全部移动）
var _xmh_clone_list: Array = []
func _xmh_clones() -> void:
	if f2 == null or f2.ko_flag:
		return
	_float_text(f2.global_position + Vector2(0, -160), "20 个分身！5真15假！全在跑！", Color(1, 0.8, 0.4))
	_xmh_clone_list.clear()
	# 随机选5个位置为真（包含原f2的位置）
	var real_indices := {}
	var positions := []
	for i in range(20):
		positions.append(Vector2(80 + i * 58, FLOOR_Y - 140))
	while real_indices.size() < 5:
		real_indices[randi() % 20] = true
	# 把原f2位置加入真的
	real_indices[0] = true
	for i in range(20):
		var pos: Vector2 = positions[i]
		var is_real: bool = real_indices.has(i)
		var img := TextureRect.new()
		if ResourceLoader.exists("res://assets/icons/xmh.png"):
			img.texture = load("res://assets/icons/xmh.png")
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.position = pos
		img.size = Vector2(50, 120)
		# 真的稍亮，假的半透明蓝紫
		if is_real:
			img.modulate = Color(1.0, 0.9, 0.9, 1.0)
		else:
			img.modulate = Color(0.6, 0.6, 0.9, 0.6)
		add_child(img)
		# 全部移动：左右来回飘
		var dir := 1.0 if (i % 2 == 0) else -1.0
		var tw := create_tween().set_loops()
		tw.tween_property(img, "position:y", pos.y - 30, 0.4 + randf() * 0.3)
		tw.tween_property(img, "position:y", pos.y + 20, 0.4 + randf() * 0.3)
		tw.tween_property(img, "position:x", pos.x + dir * 40, 0.8 + randf() * 0.4)
		tw.tween_property(img, "position:x", pos.x - dir * 40, 0.8 + randf() * 0.4)
		_xmh_clone_list.append({"img": img, "real": is_real})
	# 隐藏原f2（它已经变成20个中的一个视觉效果）
	f2.visible = false
	f2.atk_mul *= 1.5
	f2.speed *= 1.3
func _jk_transform() -> void:
	if f2 == null or f2.ko_flag:
		return
	# 旋转 + 飞天
	f2.velocity.y = -700
	f2.rotation = 0.0
	var tw := create_tween()
	tw.set_loops()
	tw.tween_property(f2, "rotation", TAU, 0.3)
	_float_text(f2.global_position + Vector2(0, -160), "Super idol 的笑容都没你的甜", Color(1, 0.85, 0.4))
	_float_text(f2.global_position + Vector2(0, -200), "八月正午的阳光都没你耀眼！", Color(1, 0.7, 0.4))
	# 变身强化
	f2.atk_mul *= 1.6
	f2.speed *= 1.2
	# 召唤田一名（临时盟友，在屏幕右侧生成）
	var tian := TextureRect.new()
	if ResourceLoader.exists("res://assets/icons/tianming.png"):
		tian.texture = load("res://assets/icons/tianming.png")
	tian.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tian.position = Vector2(900, FLOOR_Y - 160)
	tian.size = Vector2(120, 160)
	add_child(tian)
	_float_text(Vector2(900, FLOOR_Y - 200), "田一名 来助拳！", Color(1, 0.6, 0.4))
func _verity_win() -> void:
	if battle_over:
		return
	battle_over = true
	G.battle_over = true
	G.winner_side = 1
	G.story_won = true
	G.last_battle_seconds = 30.0
	G.last_battle_grade = "S"
	_float_text(f2.global_position + Vector2(0, -160), "Verity 笑了：你通过了。", Color(1, 0.9, 0.4))
	# 和平路线也算「打败 Verity」：同样获得 Verity 道具
	if SaveMgr.grant_verity():
		_float_text(f2.global_position + Vector2(0, -200), "获得 Verity 道具！", Color(1.0, 0.85, 0.2))
	var tree := get_tree()
	tree.create_timer(1.5, true, false, true).timeout.connect(func():
		if is_instance_valid(self):
			_finish_battle())

func _on_died(i: int) -> void:
	if battle_over:
		return
	battle_over = true
	G.battle_over = true
	G.winner_side = 2 if i == 0 else 1
	var player_won := (G.mode == "vs") or (i == 1)
	G.story_won = player_won
	# 玩家击杀敌人：结算评级 + 野生狗奶掉落（每 2 杀掉一瓶）
	if i == 1 and not G.autotest:
		G.last_battle_seconds = (Time.get_ticks_msec() - battle_start_ms) / 1000.0
		var p_lv := int(SaveMgr.fighters.get(G.p1_fighter, {}).get("level", 1))
		G.last_battle_grade = G.battle_grade(G.last_battle_seconds, p_lv)
		G.dog_milk_kills += 1
		if G.dog_milk_kills % 2 == 0:
			G.dog_milk_count += 1
			_float_text((f1 if f1 != null else f2).global_position + Vector2(0, -140), "获得 野生狗奶！", Color(1.0, 0.9, 0.4))
		G.eyemask_kills += 1
		if G.eyemask_kills % 2 == 0:
			G.eyemask_count += 1
			_float_text((f1 if f1 != null else f2).global_position + Vector2(0, -170), "获得 蛋小黑眼罩！", Color(0.6, 1.0, 0.9))
		G.red_eyes_kills += 1
		if G.red_eyes_kills % 2 == 0:
			G.red_eyes_count += 1
			_float_text((f1 if f1 != null else f2).global_position + Vector2(0, -200), "获得 红眼！5秒速杀！", Color(1.0, 0.5, 0.5))
		G.red_envelope_kills += 1
		if G.red_envelope_kills % 3 == 0:
			G.red_envelope_count += 1
			_float_text((f1 if f1 != null else f2).global_position + Vector2(0, -230), "获得 红包！给猪妞吃", Color(1.0, 0.9, 0.3))
		# 击杀获得网梗币
		var coins: int = int(SaveMgr.settings.get("meme_coins", 0))
		var earn := 5
		SaveMgr.settings["meme_coins"] = coins + earn
		SaveMgr.save_game()
		# 战利品存入持久背包（可在市场出售）
		if G.dog_milk_count > 0: SaveMgr.bag_add("dog_milk", G.dog_milk_count)
		if G.eyemask_count > 0: SaveMgr.bag_add("eyemask", G.eyemask_count)
		if G.red_eyes_count > 0: SaveMgr.bag_add("red_eyes", G.red_eyes_count)
		if G.red_envelope_count > 0: SaveMgr.bag_add("red_envelope", G.red_envelope_count)
		# 击杀 Verity → 额外获得 Verity 道具（战斗技能界面多一个按钮）
		if f2 != null and f2.fighter_id == "verity" and SaveMgr.grant_verity():
			_float_text(f2.global_position + Vector2(0, -290), "获得 Verity 道具！", Color(1.0, 0.85, 0.2))
		_float_text((f1 if f1 != null else f2).global_position + Vector2(0, -260), "+%d 网梗币！" % earn, Color(1.0, 0.85, 0.3))
		# 自动上传成绩到云端排行榜
		var pname: String = str(SaveMgr.settings.get("player_name", "玩家"))
		var cur_stage: int = int(SaveMgr.settings.get("level_stage", 1))
		var cur_endless: int = int(SaveMgr.settings.get("endless_floor", 0))
		if G.mode == "endless":
			cur_endless = G.endless_floor
		CloudService.upload_record(pname, cur_endless, cur_stage, SaveMgr.fighters)
	_spawn_death_fx(f1 if i == 0 else f2)
	_show_ko()
	Engine.time_scale = 0.3
	var tree := get_tree()
	tree.create_timer(1.2, true, false, true).timeout.connect(func():
		Engine.time_scale = 1.0
		_finish_battle())

## KO 弹入：先猛地放大到 1.14 再回收，带一点倾斜，像漫画里砸出来的字。
## 注意用 set_ignore_time_scale，避免紧接着的 Engine.time_scale = 0.3 把动画拖慢。
func _show_ko() -> void:
	ko_label.text = "K.O."
	ko_label.visible = true
	ko_label.scale = Vector2(0.25, 0.25)
	ko_label.rotation = -0.22
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(ko_label, "scale", Vector2(1.14, 1.14), 0.18) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(ko_label, "rotation", -0.06, 0.18) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ko_label, "scale", Vector2.ONE, 0.12) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _finish_battle() -> void:
	if G.autotest:
		return  # 自动测试中由测试驱动接管，不切场景
	if G.mode == "story":
		G.goto_scene("res://scenes/story/story_flow.tscn")
	elif G.mode == "endless" or G.mode == "extreme":
		# 无尽模式：胜则记录血量继承，败则结束；极限模式走连胜结算
		if G.mode == "endless" and G.winner_side == 1 and f1 != null:
			G.endless_player_hp = f1.hp
		G.goto_scene("res://scenes/endless_result.tscn")
	else:
		G.goto_scene("res://scenes/result_screen.tscn")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Engine.time_scale = 1.0
		G.goto_scene("res://scenes/main_menu.tscn")
