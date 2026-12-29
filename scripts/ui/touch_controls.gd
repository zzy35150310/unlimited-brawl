extends Control
## 手机虚拟摇杆 + 技能按钮 v2（太空杀风格）
## 左下动态摇杆；右下按钮=图标+名字，冷却时黑色扇形遮罩从全黑渐亮

const JOY_R := 100.0
const DEAD := 0.28
const ICON_DIR := "res://assets/icons/"

var player: Fighter = null      # arena 挂载后传入，读冷却/能量
var _joy_id := -1
var _joy_origin := Vector2.ZERO
var _joy_vec := Vector2.ZERO
var _joy_center := Vector2.ZERO
var _up_latched := false

# 遮罩比例 0=可用 1=全黑
var _cd := {"light": 0.0, "heavy": 0.0, "skill1": 0.0, "skill2": 0.0, "skill3": 0.0, "dash": 0.0, "verity": 0.0}
# Verity 道具按钮（打败第10章 Verity 获得，只在拥有时显示；3 秒冷却，点击随机给一件道具）
const VERITY_CD := 3.0
const VERITY_POS := Vector2(688, 636)
const VERITY_R := 34.0
var _verity_t: float = 0.0
var _verity_nodes: Array = []
var _locked := {"skill1": false, "skill2": false, "skill3": false}
var _masks := {}   # act -> 自绘遮罩节点
var _btns := {}    # act -> 按钮（就绪点亮/未就绪变暗）
var _texrects := {}  # act -> 图标节点（set_player 时换成真素材）

func show_ui() -> void:
	visible = true

func hide_ui() -> void:
	visible = false

func set_player(f: Fighter) -> void:
	player = f
	_refresh_lock()
	_locked["skill3"] = false
	# 没有技能3的角色隐藏该按钮
	if _btns.has("skill3"):
		_btns["skill3"].visible = f.data.get("moves", {}).has("skill3")
	_swap_skill_icons(f)
	_refresh_verity_visibility()

## 技能按钮图标换成角色真素材：坠机=直升机、巧乐兹环绕=巧乐兹、投掷=真实投掷物
func _swap_skill_icons(f: Fighter) -> void:
	if f == null:
		return
	var mv1: Dictionary = f.data.get("moves", {}).get("skill1", {})
	var mv2: Dictionary = f.data.get("moves", {}).get("skill2", {})
	var s1: String = ""
	if String(mv1.get("texture", "")) != "":
		s1 = String(mv1["texture"])  # 投掷物真贴图（薯条/巧乐兹/冰红茶）
	# skill2 按类型换招牌图标
	var s2: String = ""
	match String(mv2.get("type", "")):
		"sky_slam":
			s2 = "res://assets/fx/heli.png"
		"orbit":
			s2 = "res://assets/fighters/zhangxuefeng/qiaolezi.png"
		"ground_zone":
			s2 = "res://assets/fx/sprite_bottle.png"
		"aoe":
			s2 = "res://assets/icons/punch-blast.png"
		"takeout":
			s2 = "res://assets/fighters/pangmao/fries.png"
	if s1 != "" and _texrects.has("skill1") and ResourceLoader.exists(s1):
		_texrects["skill1"].texture = load(s1)
	if s2 != "" and _texrects.has("skill2") and ResourceLoader.exists(s2):
		_texrects["skill2"].texture = load(s2)
		_texrects["skill2"].material = null  # 素材是正常透明 PNG，不需要 ADD
	# Verity 道具按钮：换成 Verity 真素材（黄色笑脸）
	var vpath := "res://assets/fighters/verity/cutout.png"
	if _texrects.has("verity") and ResourceLoader.exists(vpath):
		_texrects["verity"].texture = load(vpath)
		_texrects["verity"].material = null  # 正常透明 PNG，不用 ADD 混合
		_texrects["verity"].modulate = Color.WHITE

func _hint_at(pos: Vector2, text: String, col: Color) -> void:
	var lab := Label.new()
	lab.text = text
	lab.position = pos - Vector2(60, 76)
	lab.size = Vector2(120, 26)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.add_theme_font_size_override("font_size", 16)
	lab.add_theme_color_override("font_color", col)
	lab.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	lab.add_theme_constant_override("shadow_offset_x", 1)
	lab.add_theme_constant_override("shadow_offset_y", 1)
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lab)
	var tw := lab.create_tween()
	tw.tween_property(lab, "position:y", lab.position.y - 34, 0.7)
	tw.parallel().tween_property(lab, "modulate:a", 0.0, 0.7)
	tw.tween_callback(lab.queue_free)

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_center = Vector2(170, 560)
	_build_buttons()
	_refresh_verity_visibility()

## Verity 按钮只在拥有该道具时显示
func _refresh_verity_visibility() -> void:
	var owned := SaveMgr.has_verity()
	for n in _verity_nodes:
		if is_instance_valid(n):
			n.visible = owned

## 点击 Verity 按钮：3 秒冷却，随机给一件战斗道具（进战斗背包，不占物品栏位）
func _use_verity() -> void:
	if not SaveMgr.has_verity():
		return
	if _verity_t > 0.0:
		_hint_at(VERITY_POS, "冷却中", Color(0.5, 0.75, 1.0))
		return
	_verity_t = VERITY_CD
	var pool := ["dog_milk", "eyemask", "red_eyes", "red_envelope"]
	var id: String = pool[randi() % pool.size()]
	match id:
		"dog_milk": G.dog_milk_count += 1
		"eyemask": G.eyemask_count += 1
		"red_eyes": G.red_eyes_count += 1
		"red_envelope": G.red_envelope_count += 1
	_hint_at(VERITY_POS, "获赠：" + str(SaveMgr.ITEM_NAMES.get(id, id)), Color(1.0, 0.9, 0.3))
	# 背包面板开着的话顺手刷新数量
	var n: Node = self
	while n != null and not n.has_method("_refresh_backpack"):
		n = n.get_parent()
	if n != null:
		n._refresh_backpack()

func _refresh_lock() -> void:
	_locked["skill1"] = false
	_locked["skill2"] = false
	if player == null:
		return
	var d: Dictionary = player.data
	if not d.get("boss_unlock", false):
		if not "k1" in d.get("learned", []):
			_locked["skill1"] = true
		var s2: Dictionary = d.get("moves", {}).get("skill2", {})
		if not s2.is_empty() and not "skill2" in d.get("unlocked_moves", []):
			_locked["skill2"] = true
		elif not "k3" in d.get("learned", []):
			_locked["skill2"] = true
	for a in _locked:
		var m = _masks.get(a)
		if m != null and _locked[a]:
			m.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and event.position.x < 460 and _joy_id == -1:
			_joy_id = event.index
			_joy_origin = event.position
			_joy_vec = Vector2.ZERO
		elif not event.pressed and event.index == _joy_id:
			_joy_id = -1
			_joy_vec = Vector2.ZERO
			G.touch_move_x = 0.0
			G.touch_block = false
			_up_latched = false
			queue_redraw()
	elif event is InputEventScreenDrag and event.index == _joy_id:
		var drag := event as InputEventScreenDrag
		var v: Vector2 = (drag.position - _joy_origin) / JOY_R
		if v.length() > 1.0:
			v = v.normalized()
		_joy_vec = v
		G.touch_move_x = v.x if absf(v.x) > DEAD else 0.0
		G.touch_block = v.y > 0.5
		if v.y < -0.5 and not _up_latched:
			_up_latched = true
			G.touch_latch("jump")
		elif v.y > -0.3:
			_up_latched = false
		queue_redraw()

func _process(_delta: float) -> void:
	_update_cd()
	queue_redraw()

func _update_cd() -> void:
	if player == null or not is_instance_valid(player):
		return
	# 轻击/重击：招式动画进行中=冷却（按招式总时长比例）
	for a in ["light", "heavy"]:
		if player.state == Fighter.S.ATTACK and player.current_move_id == a:
			var mv: Dictionary = player.current_move
			var total := float(mv.get("startup", 4)) + float(mv.get("active", 3)) + float(mv.get("recovery", 6))
			var done := float(player.state_time)
			_cd[a] = clampf(1.0 - done / maxf(total / 60.0, 0.05), 0.0, 1.0)
		else:
			_cd[a] = 0.0
	# 技能：冷却进度遮罩（刚放=全黑渐亮）；未解锁/无此技能=全黑
	for a in ["skill1", "skill2", "skill3"]:
		var ratio: float = player.skill_cd_ratio(a)
		if _locked.get(a, false) or ratio < 0.0:
			_cd[a] = 1.0
		else:
			_cd[a] = ratio
	# 冲刺：冲刺动作期间短暂遮罩
	_cd["dash"] = 1.0 if (player.state == Fighter.S.DASH) else 0.0
	# Verity 道具按钮：3 秒冷却（0=就绪全亮，1=全黑）
	_verity_t = maxf(0.0, _verity_t - get_process_delta_time())
	_cd["verity"] = clampf(_verity_t / VERITY_CD, 0.0, 1.0)
	for a in _cd:
		var m = _masks.get(a)
		if m != null:
			m.ratio = _cd[a]
			m.queue_redraw()
		# 就绪=全亮，未就绪=压暗（攒够能量瞬间点亮，一眼可辨）
		var bt = _btns.get(a)
		if bt != null:
			bt.modulate = Color(1, 1, 1, 1.0) if _cd[a] <= 0.05 else Color(0.75, 0.75, 0.8, 0.72)

func _draw() -> void:
	var base := _joy_origin if _joy_id != -1 else _joy_center
	draw_circle(base, JOY_R, Color(1, 1, 1, 0.12))
	draw_arc(base, JOY_R, 0, TAU, 40, Color(1, 1, 1, 0.35), 2.0)
	var knob := base + _joy_vec * JOY_R * 0.8
	draw_circle(knob, 46.0, Color(1, 1, 1, 0.28))
	draw_arc(knob, 46.0, 0, TAU, 32, Color(1, 1, 1, 0.6), 2.0)

func _build_buttons() -> void:
	var defs := [
		{"act": "light", "label": "轻击", "icon": "broadsword", "pos": Vector2(1160, 500), "r": 52.0, "col": Color(0.95, 0.45, 0.3)},
		{"act": "heavy", "label": "重击", "icon": "punch-blast", "pos": Vector2(1046, 562), "r": 46.0, "col": Color(0.9, 0.6, 0.25)},
		{"act": "skill1", "label": "技能1", "icon": "energy-breath", "pos": Vector2(944, 612), "r": 40.0, "col": Color(0.5, 0.55, 0.95)},
		{"act": "skill2", "label": "技能2", "icon": "lightning-storm", "pos": Vector2(852, 652), "r": 36.0, "col": Color(0.65, 0.45, 0.9)},
		{"act": "skill3", "label": "技能3", "icon": "flat-star", "pos": Vector2(764, 680), "r": 32.0, "col": Color(0.95, 0.35, 0.3)},
		{"act": "dash", "label": "冲刺", "icon": "wingfoot", "pos": Vector2(1170, 622), "r": 38.0, "col": Color(0.35, 0.75, 0.5)},
		{"act": "verity", "label": "Verity", "icon": "flat-star", "pos": VERITY_POS, "r": VERITY_R, "col": Color(1.0, 0.85, 0.2)},
	]
	for d in defs:
		var r: float = d["r"]
		var pos: Vector2 = d["pos"]
		# 底钮（触摸响应）
		var b := Button.new()
		b.position = pos - Vector2(r, r)
		b.size = Vector2(r * 2, r * 2)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(d["col"].r, d["col"].g, d["col"].b, 0.45)
		sb.set_corner_radius_all(int(r))
		sb.border_color = Color(1, 1, 1, 0.5)
		sb.set_border_width_all(2)
		b.add_theme_stylebox_override("normal", sb)
		var sbp := sb.duplicate()
		sbp.bg_color = Color(d["col"].r, d["col"].g, d["col"].b, 0.85)
		b.add_theme_stylebox_override("pressed", sbp)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var act: String = d["act"]
		_btns[act] = b
		b.button_down.connect(func():
			if act == "verity":
				_use_verity()
				return
			G.touch_latch(act)
			# 没就绪时给明确反馈：锁定=未解锁，冷却/能量不满=能量不足
			if _cd.get(act, 0.0) >= 0.99:
				if _locked.get(act, false):
					_hint_at(pos, "未解锁", Color(1, 0.55, 0.4))
				elif act.begins_with("skill"):
					_hint_at(pos, "冷却中", Color(0.5, 0.75, 1.0))
				var tw := b.create_tween()
				var base_pos: Vector2 = b.position
				tw.tween_property(b, "position:x", base_pos.x - 4, 0.04)
				tw.tween_property(b, "position:x", base_pos.x + 4, 0.04)
				tw.tween_property(b, "position:x", base_pos.x, 0.04))
		add_child(b)
		# 图标（白色图运行时染色）
		var icon_path := ICON_DIR + str(d["icon"]) + ".png"
		if ResourceLoader.exists(icon_path):
			var tex := TextureRect.new()
			tex.texture = load(icon_path)
			# 图标是黑底白线 PNG：ADD 混合让黑底透明、白线发光
			var mat := CanvasItemMaterial.new()
			mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			tex.material = mat
			tex.modulate = d["col"].lightened(0.55)
			tex.stretch_mode = TextureRect.STRETCH_SCALE
			tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tex.position = pos - Vector2(r * 0.52, r * 0.62)
			tex.size = Vector2(r * 1.04, r * 1.04)
			tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(tex)
			_texrects[act] = tex  # 供 set_player 换真素材
		# 冷却遮罩（太空杀式黑扇形，从全黑渐亮）
		var mask := CdMask.new()
		mask.position = pos
		mask.radius = r
		mask.ratio = 1.0
		mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(mask)
		_masks[act] = mask
		# 名字
		var lab := Label.new()
		lab.text = str(d["label"])
		lab.position = Vector2(pos.x - 40, pos.y + r + 2)
		lab.size = Vector2(80, 22)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.add_theme_font_size_override("font_size", 14)
		lab.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
		lab.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		lab.add_theme_constant_override("shadow_offset_x", 1)
		lab.add_theme_constant_override("shadow_offset_y", 1)
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(lab)
		# Verity 按钮的节点集合（只有拥有该道具时才显示）
		if act == "verity":
			_verity_nodes = [b, mask, lab]
			if _texrects.has("verity"):
				_verity_nodes.append(_texrects["verity"])

## 冷却遮罩：ratio=1 全黑，0=全亮；黑色扇形从顶部顺时针收缩
class CdMask extends Control:
	var ratio := 1.0
	var radius := 40.0

	func _draw() -> void:
		if ratio <= 0.01:
			return
		# 全暗底（轻微），让图标在冷却中发暗
		draw_circle(Vector2.ZERO, radius, Color(0, 0, 0, 0.45))
		if ratio >= 0.99:
			return
		# 未恢复部分：从顶部开始的扇形
		var end_angle := -PI / 2 + ratio * TAU
		var pts := PackedVector2Array()
		pts.append(Vector2.ZERO)
		var segs := 48
		for i in segs + 1:
			var ang := -PI / 2 + (end_angle - (-PI / 2)) * i / segs
			pts.append(Vector2(cos(ang), sin(ang)) * (radius + 1.0))
		draw_colored_polygon(pts, Color(0, 0, 0, 0.72))
