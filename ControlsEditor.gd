class_name ControlsEditor
extends Control
## Full-screen "Controls Layout" editor. Drag any touch button to a new spot; positions are clamped to the
## screen, saved through Global (ConfigFile in user://) and used by GameLevel the next time it builds
## or refreshes its touch controls. Used from the Main Menu and from the Pause menu.
## Add it as a child of any node (Control or CanvasLayer); it sizes itself to Global.VIEW_SIZE.

signal closed

## Screen areas the player may not drop a button on (HUD buttons in GameLevel).
const HUD_ZONES := [Rect2(1000, 8, 262, 70)]

var _chrome_rect := Rect2(330, 8, 620, 172)    # title + RESET / DONE buttons
var _drag_id := ""
var _grab_offset := Vector2.ZERO
var _tex_normal := {}
var _tex_pressed := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	position = Vector2.ZERO
	size = Global.VIEW_SIZE
	for id in Global.TOUCH_ORDER:
		var spec: Dictionary = Global.TOUCH_BUTTONS[id]
		_tex_normal[id] = Global.touch_button_texture(int(spec["radius"]), spec["color"], false, str(spec["glyph"]))
		_tex_pressed[id] = Global.touch_button_texture(int(spec["radius"]), spec["color"], true, str(spec["glyph"]))
	_build_chrome()


func _build_chrome() -> void:
	var box := VBoxContainer.new()
	box.position = _chrome_rect.position + Vector2(10, 6)
	box.custom_minimum_size = Vector2(_chrome_rect.size.x - 20.0, 0)
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var title := Global.make_label("CONTROLS LAYOUT", 36, Color(1.0, 0.85, 0.2), 8)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var hint := Global.make_label("Drag any button to move it. Changes are saved automatically.", 18, Color(0.85, 0.9, 1.0), 4)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var reset := Global.make_button("RESET TO DEFAULT", Color(0.6, 0.3, 0.15), Vector2(280, 58), 22)
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(_on_reset)
	row.add_child(reset)
	var done := Global.make_button("DONE", Color(0.15, 0.55, 0.25), Vector2(200, 58), 26)
	done.focus_mode = Control.FOCUS_NONE
	done.pressed.connect(close)
	row.add_child(done)


func close() -> void:
	_end_drag()
	Global.play_sfx("click")
	closed.emit()
	queue_free()


func _on_reset() -> void:
	_drag_id = ""
	Global.reset_touch_layout()
	Global.play_sfx("click")
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not is_inside_tree():
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()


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
		var radius := float(Global.TOUCH_BUTTONS[id]["radius"])
		var ratio := Global.get_touch_pos(id).distance_to(point) / radius
		if ratio < best_ratio:
			best_ratio = ratio
			best = id
	if best.is_empty():
		return
	_drag_id = best
	_grab_offset = Global.get_touch_pos(best) - point
	queue_redraw()


func _move_drag(point: Vector2) -> void:
	if _drag_id.is_empty():
		return
	var radius := float(Global.TOUCH_BUTTONS[_drag_id]["radius"])
	var target := Global.clamp_touch_pos(_drag_id, point + _grab_offset)
	if _blocked(target, radius):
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
	if _chrome_rect.grow(radius * 0.8).has_point(center):
		return true
	for zone in HUD_ZONES:
		var rect: Rect2 = zone
		if rect.grow(radius * 0.8).has_point(center):
			return true
	return false


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.05, 0.08, 0.94))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.8, 0.6, 0.25, 0.5), false, 3.0)
	draw_line(Vector2(0, 620), Vector2(size.x, 620), Color(1, 1, 1, 0.12), 2.0)
	var font := get_theme_default_font()
	for zone in HUD_ZONES:
		var rect: Rect2 = zone
		draw_rect(rect, Color(0.25, 0.35, 0.6, 0.3))
		draw_rect(rect, Color(0.6, 0.7, 1.0, 0.5), false, 2.0)
		draw_string(font, rect.position + Vector2(0, rect.size.y * 0.5 + 6.0), "HUD BUTTONS", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 16, Color(1, 1, 1, 0.6))
	for id in Global.TOUCH_ORDER:
		var spec: Dictionary = Global.TOUCH_BUTTONS[id]
		var radius := float(spec["radius"])
		var center := Global.get_touch_pos(id)
		var tex: Texture2D = _tex_pressed[id] if id == _drag_id else _tex_normal[id]
		draw_texture(tex, center - Vector2(radius, radius))
		var overlapping := _overlaps(id)
		if overlapping:
			draw_arc(center, radius + 3.0, 0.0, TAU, 40, Color(1.0, 0.25, 0.2, 0.9), 3.0)
		elif id == _drag_id:
			draw_arc(center, radius + 3.0, 0.0, TAU, 40, Color(1.0, 0.9, 0.4, 0.9), 3.0)
		var caption := str(spec["text"])
		if not caption.is_empty():
			var fs := 18 if radius < 50.0 else 21
			var pos := Vector2(center.x - radius, center.y + float(fs) * 0.35)
			draw_string_outline(font, pos, caption, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, fs, 5, Color(0, 0, 0, 0.95))
			draw_string(font, pos, caption, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, fs, Color.WHITE)
		draw_string(font, Vector2(center.x - 60.0, center.y + radius + 18.0), str(spec["label"]), HORIZONTAL_ALIGNMENT_CENTER, 120.0, 14, Color(1, 1, 1, 0.55))


func _overlaps(id: String) -> bool:
	var a := Global.get_touch_pos(id)
	var ra := float(Global.TOUCH_BUTTONS[id]["radius"])
	for other in Global.TOUCH_ORDER:
		if other == id:
			continue
		var rb := float(Global.TOUCH_BUTTONS[other]["radius"])
		if a.distance_to(Global.get_touch_pos(other)) < ra + rb - 4.0:
			return true
	return false
