extends Node
## 全局状态：模式上下文 / 战斗结果传递 / autotest 标记

var mode: String = "story"          # "story" | "vs" | "endless"
var endless_floor: int = 1          # 无尽模式当前层数
var endless_player_hp: int = -1     # 无尽模式玩家血量继承（-1=满血）
var p1_fighter: String = "naiwa"  # 玩家1/主角所选角色 id
var p1_arrows: bool = true          # 方向键是否同时控制P1（单人是，对战否——方向键留给P2）
var p2_fighter: String = "naiwa"     # P2 或剧情敌人 id
var current_chapter: int = 1
var current_level: int = 0          # 章内第几关（0 起）
var story_won: bool = false         # 剧情战斗结果（arena -> story_flow）
var battle_over: bool = false
var winner_side: int = 0            # 1=P1胜 2=P2胜
var story_mode: bool = true

# 野生狗奶道具：击杀敌人获得，战斗顶部出现可点击窗口，点击后 10 秒免伤
var dog_milk_count: int = 0
var dog_milk_kills: int = 0  # 累计击杀数（每 2 杀掉一瓶）

# 蛋小黑眼罩：使用后对手关进小黑屋 3 秒（不能动不能攻，只扣血）
var eyemask_count: int = 0
var eyemask_kills: int = 0

# 小鸡管麻袋（红眼）：使用后 5 秒内速攻大增，超时自己猝死
var red_eyes_count: int = 0
var red_eyes_kills: int = 0

# 红包：喂给猪妞后他放下警惕才能打
var red_envelope_count: int = 0
var red_envelope_kills: int = 0
var touch_mode: bool = false
var is_mobile_mode: bool = false
var touch_controls_ref: Node = null

# 战斗结算评级：胜利用时（秒，-1=未记录）与评级字母
var last_battle_seconds: float = -1.0
var last_battle_grade: String = ""

## 战斗评级：先按用时定档，角色等级低（以弱胜强）再上调一档
func battle_grade(seconds: float, player_level: int) -> String:
	var tier := 5  # E
	if seconds <= 30.0:
		tier = 0   # S
	elif seconds <= 60.0:
		tier = 1   # A
	elif seconds <= 120.0:
		tier = 2   # B
	elif seconds <= 300.0:
		tier = 3   # C
	elif seconds <= 600.0:
		tier = 4   # D
	if player_level <= 3:
		tier = maxi(0, tier - 1)
	return ["S", "A", "B", "C", "D", "E"][tier]

func grade_color(grade: String) -> Color:
	match grade:
		"S": return Color(1.0, 0.85, 0.2)
		"A": return Color(0.45, 1.0, 0.55)
		"B": return Color(0.5, 0.82, 1.0)
		"C": return Color(0.9, 0.9, 0.95)
		"D": return Color(1.0, 0.72, 0.35)
		_: return Color(1.0, 0.45, 0.45)

func fmt_duration(sec: float) -> String:
	var s := int(round(sec))
	var m := s / 60
	s = s % 60
	if m > 0:
		return "%d分%02d秒" % [m, s]
	return "%d秒" % s

## 剧情模式全局关卡序号（跨章累计，0 起）：野生狗奶按关发放用
func story_global_level_index() -> int:
	var total := 0
	for cid in GameDB.chapter_order:
		if int(cid) >= current_chapter:
			break
		total += int(GameDB.get_chapter(int(cid)).get("levels", []).size())
	return total + current_level

## 该关是否应发放野生狗奶：第 1 关发一瓶，之后每 2 关发一瓶
func is_dog_milk_level() -> bool:
	if mode != "story":
		return false
	return (story_global_level_index() % 2) == 0

# --autotest 参数支持
var autotest: bool = false
var autotest_step: int = 0

# 触屏虚拟输入（手机端摇杆+按钮写入，input_intent 读走）
var touch_enabled: bool = false
var touch_move_x: float = 0.0
var touch_block: bool = false
var touch_latches: Dictionary = {}

# 自定义工坊：玩家捏的对手数据（workshop -> arena）
var custom_cfg: Dictionary = {}
var custom_name: String = ""

func touch_latch(action: String) -> void:
	touch_latches[action] = true

func touch_consume(action: String) -> bool:
	if touch_latches.get(action, false):
		touch_latches[action] = false
		return true
	return false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--autotest":
			autotest = true
	# 运行时注册输入映射（避免手写 project.godot 大段输入配置）
	_setup_input()
	if autotest:
		print("AUTOTEST: flag detected, starting sequence")
		_run_autotest.call_deferred()

func _run_autotest() -> void:
	# 自动巡检各场景并截图（G 是 autoload，不会随场景释放）
	# 每步：[等待秒数, 场景路径(空=不切换), 截图文件名(空=不截图)]
	_seq([
		[0.8, "res://scenes/main_menu.tscn", "shot_menu.png"],
		[0.8, "res://scenes/fighter_select.tscn", "shot_select.png"],
		[1.5, "res://scenes/battle/arena.tscn", "shot_arena1.png"],   # vs: laoda vs naiwa (AI)
		[3.5, "res://scenes/story/story_flow.tscn", "shot_arena2.png"],
		[1.2, "res://scenes/skill_tree.tscn", "shot_story.png"],
		[1.0, "res://scenes/chapter_select.tscn", "shot_skill.png"],
		[1.0, "", "shot_chapters.png"],
	])

func _seq(steps: Array) -> void:
	mode = "vs"
	_do_step(steps, 0)

func _do_step(steps: Array, i: int) -> void:
	if i >= steps.size():
		get_tree().quit(0)
		return
	var st: Array = steps[i]
	var path := String(st[1])
	var wait := float(st[0])
	if path == "res://scenes/battle/arena.tscn":
		start_vs("laoda", "naiwa")
	elif path == "res://scenes/story/story_flow.tscn":
		start_story(1, 0)
	# 进入场景后等待 wait 秒再截图，然后下一步
	var tree := get_tree()
	if path != "":
		tree.change_scene_to_file(path)
	tree.create_timer(wait).timeout.connect(func():
		var fn := String(st[2])
		if fn != "":
			_shot(fn)
		_do_step(steps, i + 1))

func _shot(fname: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png("user://" + fname)
	print("AUTOTEST SHOT: " + fname)

# ---------------- 场景转场淡入淡出 ----------------

var _fade_layer: CanvasLayer = null
var _fade_rect: ColorRect = null
var _transitioning: bool = false

## 常驻在最上层的黑幕。鼠标永远穿透，不影响任何点击。
func _build_fade() -> void:
	if _fade_layer != null:
		return
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 128
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.position = Vector2.ZERO
	_fade_rect.size = Vector2(1280, 720)
	_fade_rect.color = Color(0.02, 0.02, 0.05, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade_rect)

## 0.15s 淡出 → 切场景 → 0.2s 淡入。
## 用 Tween 回调而不是 await 定时器；忽略 time_scale，KO 慢动作时转场也不拖沓。
func _fade_to(path: String) -> void:
	if _transitioning:
		return
	_transitioning = true
	_build_fade()
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.15) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		get_tree().change_scene_to_file(path)
		var tw2 := create_tween().set_ignore_time_scale(true)
		tw2.tween_property(_fade_rect, "color:a", 0.0, 0.2) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw2.tween_callback(func(): _transitioning = false))

func goto_scene(path: String) -> void:
	# 铁律：不在节点方法里 await 定时器后切场景，闭包只持有 tree 和字符串
	if autotest:
		get_tree().change_scene_to_file(path)
		return
	_fade_to(path)

func delayed_goto(path: String, sec: float) -> void:
	var tree := get_tree()
	tree.create_timer(sec).timeout.connect(func(): goto_scene(path))

func _setup_input() -> void:
	_add_action("p2_left", [KEY_LEFT])
	_add_action("p2_right", [KEY_RIGHT])
	_add_action("p2_up", [KEY_UP])
	_add_action("p2_down", [KEY_DOWN])
	_add_action("p2_light", [KEY_KP_1])
	_add_action("p2_heavy", [KEY_KP_2])
	_add_action("p2_skill1", [KEY_KP_4])
	_add_action("p2_skill2", [KEY_KP_5])
	_add_action("p2_skill3", [KEY_KP_3])
	_add_action("p2_dash", [KEY_KP_6])
	_add_action("ui_confirm", [KEY_SPACE, KEY_ENTER])
	_load_keybinds()
	_bind_p1_actions()

## P1 按键注册：单人模式 WASD+方向键双套；对战模式只有 WASD（方向键让给 P2）
func _bind_p1_actions() -> void:
	var base := {
		"p1_left": [KEY_A], "p1_right": [KEY_D], "p1_up": [KEY_W], "p1_down": [KEY_S],
		"p1_light": [KEY_J], "p1_heavy": [KEY_K], "p1_skill1": [KEY_U],
		"p1_skill2": [KEY_I], "p1_skill3": [KEY_O], "p1_dash": [KEY_L],
	}
	var arrows := {
		"p1_left": KEY_LEFT, "p1_right": KEY_RIGHT, "p1_up": KEY_UP, "p1_down": KEY_DOWN,
	}
	for act in base:
		var keys: Array = []
		if keybinds.has(act):
			keys.append(int(keybinds[act]))
		else:
			keys.append_array(base[act])
		if p1_arrows and arrows.has(act) and not (keybinds.has(act) and int(keybinds[act]) == int(arrows[act])):
			keys.append(int(arrows[act]))
		if InputMap.has_action(act):
			InputMap.action_erase_events(act)
		else:
			InputMap.add_action(act)
		for k in keys:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(act, ev)

func _add_action(name: String, keys: Array) -> void:
	if not InputMap.has_action(name):
		InputMap.add_action(name)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(name, ev)

# ---------------- 自定义按键绑定（电脑端） ----------------

const KEYBIND_PATH := "user://keybinds.cfg"
const REBINDABLE := ["p1_light", "p1_heavy", "p1_skill1", "p1_skill2", "p1_skill3", "p1_dash", "p1_up"]
var keybinds: Dictionary = {}   # action -> keycode
var waiting_rebind: String = "" # 正在等待改键的动作

func key_label(act: String) -> String:
	var kc: int = int(keybinds.get(act, 0))
	if kc == 0:
		var evs := InputMap.action_get_events(act) if InputMap.has_action(act) else []
		if evs.size() > 0 and evs[0] is InputEventKey:
			kc = evs[0].physical_keycode
	return OS.get_keycode_string(kc) if kc != 0 else "?"

func rebind_action(act: String, key: Key) -> void:
	keybinds[act] = key
	if InputMap.has_action(act):
		InputMap.action_erase_events(act)
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(act, ev)
	var cf := ConfigFile.new()
	for a in keybinds:
		cf.set_value("binds", a, int(keybinds[a]))
	cf.save(KEYBIND_PATH)
	# 重新绑定后统一重建（保持方向键双套规则一致）
	_bind_p1_actions()

func _load_keybinds() -> void:
	var cf := ConfigFile.new()
	if cf.load(KEYBIND_PATH) != OK:
		return
	for a in REBINDABLE:
		var v = cf.get_value("binds", a, 0)
		if int(v) != 0:
			rebind_action(a, int(v))

func start_story(chapter: int, level: int) -> void:
	mode = "story"
	_set_p1_arrows(true)
	current_chapter = chapter
	current_level = level
	battle_over = false
	story_won = false
	dog_milk_count = 0
	dog_milk_kills = 0
	eyemask_count = 0
	eyemask_kills = 0
	red_eyes_count = 0
	red_eyes_kills = 0
	red_envelope_count = 0
	red_envelope_kills = 0

func start_vs(f1: String, f2: String) -> void:
	mode = "vs"
	_set_p1_arrows(false)  # 对战模式方向键归 P2
	p1_fighter = f1
	p2_fighter = f2
	battle_over = false
	dog_milk_count = 0
	dog_milk_kills = 0
	eyemask_count = 0
	eyemask_kills = 0
	red_eyes_count = 0
	red_eyes_kills = 0
	red_envelope_count = 0
	red_envelope_kills = 0

## 极限模式：双方 1 滴血，无技能，只有移动/冲刺/攻击/护盾，连胜挑战
var extreme_streak := 0

func start_extreme() -> void:
	mode = "extreme"
	_set_p1_arrows(true)
	battle_over = false
	story_won = false
	dog_milk_count = 0
	dog_milk_kills = 0
	eyemask_count = 0
	eyemask_kills = 0
	red_eyes_count = 0
	red_eyes_kills = 0
	red_envelope_count = 0
	red_envelope_kills = 0
	roll_extreme_opponent()

func roll_extreme_opponent() -> void:
	var pool: Array = []
	for fid in GameDB.fighters.keys():
		if str(fid) != p1_fighter and not GameDB.fighters[fid].get("hidden", false) and SaveMgr.is_char_unlocked(str(fid)):
			pool.append(str(fid))
	if not pool.is_empty():
		p2_fighter = str(pool[randi() % pool.size()])

func start_endless() -> void:
	mode = "endless"
	_set_p1_arrows(true)
	endless_floor = 1
	endless_player_hp = -1
	endless_buffs = {}
	endless_preview = gen_endless_floor(1)
	battle_over = false
	story_won = false
	dog_milk_count = 0
	dog_milk_kills = 0
	eyemask_count = 0
	eyemask_kills = 0
	red_eyes_count = 0
	red_eyes_kills = 0
	red_envelope_count = 0
	red_envelope_kills = 0

# ---------------- 无尽模式 roguelite：程序生成层 + 祝福 ----------------

var endless_buffs: Dictionary = {}    # 玩家祝福累积 {atk,hp_add,move,regen}
var endless_preview: Dictionary = {}  # 当前层生成结果（打完由结算页生成下一层）

const ENDLESS_MODS := [
	{"id": "wind", "name": "疾风之影", "desc": "对手移速 +45%", "walk": 1.45},
	{"id": "iron", "name": "钢铁意志", "desc": "对手格挡强化", "block": 0.4},
	{"id": "rage", "name": "狂暴", "desc": "对手攻击 +35%", "atk": 1.35},
	{"id": "titan", "name": "巨兽", "desc": "对手血量 +60%", "hp": 1.6},
	{"id": "storm", "name": "能量风暴", "desc": "对手能量回复 +8/s", "regen": 8.0},
	{"id": "hunter", "name": "猎手本能", "desc": "对手技能频率 +50%", "skill": 0.5},
]
const ENDLESS_BOONS := [
	{"id": "blade", "name": "利刃", "desc": "攻击 +15%", "atk": 1.15},
	{"id": "body", "name": "铁躯", "desc": "血量上限 +25 并回复 25", "hp_add": 25},
	{"id": "step", "name": "疾步", "desc": "移速 +15%", "move": 1.15},
	{"id": "charge", "name": "蓄能", "desc": "能量回复 +4/s", "regen": 4.0},
	{"id": "all", "name": "全能", "desc": "攻击 +8% · 血量 +12", "atk": 1.08, "hp_add": 12},
]

## 程序生成第 fl 层：随机关卡=对手+成长+随机词条（BOSS 层双词条）
func gen_endless_floor(fl: int) -> Dictionary:
	var boss := fl % 5 == 0
	var pool: Array = []
	for fid in GameDB.fighters.keys():
		if str(fid) != p1_fighter and not GameDB.fighters[fid].get("hidden", false) and SaveMgr.is_char_unlocked(str(fid)):
			pool.append(str(fid))
	if pool.is_empty():
		pool = GameDB.fighters.keys()
	var eid: String = str(pool[randi() % pool.size()])
	var base: Dictionary = GameDB.get_fighter(eid)
	var growth: Dictionary = base.get("stats", {}).get("growth", {"hp": 6, "atk": 0.03})
	var lvl := 1 + fl / 3
	var mod_pool := ENDLESS_MODS.duplicate()
	var mods: Array = []
	var mod_count := 2 if boss else (1 if fl >= 3 else 0)
	for i in mod_count:
		mods.append(mod_pool.pop_at(randi() % mod_pool.size()))
	var ai_agg := minf(0.95, 0.55 + fl * 0.018)
	return {
		"enemy": eid, "level": lvl, "boss": boss, "mods": mods,
		"hp_mul": (1.5 if boss else 1.0) * (1.0 + fl * 0.08),
		"atk_extra": float(growth.get("atk", 0.03)) * (lvl - 1),
		"ai": ai_agg,
	}

func apply_boon(b: Dictionary) -> void:
	endless_buffs["atk"] = float(endless_buffs.get("atk", 1.0)) * float(b.get("atk", 1.0))
	endless_buffs["hp_add"] = int(endless_buffs.get("hp_add", 0)) + int(b.get("hp_add", 0))
	endless_buffs["move"] = float(endless_buffs.get("move", 1.0)) * float(b.get("move", 1.0))
	endless_buffs["regen"] = float(endless_buffs.get("regen", 0.0)) + float(b.get("regen", 0.0))
	if int(b.get("hp_add", 0)) > 0:
		endless_player_hp = maxi(0, endless_player_hp) + int(b.get("hp_add", 0))

func _set_p1_arrows(on: bool) -> void:
	if p1_arrows == on:
		return
	p1_arrows = on
	_bind_p1_actions()
