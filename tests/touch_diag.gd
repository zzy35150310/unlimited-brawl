extends Node2D
func _ready() -> void:
	var bg := ColorRect.new()
	bg.size = Vector2(1280, 720)
	bg.color = Color(0.1, 0.1, 0.18)
	add_child(bg)
	var f := Fighter.new()
	f.setup(GameDB.build_combat_data("laoda", 1, []), 1, 1)
	add_child(f)
	var tc = load("res://scripts/ui/touch_controls.gd").new()
	add_child(tc)
	tc.set_player(f)
	var tree := get_tree()
	tree.create_timer(1.0).timeout.connect(func():
		var img := get_viewport().get_texture().get_image()
		img.save_png("/tmp/shot_touch3.png")
		print("TOUCH_DIAG_DONE")
		tree.quit())
