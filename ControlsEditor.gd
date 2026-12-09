class_name ControlsEditor
extends Control
## Full-screen "Controls Layout" editor (Main Menu > CONTROLS, Pause menu > CONTROLS LAYOUT).
## Drag a touch button to move it, and use the SIZE slider to make it bigger or smaller (0.70x - 1.50x),
## either for the selected button or for ALL buttons at once. Everything is saved through Global
## (ConfigFile in user://) and applied by GameLevel the next time it builds or refreshes its touch controls.
## Add it as a child of any node; it sizes itself to the visible screen (wide phones included).

signal closed

var _view := Vector2(1280, 720)
var _chrome_rect := Rect2()          # title + size row + buttons (no touch button may sit under it)
var _hud_zone := Rect2()             # where GameLevel puts PAUSE / SOUND
var _drag_id := ""
var _sel_id := "shoot"
var _grab_offset := Vector2.ZERO
var _tex := {}                       # id -> oversampled button texture (drawn scaled, so resizing is instant)
var _size_slider: HSlider
var _size_value: Label
var _all_toggle: CheckButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	_view = Global.get_view_size()
	position = Vector2.ZERO
	size = _view
	var ins := Global.safe_insets()
	_chrome_rect = Rect2((_view.x - 700.0) * 0.5, 8.0, 700.0, 226.0)
	_hud_zone = Rect2(_view.x - ins.y - 282.0, 8.0, 270.0, 70.0)
	for id in Global.TOUCH_ORDER:
		var spec: Dictionary = Global.TOUCH_BUTTONS[id]
		var tex_radius := roundi(float(spec["radius"]) * Global.TOUCH_TEX_OVERSAMPLE)
		_tex[id] = Global.touch_button_texture(tex_radius, spec["color"], false, str(spec["glyph"]))
	_build_chrome()
	_select(_sel_id)


func _build_chrome() -> void:
	var box := VBoxContainer.new()
	box.position = _chrome_rect.position + Vector2(10, 6)
	box.custom_minimum_size = Vector2(_chrome_rect.size.x - 20.0, 0)
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var title := Global.make_label("CONTROLS LAYOUT", 36, Color(1.0, 0.85, 0.2), 8)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var hint := Global.make_label("Drag a button to move it. Pick a button and use SIZE to resize it.", 18, Color(0.85, 0.9, 1.0), 4)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)

	# size row: SIZE [ slider ] 1.00x [ ] ALL
	var size_row := HBoxContainer.new()
	size_row.alignment = BoxContainer.ALIGNMENT_CENTER
	size_row.add_theme_constant_override("separation", 12)
	box.add_child(size_row)
	size_row.add_child(Global.make_label("SIZE", 22, Color(1.0, 0.86, 0.5), 5))
	_size_slider = HSlider.new()
	_size_slider.min_value = Global.TOUCH_SCALE_MIN
	_size_slider.max_value = Global.TOUCH_SCALE_MAX
	_size_slider.step = 0.05
	_size_slider.value = 1.0
	_size_slider.custom_minimum_size = Vector2(330, 36)
	_size_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_size_slider.focus_mode = Control.FOCUS_NONE
	_size_slider.value_changed.connect(_on_size_changed)
	_size_slider.drag_ended.connect(_on_size_drag_ended)
	size_row.add_child(_size_slider)
	_size_value = Global.make_label("1.00x", 22, Color.WHITE, 5)
	_size_value.custom_minimum_size = Vector2(70, 0)
	size_row.add_child(_size_value)
	_all_toggle = CheckButton.new()
	_all_toggle.text = "ALL"
	_all_toggle.focus_mode = Control.FOCUS_NONE
	_all_toggle.add_theme_font_size_override("font_size", 22)
	size_row.add_child(_all_toggle)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var reset := Global.make_button("RESET SIZE & POSITION", Color(0.6, 0.3, 0.15), Vector2(340, 58), 21)
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(_on_reset)
	row.add_child(reset)
	var done := Global.make_button("DONE", Color(0.15, 0.55, 0.25), Vector2(200, 58), 26)
	done.focus_mode = Control.FOCUS_NONE
	done.pressed.connect(close)
	row.add_child(done)


func close() -> void:
	_end_drag()
	Global.save_touch_layout()
	Global.play_sfx("click")
	closed.emit()
	queue_free()


func _on_reset() -> void:
	_drag_id = ""
	Global.reset_touch_layout()
	_select(_sel_id)
	Global.play_sfx("click")
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not is_inside_tree():
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()


# ---------------------------------------------------------------- selection and resizing

func _select(id: String) -> void:
	_sel_id = id
	if _size_slider == null:
		return
	_size_slider.set_value_no_signal(Global.get_touch_scale(id))
	_size_value.text = "%.2fx" % Global.get_touch_scale(id)
	queue_redraw()


func _on_size_changed(value: float) -> void:
	var targets: Array = Global.TOUCH_ORDER if _all_toggle.button_pressed else [_sel_id]
	for id in targets:
		Global.set_touch_scale(id, value, false)
	_size_value.text = "%.2fx" % value
	queue_redraw()


func _on_size_drag_ended(_changed: bool) -> void:
	Global.save_touch_layout()


# ---------------------------------------------------------------- dragging

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_begin_drag(mb.position)
		else:
			_end_drag()
		accept_event()
	elif event is InputEventMouseMotion and not _drag_id.is_empty():
		_move_drag((event as InputEventMouseMotion).position)
		accept_event()


func _begin_drag(point: Vector2) -> void:
	var best := ""
	var best_ratio := 1.2
	for id in Global.TOUCH_ORDER:
		var ratio := Global.get_touch_pos(id).distance_to(point) / Global.touch_radius(id)
		if ratio < best_ratio:
			best_ratio = ratio
			best = id
	if best.is_empty():
		return
	_drag_id = best
	_grab_offset = Global.get_touch_pos(best) - point
	_select(best)


func _move_drag(point: Vector2) -> void:
	if _drag_id.is_empty():
		return
	var target := Global.clamp_touch_pos(_drag_id, point + _grab_offset)
	if _blocked(target, Global.touch_radius(_drag_id)):
		return
	Global.set_touch_pos(_drag_id, target, false)
	queue_redraw()


func _end_drag() -> void:
	if _drag_id.is_empty():
		return
	_drag_id = ""
	Global.save_touch_layout()
	queue_redraw()


## True when a button centred here would sit under the editor's own buttons or the in-game HUD buttons.
func _blocked(center: Vector2, radius: float) -> bool:
	return _chrome_rect.grow(radius * 0.8).has_point(center) or _hud_zone.grow(radius * 0.8).has_point(center)


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.05, 0.08, 0.94))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.8, 0.6, 0.25, 0.5), false, 3.0)
	draw_line(Vector2(0, size.y - 100.0), Vector2(size.x, size.y - 100.0), Color(1, 1, 1, 0.12), 2.0)
	var font := get_theme_default_font()
	draw_rect(_hud_zone, Color(0.25, 0.35, 0.6, 0.3))
	draw_rect(_hud_zone, Color(0.6, 0.7, 1.0, 0.5), false, 2.0)
	draw_string(font, _hud_zone.position + Vector2(0, _hud_zone.size.y * 0.5 + 6.0), "HUD BUTTONS", HORIZONTAL_ALIGNMENT_CENTER, _hud_zone.size.x, 16, Color(1, 1, 1, 0.6))
	for id in Global.TOUCH_ORDER:
		var spec: Dictionary = Global.TOUCH_BUTTONS[id]
		var radius := Global.touch_radius(id)
		var center := Global.get_touch_pos(id)
		var tint := Color(1.35, 1.35, 1.35) if id == _drag_id else Color.WHITE
		draw_texture_rect(_tex[id], Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, tint)
		if _overlaps(id):
			draw_arc(center, radius + 3.0, 0.0, TAU, 40, Color(1.0, 0.25, 0.2, 0.9), 3.0)
		elif id == _sel_id:
			draw_arc(center, radius + 3.0, 0.0, TAU, 40, Color(1.0, 0.9, 0.4, 0.95), 3.0)
		var caption := str(spec["text"])
		if not caption.is_empty():
			var fs := roundi((18.0 if float(spec["radius"]) < 50.0 else 21.0) * Global.get_touch_scale(id))
			var pos := Vector2(center.x - radius, center.y + float(fs) * 0.35)
			draw_string_outline(font, pos, caption, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, fs, 5, Color(0, 0, 0, 0.95))
			draw_string(font, pos, caption, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, fs, Color.WHITE)
		draw_string(font, Vector2(center.x - 60.0, center.y + radius + 18.0), str(spec["label"]), HORIZONTAL_ALIGNMENT_CENTER, 120.0, 14, Color(1, 1, 1, 0.55))


func _overlaps(id: String) -> bool:
	var a := Global.get_touch_pos(id)
	var ra := Global.touch_radius(id)
	for other in Global.TOUCH_ORDER:
		if other == id:
			continue
		if a.distance_to(Global.get_touch_pos(other)) < ra + Global.touch_radius(other) - 4.0:
			return true
	return false
