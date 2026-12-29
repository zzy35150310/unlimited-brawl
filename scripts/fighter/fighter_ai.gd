class_name FighterAI
extends Node
## AI 意图生成器：参数来自关卡数据 ai 字段
## aggression(进攻欲) reaction(反应) block_chance(格挡率) skill_chance(放技能率) mistake_rate(失误率)

var params: Dictionary = {}
var _cd: float = 0.0        # 决策冷却
var _plan: Dictionary = {}  # 当前意图（冷却期间沿用）
var _skill_cd: float = 0.0  # 技能公共冷却：防止疯狂连环甩技能
var _skill_cd_max := 3.0

func setup_ai(p: Dictionary) -> void:
	params = p
	if params.is_empty():
		params = {"aggression": 0.5, "reaction": 0.5, "block_chance": 0.3, "skill_chance": 0.3, "mistake_rate": 0.1}
	# 层数/关卡越高，技能冷却越短但不为 0（有停顿更合理）
	_skill_cd_max = maxf(1.6, 3.6 - float(params.get("aggression", 0.5)) * 2.0)

func get_intent(me: Fighter) -> Dictionary:
	_cd -= get_physics_process_delta_time()
	_skill_cd = maxf(0.0, _skill_cd - get_physics_process_delta_time())
	if _cd <= 0.0:
		_cd = lerp(0.35, 0.08, float(params.get("reaction", 0.5)))
		_plan = _decide(me)
	# 每帧刷新朝对手移动，但招式意图只在冷却窗内给出
	var it := InputIntent.empty()
	var foe: Fighter = me.get_parent().get_foe(me) if me.get_parent() != null and me.get_parent().has_method("get_foe") else null
	if foe == null or foe.ko_flag:
		return it
	it["move_x"] = _approach(me, foe)
	# 被攻击时按概率格挡
	if foe.state in [Fighter.S.ATTACK, Fighter.S.SKILL] and _dist(me, foe) < 90.0:
		if randf() < float(params.get("block_chance", 0.3)) * 0.35:
			it["block"] = true
			it["move_x"] = 0.0
			return it
	if not _plan.is_empty():
		for k in ["jump", "light", "heavy", "skill1", "skill2", "dash"]:
			it[k] = _plan.get(k, false)
		# 技能意图消费后立即进入公共冷却（大招冷却更长），避免无限连放
		if _plan.get("skill1", false) or _plan.get("skill2", false):
			_skill_cd = _skill_cd_max * (1.5 if _plan.get("skill2", false) else 1.0)
			_plan = {}
	return it

func _dist(a: Fighter, b: Fighter) -> float:
	return abs(a.global_position.x - b.global_position.x)

func _approach(me: Fighter, foe: Fighter) -> float:
	var d := _dist(me, foe)
	var want := 46.0  # 理想贴身距离（更贴身追打）
	if d > want + 8:
		return 1.0 if foe.global_position.x > me.global_position.x else -1.0
	elif d < want - 14:
		return -1.0 if foe.global_position.x > me.global_position.x else 1.0
	return 0.0

func _decide(me: Fighter) -> Dictionary:
	var foe: Fighter = me.get_parent().get_foe(me) if me.get_parent() != null and me.get_parent().has_method("get_foe") else null
	if foe == null:
		return {}
	if randf() < float(params.get("mistake_rate", 0.1)) * 0.3:
		return {"dash": true}  # 偶尔乱冲
	var d := _dist(me, foe)
	var agg := float(params.get("aggression", 0.5))
	var skc := float(params.get("skill_chance", 0.3))
	# 技能冷却中：只考虑普攻/追击，不放技能
	if _skill_cd > 0.0:
		skc = 0.0
	if d > 240.0:
		# 远距：放技能、冲刺追击或逼近
		if me.skill_cd_left("skill1") <= 0.0 and randf() < skc and me.data.get("moves", {}).has("skill1"):
			return {"skill1": true}
		if randf() < 0.22:
			return {"dash": true}
		return {}
	if d > 110.0:
		var mv3: Dictionary = me.data.get("moves", {}).get("skill3", {})
		if not mv3.is_empty() and me.skill_cd_left("skill3") <= 0.0 and randf() < skc * 0.4:
			return {"skill3": true}
		if me.skill_cd_left("skill2") <= 0.0 and randf() < skc * 0.6:
			return {"skill2": true}
		return {"jump": randf() < 0.25}
	# 近身：按进攻欲出招
	var r := randf()
	if r < agg * 0.5:
		return {"light": true}
	elif r < agg * 0.8:
		return {"heavy": true}
	return {}
