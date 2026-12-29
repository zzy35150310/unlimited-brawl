class_name Fighter
extends CharacterBody2D
## 全角色共用的战斗实现：状态机 + 帧数据判定 + 能量技能
## 角色差异全部来自 GameDB.build_combat_data() 合成后的数据字典

signal hp_changed(hp: int, hp_max: int)
signal died
signal hit_connected(dmg: int)
signal shield_changed(shield: int, shield_max: int)
signal healed(amount: int, heal_name: String)

enum S { IDLE, RUN, JUMP, FALL, ATTACK, SKILL, DASH, HURT, BLOCK, KO }

var data: Dictionary = {}          # 合成后的战斗数据
var fighter_id: String = ""
var display_name: String = ""
var side: int = 1                  # 1=P1/主角(面向右) 2=P2/敌人(面向左)
var player_index: int = 1          # 1/2 = 人类玩家；0 = AI
var ai: Node = null                # fighter_ai.gd 实例

var hp: int = 100
var hp_max: int = 100
var atk_mul: float = 1.0
# 护盾（牢大冰红茶护盾）：先打碎护盾才扣本体血
var shield: int = 0
var shield_max: int = 0
# 自动回血（血量低于阈值喝饮料，带冷却）
var _heal_cd: float = 0.0
# 坠机大招状态
var _slam_falling := false
var _slam_flying := false  # 直升机起飞阶段（无重力上升）
# 野生狗奶免伤：>0 时不掉血、不硬直
var invuln_t: float = 0.0
var trapped_t: float = 0.0  # 被关进小黑屋：不能动不能攻，只扣血
var red_eyes_t: float = 0.0  # 红眼限时：5秒内速攻大增，超时猝死

var state: int = S.IDLE
var state_time: float = 0.0
var current_move: Dictionary = {}
var current_move_id: String = ""
var move_phase: String = ""        # startup/active/recovery
var phase_time: float = 0.0
var hit_targets: Array = []        # 本次攻击已命中对象
var facing: int = 1
var ko_flag: bool = false
var frozen: bool = false   # 开局倒计时等：完全冻结，不接收输入/AI，计时器也不推进

const GRAV := 1400.0
const F := 1.0 / 60.0              # 帧数据单位 -> 秒

var hurtbox: Area2D
var hitbox: Area2D
var hitbox_shape: CollisionShape2D
var visual: Node2D
var anim: AnimatedSprite2D = null
var last_anim: String = ""

func setup(fdata: Dictionary, p_side: int, p_player: int) -> void:
	data = fdata
	fighter_id = data.get("id", "unknown")
	display_name = data.get("name", fighter_id)
	side = p_side
	player_index = p_player
	facing = 1 if side == 1 else -1
	var st: Dictionary = data.get("stats", {})
	hp_max = int(st.get("hp", 100))
	hp = hp_max
	atk_mul = float(st.get("atk_mul", 1.0))
	shield_max = int(data.get("shield_hp", 0))
	shield = shield_max
	# 已解锁技能（skill2 需技能树解锁，BOSS 数据自带全解锁）
	if not data.get("moves", {}).has("skill1"):
		pass
	for mv in ["skill1", "skill2"]:
		if data.get("moves", {}).has(mv) and fighter_id != "" and data.get("boss_unlock", false):
			pass

func _ready() -> void:
	collision_layer = 2 if side == 1 else 4
	collision_mask = 1  # 只与地板碰撞，角色间不硬碰撞
	_build_body()
	_build_boxes()
	var vis_script := load("res://scripts/fighter/placeholder_visual.gd")
	visual = Node2D.new()
	visual.set_script(vis_script)
	visual.fighter = self
	add_child(visual)
	_build_sprite()
	if player_index == 0:
		ai = load("res://scripts/fighter/fighter_ai.gd").new()
		add_child(ai)

func _build_sprite() -> void:
	var spr: Dictionary = data.get("sprite", {})
	if not spr.has("sheet") or not ResourceLoader.exists(spr["sheet"]):
		return
	var meta_path: String = spr["sheet"].get_basename() + ".json"
	if not FileAccess.file_exists(meta_path):
		return
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	if not (meta is Dictionary):
		return
	var tex := load(spr["sheet"])
	var fw := int(meta.get("frame_w", 120))
	var fh := int(meta.get("frame_h", 87))
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	for aname in meta.get("anims", {}):
		var a: Dictionary = meta["anims"][aname]
		anim_meta_faces[aname] = bool(a.get("faces_left", false))
		sf.add_animation(aname)
		sf.set_animation_speed(aname, float(a.get("fps", 8)))
		sf.set_animation_loop(aname, bool(a.get("loop", true)))
		for fi in int(a.get("frames", 1)):
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(fi * fw, int(a.get("row", 0)) * fh, fw, fh)
			sf.add_frame(aname, at)
	anim = AnimatedSprite2D.new()
	anim.sprite_frames = sf
	var sc := float(spr.get("scale", 0.85))
	if data.get("sprite_scale", 0) != 0:
		sc = float(data["sprite_scale"])
	anim.scale = Vector2(sc, sc)
	anim.position = Vector2(0, -(fh * sc / 2.0 - 5.0))
	add_child(anim)
	visual.visible = false

func _build_body() -> void:
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(28, 56)
	cs.shape = shape
	cs.position = Vector2(0, -28)
	add_child(cs)

func _build_boxes() -> void:
	hurtbox = Area2D.new()
	hurtbox.collision_layer = 8
	hurtbox.collision_mask = 0
	hurtbox.monitoring = false
	hurtbox.monitorable = true
	var hs := CollisionShape2D.new()
	var hshape := RectangleShape2D.new()
	hshape.size = Vector2(30, 58)
	hs.shape = hshape
	hs.position = Vector2(0, -29)
	hurtbox.add_child(hs)
	hurtbox.set_meta("owner_fighter", self)
	add_child(hurtbox)

	hitbox = Area2D.new()
	hitbox.collision_layer = 0
	hitbox.collision_mask = 8
	hitbox.monitoring = true
	hitbox.monitorable = false
	hitbox_shape = CollisionShape2D.new()
	var ashape := RectangleShape2D.new()
	ashape.size = Vector2(46, 36)
	hitbox_shape.shape = ashape
	hitbox_shape.disabled = true
	hitbox.add_child(hitbox_shape)
	add_child(hitbox)

# ---------------- 主循环 ----------------

func _physics_process(delta: float) -> void:
	if ko_flag:
		velocity.x = move_toward(velocity.x, 0, 800 * delta)
		velocity.y += GRAV * delta
		move_and_slide()
		return
	# 冻结（开局倒计时）：原地站定，不接收输入/AI，所有计时器一并暂停
	if frozen:
		velocity.x = move_toward(velocity.x, 0, 2000 * delta)
		velocity.y += GRAV * delta
		move_and_slide()
		return
	state_time += delta
	_heal_cd = maxf(0.0, _heal_cd - delta)
	# 野生狗奶免伤倒计时
	invuln_t = maxf(0.0, invuln_t - delta)
	# 小黑屋倒计时
	trapped_t = maxf(0.0, trapped_t - delta)
	# 红眼倒计时：超时猝死
	if red_eyes_t > 0.0:
		red_eyes_t = maxf(0.0, red_eyes_t - delta)
		if red_eyes_t <= 0.0 and not ko_flag and is_inside_tree():
			hp = 0
			ko_flag = true
			emit_signal("hp_changed", 0, hp_max)
			queue_redraw()
	var base_mod := Color(0.75, 0.95, 1.25) if invuln_t > 0.0 else Color.WHITE
	if trapped_t > 0.0:
		base_mod = Color(0.3, 0.3, 0.4)  # 暗化
	if red_eyes_t > 0.0:
		base_mod = Color(1.3, 0.8, 0.8)  # 红眼泛红
	modulate = base_mod
	# 技能冷却（替代能量条）
	for k in _skill_cds:
		_skill_cds[k] = maxf(0.0, float(_skill_cds[k]) - delta)
	# 自动回血（喝饮料）：血量低于阈值、冷却好、不在动作中
	var ah: Dictionary = data.get("auto_heal", {})
	if not ah.is_empty() and _heal_cd <= 0.0 and state not in [S.ATTACK, S.SKILL, S.HURT, S.KO] \
			and hp < int(hp_max * float(ah.get("threshold", 0.4))) and hp < hp_max:
		var amt := mini(int(ah.get("amount", 30)), hp_max - hp)
		hp += amt
		_heal_cd = float(ah.get("cd", 18.0))
		emit_signal("hp_changed", hp, hp_max)
		emit_signal("healed", amt, String(ah.get("name", "")))

	var intent: Dictionary
	if player_index == 0:
		intent = ai.get_intent(self) if ai != null else InputIntent.empty()
	else:
		intent = InputIntent.from_player(player_index)
	# 小黑屋：不能动不能攻
	if trapped_t > 0.0:
		intent = InputIntent.empty()
		velocity.x = move_toward(velocity.x, 0, 2000 * delta)
	# 等外卖/吃外卖：不能动不能攻
	elif _takeout_wait > 0.0:
		_takeout_wait = maxf(0.0, _takeout_wait - delta)
		intent = InputIntent.empty()
		velocity.x = move_toward(velocity.x, 0, 2000 * delta)
	# 攻击/技能锁定：recovery 段可缓慢移动（受击 HURT 也可移动）
	var locked := state in [S.ATTACK, S.SKILL, S.DASH]

	if not locked:
		_apply_free_intent(intent, delta, false, 1.0, state == S.HURT)
	elif state in [S.ATTACK, S.SKILL] and move_phase == "recovery":
		_tick_move(delta)
		_apply_free_intent(intent, delta, true, 0.45)
	else:
		_tick_move(delta)

	# 直升机起飞阶段：无重力，平滑上升 + 轻微震动
	if _slam_flying:
		velocity.y = -320.0
		velocity.x = 0
		if visual != null:
			visual.rotation = sin(Time.get_ticks_msec() * 0.02) * 0.05
	else:
		velocity.y += GRAV * delta
	if is_on_floor() and state in [S.JUMP]:
		state = S.FALL if velocity.y > 0 else S.IDLE
	# 坠机大招落地判定
	if _slam_falling and is_on_floor():
		_finish_sky_slam()
	move_and_slide()
	if is_on_floor() and state == S.FALL:
		state = S.IDLE
	# 面向对手由 arena 每帧校正
	_update_visual()

func _apply_free_intent(intent: Dictionary, delta: float, move_only := false, move_scale := 1.0, from_hurt := false) -> void:
	var st: Dictionary = data.get("stats", {})
	var walk := float(st.get("walk", 130)) * move_scale * (0.6 if from_hurt else 1.0)
	if red_eyes_t > 0.0:
		walk *= 1.8  # 红眼加速
	if not move_only:
		# 格挡优先（地面）：但按住格挡时按攻击键=举盾出招
		var want_attack: bool = intent.get("light", false) or intent.get("heavy", false) \
			or intent.get("skill1", false) or intent.get("skill2", false) or intent.get("skill3", false)
		if intent.get("block", false) and is_on_floor() and not want_attack:
			state = S.BLOCK
			velocity.x = move_toward(velocity.x, 0, 2000 * delta)
			return
		if state == S.BLOCK:
			state = S.IDLE
		# 招式
		if intent.get("light", false):
			_start_move("light"); return
		if intent.get("heavy", false):
			_start_move("heavy"); return
		if intent.get("skill1", false):
			if _try_skill("skill1"): return
		if intent.get("skill2", false):
			if _try_skill("skill2"): return
		if intent.get("skill3", false):
			if _try_skill("skill3"): return
		if intent.get("dash", false):
			_start_dash(intent); return
	else:
		if state == S.BLOCK:
			state = S.IDLE
	if intent.get("jump", false) and is_on_floor():
		velocity.y = float(st.get("jump_v", -430))
		state = S.JUMP
	# 移动
	var mx: float = float(intent.get("move_x", 0.0))
	if is_on_floor():
		if abs(mx) > 0.1:
			velocity.x = mx * walk
			if state != S.JUMP:
				state = S.RUN
		else:
			velocity.x = move_toward(velocity.x, 0, 2200 * delta)
			if state == S.RUN:
				state = S.IDLE
	else:
		velocity.x = mx * walk * 0.9
		state = S.JUMP if velocity.y < 0 else S.FALL

func _start_move(mv_id: String) -> void:
	var mv: Dictionary = data.get("moves", {}).get(mv_id, {})
	if mv.is_empty():
		return
	current_move = mv
	current_move_id = mv_id
	move_phase = "startup"
	phase_time = 0.0
	state = S.ATTACK
	hit_targets.clear()
	hitbox_shape.disabled = true
	_update_hitbox_pos(mv)

func _update_hitbox_pos(mv: Dictionary) -> void:
	var rng := float(mv.get("range", 46))
	hitbox_shape.position = Vector2(facing * (rng * 0.5 + 8), -30)
	var ashape: RectangleShape2D = hitbox_shape.shape
	ashape.size = Vector2(max(20.0, rng), 36)

func _tick_move(delta: float) -> void:
	if state not in [S.ATTACK, S.SKILL]:
		return
	phase_time += delta
	var dur := float(current_move.get(move_phase, 1)) * F
	if move_phase == "startup" and phase_time >= dur:
		move_phase = "active"
		phase_time = 0.0
		hitbox_shape.disabled = false
		if state == S.SKILL:
			_fire_skill_effect()
	elif move_phase == "active":
		_check_hits()
		if phase_time >= dur:
			move_phase = "recovery"
			phase_time = 0.0
			hitbox_shape.disabled = true
	elif move_phase == "recovery" and phase_time >= float(current_move.get("recovery", 6)) * F:
		state = S.IDLE
		current_move = {}

func _check_hits() -> void:
	for area in hitbox.get_overlapping_areas():
		var target = area.get_meta("owner_fighter", null)
		if target == null or target == self:
			continue
		if target in hit_targets:
			continue
		if target.ko_flag:
			continue
		if target.side == side:
			continue  # 同阵营（玩家与出战宠物）互不伤害
		hit_targets.append(target)
		var dmg := int(round(float(current_move.get("dmg", 6)) * atk_mul))
		var kb := float(current_move.get("kb", 140))
		target.receive_hit(dmg, kb, facing, current_move.get("hitstop", 0.06))
		emit_signal("hit_connected", dmg)

## 野生狗奶：激活 sec 秒免伤（不掉血、不硬直）
func activate_invuln(sec: float) -> void:
	invuln_t = maxf(invuln_t, sec)

func activate_red_eyes() -> void:
	red_eyes_t = 5.0
	atk_mul *= 2.0  # 伤害翻倍

func receive_hit(dmg: int, kb: float, dir: int, hitstop: float) -> void:
	if ko_flag:
		return
	# 野生狗奶免伤期间：完全不掉血、不硬直、不退反
	if invuln_t > 0.0:
		return
	var blocked := state == S.BLOCK
	if blocked:
		dmg = maxi(1, int(round(dmg * 0.3)))
		kb *= 0.4
	# 护盾先扛伤害（打碎护盾才扣本体血）
	if shield > 0:
		var to_shield := mini(shield, dmg)
		shield -= to_shield
		dmg -= to_shield
		emit_signal("shield_changed", shield, shield_max)
		if dmg <= 0:
			velocity.x = dir * kb * 0.4
			if get_parent() != null and get_parent().has_method("on_impact"):
				get_parent().on_impact(hitstop, to_shield)
			return
	hp = maxi(0, hp - dmg)
	emit_signal("hp_changed", hp, hp_max)
	velocity.x = dir * kb
	velocity.y = -80 if not blocked else velocity.y
	if blocked:
		return  # 格挡不进硬直
	if hp <= 0:
		ko_flag = true
		state = S.KO
		collision_mask = 1
		emit_signal("died")
		return
	state = S.HURT
	state_time = 0.0
	hitbox_shape.disabled = true
	current_move = {}
	# 硬直时长随伤害（缩短，受击更自由）
	var stun := 0.10 + 0.004 * dmg
	_set_stun(stun)
	# hitstop + 震屏
	if get_parent() != null and get_parent().has_method("on_impact"):
		get_parent().on_impact(hitstop, dmg)

var _stun_timer: SceneTreeTimer = null

# ---------------- 技能冷却（替代能量条） ----------------

var _skill_cds: Dictionary = {}    # mv_id -> 剩余秒数
var _takeout_wait: float = 0.0    # 等外卖+吃外卖期间锁定移动/出招

## 冷却总时长：skill1 8s / skill2 14s / skill3 20s，可用数据 "cd" 覆盖；
## energy_regen 词条复用为冷却缩减（8/s=无缩减，越高越快）
func _skill_cd_total(mv_id: String, mv: Dictionary) -> float:
	var defaults := {"skill1": 8.0, "skill2": 14.0, "skill3": 20.0}
	var cd := float(mv.get("cd", defaults.get(mv_id, 10.0)))
	var regen := float(data.get("stats", {}).get("energy_regen", 8))
	return cd * 10.0 / (10.0 + maxf(0.0, regen - 8.0))

## 剩余冷却秒数（AI/UI 用）
func skill_cd_left(mv_id: String) -> float:
	return float(_skill_cds.get(mv_id, 0.0))

## 冷却进度 0~1（1=刚放完全黑，0=可用）；无此技能返回 -1
func skill_cd_ratio(mv_id: String) -> float:
	var mv: Dictionary = data.get("moves", {}).get(mv_id, {})
	if mv.is_empty():
		return -1.0
	var total := _skill_cd_total(mv_id, mv)
	return clampf(float(_skill_cds.get(mv_id, 0.0)) / maxf(total, 0.01), 0.0, 1.0)

func _set_stun(sec: float) -> void:
	# 用世界树计时器恢复（回调式，不 await）
	var tree := get_tree()
	var ref: WeakRef = weakref(self)
	var st_idle := S.IDLE
	var st_hurt := S.HURT
	tree.create_timer(sec).timeout.connect(func():
		var me = ref.get_ref()
		if me != null and me.state == st_hurt:
			me.state = st_idle)

func _try_skill(mv_id: String) -> bool:
	var mv: Dictionary = data.get("moves", {}).get(mv_id, {})
	if mv.is_empty():
		return false
	# 冷却中不可放（替代能量消耗）
	if float(_skill_cds.get(mv_id, 0.0)) > 0.0:
		return false
	# skill2 默认需解锁（BOSS 的 boss_unlock 或技能树 unlock_move）
	if mv_id == "skill2" and not data.get("boss_unlock", false):
		if not mv_id in data.get("unlocked_moves", []):
			return false
	# 玩家的 skill1 需在技能树学会 k1 才能按（没解锁按了没反应）；BOSS 不受限
	if mv_id == "skill1" and player_index != 0 and not data.get("boss_unlock", false):
		if not "k1" in data.get("learned", []):
			return false
	_skill_cds[mv_id] = _skill_cd_total(mv_id, mv)
	current_move = mv
	current_move_id = mv_id
	move_phase = "startup"
	phase_time = 0.0
	state = S.SKILL
	hit_targets.clear()
	hitbox_shape.disabled = true
	_update_hitbox_pos(mv)
	# 光头赵老师·闪身步：2 秒无敌
	if fighter_id == "zhaolaoshi" and mv_id == "skill1":
		invuln_t = maxf(invuln_t, 2.0)
	return true

func _fire_skill_effect() -> void:
	var t := String(current_move.get("type", "projectile"))
	if t == "projectile":
		var proj = load("res://scripts/fighter/projectile.gd").new()
		proj.setup(self, current_move)
		get_parent().add_child(proj)
	elif t == "dash_attack":
		velocity.x = facing * float(current_move.get("dash_speed", 700))
	elif t == "aoe":
		_do_aoe(float(current_move.get("radius", 140)), int(round(float(current_move.get("dmg", 10)) * atk_mul)))
	elif t == "ground_zone":
		var zone = load("res://scripts/fighter/ground_zone.gd").new()
		zone.setup(self, current_move)
		get_parent().add_child(zone)
	elif t == "sky_slam":
		_start_sky_slam()
	elif t == "orbit":
		var orb = load("res://scripts/fighter/qiaolezi_orbit.gd").new()
		orb.setup(self, current_move)
		get_parent().add_child(orb)
	elif t == "takeout":
		_start_takeout()
	elif t == "beam":
		_fire_beam()
	elif t == "melee":
		pass  # 普通 hitbox 判定已生效

## 镭射眼：从眼睛高度瞬发水平光束，对线上敌人造成一次伤害，红色渐隐光束 + 震屏
func _fire_beam() -> void:
	var rng := float(current_move.get("beam_range", 700))
	var eye_h := float(current_move.get("eye_h", 60))
	var thick := float(current_move.get("thickness", 14))
	var y := -eye_h
	var start := global_position + Vector2(facing * 20.0, y)
	var end := global_position + Vector2(facing * rng, y)
	# 命中判定：同方向、高度相近、距离内
	var foe: Fighter = null
	if get_parent() != null and get_parent().has_method("get_foe"):
		foe = get_parent().get_foe(self)
	if foe != null and not foe.ko_flag:
		var dx := (foe.global_position.x - global_position.x) * facing
		var dy: float = absf(foe.global_position.y - (global_position.y + y))
		if dx > 0 and dx <= rng + 20.0 and dy <= eye_h + 10.0:
			var dmg := int(round(float(current_move.get("dmg", 20)) * atk_mul))
			foe.receive_hit(dmg, float(current_move.get("kb", 300)), facing, current_move.get("hitstop", 0.1))
			emit_signal("hit_connected", dmg)
	if get_parent() != null and get_parent().has_method("on_impact"):
		get_parent().on_impact(0.08, int(current_move.get("dmg", 20)))
	# 视觉：红色渐隐光束（Line2D 内建节点，无需额外脚本）
	var line := Line2D.new()
	line.points = PackedVector2Array([start, end])
	line.width = thick
	line.default_color = Color(1.0, 0.15, 0.1, 0.95)
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	# 白热核心
	var core := Line2D.new()
	core.points = line.points
	core.width = thick * 0.45
	core.default_color = Color(1.0, 0.85, 0.7, 1.0)
	core.begin_cap_mode = Line2D.LINE_CAP_ROUND
	core.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.add_child(core)
	get_parent().add_child(line)
	var tw := line.create_tween()
	tw.tween_property(line, "modulate:a", 0.0, 0.3)
	tw.tween_callback(line.queue_free)

## 点外卖（肥嘟嘟）：外卖从屏幕边飞来（薯条+可乐），到达后吃掉 → 回血 + 血量上限永久增加（本局）
func _start_takeout() -> void:
	var heal := int(current_move.get("heal", 40))
	var max_up := int(current_move.get("max_up", 10))
	# 等外卖1.2秒 + 吃外卖0.25秒期间锁定
	_takeout_wait = 1.45
	var pack := Node2D.new()
	# 外卖袋：薯条 + 可乐两件套
	if ResourceLoader.exists("res://assets/fighters/pangmao/fries.png"):
		var fries := Sprite2D.new()
		fries.texture = load("res://assets/fighters/pangmao/fries.png")
		fries.scale = Vector2(0.5, 0.5)
		fries.position = Vector2(-8, 0)
		pack.add_child(fries)
	if ResourceLoader.exists("res://assets/fx/sprite_bottle.png"):
		var cola := Sprite2D.new()
		cola.texture = load("res://assets/fx/sprite_bottle.png")
		cola.scale = Vector2(0.45, 0.45)
		cola.position = Vector2(10, 2)
		pack.add_child(cola)
	pack.z_index = 20
	var parent := get_parent()
	if parent == null:
		return
	parent.add_child(pack)
	var start_pos := global_position + Vector2(-facing * 900.0, -180.0)
	var end_pos := global_position + Vector2(facing * 26.0, -34.0)
	pack.position = start_pos
	# 骑手送达：1.2 秒飞到身前
	var tw := pack.create_tween()
	tw.tween_property(pack, "position", end_pos, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var ref: WeakRef = weakref(self)
	var parent_ref: WeakRef = weakref(parent)
	tw.tween_callback(func():
		var me = ref.get_ref()
		var par = parent_ref.get_ref()
		if me == null or me.ko_flag or par == null:
			pack.queue_free()
			return
		# 吃掉外卖：先加上限再加血
		me.hp_max += max_up
		var amt: int = mini(heal, me.hp_max - me.hp)
		me.hp += amt
		me.emit_signal("hp_changed", me.hp, me.hp_max)
		if par.has_method("_float_text"):
			par._float_text(me.global_position + Vector2(0, -130), "外卖到了！+%d上限 +%d血" % [max_up, amt], Color(1.0, 0.75, 0.3))
		# 吃东西音效粒子（上飘渐隐的小星星）
		var bite := Sprite2D.new()
		if ResourceLoader.exists("res://assets/icons/flat-star.png"):
			bite.texture = load("res://assets/icons/flat-star.png")
			bite.scale = Vector2(0.4, 0.4)
		bite.position = me.global_position + Vector2(0, -80)
		bite.z_index = 21
		par.add_child(bite)
		var tw2 := bite.create_tween()
		tw2.tween_property(bite, "position:y", bite.position.y - 40, 0.5)
		tw2.parallel().tween_property(bite, "modulate:a", 0.0, 0.5)
		tw2.tween_callback(bite.queue_free)
		# 吃掉外卖袋
		var tw3 := pack.create_tween()
		tw3.tween_property(pack, "scale", Vector2(0.1, 0.1), 0.25)
		tw3.tween_callback(pack.queue_free))

## 范围伤害（奶蛙狂笑 / 牢大坠机落地冲击波）
func _do_aoe(radius: float, dmg: int) -> void:
	var foe: Fighter = null
	if get_parent() != null and get_parent().has_method("get_foe"):
		foe = get_parent().get_foe(self)
	if foe != null and not foe.ko_flag and global_position.distance_to(foe.global_position) <= radius:
		var kb := float(current_move.get("kb", 260))
		foe.receive_hit(dmg, kb, 1 if foe.global_position.x > global_position.x else -1, current_move.get("hitstop", 0.08))
	if get_parent() != null and get_parent().has_method("on_impact"):
		get_parent().on_impact(0.05, dmg)

## 坠机大招：牢大变身直升机飞上天→锁定敌人→俯冲砸地→大范围冲击波（飞行期间无敌）
var _slam_dmg := 25
var _slam_radius := 220.0
var _heli: Node = null       # 直升机特效实例
func _start_sky_slam() -> void:
	_slam_dmg = int(round(float(current_move.get("dmg", 25)) * atk_mul))
	_slam_radius = float(current_move.get("radius", 220))
	# 直升机：从画面外飞入 → 悬停跟随 → 落地爆炸坠毁
	if _heli == null or not is_instance_valid(_heli):
		_heli = load("res://scripts/fighter/heli_fx.gd").new()
		_heli.setup(self)
		var host := get_parent()
		if host != null:
			host.add_child(_heli)
	# 进入直升机飞行状态：无重力上升，全程无敌
	_slam_flying = true
	activate_invuln(2.2)
	var tree := get_tree()
	var ref: WeakRef = weakref(self)
	tree.create_timer(1.0).timeout.connect(func():
		var me = ref.get_ref()
		if me == null or me.ko_flag:
			return
		# 锁定敌人 X 位置，开始俯冲
		me._slam_flying = false
		if me.visual != null:
			me.visual.rotation = 0
		var foe = null
		if me.get_parent() != null and me.get_parent().has_method("get_foe"):
			foe = me.get_parent().get_foe(me)
		if foe != null:
			me.global_position.x = foe.global_position.x
		me.velocity.y = 1600.0
		me._slam_falling = true)

func _finish_sky_slam() -> void:
	_slam_falling = false
	_slam_flying = false
	# 直升机落地炸毁
	if is_instance_valid(_heli):
		_heli.boom()
	_heli = null
	if visual != null:
		visual.rotation = 0
	# 落地：大范围高额伤害 + 冲击波
	_do_aoe(_slam_radius, _slam_dmg)
	if get_parent() != null and get_parent().has_method("on_impact"):
		get_parent().on_impact(0.12, _slam_dmg)

func _start_dash(intent: Dictionary) -> void:
	state = S.DASH
	state_time = 0.0
	var dir := facing
	var mx := float(intent.get("move_x", 0.0))
	if abs(mx) > 0.2:
		dir = 1 if mx > 0 else -1
	velocity.x = dir * float(data.get("stats", {}).get("dash_speed", 620))
	_set_dash_end()

func _set_dash_end() -> void:
	var tree := get_tree()
	var ref: WeakRef = weakref(self)
	var st_idle := S.IDLE
	var st_dash := S.DASH
	tree.create_timer(0.16).timeout.connect(func():
		var me = ref.get_ref()
		if me != null and me.state == st_dash:
			me.state = st_idle)

func face_toward(x: float) -> void:
	if state in [S.ATTACK, S.SKILL]:
		return
	facing = 1 if x > global_position.x else -1
	hitbox.position.x = 0

func is_blocking() -> bool:
	return state == S.BLOCK

func _update_visual() -> void:
	if anim != null:
		_play_state_anim()
	if visual != null and visual.has_method("queue_redraw"):
		visual.queue_redraw()

## 状态 -> 动画名映射（精灵表行名一致）
func _anim_for_state() -> String:
	match state:
		S.IDLE: return "idle"
		S.RUN: return "run"
		S.JUMP: return "jump"
		S.FALL: return "fall"
		S.ATTACK:
			if current_move_id == "heavy":
				return "attack_heavy"
			return "attack_light"
		S.SKILL:
			if current_move_id == "skill1":
				return "skill1"
			if current_move_id == "skill2":
				return "skill2"
			return "attack_heavy"
		S.DASH: return "run"
		S.HURT: return "hurt"
		S.BLOCK: return "block"
		S.KO: return "ko"
	return "idle"

func _play_state_anim() -> void:
	var aname := _anim_for_state()
	if not anim.sprite_frames.has_animation(aname):
		return
	# 素材原生朝向：faces_left=true 的动画原本朝左
	var faces_left: bool = bool(anim_meta_faces.get(aname, false))
	var flip := facing < 0
	anim.flip_h = faces_left != flip
	if last_anim != aname:
		anim.play(aname)
		last_anim = aname

var anim_meta_faces: Dictionary = {}
