extends Sprite2D
## 牢大坠机大招特效直升机：从画面外飞入 → 悬停跟随 → 落地爆爆坠毁

var target: Fighter = null
var _t := 0.0
var _phase := "fly_in"   # fly_in / follow / dead

func setup(f: Fighter) -> void:
	target = f
	texture = load("res://assets/fx/heli.png")
	scale = Vector2(0.42, 0.42)
	z_index = 30
	var side := -1.0 if f.global_position.x < 640 else 1.0
	position = f.global_position + Vector2(side * 760.0, -420.0)

func _process(delta: float) -> void:
	_t += delta
	if _phase == "dead":
		return
	if target == null or not is_instance_valid(target):
		_boom()
		return
	var desired := target.global_position + Vector2(0, -230.0 + sin(_t * 5.0) * 8.0)
	var k := 1.0 - pow(0.002, delta)   # 平滑追赶（俯冲时会自然滞后）
	position = position.lerp(desired, k)
	rotation = sin(_t * 7.0) * 0.06

func boom() -> void:
	_boom()

func _boom() -> void:
	if _phase == "dead":
		return
	_phase = "dead"
	# 爆炸火球粒子
	var p := CPUParticles2D.new()
	p.position = position
	p.amount = 40
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = 0.8
	p.spread = 180.0
	p.gravity = Vector2(0, 700)
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 460.0
	p.scale_amount_min = 4.0
	p.scale_amount_max = 9.0
	p.color = Color(1.0, 0.55, 0.15)
	p.z_index = 41
	var parent := get_parent()
	if parent != null:
		parent.add_child(p)
		p.emitting = true
		var tree := p.get_tree()
		tree.create_timer(1.4).timeout.connect(func():
			if is_instance_valid(p):
				p.queue_free())
	queue_free()
