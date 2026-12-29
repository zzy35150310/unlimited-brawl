extends Area2D
## 地面区域伤害（奶蛙呕吐物）：落在玩家走过的位置，站上去持续扣血

var owner_f: Fighter
var dmg_per_tick := 5
var radius := 100.0
var duration := 4.0
var _tick := 0.0
var _puddle: Node2D

func setup(f: Fighter, mv: Dictionary) -> void:
	owner_f = f
	dmg_per_tick = int(mv.get("zone_dmg", 5))
	radius = float(mv.get("radius", 100))
	duration = float(mv.get("duration", 4.0))
	# 落在对手刚刚走过/所在的位置
	var foe: Fighter = null
	if f.get_parent() != null and f.get_parent().has_method("get_foe"):
		foe = f.get_parent().get_foe(f)
	if foe != null:
		global_position = foe.global_position + Vector2(0, -10)
	else:
		global_position = f.global_position + Vector2(f.facing * 160, -10)

func _ready() -> void:
	collision_layer = 0
	collision_mask = 8
	monitoring = true
	var cs := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = radius
	cs.shape = shape
	cs.position = Vector2(0, -14)
	add_child(cs)
	# 视觉：一滩呕吐物（黄绿色圆 + 泡泡）
	_puddle = Node2D.new()
	_puddle.set_script(load("res://scripts/ui/circle_draw.gd"))
	_puddle.radius = radius
	_puddle.color = Color(0.65, 0.75, 0.25, 0.55)
	_puddle.position = Vector2(0, -8)
	add_child(_puddle)
	var bub := Node2D.new()
	bub.set_script(load("res://scripts/ui/circle_draw.gd"))
	bub.radius = radius * 0.5
	bub.color = Color(0.8, 0.85, 0.4, 0.4)
	bub.position = Vector2(radius * 0.2, -14)
	add_child(bub)
	# 到时消失
	var tree := get_tree()
	tree.create_timer(duration).timeout.connect(func():
		if is_instance_valid(self):
			queue_free())

func _physics_process(delta: float) -> void:
	_tick += delta
	if _tick < 0.5:
		return
	_tick = 0.0
	for area in get_overlapping_areas():
		var target = area.get_meta("owner_fighter", null)
		if target == null or target == owner_f or target.ko_flag:
			continue
		target.receive_hit(dmg_per_tick, 0, 1 if target.global_position.x > global_position.x else -1, 0.0)
