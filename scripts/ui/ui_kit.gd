class_name UIKit
extends RefCounted
## Shared UI look: theme, fonts, colours and helper constructors.

const ACCENT := Color(0.2, 0.86, 1.0)
const TEXT := Color(0.94, 0.96, 0.99)
const MUTED := Color(0.62, 0.68, 0.77)
const PANEL := Color(0.045, 0.06, 0.085, 0.88)
const PANEL_LIGHT := Color(0.09, 0.115, 0.155, 0.92)
const GOLD := Color(1.0, 0.82, 0.3)

static var _theme: Theme = null
static var _font: Font = null
static var _font_bold: Font = null


static func font(bold := false) -> Font:
	if bold:
		if _font_bold == null:
			var fb := SystemFont.new()
			fb.font_names = PackedStringArray(["Montserrat", "Segoe UI", "Roboto", "Arial", "DejaVu Sans", "Sans-Serif"])
			fb.font_weight = 800
			fb.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
			_font_bold = fb
		return _font_bold
	if _font == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Segoe UI", "Roboto", "Arial", "DejaVu Sans", "Sans-Serif"])
		f.font_weight = 500
		_font = f
	return _font


static func box(color: Color, radius := 10, border := 0, border_color := Color.TRANSPARENT, pad := 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = border_color
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	s.anti_aliasing = true
	return s


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font(false)
	t.default_font_size = 20
	# Buttons
	t.set_stylebox("normal", "Button", box(Color(0.1, 0.13, 0.18, 0.92), 8, 1, Color(1, 1, 1, 0.08), 18))
	t.set_stylebox("hover", "Button", box(Color(0.14, 0.2, 0.28, 0.96), 8, 2, ACCENT, 18))
	t.set_stylebox("pressed", "Button", box(Color(0.1, 0.45, 0.6, 0.96), 8, 2, ACCENT, 18))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), 8, 2, Color(ACCENT, 0.5), 18))
	t.set_stylebox("disabled", "Button", box(Color(0.08, 0.09, 0.11, 0.7), 8, 0, Color.TRANSPARENT, 18))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", TEXT)
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.48, 0.52))
	t.set_font("font", "Button", font(true))
	t.set_font_size("font_size", "Button", 20)
	# Labels
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.45))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 2)
	# Panels
	t.set_stylebox("panel", "Panel", box(PANEL, 14, 1, Color(1, 1, 1, 0.07)))
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 14, 1, Color(1, 1, 1, 0.07), 24))
	# Sliders
	var track := box(Color(0.15, 0.18, 0.24), 4, 0, Color.TRANSPARENT, 0)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", track)
	var fill := box(ACCENT, 4, 0, Color.TRANSPARENT, 0)
	fill.content_margin_top = 4
	fill.content_margin_bottom = 4
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_icon("grabber", "HSlider", _circle_tex(22, Color.WHITE))
	t.set_icon("grabber_highlight", "HSlider", _circle_tex(24, ACCENT))
	# Option buttons & popups
	t.set_stylebox("normal", "OptionButton", box(Color(0.1, 0.13, 0.18, 0.95), 8, 1, Color(1, 1, 1, 0.1), 14))
	t.set_stylebox("hover", "OptionButton", box(Color(0.14, 0.2, 0.28, 0.95), 8, 2, ACCENT, 14))
	t.set_stylebox("pressed", "OptionButton", box(Color(0.14, 0.2, 0.28, 0.95), 8, 2, ACCENT, 14))
	t.set_stylebox("focus", "OptionButton", box(Color(0, 0, 0, 0), 8, 1, Color(ACCENT, 0.4), 14))
	t.set_font("font", "OptionButton", font(true))
	t.set_stylebox("panel", "PopupMenu", box(Color(0.07, 0.09, 0.13, 0.98), 8, 1, Color(1, 1, 1, 0.1), 8))
	t.set_stylebox("hover", "PopupMenu", box(Color(0.14, 0.3, 0.42), 6, 0, Color.TRANSPARENT, 8))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_font_size("font_size", "PopupMenu", 18)
	# Check buttons
	t.set_color("font_color", "CheckButton", TEXT)
	t.set_color("font_hover_color", "CheckButton", Color.WHITE)
	t.set_color("font_pressed_color", "CheckButton", TEXT)
	t.set_stylebox("normal", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("hover", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("pressed", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("focus", "CheckButton", StyleBoxEmpty.new())
	# Tabs
	t.set_stylebox("tab_selected", "TabContainer", box(Color(0.12, 0.36, 0.5, 0.95), 8, 0, Color.TRANSPARENT, 20))
	t.set_stylebox("tab_unselected", "TabContainer", box(Color(0.08, 0.1, 0.14, 0.9), 8, 0, Color.TRANSPARENT, 20))
	t.set_stylebox("tab_hovered", "TabContainer", box(Color(0.12, 0.18, 0.26, 0.95), 8, 0, Color.TRANSPARENT, 20))
	t.set_stylebox("panel", "TabContainer", box(Color(0.05, 0.065, 0.09, 0.6), 10, 0, Color.TRANSPARENT, 18))
	t.set_font("font", "TabContainer", font(true))
	t.set_font_size("font_size", "TabContainer", 18)
	t.set_color("font_selected_color", "TabContainer", Color.WHITE)
	t.set_color("font_unselected_color", "TabContainer", MUTED)
	t.set_color("font_hovered_color", "TabContainer", TEXT)
	# Progress bars
	t.set_stylebox("background", "ProgressBar", box(Color(0.1, 0.12, 0.16, 0.85), 5, 0, Color.TRANSPARENT, 0))
	t.set_stylebox("fill", "ProgressBar", box(ACCENT, 5, 0, Color.TRANSPARENT, 0))
	t.set_stylebox("normal", "LineEdit", box(Color(0.08, 0.1, 0.14, 0.95), 8, 1, Color(1, 1, 1, 0.12), 14))
	t.set_stylebox("focus", "LineEdit", box(Color(0.1, 0.13, 0.18, 0.98), 8, 2, ACCENT, 14))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", MUTED)
	t.set_font_size("font_size", "LineEdit", 20)
	t.set_constant("separation", "VBoxContainer", 10)
	t.set_constant("separation", "HBoxContainer", 10)
	# Scrollbars
	t.set_stylebox("scroll", "VScrollBar", box(Color(0.1, 0.12, 0.16, 0.6), 4, 0, Color.TRANSPARENT, 2))
	t.set_stylebox("grabber", "VScrollBar", box(Color(0.3, 0.4, 0.5), 4, 0, Color.TRANSPARENT, 2))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(ACCENT, 4, 0, Color.TRANSPARENT, 2))
	# Confirmation dialogs
	t.set_stylebox("panel", "AcceptDialog", box(Color(0.06, 0.08, 0.11, 0.98), 10, 2, ACCENT, 20))
	t.set_stylebox("embedded_border", "Window", box(Color(0.06, 0.08, 0.11, 0.98), 10, 2, ACCENT, 8))
	t.set_color("title_color", "Window", TEXT)
	_theme = t
	return t


static func _circle_tex(size: int, color: Color) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := (size - 1) / 2.0
	for y in size:
		for x in size:
			var d := Vector2(x - c, y - c).length()
			var a := clampf(c - d + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(color, a))
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- constructors
static func label(text: String, size := 20, color := TEXT, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_override("font", font(true))
	return l


static func button(text: String, callback: Callable = Callable(), min_size := Vector2(0, 52)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_ALL
	if callback.is_valid():
		b.pressed.connect(callback)
	fx(b)
	return b


## Hover / press animations and sounds for any button.
static func fx(btn: BaseButton) -> void:
	btn.mouse_entered.connect(_on_hover.bind(btn, true))
	btn.mouse_exited.connect(_on_hover.bind(btn, false))
	btn.button_down.connect(_on_press.bind(btn, true))
	btn.button_up.connect(_on_press.bind(btn, false))
	btn.pressed.connect(_on_click)
	btn.resized.connect(func() -> void: btn.pivot_offset = btn.size * 0.5)


static func _on_click() -> void:
	Audio.play("click", -4.0)


static func _on_hover(btn: BaseButton, on: bool) -> void:
	if btn.disabled or not btn.is_inside_tree():
		return
	if on:
		Audio.play("hover", -10.0)
	var t := btn.create_tween()
	t.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(btn, "scale", Vector2.ONE * (1.035 if on else 1.0), 0.12)


static func _on_press(btn: BaseButton, down: bool) -> void:
	if not btn.is_inside_tree():
		return
	var t := btn.create_tween()
	t.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(btn, "scale", Vector2.ONE * (0.95 if down else 1.035), 0.09 if down else 0.18)


static func panel(color := PANEL, radius := 14, pad := 24) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(color, radius, 1, Color(1, 1, 1, 0.07), pad))
	return p


static func spacer(h := 10) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


static func format_time(seconds: float) -> String:
	var s := maxi(0, int(ceil(seconds)))
	return "%d:%02d" % [s / 60, s % 60]
