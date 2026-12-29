extends Node2D
## 简单圆形绘制（背景月亮/光圈用）

var radius: float = 20.0
var color: Color = Color.WHITE

func _draw() -> void:
	draw_circle(Vector2.ZERO, radius, color)
	draw_circle(Vector2.ZERO, radius * 1.4, Color(color, 0.25))
