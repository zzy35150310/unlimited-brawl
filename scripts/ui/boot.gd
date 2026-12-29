extends Node
## 启动：直接进主菜单（离线版已去掉登录/账号系统）

func _ready() -> void:
	print("GAME BOOTED: entering main menu (offline, no login)")
	get_tree().change_scene_to_file.call_deferred("res://scenes/main_menu.tscn")
