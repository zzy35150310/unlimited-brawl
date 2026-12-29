extends SceneTree
func _init():
	print("exists_png=", FileAccess.file_exists("res://assets/fighters/laoda/sheet.png"), " ", ResourceLoader.exists("res://assets/fighters/laoda/sheet.png"))
	print("json_str_len=", FileAccess.get_file_as_string("res://assets/fighters/laoda/sheet.json").length())
	var t = load("res://assets/fighters/laoda/sheet.png")
	print("load_tex=", t != null, " ", t.get_size() if t else Vector2.ZERO)
	quit()
