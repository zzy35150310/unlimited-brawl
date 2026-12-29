extends Node
## 设置页「支持作者」入口验证
##
## 说明：headless 下 viewport.push_input 送不进鼠标事件（实测无效），所以这里用
##   (1) 按钮自身 pressed 信号 —— 走真实信号连线，而不是直接调内部函数；
##   (2) 几何遮挡断言 —— 断言入口按钮没有被支持面板盖住。
## 第 (2) 条是上一版遗漏的：面板盖住入口时，「再点一次收起」在真实 UI 里点不到，
## 而直接调函数的测试会给出假的 PASS。
## 运行：godot --headless --path . res://tests/support_check.tscn

var fails := 0
var mm: Node = null

func _ready() -> void:
	print("SUPPORT CHECK: start")
	mm = load("res://scenes/main_menu.tscn").instantiate()
	add_child(mm)
	await get_tree().process_frame
	await _check()
	await _finish()

func _finish() -> void:
	if fails == 0:
		print("SUPPORT CHECK: ALL PASS")
	else:
		print("SUPPORT CHECK: %d FAIL" % fails)
	# 收尾：停掉音效播放，否则退出时会因 AudioStreamPlaybackWAV 未释放刷泄漏噪音
	Sfx.stop_all()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit(0 if fails == 0 else 1)

# ---------- 工具 ----------

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	fails += 1

## 派发按钮自身的 pressed 信号（等价于被点击后的回调路径）
func _press(btn: Button) -> void:
	btn.pressed.emit()
	await get_tree().process_frame

func _find_btn(root: Node, text: String) -> Button:
	if root == null:
		return null
	for c in root.get_children():
		if c is Button and (c as Button).text == text:
			return c
		var r := _find_btn(c, text)
		if r != null:
			return r
	return null

func _find_node_named(root: Node, n: String) -> Node:
	for c in root.get_children():
		if c.name == n:
			return c
		var r := _find_node_named(c, n)
		if r != null:
			return r
	return null

func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png("user://" + name)
		print("SHOT: " + name)

func _sp() -> Panel:
	var sp = mm.get("_settings_panel")
	if sp == null or not is_instance_valid(sp):
		return null
	return sp

func _panel() -> Panel:
	var sp := _sp()
	if sp == null:
		return null
	var p = sp.get_node_or_null("SupportPanel")
	return p if is_instance_valid(p) else null

# ---------- 主流程 ----------

func _check() -> void:
	var consts: Dictionary = mm.get_script().get_script_constant_map()
	var url: String = str(consts.get("SUPPORT_AFDIAN_URL", ""))
	var qr_path: String = str(consts.get("SUPPORT_ALIPAY_QR", ""))

	# 1) 打开设置
	var set_btn := _find_btn(mm.get("_root_box"), "设置")
	if set_btn == null:
		_fail("主菜单里找不到「设置」按钮"); return
	await _press(set_btn)
	if _sp() == null:
		_fail("点「设置」后面板没打开"); return
	print("step1: 打开设置面板 OK")

	# 2) 入口按钮存在
	var entry := _find_btn(_sp(), "支持作者")
	if entry == null:
		_fail("设置里找不到「支持作者」按钮"); return
	print("step2: 找到「支持作者」入口 OK")

	# 3) 与「关于」不重叠
	var about := _find_btn(_sp(), "关于")
	if about == null:
		_fail("「关于」按钮没了")
	elif entry.get_global_rect().intersects(about.get_global_rect()):
		_fail("「支持作者」和「关于」重叠了")
	else:
		print("step3: 入口与「关于」不重叠 OK")

	# 4) 点入口 -> 打开支持面板
	await _press(entry)
	var panel := _panel()
	if panel == null:
		_fail("点入口后支持面板没打开"); return
	print("step4: 点入口 -> 支持面板打开 OK")

	# 5) 【上一版漏掉的关键断言】入口不能被面板盖住
	var er: Rect2 = entry.get_global_rect()
	var pr: Rect2 = panel.get_global_rect()
	if er.intersects(pr):
		_fail("支持面板盖住了入口按钮，入口将无法再被点击。重叠区=%s，入口=%s，面板=%s"
			% [str(er.intersection(pr)), str(er), str(pr)])
	elif pr.has_point(er.get_center()):
		_fail("入口按钮中心点落在面板内，点击会被面板吃掉")
	else:
		print("step5: 入口未被面板遮挡 OK（入口 %s / 面板 %s）" % [str(er), str(pr)])

	# 5b) 「邮箱」入口同样不能被支持面板挡住（否则切不回邮箱面板）
	var mail_entry := _find_btn(_sp(), "邮箱")
	if mail_entry != null and mail_entry.get_global_rect().intersects(pr):
		_fail("支持面板挡住了「邮箱」入口")
	else:
		print("step5b: 邮箱入口也没被遮挡 OK")

	# 6) 面板不越界
	print("step6: 面板范围 %.0f,%.0f-%.0f,%.0f" % [pr.position.x, pr.position.y, pr.end.x, pr.end.y])
	if pr.position.x < 0.0 or pr.position.y < 0.0 or pr.end.x > 1280.0 or pr.end.y > 720.0:
		_fail("支持面板超出 1280x720")

	# 7) 收款码区域
	var has_img := _find_node_named(panel, "QRCode") != null
	var has_ph := _find_node_named(panel, "QRPlaceholder") != null
	print("step7: 收款码区域 = %s（图存在=%s）" % [
		"已显示图片" if has_img else ("占位提示" if has_ph else "完全没有"),
		str(ResourceLoader.exists(qr_path))])
	if not has_img and not has_ph:
		_fail("收款码区域完全没有")
	if ResourceLoader.exists(qr_path) and not has_img:
		_fail("图存在却没显示")

	# 8) 按钮 + 链接
	if _find_btn(panel, "爱发电") == null:
		_fail("缺「爱发电」按钮")
	if _find_btn(panel, "复制链接") == null:
		_fail("缺「复制链接」按钮")
	print("step8: 爱发电 / 复制链接 按钮 OK，链接 = %s" % url)
	if not (url.begins_with("http://") or url.begins_with("https://")):
		_fail("爱发电链接不是网址")

	await get_tree().process_frame
	_shot("shot_support_panel.png")

	# 9) 再点一次入口 -> 必须收起（这一条上一版点不到）
	await _press(entry)
	await get_tree().process_frame
	if _panel() != null:
		_fail("再点一次入口没有收起")
	else:
		print("step9: 再点一次入口 -> 收起 OK")

	# 10) 面板内「关闭」按钮也能关
	await _press(entry)
	var panel2 := _panel()
	if panel2 == null:
		_fail("第二次打开面板失败")
	else:
		var close_btn := _find_btn(panel2, "关闭")
		if close_btn == null:
			_fail("支持面板里没有「关闭」按钮")
		else:
			await _press(close_btn)
			await get_tree().process_frame
			if _panel() != null:
				_fail("点「关闭」按钮没关掉")
			else:
				print("step10: 面板内「关闭」按钮可关 OK")

	# 11) 关设置面板
	await _press(_find_btn(mm.get("_root_box"), "设置"))
	await get_tree().process_frame
	if _sp() != null:
		_fail("再点「设置」没有关闭设置面板")
	else:
		print("step11: 关设置面板 OK")
