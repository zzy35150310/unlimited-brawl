class_name Projectile
extends Area2D
## 飞行道具（风斩波/火球等），颜色由角色元素色染色

var speed: float = 520.0
var dmg: int = 12
var kb: float = 220.0
var dir: int = 1
var owner_fighter: Fighter = null
var life: float = 1.6
var color: Color = Color(0.5, 0.9, 1.0)
var tex_path: String = ""
var _hit_done := false

func setup(f: Fighter, mv: Dictionary) -> void:
	owner_fighter = f
	speed = float(mv.get("speed", 520))
	dmg = int(round(float(mv.get("dmg", 12)) * f.atk_mul))
	kb = float(mv.get("kb", 220))
	dir = f.facing
	tex_path = String(mv.get("texture", ""))
	color = Color(f.data.get("element_color", [0.5, 0.9, 1.0])[0],
		f.data.get("element_color", [0.5, 0.9, 1.0])[1],
		f.data.get("element_color", [0.5, 0.9, 1.0])[2])
	position = f.global_position + Vector2(f.facing * 24, -30)

func _ready() -> void:
	collision_layer = 0
	collision_mask = 8  # hurtbox
	monitoring = true
	var cs := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = Vector2(30, 16)
	cs.shape = sh
	add_child(cs)
	if tex_path != "" and ResourceLoader.exists(tex_path):
		var spr := Sprite2D.new()
		spr.texture = load(tex_path)
		var sz: Vector2 = spr.texture.get_size()
		var sc := 46.0 / maxf(sz.x, sz.y)
		spr.scale = Vector2(sc, sc)
		spr.flip_h = dir < 0
		spr.rotation = dir * 0.6
		add_child(spr)
	queue_redraw()

func _physics_process(delta: float) -> void:
	position.x += dir * speed * delta
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	for area in get_overlapping_areas():
		if _hit_done:
			break
		var target = area.get_meta("owner_fighter", null)
		if target == null or target == owner_fighter or target.ko_flag:
			continue
		_hit_done = true
		target.receive_hit(dmg, kb, dir, 0.05)
		if owner_fighter != null:
			owner_fighter.emit_signal("hit_connected", dmg)
		queue_free()

func _draw() -> void:
	draw_circle(Vector2.ZERO, 9.0, color)
	draw_circle(Vector2(-dir * 6, 0), 5.0, Color(color, 0.5))
