extends CanvasLayer
## Scenes (autoload "Scenes")
## Smooth fade transitions between scenes with a loading caption.

var _rect: ColorRect
var _label: Label
var _busy := false


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.color = Color(0.02, 0.03, 0.05, 1.0)
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)
	_label = Label.new()
	_label.text = "LOADING"
	_label.set_anchors_preset(Control.PRESET_CENTER)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 28)
	_label.add_theme_color_override("font_color", Color(0.6, 0.85, 1.0))
	_label.position = Vector2(-80, -20)
	_label.size = Vector2(160, 40)
	_rect.add_child(_label)
	_label.visible = false
	# Fade in from black when the game starts.
	_rect.modulate.a = 1.0
	var t := create_tween()
	t.tween_interval(0.15)
	t.tween_property(_rect, "modulate:a", 0.0, 0.6)


func is_busy() -> bool:
	return _busy


func change_scene(path: String) -> void:
	if _busy:
		return
	_busy = true
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	var t := create_tween()
	t.tween_property(_rect, "modulate:a", 1.0, 0.3)
	await t.finished
	_label.visible = true
	await get_tree().process_frame
	get_tree().paused = false
	Engine.time_scale = 1.0
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("Scenes: failed to load " + path)
	# keep the screen black for a few frames: the new scene warms up its shaders
	for i in 6:
		await get_tree().process_frame
	_label.visible = false
	t = create_tween()
	t.tween_property(_rect, "modulate:a", 0.0, 0.45)
	await t.finished
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy = false
