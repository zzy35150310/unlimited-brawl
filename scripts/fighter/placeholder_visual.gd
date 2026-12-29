extends Node2D
## 占位程序化小人：素材接入前兜底（素材到位后替换为 AnimatedSprite2D，战斗代码零改动）

var fighter: Fighter

func _draw() -> void:
	if fighter == null:
		return
	var body_col: Color = Color(fighter.data.get("body_color", [0.85, 0.3, 0.3])[0],
		fighter.data.get("body_color", [0.85, 0.3, 0.3])[1],
		fighter.data.get("body_color", [0.85, 0.3, 0.3])[2])
	var head_col := body_col.lightened(0.25)
	var f := fighter.facing
	var crouch := fighter.state == Fighter.S.BLOCK
	var attack_phase := ""
	if fighter.state in [Fighter.S.ATTACK, Fighter.S.SKILL]:
		attack_phase = fighter.move_phase
	# 受击闪白
	if fighter.state == Fighter.S.HURT:
		body_col = Color(1, 1, 1)
		head_col = Color(1, 1, 1)
	if fighter.state == Fighter.S.KO:
		body_col = Color(0.4, 0.4, 0.4)
		head_col = Color(0.5, 0.5, 0.5)
	var oy := 12.0 if crouch else 0.0
	# 腿
	draw_line(Vector2(-6, 0), Vector2(-8, -20 + oy), body_col.darkened(0.3), 4.0)
	draw_line(Vector2(6, 0), Vector2(8, -20 + oy), body_col.darkened(0.3), 4.0)
	# 身体
	draw_rect(Rect2(-9, -46 + oy, 18, 26), body_col)
	# 头 + 头带
	draw_circle(Vector2(0, -52 + oy), 9.0, head_col)
	draw_rect(Rect2(-9, -56 + oy, 18, 4), body_col.darkened(0.5))
	# 眼睛（朝向侧）
	draw_circle(Vector2(f * 3, -52 + oy), 1.6, Color(0.1, 0.1, 0.1))
	# 手臂：攻击时前伸
	var arm_x := f * 10.0
	if attack_phase == "active":
		arm_x = f * 26.0
	elif attack_phase == "startup":
		arm_x = f * 4.0
	draw_line(Vector2(0, -40 + oy), Vector2(arm_x, -36 + oy), head_col, 4.0)
	if attack_phase == "active":
		draw_circle(Vector2(arm_x, -36 + oy), 4.5, Color(1.0, 1.0, 0.7))
	# 格挡护罩
	if crouch:
		draw_rect(Rect2(f * 6, -50 + oy, 6, 44), Color(0.6, 0.8, 1.0, 0.35))
