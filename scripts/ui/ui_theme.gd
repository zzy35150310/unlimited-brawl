class_name UITheme
extends RefCounted
## 统一 UI 风格工厂：现代游戏质感 + 网梗综艺味儿
##
## 设计约定：
## - 颜色一律从这里取，别再散落写 Color(...)。
## - 渐变只能用 GradientTexture2D 叠 TextureRect（StyleBoxFlat 不支持渐变）。
## - 不用 shader：网点是运行时生成的小贴图，放射光是 Polygon2D。
## - 新增的纯装饰节点一律 MOUSE_FILTER_IGNORE，不能挡住按钮点击。

const C_BG := Color("#0B0D16")
const C_BG_DEEP := Color("#07080F")
const C_PANEL := Color(0.09, 0.10, 0.16, 0.95)
const C_PANEL_HI := Color(0.14, 0.16, 0.25, 0.96)
const C_GOLD := Color("#FFC94A")
const C_GREEN := Color("#4FD18B")
const C_BLUE := Color("#4FD1E0")
const C_RED := Color("#E24A3B")
const C_PURPLE := Color("#A98BFF")
const C_ACID := Color("#D7F250")
const C_INK := Color("#0A0B12")
const C_TEXT := Color("#F2F0EA")
const C_TEXT_DIM := Color("#8B8FA3")

const INK := Color("#0A0B12")
const INK_2 := Color("#06070C")

# ---------- 字体 ----------

static func display_font() -> Font:
	# 800 字重的系统字体，专供标题/编号，正文仍走 project.godot 的全局字体
	return load("res://assets/fonts/display_font.tres")

static func spaced_font(spacing := 5) -> Font:
	# 给英文副标题加字距，做出“节目片头”的感觉
	var fv := FontVariation.new()
	fv.base_font = display_font()
	fv.spacing_glyph = spacing
	return fv

# ---------- 色块 / 渐变 ----------

static func gradient_texture(top: Color, bottom: Color, height := 64) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([top, bottom])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 1
	gt.height = height
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	return gt

static func horizontal_gradient(left: Color, right: Color, width := 256) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([left, right])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = width
	gt.height = 1
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	return gt

static func radial_texture(inner: Color, outer: Color, size := 512) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	g.colors = PackedColorArray([inner, inner, outer])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = size
	gt.height = size
	return gt

static func gradient_rect(parent: Node, top: Color, bottom: Color, x: float, y: float,
		w: float, h: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = gradient_texture(top, bottom)
	tr.position = Vector2(x, y)
	tr.size = Vector2(w, h)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)
	return tr

# ---------- 按钮 ----------

static func button_style_gradient(top: Color, bottom: Color, border: Color, radius := 14,
		pad_left := 20) -> StyleBoxFlat:
	# 名字保留（旧调用多），现在做成“上面亮、下面暗”的实心块，
	# 真正的渐变由 sheen() 叠一层竖向高光补足。
	var sb := StyleBoxFlat.new()
	sb.bg_color = top
	sb.border_color = border
	sb.border_width_top = 2
	sb.border_width_bottom = 3
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_left
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 12
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	return sb

static func style_button(b: Button, base: Color, border: Color, pad_left := 20) -> void:
	var hover := base.lightened(0.12)
	var press := base.darkened(0.18)
	b.add_theme_stylebox_override("normal", button_style_gradient(base, base.darkened(0.18), border, 14, pad_left))
	b.add_theme_stylebox_override("hover", button_style_gradient(hover, hover.darkened(0.1), border.lightened(0.25), 14, pad_left))
	b.add_theme_stylebox_override("pressed", button_style_gradient(press, press.darkened(0.12), border, 14, pad_left))
	b.add_theme_stylebox_override("focus", button_style_gradient(base, base.darkened(0.18), C_GOLD, 14, pad_left))
	b.add_theme_stylebox_override("disabled", button_style_gradient(base.darkened(0.35),
			base.darkened(0.45), Color(1, 1, 1, 0.08), 14, pad_left))
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(0.88, 0.88, 0.92))
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
	b.add_theme_font_size_override("font_size", 20)
	# 顶部高光：视觉上把纯色块变成渐变块
	sheen(b, 0.13)

static func node_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := button_style_gradient(bg, bg.darkened(0.15), border, 46)
	sb.set_border_width_all(3)
	return sb

## 给按钮/面板叠一层“上白下黑”的竖向渐变，纯色块立刻有体积感。
static func sheen(ctrl: Control, alpha := 0.10) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.28, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, alpha),
		Color(1, 1, 1, 0.0),
		Color(0, 0, 0, alpha * 0.8),
	])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 1
	gt.height = 64
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	var tr := TextureRect.new()
	tr.texture = gt
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.offset_left = 2
	tr.offset_top = 2
	tr.offset_right = -2
	tr.offset_bottom = -2
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ctrl.add_child(tr)
	return tr

# ---------- 标题 ----------

static func title_label(text: String, size: int, color: Color, outline := INK,
		outline_w := 10) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", display_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", outline)
	l.add_theme_constant_override("outline_size", outline_w)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", maxi(2, outline_w / 3))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func glow_title(text: String, size: int, color: Color) -> Node2D:
	# 保留旧名字：三层错位标题，最底层是暗描边，最上层是亮色
	var holder := Node2D.new()
	var back := title_label(text, size, C_INK, C_INK, 16)
	back.position = Vector2(0, 3)
	holder.add_child(back)
	var mid := title_label(text, size, color.darkened(0.35), color.darkened(0.2), 10)
	holder.add_child(mid)
	var front := title_label(text, size, color, INK, 8)
	holder.add_child(front)
	return holder

## 旋转贴纸：“梗王争霸”“v1.8 宠物版”这类小标签。
static func sticker(text: String, bg: Color, angle := -0.08, font_size := 15) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(3)
	sb.set_border_width_all(2)
	sb.border_color = Color(1, 1, 1, 0.6)
	sb.skew = Vector2(0.16, 0)
	p.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", display_font())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.rotation = angle
	p.size = Vector2(maxf(72.0, text.length() * font_size + 26.0), font_size + 19.0)
	p.pivot_offset = p.size / 2.0
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

## 角色气泡台词：白纸 + 深描边 + 左下角小尾巴。
static func bubble(text: String, width := 250) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.98, 0.96, 0.89, 0.97)
	sb.border_color = INK
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(3, 4)
	p.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", INK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.offset_left = 10
	l.offset_right = -10
	p.custom_minimum_size = Vector2(width, 58)
	p.size = Vector2(width, 58)
	# 尾巴
	var tail := Polygon2D.new()
	tail.polygon = PackedVector2Array([
		Vector2(26, 54), Vector2(58, 54), Vector2(34, 76),
	])
	tail.color = Color(0.98, 0.96, 0.89, 0.97)
	tail.position = Vector2(0, 0)
	p.add_child(tail)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

# ---------- 面板 ----------

static func panel_style(bg := C_PANEL) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(1, 1, 1, 0.13)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(16)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 6)
	return sb

## 面板卡片：深色底 + 顶部金线 + 高光渐变。
static func panel_card(parent: Node, rect: Rect2, accent := C_GOLD) -> Panel:
	var p := Panel.new()
	p.position = rect.position
	p.size = rect.size
	p.add_theme_stylebox_override("panel", panel_style())
	parent.add_child(p)
	var line := ColorRect.new()
	line.color = accent
	line.position = Vector2(18, 0)
	line.size = Vector2(maxf(0.0, rect.size.x - 36.0), 3)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(line)
	sheen(p, 0.09)
	return p

# ---------- 背景 ----------

static func vignette(parent: Node, strength := 0.55) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = radial_texture(Color(0, 0, 0, 0), Color(0, 0, 0, strength), 512)
	tr.size = Vector2(1280, 720)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)
	return tr

## 半调网点：运行时画一个 12×12 的圆点贴图再平铺，零素材。
static func halftone(parent: Node, color := Color(1, 1, 1, 0.045)) -> TextureRect:
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 12:
		for x in 12:
			var d := Vector2(x - 5.5, y - 5.5).length()
			if d <= 2.4:
				var a: float = clampf(1.0 - d / 2.4, 0.0, 1.0)
				img.set_pixel(x, y, Color(color.r, color.g, color.b, color.a * a))
	var tex := ImageTexture.create_from_image(img)
	var tr := TextureRect.new()
	tr.texture = tex
	tr.size = Vector2(1280, 720)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_TILE
	tr.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)
	return tr

## 综艺舞台放射光：14 个细长三角，不用 shader。
static func rays(parent: Node, center: Vector2, length := 620.0,
		color := Color(1, 0.85, 0.45, 0.075), count := 14) -> Node2D:
	var holder := Node2D.new()
	holder.position = center
	for i in count:
		var a0 := TAU * float(i) / float(count)
		var spread := 0.055
		var poly := Polygon2D.new()
		poly.polygon = PackedVector2Array([
			Vector2.ZERO,
			Vector2(cos(a0 - spread), sin(a0 - spread)) * length,
			Vector2(cos(a0 + spread), sin(a0 + spread)) * length,
		])
		var c := color
		c.a = color.a * (1.0 if i % 2 == 0 else 0.45)
		poly.color = c
		holder.add_child(poly)
	parent.add_child(holder)
	return holder

## 统一背景：
##   art=true  —— 用竞技场照片做底（主菜单/登录），保留庙会的彩色热闹感；
##   art=false —— 深色竖向渐变 + 网点（其余功能界面）。
static func screen_bg(parent: Node, art := false, top := Color("#141A2E"),
		bottom := C_BG_DEEP) -> void:
	var base := ColorRect.new()
	base.size = Vector2(1280, 720)
	base.color = bottom
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(base)

	if art and ResourceLoader.exists("res://assets/bg/arena_bg.jpg"):
		var tex := TextureRect.new()
		tex.texture = load("res://assets/bg/arena_bg.jpg")
		tex.size = Vector2(1280, 720)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_SCALE
		tex.modulate = Color(0.62, 0.62, 0.68)
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(tex)
		# 左深右浅：左边压暗放文字，右边保留庙会颜色
		var shade := TextureRect.new()
		shade.texture = horizontal_gradient(
			Color(0.03, 0.04, 0.08, 0.96), Color(0.03, 0.04, 0.08, 0.28))
		shade.size = Vector2(1280, 720)
		shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shade.stretch_mode = TextureRect.STRETCH_SCALE
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(shade)
	else:
		var grad := TextureRect.new()
		grad.texture = gradient_texture(top, bottom)
		grad.size = Vector2(1280, 720)
		grad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		grad.stretch_mode = TextureRect.STRETCH_SCALE
		grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(grad)

	halftone(parent)
	vignette(parent, 0.6)

# ---------- 其它控件 ----------

static func style_line_edit(le: LineEdit) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.05, 0.06, 0.10, 0.92)
	normal.border_color = Color(1, 1, 1, 0.14)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(10)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	var focus := normal.duplicate()
	focus.border_color = C_GOLD
	focus.bg_color = Color(0.07, 0.08, 0.13, 0.96)
	le.add_theme_stylebox_override("normal", normal)
	le.add_theme_stylebox_override("focus", focus)
	le.add_theme_color_override("font_color", C_TEXT)
	le.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.28))
	le.add_theme_color_override("caret_color", C_GOLD)
	le.add_theme_font_size_override("font_size", 18)

static func hover_lift(btn: Control, amount := 1.04) -> void:
	# 只做缩放，不碰 position —— VBox/手动布局都不会被破坏
	btn.pivot_offset = btn.size / 2.0
	btn.mouse_entered.connect(func():
		var tw := btn.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(btn, "scale", Vector2(amount, amount), 0.10))
	btn.mouse_exited.connect(func():
		var tw := btn.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(btn, "scale", Vector2.ONE, 0.10))

# ---------- 旧接口 ----------

static func starfield(parent: Node, count := 50) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261010
	for i in count:
		var s := ColorRect.new()
		var sz := 2 + int(rng.randf() * 3)
		s.size = Vector2(sz, sz)
		s.position = Vector2(rng.randf() * 1280, rng.randf() * 720)
		s.color = Color(0.8, 0.85, 1.0, 0.1 + rng.randf() * 0.3)
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(s)
		var tw := s.create_tween().set_loops()
		tw.tween_property(s, "color:a", 0.05, rng.randf_range(1.0, 2.5))
		tw.tween_property(s, "color:a", s.color.a, rng.randf_range(1.0, 2.5))

static func gradient_bg(parent: Node, top: Color, bottom: Color) -> void:
	# 旧实现是 20 条 ColorRect；现在一张渐变压缩成一层，效果一样但节点少 19 个
	var tr := TextureRect.new()
	tr.texture = gradient_texture(top, bottom)
	tr.size = Vector2(1280, 720)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)
