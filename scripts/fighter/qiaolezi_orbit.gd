extends Node2D
## 巧乐兹环绕：N 个巧乐兹包装绕张雪峰旋转，碰到敌人造成伤害（每个有独立命中冷却）

var owner_fighter: Fighter = null
var radius: float = 90.0
var dmg: int = 8
var duration: float = 8.0
var spin: float = 3.2
var count: int = 3
var packs: Array = []
var _hit_cd: float = 0.0
var _t: float = 0.0

func setup(f: Fighter, mv: Dictionary) -> void:
	owner_fighter = f
	radius = float(mv.get("orbit_radius", 90))
	dmg = int(round(float(mv.get("dmg", 8)) * f.atk_mul))
	duration = float(mv.get("duration", 8.0))
	count = int(mv.get("count", 3))
	spin = float(mv.get("spin", 3.2))

func _ready() -> void:
	var tex := load("res://assets/fighters/zhangxuefeng/qiaolezi.png")
	for i in count:
		var s := Sprite2D.new()
		s.texture = tex
		s.scale = Vector2(0.28, 0.28)
		add_child(s)
		packs.append(s)

func _physics_process(delta: float) -> void:
	_t += delta
	if _t >= duration or owner_fighter == null or not is_instance_valid(owner_fighter) or owner_fighter.ko_flag:
		queue_free()
		return
	global_position = owner_fighter.global_position + Vector2(0, -30)
	rotation += spin * delta
	_hit_cd = maxf(0.0, _hit_cd - delta)
	if _hit_cd > 0.0:
		return
	var foe: Fighter = null
	if owner_fighter.get_parent() != null and owner_fighter.get_parent().has_method("get_foe"):
		foe = owner_fighter.get_parent().get_foe(owner_fighter)
	if foe != null and not foe.ko_flag:
		# 任意包装靠近对手即命中（旋转对称，用环带判定）
		if abs(foe.global_position.distance_to(global_position) - radius) < 26.0 \
				and abs(foe.global_position.y - global_position.y) < 90.0:
			_hit_cd = 0.6
			var dir := 1 if foe.global_position.x > global_position.x else -1
			foe.receive_hit(dmg, 160, dir, 0.04)
			owner_fighter.emit_signal("hit_connected", dmg)
