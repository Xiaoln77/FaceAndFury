extends Node2D
## Main level controller: parallax background, ground, camera + screen-shake, wave spawner,
## HUD, mobile touch controls, pickups and the end-of-mission panels. Everything is built in code.

const LEVEL_W := 6200.0
const GROUND_Y := 620.0
var VIEW := Vector2(1280, 720)      # visible screen: wider than 1280 on 20:9 / 21:9 phones (set in _ready)
const BOSS_TRIGGER_X := 5250.0
const HORIZON := 640   # y where the far background layers meet the ground
const SOLDIER := Enemy.Type.SOLDIER
const THROWER := Enemy.Type.THROWER

const PLATFORM_H := 135.0    # walking surface of the one-way catwalks, above the ground
const SOLID_H := 42.0        # solid part of every obstacle: low enough for enemies to hop onto
## [centre x, width, style]
const PLATFORMS := [
	[900.0, 250, "catwalk"], [1950.0, 240, "balcony"], [2850.0, 260, "catwalk"],
	[3750.0, 230, "balcony"], [4520.0, 250, "catwalk"],
]
## [kind, centre x]. Keep x below 5500 so nothing blocks the Boss Tank.
const OBSTACLES := [
	["sandbags", 430.0], ["car", 1250.0], ["jeep", 2400.0],
	["truck", 3380.0], ["bunker", 4140.0], ["apc", 4960.0],
]
## Per kind: image size, solid x-range (SOLID_H tall) and one-way roofs [x0, x1, height].
const OBSTACLE_SPECS := {
	"sandbags": {"w": 110, "h": 60, "solid": [4, 106], "roofs": []},
	"car": {"w": 170, "h": 84, "solid": [4, 166], "roofs": [[50, 124, 84]]},
	"jeep": {"w": 150, "h": 92, "solid": [4, 146], "roofs": [[48, 122, 92]]},
	"truck": {"w": 224, "h": 108, "solid": [4, 220], "roofs": [[6, 140, 108], [150, 204, 88]]},
	"bunker": {"w": 140, "h": 80, "solid": [4, 90], "roofs": [[90, 136, 80]]},
	"apc": {"w": 204, "h": 100, "solid": [6, 198], "roofs": [[44, 160, 96]]},
}

var world: Node2D
var camera: Camera2D
var player: Player
var boss: Enemy = null

var hud: CanvasLayer
var touch: CanvasLayer
var score_label: Label
var kills_label: Label
var best_label: Label
var slot_boxes: Array[ColorRect] = []
var slot_labels: Array[Label] = []     # ammo text of each weapon slot
var slot_icons: Array[TextureRect] = []   # gun picture of each weapon slot
var slot_marks: Array[ColorRect] = []     # gold underline of the active slot
var grenade_label: Label
var stage_label: Label
var boss_name_label: Label
var buff_labels: Dictionary = {}
var _fade: ColorRect
var hp_text: Label
var msg_label: Label
var hp_fill: ColorRect
var pause_layer: CanvasLayer
var hud_mute_btn: Button
var pause_mute_btn: Button
var _pause_panel: Control            # centred pause buttons (hidden while the layout editor is open)
var _touch_nodes := {}               # touch button id -> TouchScreenButton
var _controls_editor: ControlsEditor
var return_label: Label
var boss_box: Control
var boss_fill: ColorRect

var shake := 0.0
var cam_min_x := 0.0
var cam_max_x := LEVEL_W - 640.0
var wave_idx := 0
var ambient_t := 6.0
var boss_started := false
var built := false              # every part of the level exists (loading-screen steps finished)
var play_started := false       # the loading screen is gone and the world is running
var _pickup_cache := {}         # textures are built once per kind
var boss_down := false          # set the moment the boss starts its death sequence
var state := "play"
var _msg_tween: Tween
var run_best := 0              # personal record at the start of this run (the number to beat)
var _record_announced := false
var _return_left := 8

var waves: Array = []
var _solid_spans: Array[Vector3] = []   # (left, right, height) of solid obstacle parts


func _ready() -> void:
	Global.level = self
	add_to_group("level")
	# The level node keeps running while paused (so the pause menu works);
	# only the world and the touch controls actually freeze.
	process_mode = Node.PROCESS_MODE_ALWAYS
	VIEW = Global.get_view_size()
	cam_max_x = LEVEL_W - VIEW.x * 0.5
	run_best = Global.personal_best(Global.player_name)
	world = Node2D.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_DISABLED      # frozen until the loading screen is gone
	add_child(world)
	# Build in steps, one per frame, so the loading screen can show real progress.
	var steps := [
		[0.04, "BUILDING SKYLINE", _build_background],
		[0.40, "LAYING GROUND AND CATWALKS", _build_ground],
		[0.55, "SETTING UP CAMERA", _build_camera],
		[0.62, "DEPLOYING PILOT", _spawn_player],
		[0.70, "POWERING UP HUD", _build_hud],
		[0.80, "WIRING TOUCH CONTROLS", _build_touch_controls],
		[0.87, "PREPARING PAUSE MENU", _build_pause_menu],
		[0.93, "SCOUTING ENEMY POSITIONS", _build_enemies],
	]
	for step in steps:
		Global.loading_step(float(step[0]), str(step[1]))
		await get_tree().process_frame
		if not is_inside_tree() or Global.level != self:
			return
		(step[2] as Callable).call()
	finish_loading()


func _build_enemies() -> void:
	_build_waves()
	_apply_difficulty_to_waves()
	_place_crates()


## Marks the level as built. Gameplay starts when the loading screen has faded out
## (or at once when the level runs without one). Also used by Global as a fail-safe after a timeout.
func finish_loading() -> void:
	if built:
		return
	built = true
	Global.loading_finished()
	if Global.is_transitioning():
		Global.screen_revealed.connect(_begin_play, CONNECT_ONE_SHOT)
	else:
		_begin_play()


func _begin_play() -> void:
	if play_started or not is_inside_tree():
		return
	play_started = true
	if is_instance_valid(world):
		world.process_mode = Node.PROCESS_MODE_PAUSABLE
	ambient_t = Global.diff_value("ambient_interval") - 1.0
	_show_message("STAGE 1" if Global.is_endless() else "MISSION START!  -  %s" % Global.difficulty_name(), 2.0)
	Global.play_sfx("alarm")


func _exit_tree() -> void:
	if Global.level == self:
		Global.level = null


func _unhandled_input(event: InputEvent) -> void:
	if not play_started:
		return
	if is_instance_valid(_controls_editor):
		return      # the layout editor handles its own close keys
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		_toggle_pause()
	elif event.is_action_pressed("mute"):
		_toggle_mute()


## Auto-pause when the app goes to the background (mobile) or the window loses focus.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if is_inside_tree() and play_started and state == "play" and pause_layer != null and not get_tree().paused:
			_toggle_pause()


# ---------------------------------------------------------------- camera helpers (used by other scripts)

func camera_left() -> float:
	return camera.position.x - VIEW.x * 0.5


func camera_right() -> float:
	return camera.position.x + VIEW.x * 0.5


func is_on_screen(x: float, margin: float = 0.0) -> bool:
	return x > camera_left() - margin and x < camera_right() + margin


func add_shake(amount: float) -> void:
	shake = minf(shake + amount, 22.0)


# ---------------------------------------------------------------- spawning API

func spawn_projectile(kind: int, pos: Vector2, dir: Vector2) -> Projectile:
	var p := Projectile.new()
	p.setup(kind, pos, dir)
	world.add_child.call_deferred(p)
	return p


func spawn_enemy(t: int, x: float) -> Enemy:
	# stand on top of an obstacle instead of spawning inside it
	var e := Enemy.create(t, Vector2(x, GROUND_Y - 2.0 - _solid_height_at(x, 18.0)))
	world.add_child(e)
	return e


func spawn_popup(text: String, pos: Vector2, color: Color) -> void:
	var l := Global.make_label(text, 22, color, 5)
	l.position = pos - Vector2(20, 0)
	l.z_index = 100
	world.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", pos.y - 55.0, 0.8)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.3)
	tw.tween_callback(l.queue_free)


func spawn_pickup(kind: String, pos: Vector2) -> void:
	var a := Area2D.new()
	a.collision_layer = 0
	a.collision_mask = 2
	a.position = pos
	a.z_index = 3
	a.add_to_group("pickups")
	if kind == "health":
		kind = "kwekkwek"   # legacy name
	var cs := CollisionShape2D.new()
	var sh := CircleShape2D.new()
	sh.radius = 26.0
	cs.shape = sh
	a.add_child(cs)
	var accent := _pickup_accent(kind)
	var glow := Sprite2D.new()
	glow.texture = _pickup_texture("glow")
	glow.modulate = Color(accent, 0.7)
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add_mat
	glow.z_index = -1
	a.add_child(glow)
	var frame := Sprite2D.new()
	frame.texture = _pickup_texture("frame_" + kind)
	a.add_child(frame)
	var icon := Sprite2D.new()
	icon.texture = _pickup_texture("icon_" + kind)
	icon.rotation = -0.45 if kind == "rocket" else 0.0
	a.add_child(icon)
	var tag := Global.make_label(_pickup_name(kind), 15, accent.lightened(0.5), 4)
	tag.size = Vector2(120, 20)
	tag.position = Vector2(-60, -50)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	a.add_child(tag)
	a.set_meta("glow", glow)
	a.body_entered.connect(func(body: Node) -> void:
		if body is Player and not body.dead and is_instance_valid(a) and not a.is_queued_for_deletion():
			body.pickup(kind)
			a.queue_free())
	world.add_child.call_deferred(a)
	_start_pickup_anim.call_deferred(a)
	var expiry := Timer.new()
	expiry.wait_time = 25.0
	expiry.one_shot = true
	expiry.autostart = true
	expiry.timeout.connect(a.queue_free)
	a.add_child(expiry)


func _start_pickup_anim(a: Area2D) -> void:
	if not is_instance_valid(a) or not a.is_inside_tree():
		return
	var tw := a.create_tween().set_loops()
	tw.tween_property(a, "position:y", a.position.y - 6.0, 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_property(a, "position:y", a.position.y + 6.0, 0.5).set_trans(Tween.TRANS_SINE)
	var glow := a.get_meta("glow", null) as Sprite2D
	if is_instance_valid(glow):
		var pulse := glow.create_tween().set_loops()
		pulse.tween_property(glow, "modulate:a", 0.35, 0.6).set_trans(Tween.TRANS_SINE)
		pulse.tween_property(glow, "modulate:a", 0.9, 0.6).set_trans(Tween.TRANS_SINE)


# ---------------------------------------------------------------- pickup art

func _pickup_name(kind: String) -> String:
	var names := {"kwekkwek": "KWEK-KWEK", "fishball": "FISHBALL", "kikiam": "KIKIAM", "spicy": "SPICY!",
		"hmg": "HMG", "rocket": "ROCKET", "grenade": "GRENADES"}
	return names.get(kind, "")


func _pickup_accent(kind: String) -> Color:
	if kind == "hmg":
		return Color(0.55, 0.7, 0.95)
	if kind == "kwekkwek":
		return Color(1.0, 0.62, 0.1)
	if kind == "fishball":
		return Color(0.95, 0.8, 0.35)
	if kind == "kikiam":
		return Color(0.78, 0.5, 0.26)
	if kind == "spicy":
		return Color(1.0, 0.35, 0.1)
	if kind == "rocket":
		return Color(0.9, 0.3, 0.2)
	if kind == "grenade":
		return Color(0.35, 0.75, 0.3)
	return Color(0.95, 0.3, 0.4)


## Cached texture by name: "glow", "frame_<kind>" or "icon_<kind>".
func _pickup_texture(key: String) -> ImageTexture:
	if _pickup_cache.has(key):
		return _pickup_cache[key]
	var tex: ImageTexture
	if key == "glow":
		var halo := Image.create_empty(96, 96, false, Image.FORMAT_RGBA8)
		_blob(halo, 48.0, 48.0, 46.0, 46.0, Color(1, 1, 1, 0.9), true)
		tex = ImageTexture.create_from_image(halo)
	elif key.begins_with("frame_"):
		tex = _pickup_frame(_pickup_accent(key.trim_prefix("frame_")))
	else:
		tex = _pickup_icon(key.trim_prefix("icon_"))
	_pickup_cache[key] = tex
	return tex


## Riveted metal badge with an accent-coloured inner rim and corner brackets.
func _pickup_frame(accent: Color) -> ImageTexture:
	var img := Image.create_empty(56, 56, false, Image.FORMAT_RGBA8)
	_plate_px(img, 1, 1, 54, 54, accent.darkened(0.5))
	for y in range(6, 50):
		var t := float(y - 6) / 43.0
		_box_px(img, 6, y, 44, 1, Color(0.1, 0.12, 0.15).lerp(accent.darkened(0.65), t))
	_box_px(img, 6, 6, 44, 1, accent)
	_box_px(img, 6, 49, 44, 1, accent.darkened(0.3))
	_box_px(img, 6, 6, 1, 44, accent.darkened(0.15))
	_box_px(img, 49, 6, 1, 44, accent.darkened(0.15))
	var bracket := accent.lightened(0.3)
	for corner in [Vector2i(3, 3), Vector2i(43, 3), Vector2i(3, 50), Vector2i(43, 50)]:
		_box_px(img, corner.x, corner.y, 10, 3, bracket)
	for corner in [Vector2i(3, 3), Vector2i(50, 3), Vector2i(3, 43), Vector2i(50, 43)]:
		_box_px(img, corner.x, corner.y, 3, 10, bracket)
	return ImageTexture.create_from_image(img)


func _pickup_icon(kind: String) -> ImageTexture:
	var img := Image.create_empty(44, 44, false, Image.FORMAT_RGBA8)
	if kind == "rocket":
		_icon_rocket(img)
	elif kind == "kwekkwek":
		_icon_kwekkwek(img)
	elif kind == "fishball":
		_icon_fishball(img)
	elif kind == "kikiam":
		_icon_kikiam(img)
	elif kind == "spicy":
		_icon_spicy(img)
	elif kind == "hmg":
		_icon_hmg(img)
	else:
		_icon_grenade(img)
	return ImageTexture.create_from_image(img)


func _icon_rocket(img: Image) -> void:
	var dark := Color(0.06, 0.06, 0.07)
	var olive := Color(0.38, 0.44, 0.22)
	var steel := Color(0.55, 0.58, 0.64)
	var red := Color(0.85, 0.15, 0.1)
	_blob(img, 5.0, 22.0, 5.5, 4.0, Color(1.0, 0.55, 0.1, 0.95))   # exhaust
	_blob(img, 4.0, 22.0, 3.0, 2.0, Color(1.0, 0.95, 0.6))
	_line_px(img, Vector2(12, 17), Vector2(8, 8), dark, 5)         # tail fins
	_line_px(img, Vector2(12, 27), Vector2(8, 36), dark, 5)
	_line_px(img, Vector2(12, 17), Vector2(8, 8), steel, 3)
	_line_px(img, Vector2(12, 27), Vector2(8, 36), steel, 3)
	_plate_px(img, 10, 16, 23, 12, olive)                          # body
	_box_px(img, 16, 16, 2, 12, dark)
	_box_px(img, 24, 18, 2, 8, Color(0.9, 0.8, 0.2))
	_box_px(img, 12, 19, 3, 6, steel)                              # nozzle ring
	for i in 11:                                                   # red nose cone
		var half := roundi(6.5 - float(i) * 0.55)
		_box_px(img, 33 + i, 22 - half - 1, 1, half * 2 + 2, dark)
	for i in 11:
		var half := roundi(6.5 - float(i) * 0.55)
		_box_px(img, 33 + i, 22 - half, 1, half * 2, red)
		_box_px(img, 33 + i, 22 - half, 1, 2, red.lightened(0.45))


func _icon_kwekkwek(img: Image) -> void:
	var dark := Color(0.09, 0.05, 0.03)
	_line_px(img, Vector2(5, 41), Vector2(41, 3), dark, 4)                  # bamboo skewer
	_line_px(img, Vector2(5, 41), Vector2(41, 3), Color(0.85, 0.65, 0.35), 2)
	_egg(img, 15.0, 30.0, 9.0, 11.0, 4)
	_egg(img, 28.0, 17.0, 9.0, 11.0, 9)
	_blob(img, 38.0, 36.0, 3.5, 2.4, Color(0.55, 0.1, 0.06))               # sweet-and-sour dab


## One orange-battered quail egg: dark outline, orange body, batter specks and a shine.
func _egg(img: Image, cx: float, cy: float, rx: float, ry: float, seed_value: int) -> void:
	_blob(img, cx, cy, rx + 1.6, ry + 1.6, Color(0.09, 0.05, 0.03))
	_blob(img, cx, cy, rx, ry, Color(0.95, 0.42, 0.06))
	_blob(img, cx + 1.0, cy + 2.0, rx * 0.8, ry * 0.75, Color(1.0, 0.58, 0.1))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in 16:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 0.85
		var speck := Color(0.78, 0.26, 0.04) if rng.randf() < 0.6 else Color(1.0, 0.82, 0.3)
		_box_px(img, int(cx + cos(a) * rx * d), int(cy + sin(a) * ry * d), 2, 2, speck)
	_blob(img, cx - rx * 0.35, cy - ry * 0.45, rx * 0.28, ry * 0.2, Color(1.0, 0.92, 0.6, 0.85))


func _icon_fishball(img: Image) -> void:
	var dark := Color(0.09, 0.06, 0.04)
	_line_px(img, Vector2(6, 42), Vector2(39, 2), dark, 4)                  # skewer
	_line_px(img, Vector2(6, 42), Vector2(39, 2), Color(0.85, 0.65, 0.35), 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var balls := [Vector2(15, 33), Vector2(23, 22), Vector2(32, 11)]
	for b: Vector2 in balls:
		_blob(img, b.x, b.y, 8.4, 8.0, dark)
		for bump: Vector2 in [Vector2(-6, -2), Vector2(5, 4), Vector2(1, -7)]:   # slightly irregular edge
			_blob(img, b.x + bump.x, b.y + bump.y, 2.2, 2.2, Color(0.7, 0.42, 0.14))
		_blob(img, b.x, b.y, 7.0, 6.6, Color(0.82, 0.52, 0.17))
		_blob(img, b.x + 1.0, b.y + 1.5, 5.4, 4.8, Color(0.9, 0.62, 0.22))
		for i in 7:
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * 5.5
			_box_px(img, int(b.x + cos(a) * d), int(b.y + sin(a) * d), 2, 1, Color(0.6, 0.35, 0.1))
		_blob(img, b.x - 2.5, b.y - 2.6, 2.4, 1.6, Color(1.0, 0.9, 0.62, 0.9))   # warm highlight
	_blob(img, 38.0, 36.0, 3.5, 2.4, Color(0.5, 0.12, 0.08))                     # sauce


func _icon_kikiam(img: Image) -> void:
	var dark := Color(0.09, 0.05, 0.03)
	var crust := Color(0.74, 0.44, 0.17)
	_box_px(img, 8, 10, 28, 24, dark)                                      # rolled cylinder
	_blob(img, 8.0, 22.0, 6.5, 12.0, dark)
	_blob(img, 36.0, 22.0, 6.5, 12.0, dark)
	_box_px(img, 8, 12, 28, 20, crust)
	_blob(img, 8.0, 22.0, 5.0, 10.0, crust.darkened(0.1))
	_box_px(img, 8, 13, 28, 3, crust.lightened(0.3))                       # top highlight
	_box_px(img, 8, 28, 28, 4, crust.darkened(0.3))                        # underside shade
	_blob(img, 36.0, 22.0, 5.0, 10.0, Color(0.55, 0.3, 0.2))               # cut end: meat filling
	_blob(img, 36.0, 22.0, 3.4, 7.2, Color(0.72, 0.45, 0.32))
	_blob(img, 36.0, 22.0, 1.4, 3.0, Color(0.85, 0.6, 0.45))
	for gx in [14, 21, 28]:                                                # segment grooves
		_line_px(img, Vector2(gx, 12), Vector2(gx + 3, 31), Color(0.3, 0.15, 0.06), 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	for i in 24:                                                           # crispy flecks
		var fx := rng.randi_range(9, 33)
		var fy := rng.randi_range(13, 30)
		_box_px(img, fx, fy, 2, 1, Color(0.97, 0.78, 0.42) if rng.randf() < 0.55 else Color(0.5, 0.26, 0.08))
	_line_px(img, Vector2(3, 40), Vector2(41, 40), dark, 3)                # tray edge
	_line_px(img, Vector2(3, 40), Vector2(41, 40), Color(0.85, 0.65, 0.35), 1)


func _icon_spicy(img: Image) -> void:
	var dark := Color(0.08, 0.05, 0.04)
	var red := Color(0.9, 0.1, 0.08)
	for i in 14:                                                   # curved chili from stem (top right) to tip (bottom left)
		var t := float(i) / 13.0
		var p := Vector2(34, 10).lerp(Vector2(32, 26), t).lerp(Vector2(32, 26).lerp(Vector2(8, 38), t), t)
		_blob(img, p.x, p.y, 7.0 - t * 4.5, 7.0 - t * 4.5, dark)
	for i in 14:
		var t := float(i) / 13.0
		var p := Vector2(34, 10).lerp(Vector2(32, 26), t).lerp(Vector2(32, 26).lerp(Vector2(8, 38), t), t)
		_blob(img, p.x, p.y, 5.5 - t * 4.0, 5.5 - t * 4.0, red)
		_blob(img, p.x + 1.5, p.y - 2.0, 1.8, 1.4, Color(1.0, 0.6, 0.5))
	_box_px(img, 33, 2, 4, 6, Color(0.25, 0.6, 0.15))              # stem
	_box_px(img, 35, 1, 3, 3, Color(0.25, 0.6, 0.15))
	_blob(img, 12.0, 14.0, 4.0, 5.0, Color(1.0, 0.55, 0.1))        # flames
	_blob(img, 12.0, 15.0, 2.0, 3.0, Color(1.0, 0.95, 0.5))
	_blob(img, 20.0, 8.0, 3.0, 4.0, Color(1.0, 0.55, 0.1))
	_blob(img, 20.0, 9.0, 1.5, 2.2, Color(1.0, 0.95, 0.5))


func _icon_hmg(img: Image) -> void:
	var dark := Color(0.07, 0.07, 0.08)
	var gunmetal := Color(0.24, 0.25, 0.29)
	var olive := Color(0.35, 0.4, 0.22)
	var wood := Color(0.52, 0.32, 0.16)
	var brass := Color(0.95, 0.75, 0.25)
	_line_px(img, Vector2(31, 24), Vector2(35, 36), dark, 2)       # bipod legs
	_line_px(img, Vector2(31, 24), Vector2(27, 36), dark, 2)
	_plate_px(img, 1, 16, 9, 11, wood)                             # stock
	_box_px(img, 3, 21, 6, 1, wood.darkened(0.4))
	_plate_px(img, 9, 15, 15, 10, gunmetal)                        # receiver
	_plate_px(img, 11, 10, 10, 6, olive)                           # feed cover
	_box_px(img, 17, 18, 4, 2, dark)
	_box_px(img, 12, 25, 4, 8, dark)                               # grip
	_plate_px(img, 24, 16, 14, 7, Color(0.32, 0.33, 0.38))         # perforated shroud
	for k in 4:
		_box_px(img, 26 + k * 3, 19, 2, 2, dark)
	_box_px(img, 38, 18, 4, 3, dark)                               # barrel and muzzle
	_box_px(img, 40, 16, 3, 7, dark)
	_box_px(img, 34, 12, 2, 4, dark)                               # front sight
	_blob(img, 20.0, 31.0, 7.0, 7.0, dark)                         # drum magazine
	_blob(img, 20.0, 31.0, 5.6, 5.6, olive)
	_blob(img, 20.0, 31.0, 2.4, 2.4, Color(0.6, 0.62, 0.68))
	_blob(img, 18.0, 29.0, 1.8, 1.8, olive.lightened(0.5))
	_box_px(img, 21, 24, 2, 3, brass)                              # ammo belt
	_box_px(img, 23, 24, 2, 3, brass)


func _icon_grenade(img: Image) -> void:
	var dark := Color(0.05, 0.06, 0.05)
	var steel := Color(0.62, 0.63, 0.67)
	var gold := Color(0.95, 0.78, 0.25)
	for y in range(12, 41):                                        # pineapple body
		for x in range(11, 34):
			var nx := (float(x) - 22.0) / 10.5
			var ny := (float(y) - 26.0) / 13.0
			var d := nx * nx + ny * ny
			if d > 1.0:
				continue
			var col := Color(0.34, 0.46, 0.2).lerp(Color(0.14, 0.22, 0.1), d * 0.7)
			if posmod(x - 11, 6) < 1 or posmod(y - 13, 6) < 1:
				col = col.darkened(0.45)
			if d > 0.8:
				col = dark
			var hx := nx + 0.45
			var hy := ny + 0.45
			if hx * hx + hy * hy < 0.07 and d < 0.8:
				col = col.lightened(0.45)
			img.set_pixel(x, y, col)
	_plate_px(img, 17, 8, 10, 7, steel)                            # fuze
	_box_px(img, 19, 5, 6, 4, Color(0.3, 0.3, 0.34))
	_line_px(img, Vector2(27, 10), Vector2(33, 24), dark, 5)       # safety lever
	_line_px(img, Vector2(27, 10), Vector2(33, 24), steel, 3)
	_box_px(img, 12, 10, 7, 2, gold)                               # pin and ring
	for y in range(4, 17):
		for x in range(5, 16):
			var dist := Vector2(float(x) - 10.0, float(y) - 10.0).length()
			if dist > 2.4 and dist < 4.2 and x < 12:
				img.set_pixel(x, y, gold)


# ---------------------------------------------------------------- HUD weapon pictures

## Cached 84x36 gun silhouette for a weapon id (barrel points right).
func _weapon_icon(w: int) -> ImageTexture:
	var key := "weapon_%d" % w
	if _pickup_cache.has(key):
		return _pickup_cache[key]
	var img := Image.create_empty(84, 36, false, Image.FORMAT_RGBA8)
	if w == Global.W_HMG:
		_wicon_hmg(img)
	elif w == Global.W_ROCKET:
		_wicon_rocket(img)
	elif w == Global.W_NONE:
		for x in range(10, 74, 8):
			_box_px(img, x, 17, 4, 2, Color(0.5, 0.5, 0.55, 0.6))
	else:
		_wicon_pistol(img)
	var tex := ImageTexture.create_from_image(img)
	_pickup_cache[key] = tex
	return tex


func _wicon_pistol(img: Image) -> void:
	var steel := Color(0.52, 0.55, 0.62)
	var dark := Color(0.1, 0.1, 0.12)
	_plate_px(img, 14, 19, 44, 6, Color(0.3, 0.3, 0.34))                   # frame
	_plate_px(img, 24, 20, 20, 15, Color(0.36, 0.22, 0.12))                # grip
	for k in 3:
		_box_px(img, 28, 24 + k * 3, 12, 1, dark)
	_line_px(img, Vector2(46, 25), Vector2(50, 31), dark, 2)               # trigger guard
	_line_px(img, Vector2(50, 31), Vector2(42, 31), dark, 2)
	_plate_px(img, 12, 9, 58, 12, steel)                                   # slide
	_box_px(img, 14, 11, 54, 2, Color(0.85, 0.87, 0.93))
	_box_px(img, 34, 14, 12, 3, dark)                                      # ejection port
	_box_px(img, 70, 12, 10, 6, dark)                                      # barrel
	_box_px(img, 15, 5, 6, 4, dark)                                        # rear sight
	_box_px(img, 62, 5, 5, 4, dark)                                        # front sight


func _wicon_hmg(img: Image) -> void:
	var dark := Color(0.08, 0.08, 0.1)
	var gunmetal := Color(0.26, 0.27, 0.32)
	var olive := Color(0.34, 0.4, 0.22)
	var wood := Color(0.52, 0.32, 0.16)
	var brass := Color(0.95, 0.75, 0.25)
	_line_px(img, Vector2(56, 22), Vector2(62, 33), dark, 2)               # bipod
	_line_px(img, Vector2(56, 22), Vector2(50, 33), dark, 2)
	_plate_px(img, 1, 12, 15, 13, wood)                                    # stock
	_plate_px(img, 15, 10, 28, 13, gunmetal)                               # receiver
	_plate_px(img, 20, 3, 18, 9, olive)                                    # feed cover
	_box_px(img, 30, 14, 8, 3, dark)
	_plate_px(img, 43, 12, 26, 9, Color(0.34, 0.35, 0.4))                  # perforated shroud
	for k in 5:
		_box_px(img, 47 + k * 4, 15, 2, 3, dark)
	_box_px(img, 69, 14, 9, 4, dark)                                       # barrel and muzzle
	_box_px(img, 76, 11, 6, 10, dark)
	_box_px(img, 62, 8, 3, 5, dark)                                        # front sight
	_box_px(img, 22, 22, 6, 10, dark)                                      # grip
	_blob(img, 34.0, 28.0, 6.5, 6.5, dark)                                 # drum magazine
	_blob(img, 34.0, 28.0, 5.2, 5.2, olive)
	_blob(img, 34.0, 28.0, 2.0, 2.0, Color(0.6, 0.62, 0.68))
	_box_px(img, 38, 22, 3, 4, brass)                                      # ammo belt
	_box_px(img, 42, 22, 3, 4, brass)


func _wicon_rocket(img: Image) -> void:
	var dark := Color(0.12, 0.12, 0.15)
	var olive := Color(0.34, 0.4, 0.22)
	var red := Color(0.85, 0.15, 0.1)
	_plate_px(img, 8, 11, 54, 15, olive)                                   # launch tube
	_box_px(img, 10, 13, 50, 2, Color(0.55, 0.62, 0.36))
	_box_px(img, 22, 11, 3, 15, dark)
	_box_px(img, 48, 11, 3, 15, Color(0.85, 0.75, 0.2))
	_plate_px(img, 2, 8, 8, 21, dark)                                      # rear bell
	_plate_px(img, 62, 9, 6, 19, dark)                                     # front bell
	for i in 14:                                                           # warhead
		var half := roundi(7.0 - float(i) * 0.5)
		_box_px(img, 68 + i, 18 - half - 1, 1, half * 2 + 2, dark)
	for i in 14:
		var half := roundi(7.0 - float(i) * 0.5) - 1
		if half > 0:
			_box_px(img, 68 + i, 18 - half, 1, half * 2, red)
	_plate_px(img, 30, 4, 14, 8, dark)                                     # optical sight
	_blob(img, 42.0, 8.0, 1.8, 1.8, Color(0.45, 0.9, 1.0))
	_box_px(img, 18, 26, 5, 8, dark)                                       # grips
	_box_px(img, 38, 26, 4, 7, dark)


# ---------------------------------------------------------------- world building

func _static_box(pos: Vector2, size: Vector2, color: Color, oneway: bool, visual: bool) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = size
	cs.shape = rs
	if oneway:
		cs.one_way_collision = true
		cs.one_way_collision_margin = 6.0
		body.add_to_group("oneway")
	body.add_child(cs)
	if visual:
		var vis := ColorRect.new()
		vis.color = color
		vis.size = size
		vis.position = -size * 0.5
		vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(vis)
		var top := ColorRect.new()
		top.color = color.lightened(0.3)
		top.size = Vector2(size.x, 4.0)
		top.position = Vector2(-size.x * 0.5, -size.y * 0.5)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(top)
	world.add_child(body)
	return body


func _build_ground() -> void:
	_static_box(Vector2(LEVEL_W * 0.5, GROUND_Y + 100.0), Vector2(LEVEL_W + 800.0, 200.0), Color.BLACK, false, false)
	var gs := Sprite2D.new()
	gs.texture = _tex_ground()
	gs.centered = false
	gs.region_enabled = true
	gs.region_rect = Rect2(0, 0, LEVEL_W + 800.0, 200)
	gs.position = Vector2(-400, GROUND_Y)
	gs.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	gs.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	gs.z_index = -1
	world.add_child(gs)
	_build_ground_details()
	for item in PLATFORMS:
		_build_platform(float(item[0]), int(item[1]), str(item[2]))
	_solid_spans.clear()
	for item in OBSTACLES:
		_build_obstacle(str(item[0]), float(item[1]))


## One-way catwalk: jump up through it from below. Decoration is behind the characters.
func _build_platform(x: float, width: int, style: String) -> void:
	var surface := GROUND_Y - PLATFORM_H
	_static_box(Vector2(x, surface + 7.0), Vector2(width, 14), Color.BLACK, true, false)
	# dim support columns, no collision
	var column := _tex_column(int(PLATFORM_H) - 14)
	for side in [-1.0, 1.0]:
		_add_prop(column, Vector2(x + side * (width * 0.5 - 22.0) - 6.0, surface + 14.0), -1)
	var tex := _tex_catwalk(width) if style == "catwalk" else _tex_balcony(width)
	_add_prop(tex, Vector2(x - width * 0.5, surface - 30.0), 0)   # rows 0-29 are the railing


func _build_obstacle(kind: String, x: float) -> void:
	var spec: Dictionary = OBSTACLE_SPECS[kind]
	var w: int = spec["w"]
	var h: int = spec["h"]
	var left := x - w * 0.5
	var solid: Array = spec["solid"]
	var solid_w := float(solid[1] - solid[0])
	var solid_left := left + float(solid[0])
	_static_box(Vector2(solid_left + solid_w * 0.5, GROUND_Y - SOLID_H * 0.5), Vector2(solid_w, SOLID_H), Color.BLACK, false, false)
	_solid_spans.append(Vector3(solid_left, solid_left + solid_w, SOLID_H))
	for roof in spec["roofs"]:
		var roof_w := float(roof[1] - roof[0])
		var centre := Vector2(left + float(roof[0]) + roof_w * 0.5, GROUND_Y - float(roof[2]) + 6.0)
		_static_box(centre, Vector2(roof_w, 12), Color.BLACK, true, false)
	_add_prop(_tex_obstacle(kind, w, h), Vector2(left, GROUND_Y - h), 0)


func _add_prop(tex: Texture2D, top_left: Vector2, z: int) -> void:
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.centered = false
	spr.position = top_left
	spr.z_index = z
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	world.add_child(spr)


func _solid_height_at(x: float, half_width: float) -> float:
	var height := 0.0
	for span in _solid_spans:
		if x + half_width > span.x and x - half_width < span.y:
			height = maxf(height, span.z)
	return height


func _place_crates() -> void:
	for x in [700.0, 1600.0, 2200.0, 3100.0, 3900.0, 4700.0]:
		world.add_child(Enemy.create(Enemy.Type.CRATE, Vector2(x, GROUND_Y - 2.0)))


func _build_camera() -> void:
	camera = Camera2D.new()
	camera.position = Vector2(VIEW.x * 0.5, 720.0 - VIEW.y * 0.5)    # the ground stays at the bottom, extra height shows more sky
	add_child(camera)
	camera.make_current()


func _spawn_player() -> void:
	player = Player.new()
	player.position = Vector2(150, GROUND_Y - 4.0)
	world.add_child(player)
	player.died.connect(_on_player_died)


func _build_waves() -> void:
	waves = [
		{"x": 250.0, "e": [[SOLDIER, 0.0], [SOLDIER, 140.0]]},
		{"x": 750.0, "e": [[SOLDIER, 0.0], [SOLDIER, 140.0]]},
		{"x": 1300.0, "e": [[SOLDIER, 0.0], [THROWER, 120.0], [SOLDIER, 240.0]]},
		{"x": 1900.0, "e": [[SOLDIER, 0.0], [SOLDIER, 120.0], [THROWER, 240.0]]},
		{"x": 2400.0, "side": -1, "e": [[SOLDIER, 0.0], [SOLDIER, 120.0]]},
		{"x": 2900.0, "e": [[THROWER, 0.0], [THROWER, 160.0], [SOLDIER, 80.0], [SOLDIER, 240.0]]},
		{"x": 3500.0, "e": [[SOLDIER, 0.0], [SOLDIER, 100.0], [SOLDIER, 200.0], [THROWER, 300.0]]},
		{"x": 4100.0, "side": -1, "e": [[SOLDIER, 0.0], [THROWER, 140.0]]},
		{"x": 4400.0, "e": [[SOLDIER, 0.0], [THROWER, 120.0], [SOLDIER, 240.0], [THROWER, 360.0]]},
		{"x": 4900.0, "e": [[SOLDIER, 0.0], [SOLDIER, 100.0], [THROWER, 200.0], [SOLDIER, 300.0]]},
	]


## Easy trims big waves by one enemy; Hard adds a soldier to every wave.
func _apply_difficulty_to_waves() -> void:
	for w in waves:
		var list: Array = w["e"]
		if Global.difficulty == Global.Difficulty.EASY and list.size() >= 3:
			list.pop_back()
		elif Global.difficulty == Global.Difficulty.HARD:
			var furthest := 0.0
			for item in list:
				furthest = maxf(furthest, float(item[1]))
			list.append([SOLDIER, furthest + 130.0])


## Endless mode: every cleared stage adds enemies to each wave (up to 6 extra).
func _apply_stage_to_waves() -> void:
	var extra := mini(Global.stage - 1, 6)
	if extra <= 0:
		return
	for w in waves:
		var list: Array = w["e"]
		var furthest := 0.0
		for item in list:
			furthest = maxf(furthest, float(item[1]))
		for i in extra:
			furthest += 110.0
			list.append([THROWER if i % 3 == 2 else SOLDIER, furthest])


func _spawn_wave(w: Dictionary) -> void:
	var side: int = w.get("side", 1)
	for e in w["e"]:
		var x := 0.0
		if side > 0:
			x = camera_right() + 60.0 + float(e[1])
		else:
			x = camera_left() - 60.0 - float(e[1])
		spawn_enemy(e[0], x)


# ---------------------------------------------------------------- obstacle and platform art

func _box_px(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h), col)


## Filled panel with dark outline, top highlight and bottom shade.
func _plate_px(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	_box_px(img, x, y, w, h, Color(0.07, 0.06, 0.06))
	_box_px(img, x + 2, y + 2, w - 4, h - 4, col)
	_box_px(img, x + 2, y + 2, w - 4, 2, col.lightened(0.3))
	_box_px(img, x + 2, y + h - 5, w - 4, 3, col.darkened(0.3))


func _rivet_row(img: Image, x0: int, x1: int, y: int, gap: int, col: Color) -> void:
	for x in range(x0, x1, gap):
		_box_px(img, x, y, 3, 3, col.lightened(0.45))
		_box_px(img, x + 1, y + 1, 2, 2, col.darkened(0.5))


## Scratches, rust and bullet holes, only on pixels that are already painted.
func _weather(img: Image, seed_value: int, amount: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in amount:
		var x := rng.randi_range(2, img.get_width() - 7)
		var y := rng.randi_range(2, img.get_height() - 5)
		if img.get_pixel(x, y).a < 0.9:
			continue
		var roll := rng.randf()
		if roll < 0.5:
			_blend_px(img, x, y, Color(0.45, 0.2, 0.08, 0.7))
			_blend_px(img, x + 1, y, Color(0.45, 0.2, 0.08, 0.5))
			_blend_px(img, x, y + 1, Color(0.35, 0.15, 0.06, 0.6))
		elif roll < 0.9:
			for k in 4:
				_blend_px(img, x + k, y, Color(1, 1, 1, 0.22))
		else:
			_blob(img, x + 2, y + 2, 3.0, 3.0, Color(0.75, 0.72, 0.65, 0.9))
			_blob(img, x + 2, y + 2, 1.6, 1.6, Color(0.03, 0.02, 0.02))


func _stripes(img: Image, x0: int, y0: int, w: int, h: int) -> void:
	for y in h:
		for x in w:
			var band := posmod(x + y, 14)
			img.set_pixel(x0 + x, y0 + y, Color(0.95, 0.72, 0.08) if band < 7 else Color(0.1, 0.09, 0.08))


func _wheel(img: Image, cx: int, cy: int, r: int) -> void:
	_blob(img, cx, cy, r, r, Color(0.05, 0.05, 0.06))
	_blob(img, cx, cy, r - 3, r - 3, Color(0.17, 0.17, 0.19))
	_blob(img, cx, cy, r * 0.5, r * 0.5, Color(0.45, 0.44, 0.4))
	_blob(img, cx, cy, 3.0, 3.0, Color(0.12, 0.11, 0.1))
	for k in 5:
		var a := TAU * k / 5.0
		_box_px(img, cx + int(cos(a) * r * 0.32) - 1, cy + int(sin(a) * r * 0.32) - 1, 2, 2, Color(0.15, 0.14, 0.12))


func _window(img: Image, x: int, y: int, w: int, h: int) -> void:
	_box_px(img, x, y, w, h, Color(0.07, 0.06, 0.06))
	_box_px(img, x + 2, y + 2, w - 4, h - 4, Color(0.22, 0.34, 0.42))
	_line_px(img, Vector2(x + 4, y + h - 6), Vector2(x + w * 0.5, y + 3), Color(0.6, 0.76, 0.82), 2)
	_line_px(img, Vector2(x + w - 6, y + 4), Vector2(x + w * 0.6, y + h * 0.6), Color(0.05, 0.05, 0.06), 1)
	_line_px(img, Vector2(x + w * 0.6, y + h * 0.6), Vector2(x + w - 4, y + h - 5), Color(0.05, 0.05, 0.06), 1)


func _sandbag(img: Image, cx: int, cy: int) -> void:
	_blob(img, cx, cy, 15.0, 8.0, Color(0.2, 0.16, 0.09))
	_blob(img, cx, cy, 13.5, 6.5, Color(0.62, 0.53, 0.33))
	_blob(img, cx - 2, cy - 2, 9.0, 2.5, Color(0.8, 0.71, 0.48))
	_box_px(img, cx + 8, cy - 4, 1, 8, Color(0.34, 0.27, 0.15))


func _wood_box(img: Image, x: int, y: int, w: int, h: int) -> void:
	_plate_px(img, x, y, w, h, Color(0.52, 0.34, 0.17))
	_line_px(img, Vector2(x + 4, y + h - 6), Vector2(x + w - 6, y + 4), Color(0.3, 0.18, 0.08), 3)
	_box_px(img, x + 2, y + int(h * 0.5), w - 4, 2, Color(0.3, 0.18, 0.08))
	_rivet_row(img, x + 4, x + w - 4, y + 4, 14, Color(0.4, 0.4, 0.38))


func _barbed_wire(img: Image, x0: int, x1: int, y: int) -> void:
	var col := Color(0.12, 0.11, 0.1)
	for x in range(x0, x1, 2):
		var wy := y + int(sin(x * 0.35) * 4.0)
		_box_px(img, x, wy, 2, 2, col)
		if posmod(x, 12) < 2:
			_line_px(img, Vector2(x - 2, wy - 3), Vector2(x + 2, wy + 3), col, 1)


func _tex_obstacle(kind: String, w: int, h: int) -> ImageTexture:
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	if kind == "sandbags":
		_art_sandbags(img)
	elif kind == "bunker":
		_art_bunker(img)
	elif kind == "car":
		_art_car(img)
	elif kind == "jeep":
		_art_jeep(img)
	elif kind == "truck":
		_art_truck(img)
	else:
		_art_apc(img)
	return ImageTexture.create_from_image(img)


func _art_sandbags(img: Image) -> void:
	var base := img.get_height()
	for px in [8, 100]:
		_box_px(img, px, base - 58, 4, 26, Color(0.28, 0.19, 0.1))
	_barbed_wire(img, 10, 102, base - 53)
	for row in 3:
		var count := 4 if row < 2 else 3
		var start := 17 if row < 2 else 29
		if row == 1:
			start = 21
		for i in count:
			_sandbag(img, start + i * 26, base - 8 - row * 13)


func _art_bunker(img: Image) -> void:
	var base := img.get_height()
	_wood_box(img, 90, base - 40, 46, 40)
	_wood_box(img, 92, base - 80, 42, 40)
	_box_px(img, 84, base - 66, 4, 30, Color(0.28, 0.19, 0.1))
	_box_px(img, 8, base - 60, 4, 26, Color(0.28, 0.19, 0.1))
	_barbed_wire(img, 10, 86, base - 54)
	for row in 3:
		var count := 3
		var start := 18 if row != 1 else 24
		for i in count:
			_sandbag(img, start + i * 27, base - 8 - row * 13)


func _art_car(img: Image) -> void:
	var b := img.get_height()
	var paint := Color(0.6, 0.2, 0.15)
	# cabin
	_plate_px(img, 50, b - 84, 74, 44, paint)
	_line_px(img, Vector2(36, b - 44), Vector2(52, b - 80), paint.darkened(0.2), 6)
	_line_px(img, Vector2(122, b - 80), Vector2(140, b - 44), paint.darkened(0.2), 6)
	_window(img, 55, b - 76, 30, 28)
	_window(img, 89, b - 76, 30, 28)
	_box_px(img, 54, b - 84, 66, 3, Color(0.85, 0.82, 0.75))
	# body with hood and boot
	_plate_px(img, 4, b - 46, 162, 32, paint)
	_box_px(img, 60, b - 44, 2, 26, paint.darkened(0.45))
	_box_px(img, 108, b - 44, 2, 26, paint.darkened(0.45))
	_box_px(img, 94, b - 36, 9, 3, Color(0.8, 0.8, 0.75))
	_blob(img, 36.0, b - 36.0, 11.0, 7.0, paint.darkened(0.35))
	_blob(img, 134.0, b - 32.0, 9.0, 6.0, paint.darkened(0.4))
	_weather(img, 31, 90)
	_box_px(img, 0, b - 24, 12, 8, Color(0.55, 0.55, 0.52))
	_box_px(img, 158, b - 24, 12, 8, Color(0.55, 0.55, 0.52))
	_blob(img, 160.0, b - 35.0, 5.0, 6.0, Color(1.0, 0.9, 0.55))
	_box_px(img, 6, b - 40, 5, 9, Color(0.9, 0.15, 0.1))
	_wheel(img, 38, b - 16, 16)
	_wheel(img, 132, b - 16, 16)


func _art_jeep(img: Image) -> void:
	var b := img.get_height()
	var paint := Color(0.36, 0.42, 0.22)
	# canopy on a roll cage
	_box_px(img, 50, b - 84, 6, 42, Color(0.1, 0.1, 0.09))
	_box_px(img, 114, b - 84, 6, 42, Color(0.1, 0.1, 0.09))
	_line_px(img, Vector2(54, b - 82), Vector2(112, b - 46), Color(0.15, 0.15, 0.13), 3)
	_plate_px(img, 46, b - 92, 80, 12, paint.darkened(0.15))
	_rivet_row(img, 52, 120, b - 88, 12, paint)
	_window(img, 116, b - 70, 14, 28)
	# body
	_plate_px(img, 6, b - 46, 138, 30, paint)
	_plate_px(img, 118, b - 52, 28, 12, paint)
	_box_px(img, 60, b - 46, 34, 14, Color(0, 0, 0, 0))
	_box_px(img, 62, b - 34, 30, 2, Color(0.07, 0.06, 0.06))
	_blob(img, 80.0, b - 24.0, 7.0, 7.0, Color(0.85, 0.83, 0.7))
	_box_px(img, 79, b - 29, 3, 11, paint.darkened(0.3))
	_box_px(img, 74, b - 25, 13, 3, paint.darkened(0.3))
	_rivet_row(img, 12, 140, b - 42, 16, paint)
	_weather(img, 52, 70)
	_blob(img, 8.0, b - 42.0, 8.0, 14.0, Color(0.06, 0.06, 0.07))
	_blob(img, 142.0, b - 34.0, 5.0, 5.0, Color(1.0, 0.9, 0.55))
	_box_px(img, 136, b - 20, 14, 6, Color(0.2, 0.2, 0.2))
	_wheel(img, 34, b - 17, 17)
	_wheel(img, 118, b - 17, 17)


func _art_truck(img: Image) -> void:
	var b := img.get_height()
	var paint := Color(0.4, 0.37, 0.22)
	var canvas := Color(0.45, 0.44, 0.3)
	# canvas cargo cover with ribs and a tear
	_plate_px(img, 6, b - 108, 134, 70, canvas)
	for x in range(24, 130, 26):
		_box_px(img, x, b - 105, 4, 64, canvas.darkened(0.22))
		_box_px(img, x + 4, b - 105, 2, 64, canvas.lightened(0.15))
	_blob(img, 96.0, b - 74.0, 9.0, 15.0, Color(0.1, 0.08, 0.06))
	_line_px(img, Vector2(88, b - 90), Vector2(104, b - 60), canvas.lightened(0.3), 2)
	# cab
	_plate_px(img, 146, b - 88, 62, 52, paint)
	_window(img, 164, b - 80, 36, 24)
	_plate_px(img, 192, b - 56, 28, 22, paint)
	# chassis
	_plate_px(img, 4, b - 42, 216, 22, paint.darkened(0.18))
	_rivet_row(img, 10, 214, b - 38, 17, paint)
	_stripes(img, 8, b - 28, 40, 6)
	_weather(img, 77, 130)
	_blob(img, 215.0, b - 46.0, 4.0, 6.0, Color(1.0, 0.9, 0.55))
	_box_px(img, 142, b - 100, 5, 58, Color(0.13, 0.12, 0.11))
	_wheel(img, 34, b - 18, 18)
	_wheel(img, 76, b - 18, 18)
	_wheel(img, 186, b - 18, 18)


func _art_apc(img: Image) -> void:
	var b := img.get_height()
	var steel := Color(0.34, 0.37, 0.3)
	# raised troop compartment (its roof is the one-way surface, 96 px up)
	_plate_px(img, 44, b - 96, 116, 52, steel)
	_rivet_row(img, 52, 154, b - 91, 14, steel)
	for x in [58, 90, 122]:
		_box_px(img, x, b - 78, 22, 8, Color(0.05, 0.05, 0.05))
		_box_px(img, x, b - 70, 22, 2, steel.lightened(0.3))
	_line_px(img, Vector2(46, b - 94), Vector2(22, b - 46), steel.darkened(0.25), 8)
	_line_px(img, Vector2(158, b - 94), Vector2(186, b - 46), steel.darkened(0.25), 8)
	# hull
	_plate_px(img, 6, b - 48, 192, 32, steel)
	_rivet_row(img, 12, 192, b - 43, 15, steel)
	_stripes(img, 150, b - 30, 40, 7)
	_blob(img, 104.0, b - 60.0, 7.0, 7.0, Color(0.7, 0.15, 0.1))
	_weather(img, 93, 120)
	_blob(img, 166.0, b - 70.0, 12.0, 10.0, Color(0.06, 0.04, 0.03, 0.75))
	_line_px(img, Vector2(30, b - 46), Vector2(30, b - 99), Color(0.1, 0.1, 0.1), 2)
	for x in [30, 76, 128, 172]:
		_wheel(img, x, b - 17, 17)


## Steel truss walkway: rows 0-29 railing, row 30 = walking surface.
func _tex_catwalk(w: int) -> ImageTexture:
	var img := Image.create_empty(w, 60, false, Image.FORMAT_RGBA8)
	var steel := Color(0.4, 0.43, 0.47)
	var dark := Color(0.13, 0.13, 0.15)
	for x in range(4, w - 4, 38):
		_box_px(img, x, 8, 4, 22, dark)
	_box_px(img, 2, 8, w - 4, 4, steel.darkened(0.2))
	_box_px(img, 2, 8, w - 4, 1, steel.lightened(0.35))
	# truss under the deck
	_box_px(img, 4, 49, w - 8, 4, dark)
	for x in range(6, w - 24, 22):
		_line_px(img, Vector2(x, 44), Vector2(x + 11, 49), steel.darkened(0.3), 2)
		_line_px(img, Vector2(x + 11, 49), Vector2(x + 22, 44), steel.darkened(0.3), 2)
	# end brackets
	for k in 14:
		_box_px(img, 2, 44 + k, 16 - k, 1, steel.darkened(0.35))
		_box_px(img, w - 18 + k, 44 + k, 16 - k, 1, steel.darkened(0.35))
	# deck
	_plate_px(img, 0, 30, w, 15, steel)
	_stripes(img, 2, 36, w - 4, 6)
	_rivet_row(img, 6, w - 6, 32, 18, steel)
	_weather(img, w, 70)
	return ImageTexture.create_from_image(img)


## War-torn iron balcony: bent railing, cracked concrete lip, rusty brackets.
func _tex_balcony(w: int) -> ImageTexture:
	var img := Image.create_empty(w, 60, false, Image.FORMAT_RGBA8)
	var iron := Color(0.17, 0.14, 0.13)
	var stone := Color(0.56, 0.47, 0.38)
	var rng := RandomNumberGenerator.new()
	rng.seed = w
	for x in range(8, w - 8, 14):
		if rng.randf() < 0.2:
			_line_px(img, Vector2(x, 30), Vector2(x + rng.randi_range(-7, 7), 18), iron, 3)
		else:
			_box_px(img, x, 8, 3, 22, iron)
			_blob(img, x + 1.5, 18.0, 4.0, 4.0, iron)
	_box_px(img, 4, 6, int(w * 0.6), 4, iron)
	_box_px(img, int(w * 0.72), 6, w - int(w * 0.72) - 4, 4, iron)
	for x in [10, w - 30]:
		_line_px(img, Vector2(x, 44), Vector2(x + 16, 44), iron, 4)
		_line_px(img, Vector2(x, 44), Vector2(x, 56), iron, 4)
		_line_px(img, Vector2(x + 16, 45), Vector2(x + 1, 56), iron, 3)
	_plate_px(img, 0, 30, w, 15, stone)
	for x in range(26, w - 10, 34):
		_box_px(img, x, 34, 2, 9, stone.darkened(0.35))
	for i in 7:
		var cx := rng.randi_range(8, w - 12)
		_line_px(img, Vector2(cx, 32), Vector2(cx + rng.randi_range(-6, 6), 42), Color(0.2, 0.16, 0.13), 1)
		_box_px(img, cx, 43, rng.randi_range(3, 7), 2, Color(0, 0, 0, 0))
	_rivet_row(img, 6, w - 6, 39, 24, Color(0.4, 0.28, 0.2))
	_weather(img, w + 1, 60)
	return ImageTexture.create_from_image(img)


func _tex_column(h: int) -> ImageTexture:
	var img := Image.create_empty(12, h, false, Image.FORMAT_RGBA8)
	_box_px(img, 2, 0, 8, h, Color(0.2, 0.18, 0.18, 0.85))
	_box_px(img, 3, 0, 2, h, Color(0.38, 0.34, 0.32, 0.85))
	for y in range(0, h - 20, 22):
		_line_px(img, Vector2(2, y), Vector2(8, y + 18), Color(0.1, 0.09, 0.09, 0.85), 2)
	_box_px(img, 0, h - 5, 12, 5, Color(0.12, 0.1, 0.1))
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- frame loop

func _physics_process(delta: float) -> void:
	if not play_started or get_tree().paused:
		return
	if is_instance_valid(player) and not player.dead:
		var target_x := player.global_position.x + player.facing * 90.0
		var cx := lerpf(camera.position.x, target_x, minf(1.0, 6.0 * delta))
		cx = clampf(cx, cam_min_x + VIEW.x * 0.5, cam_max_x)
		camera.position.x = cx
		cam_min_x = maxf(cam_min_x, cx - VIEW.x * 0.5)
	shake = maxf(0.0, shake - 40.0 * delta)
	camera.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake

	if state != "play" or boss_started or not is_instance_valid(player) or player.dead:
		return
	while wave_idx < waves.size() and player.global_position.x >= waves[wave_idx]["x"]:
		_spawn_wave(waves[wave_idx])
		wave_idx += 1
	ambient_t -= delta
	if ambient_t <= 0.0:
		ambient_t = Global.diff_value("ambient_interval")
		if get_tree().get_nodes_in_group("enemies").size() < int(Global.diff_value("ambient_cap")):
			spawn_enemy(SOLDIER, camera_right() + 60.0)
	if player.global_position.x >= BOSS_TRIGGER_X:
		_start_boss()


func _start_boss() -> void:
	boss_started = true
	cam_max_x = camera.position.x
	cam_min_x = camera.position.x - VIEW.x * 0.5
	_show_message("STAGE %d BOSS!" % Global.stage if Global.is_endless() else "WARNING!", 2.5)
	Global.play_sfx("alarm")
	get_tree().create_timer(2.5, false).timeout.connect(_spawn_boss)


func _spawn_boss() -> void:
	if state != "play" or is_instance_valid(boss):
		return
	var variant := Global.boss_variant_for_stage()
	boss = Enemy.create_boss(variant, Vector2(camera_right() + 150.0, GROUND_Y - 2.0))
	boss.died.connect(_on_boss_died)
	world.add_child(boss)
	var title := "%s  -  %s" % [Enemy.boss_name_of(variant), Enemy.boss_tag_of(variant)]
	boss_name_label.text = "%s  -  STAGE %d" % [title, Global.stage] if Global.is_endless() else title
	boss_fill.color = Enemy.boss_color_of(variant)
	boss_box.visible = true
	_show_message(Enemy.boss_name_of(variant), 2.0)


## Called by the boss as soon as its HP reaches 0: remove incoming fire so the win is safe.
func on_boss_defeated() -> void:
	boss_down = true
	for shot in get_tree().get_nodes_in_group("hostile_shots"):
		if is_instance_valid(shot):
			shot.queue_free()


func _on_boss_died() -> void:
	if state != "play":
		return
	boss_box.visible = false
	if Global.is_endless():
		_stage_cleared()
		return
	state = "victory"
	_show_message("MISSION COMPLETE!", 4.0)
	get_tree().create_timer(2.0, false).timeout.connect(_finish_run.bind(true))


## Endless mode: the boss is down. Reward the player, then roll into the next, harder stage.
func _stage_cleared() -> void:
	state = "stage_clear"
	var cleared := Global.stage
	Global.score += 1000 * cleared
	Global.grenades += 3
	if is_instance_valid(player) and not player.dead:
		player.grow_max_hp(Global.ENDLESS_HP_PER_STAGE)
	_show_message("STAGE %d CLEAR!" % cleared, 3.0)
	Global.play_sfx("victory")
	get_tree().create_timer(3.0, false).timeout.connect(_begin_next_stage)


func _begin_next_stage() -> void:
	if state != "stage_clear" or not is_inside_tree():
		return
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	tw.tween_property(_fade, "color:a", 1.0, 0.4)
	tw.tween_callback(_reset_for_stage)
	tw.tween_property(_fade, "color:a", 0.0, 0.4)
	tw.tween_callback(_stage_ready)


func _reset_for_stage() -> void:
	if state != "stage_clear" or not is_instance_valid(player):
		return
	Global.stage += 1
	for group in ["enemies", "shots", "hostile_shots", "pickups"]:
		for n in get_tree().get_nodes_in_group(group):
			if is_instance_valid(n):
				n.queue_free()
	boss = null
	boss_started = false
	boss_down = false
	wave_idx = 0
	cam_min_x = 0.0
	cam_max_x = LEVEL_W - VIEW.x * 0.5
	camera.position.x = VIEW.x * 0.5
	player.global_position = Vector2(150.0, GROUND_Y - 4.0)
	player.velocity = Vector2.ZERO
	player.invuln = 2.0
	_build_waves()
	_apply_difficulty_to_waves()
	_apply_stage_to_waves()
	_place_crates()
	ambient_t = Global.diff_value("ambient_interval") - 1.0
	boss_box.visible = false


func _stage_ready() -> void:
	if state != "stage_clear":
		return
	state = "play"
	_show_message("STAGE %d" % Global.stage, 2.0)
	Global.play_sfx("alarm")


## HP reached 0: the run ends (also in Endless); _finish_run saves the score.
func _on_player_died() -> void:
	if state != "play":
		return
	state = "gameover"
	Global.shake(12.0)
	Global.play_sfx("gameover")
	_show_message("YOU DIED", 3.0)
	get_tree().create_timer(2.0, false).timeout.connect(_finish_run.bind(false))


# ---------------------------------------------------------------- HUD

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 5
	add_child(hud)

	score_label = Global.make_label("", 34, Color(1.0, 0.9, 0.3))
	score_label.position = Vector2(24, 6)
	hud.add_child(score_label)

	kills_label = Global.make_label("", 22)
	kills_label.position = Vector2(24, 48)
	hud.add_child(kills_label)

	best_label = Global.make_label("", 18, Color(1.0, 0.85, 0.4), 4)
	best_label.position = Vector2(24, 76)
	hud.add_child(best_label)

	var hp_tag := Global.make_label("HP", 22, Color(0.7, 1.0, 0.75), 4)
	hp_tag.position = Vector2(24, 102)
	hud.add_child(hp_tag)
	var hp_bg := ColorRect.new()
	hp_bg.color = Color(0, 0, 0, 0.7)
	hp_bg.position = Vector2(66, 104)
	hp_bg.size = Vector2(224, 22)
	hud.add_child(hp_bg)
	hp_fill = ColorRect.new()
	hp_fill.color = Color(0.3, 0.9, 0.35)
	hp_fill.position = Vector2(68, 106)
	hp_fill.size = Vector2(220, 18)
	hud.add_child(hp_fill)
	hp_text = Global.make_label("", 18, Color.WHITE, 4)
	hp_text.position = Vector2(298, 102)
	hud.add_child(hp_text)

	for i in 2:   # primary / secondary weapon slots: gun picture + ammo
		var box := ColorRect.new()
		box.color = Color(0, 0, 0, 0.6)
		box.position = Vector2(24.0 + i * 258.0, 134)
		box.size = Vector2(250, 44)
		hud.add_child(box)
		slot_boxes.append(box)
		var mark := ColorRect.new()      # gold underline shown on the active slot
		mark.color = Color(1.0, 0.8, 0.2)
		mark.position = Vector2(0, 40)
		mark.size = Vector2(250, 4)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(mark)
		slot_marks.append(mark)
		var tag := Global.make_label("%d" % (i + 1), 16, Color(1.0, 0.9, 0.5), 4)
		tag.position = Vector2(6, 2)
		box.add_child(tag)
		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.position = Vector2(26, 4)
		icon.size = Vector2(84, 36)
		box.add_child(icon)
		slot_icons.append(icon)
		var sl := Global.make_label("", 24, Color.WHITE, 4)
		sl.position = Vector2(122, 6)
		box.add_child(sl)
		slot_labels.append(sl)
	grenade_label = Global.make_label("", 20)
	grenade_label.position = Vector2(24, 184)
	hud.add_child(grenade_label)
	for i in 3:   # active Emergency Merienda buffs
		var key: String = ["fishball", "kikiam", "spicy"][i]
		var bufl := Global.make_label("", 18, [Color(1.0, 0.92, 0.4), Color(0.95, 0.72, 0.45), Color(1.0, 0.5, 0.2)][i], 4)
		bufl.position = Vector2(24, 214.0 + i * 24.0)
		hud.add_child(bufl)
		buff_labels[key] = bufl
	stage_label = Global.make_label("", 30, Color(1.0, 0.6, 0.2), 6)
	stage_label.position = Vector2(0, 64)
	stage_label.size = Vector2(VIEW.x, 40)
	stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage_label.visible = Global.is_endless()
	hud.add_child(stage_label)

	msg_label = Global.make_label("", 64, Color(1.0, 0.85, 0.2), 12)
	msg_label.position = Vector2(0, 170)
	msg_label.size = Vector2(VIEW.x, 80)
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_label.modulate.a = 0.0
	hud.add_child(msg_label)

	boss_box = Control.new()
	boss_box.visible = false
	boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_box.position.x = (VIEW.x - 1280.0) * 0.5     # the bar below is laid out for 1280 wide
	hud.add_child(boss_box)
	var bb_bg := ColorRect.new()
	bb_bg.color = Color(0, 0, 0, 0.75)
	bb_bg.position = Vector2(398, 18)
	bb_bg.size = Vector2(504, 26)
	boss_box.add_child(bb_bg)
	boss_fill = ColorRect.new()
	boss_fill.color = Color(0.9, 0.15, 0.15)
	boss_fill.position = Vector2(400, 20)
	boss_fill.size = Vector2(500, 22)
	boss_box.add_child(boss_fill)
	boss_name_label = Global.make_label("BOSS TANK", 18, Color.WHITE, 4)
	boss_name_label.position = Vector2(400, 44)
	boss_box.add_child(boss_name_label)

	# top-right: sound + pause (large touch targets)
	var pause_btn := Global.make_button("PAUSE", Color(0.25, 0.35, 0.6), Vector2(110, 58), 22)
	var ins := Global.safe_insets()
	pause_btn.position = Vector2(VIEW.x - ins.y - 24.0 - 110.0, 14)
	pause_btn.pressed.connect(_toggle_pause)
	hud.add_child(pause_btn)
	hud_mute_btn = Global.make_button("", Color(0.32, 0.32, 0.38), Vector2(130, 58), 20)
	hud_mute_btn.position = Vector2(VIEW.x - ins.y - 24.0 - 110.0 - 12.0 - 130.0, 14)
	hud_mute_btn.pressed.connect(_toggle_mute)
	hud.add_child(hud_mute_btn)
	pause_btn.focus_mode = Control.FOCUS_NONE   # Tab is the weapon switch key
	hud_mute_btn.focus_mode = Control.FOCUS_NONE
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.size = VIEW
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_fade)
	_refresh_mute_buttons()
	if ins.x > 0.0:      # keep the left-hand HUD out of a camera notch / rounded corner
		for c in hud.get_children():
			if c is Control and c != _fade and (c as Control).position.x < 400.0 and (c as Control).size.x < VIEW.x * 0.8 and c != boss_box:
				(c as Control).position.x += ins.x


func _process(_delta: float) -> void:
	if not built:
		return      # HUD is still being built behind the loading screen
	score_label.text = "SCORE %06d" % Global.score
	kills_label.text = "KILLS %d   |   %s" % [Global.kills, Global.difficulty_name()]
	if Global.is_endless():
		stage_label.text = "STAGE %d" % Global.stage
	if run_best <= 0:
		best_label.text = "SET YOUR FIRST RECORD!"
	elif Global.score > run_best:
		best_label.text = "NEW RECORD!  (was %06d)" % run_best
		best_label.add_theme_color_override("font_color", Color(0.5, 1.0, 0.55))
	else:
		best_label.text = "RECORD TO BEAT  %06d" % run_best
	for i in 2:
		var w: int = Global.slot_weapon[i]
		var active: bool = i == Global.active_slot
		var ammo_text := "--"
		if w == Global.W_PISTOL:
			ammo_text = "INF"
		elif w != Global.W_NONE:
			ammo_text = str(Global.slot_ammo[i])
		slot_icons[i].texture = _weapon_icon(w)
		slot_icons[i].modulate = Color.WHITE if active else Color(0.55, 0.55, 0.6, 0.8)
		slot_labels[i].text = ammo_text
		slot_labels[i].modulate = Color.WHITE if active else Color(0.7, 0.7, 0.75)
		slot_boxes[i].color = Color(0.55, 0.4, 0.05, 0.85) if active else Color(0, 0, 0, 0.55)
		slot_marks[i].visible = active
	grenade_label.text = "GRENADES %d" % Global.grenades
	if is_instance_valid(player):
		var names := {"fishball": "FISHBALL RUSH", "kikiam": "KIKIAM SHIELD", "spicy": "SPICY FIRE"}
		for key in buff_labels:
			var left: float = player.buffs[key]
			var bl: Label = buff_labels[key]
			bl.visible = left > 0.0
			if left > 0.0:
				bl.text = "%s  %.1fs" % [names[key], left]
		hp_fill.size.x = 220.0 * clampf(float(player.hp) / float(player.max_hp), 0.0, 1.0)
		hp_text.text = "%d/%d" % [maxi(player.hp, 0), player.max_hp]
	if is_instance_valid(boss):
		boss_fill.size.x = 500.0 * clampf(float(boss.hp) / float(boss.max_hp), 0.0, 1.0)
	if state == "play" and not _record_announced and run_best > 0 and Global.score > run_best:
		_record_announced = true
		_show_message("NEW PERSONAL BEST!", 2.0)
		Global.play_sfx("record")


func _show_message(text: String, secs: float) -> void:
	msg_label.text = text
	msg_label.modulate.a = 1.0
	if _msg_tween != null and _msg_tween.is_valid():
		_msg_tween.kill()
	_msg_tween = create_tween()
	_msg_tween.set_pause_mode(Tween.TWEEN_PAUSE_STOP)   # the level node never pauses, its message should
	_msg_tween.tween_interval(secs)
	_msg_tween.tween_property(msg_label, "modulate:a", 0.0, 0.5)


# ---------------------------------------------------------------- pause / restart / mute

func _build_pause_menu() -> void:
	pause_layer = CanvasLayer.new()
	pause_layer.layer = 20
	pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_layer.visible = false
	add_child(pause_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.size = VIEW
	pause_layer.add_child(dim)
	var cc := CenterContainer.new()
	cc.size = VIEW
	pause_layer.add_child(cc)
	_pause_panel = cc
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	cc.add_child(vb)
	var title := Global.make_label("PAUSED", 72, Color(1.0, 0.85, 0.2), 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var resume := Global.make_button("RESUME", Color(0.15, 0.55, 0.25), Vector2(340, 64), 28)
	resume.pressed.connect(_toggle_pause)
	vb.add_child(resume)
	var restart := Global.make_button("RESTART RUN", Color(0.75, 0.45, 0.1), Vector2(340, 64), 28)
	restart.pressed.connect(_restart_run)
	vb.add_child(restart)
	pause_mute_btn = Global.make_button("", Color(0.32, 0.32, 0.38), Vector2(340, 64), 28)
	pause_mute_btn.pressed.connect(_toggle_mute)
	vb.add_child(pause_mute_btn)
	var layout_btn := Global.make_button("CONTROLS LAYOUT", Color(0.3, 0.5, 0.55), Vector2(340, 64), 28)
	layout_btn.pressed.connect(_open_controls_editor)
	vb.add_child(layout_btn)
	var menu := Global.make_button("MAIN MENU", Color(0.25, 0.35, 0.6), Vector2(340, 64), 28)
	menu.pressed.connect(_quit_to_menu)
	vb.add_child(menu)
	_refresh_mute_buttons()


func _toggle_pause() -> void:
	if state != "play" or not play_started:
		return
	var now_paused := not get_tree().paused
	for action in ["ui_left", "ui_right", "ui_up", "ui_down", "shoot", "jump", "grenade", "switch_weapon"]:
		Input.action_release(action)   # avoid stuck keys / touch buttons across the pause
	get_tree().paused = now_paused
	pause_layer.visible = now_paused
	Global.play_sfx("click")


func _toggle_mute() -> void:
	Global.set_muted(not Global.muted)
	_refresh_mute_buttons()
	Global.play_sfx("click")


func _refresh_mute_buttons() -> void:
	var label := "SOUND: OFF" if Global.muted else "SOUND: ON"
	if hud_mute_btn != null:
		hud_mute_btn.text = "SFX OFF" if Global.muted else "SFX ON"
	if pause_mute_btn != null:
		pause_mute_btn.text = label


func _restart_run() -> void:
	Global.play_sfx("click")
	Global.goto_game(self)


func _quit_to_menu() -> void:
	if Global.score > 0:
		Global.submit_score(Global.score, Global.kills, false)
	Global.goto_menu(self)


# ---------------------------------------------------------------- end of run

func _finish_run(won: bool) -> void:
	if state == "ended":
		return
	state = "ended"
	for action in ["ui_left", "ui_right", "ui_up", "ui_down", "shoot", "jump", "grenade"]:
		Input.action_release(action)
	if is_instance_valid(touch):
		touch.visible = false
	Global.play_sfx("victory" if won else "gameover")
	var res: Dictionary = Global.submit_score(Global.score, Global.kills, won)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.size = VIEW
	hud.add_child(dim)
	var cc := CenterContainer.new()
	cc.size = VIEW
	hud.add_child(cc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	cc.add_child(vb)

	var title := Global.make_label("MISSION COMPLETE" if won else "GAME OVER", 72, Color(0.4, 1.0, 0.5) if won else Color(1.0, 0.3, 0.25), 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var who := Global.make_label("%s  -  SCORE %06d   KILLS %d   (%s)" % [res["name"], res["score"], res["kills"], Global.difficulty_name(int(res["difficulty"]))], 32, Color(1.0, 0.9, 0.3))
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(who)
	if Global.is_endless():
		var sl := Global.make_label("REACHED STAGE %d" % Global.stage, 34, Color(1.0, 0.6, 0.2))
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(sl)

	var prev := int(res["previous_best"])
	var rec_text := ""
	var rec_color := Color(0.85, 0.9, 1.0)
	if bool(res["new_record"]):
		rec_text = "NEW PERSONAL RECORD!" + ("   (previous best %06d)" % prev if prev > 0 else "")
		rec_color = Color(0.5, 1.0, 0.55)
	elif prev > 0:
		rec_text = "Record to beat: %06d" % prev
	if rec_text != "":
		var rl := Global.make_label(rec_text, 28, rec_color)
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(rl)
	if int(res["rank"]) > 0:
		var rk := Global.make_label("LEADERBOARD RANK  #%d" % int(res["rank"]), 28, Color(1.0, 0.85, 0.4))
		rk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(rk)

	var again := Global.make_button("PLAY AGAIN", Color(0.15, 0.55, 0.25), Vector2(340, 64), 28)
	again.pressed.connect(_restart_run)
	vb.add_child(again)
	var menu := Global.make_button("MAIN MENU", Color(0.25, 0.35, 0.6), Vector2(340, 64), 28)
	menu.pressed.connect(_go_menu)
	vb.add_child(menu)
	return_label = Global.make_label("Returning to the main menu in %d..." % _return_left, 20, Color(0.8, 0.85, 0.95), 4)
	return_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(return_label)
	get_tree().create_timer(1.0, false).timeout.connect(_tick_return)


func _go_menu() -> void:
	Global.play_sfx("click")
	Global.goto_menu(self)


func _tick_return() -> void:
	if state != "ended" or not is_inside_tree():
		return
	_return_left -= 1
	if not is_instance_valid(return_label):
		return
	if _return_left <= 0:
		Global.goto_menu(self)
		return
	return_label.text = "Returning to the main menu in %d..." % _return_left
	get_tree().create_timer(1.0, false).timeout.connect(_tick_return)


# ---------------------------------------------------------------- touch controls

## Builds every touch button at the player's saved position (or the default one).
func _build_touch_controls() -> void:
	touch = CanvasLayer.new()
	touch.layer = 10
	touch.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(touch)
	_touch_nodes.clear()
	for id in Global.TOUCH_ORDER:
		_touch_button(id)


func _touch_button(id: String) -> void:
	var spec: Dictionary = Global.TOUCH_BUTTONS[id]
	var tex_radius := roundi(float(spec["radius"]) * Global.TOUCH_TEX_OVERSAMPLE)   # drawn big, only ever scaled down
	var glyph := str(spec["glyph"])
	var text := str(spec["text"])
	var color: Color = spec["color"]
	var b := TouchScreenButton.new()
	b.texture_normal = _btn_tex(tex_radius, color, false, glyph)
	b.texture_pressed = _btn_tex(tex_radius, color, true, glyph)
	var shape := CircleShape2D.new()
	shape.radius = float(tex_radius) * 1.05          # the node scale shrinks / grows the hit area with the picture
	b.shape = shape
	b.shape_visible = false
	b.action = str(spec["action"])
	b.passby_press = glyph != ""
	if text != "":
		var base_font := 18 if float(spec["radius"]) < 50.0 else 21
		var l := Global.make_label(text, roundi(base_font * Global.TOUCH_TEX_OVERSAMPLE), Color.WHITE, 8)
		l.size = Vector2(tex_radius * 2, tex_radius * 2)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(l)
	touch.add_child(b)
	_touch_nodes[id] = b
	_place_touch_button(id)


## Position + size of one touch button from the saved layout (centre, size multiplier, wide-screen anchoring).
func _place_touch_button(id: String) -> void:
	var b: TouchScreenButton = _touch_nodes.get(id)
	if not is_instance_valid(b):
		return
	var tex_radius := roundi(float(Global.TOUCH_BUTTONS[id]["radius"]) * Global.TOUCH_TEX_OVERSAMPLE)
	var node_scale := Global.get_touch_scale(id) / Global.TOUCH_TEX_OVERSAMPLE
	b.scale = Vector2.ONE * node_scale
	b.position = Global.get_touch_pos(id) - Vector2(tex_radius, tex_radius) * node_scale


## Moves / resizes the existing touch buttons to the saved layout (called after the layout editor closes).
func _apply_touch_layout() -> void:
	for id in _touch_nodes:
		_place_touch_button(id)


## Opens the Controls Layout editor from the pause menu.
func _open_controls_editor() -> void:
	if is_instance_valid(_controls_editor) or pause_layer == null:
		return
	Global.play_sfx("click")
	_controls_editor = ControlsEditor.new()
	_controls_editor.closed.connect(_on_controls_editor_closed)
	pause_layer.add_child(_controls_editor)
	if is_instance_valid(_pause_panel):
		_pause_panel.visible = false
	if is_instance_valid(touch):
		touch.visible = false     # the editor draws its own copies of the buttons


func _on_controls_editor_closed() -> void:
	_apply_touch_layout()
	if is_instance_valid(_pause_panel):
		_pause_panel.visible = true
	if is_instance_valid(touch) and state == "play":
		touch.visible = true


func _btn_tex(radius: int, color: Color, pressed: bool, glyph: String) -> ImageTexture:
	return Global.touch_button_texture(radius, color, pressed, glyph)


# ---------------------------------------------------------------- background (procedural, layered)

func _build_background() -> void:
	var pb := ParallaxBackground.new()
	add_child(pb)
	_add_parallax(pb, _tex_sky(), 0.0)
	_add_parallax(pb, _tex_industry(), 0.12)
	_add_parallax(pb, _tex_ridge(), 0.22)
	_add_parallax(pb, _tex_ruins(), 0.38)
	_add_parallax(pb, _tex_frontline(), 0.62)
	_build_atmosphere()


func _add_parallax(pb: ParallaxBackground, tex: Texture2D, scale_x: float) -> void:
	var layer := ParallaxLayer.new()
	layer.motion_scale = Vector2(scale_x, 1.0)
	if scale_x > 0.0:
		layer.motion_mirroring = Vector2(tex.get_width(), 0)
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.centered = false
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if scale_x <= 0.0:      # the sky does not scroll: stretch it over the whole visible screen
		spr.scale = Vector2(VIEW.x / float(tex.get_width()), VIEW.y / float(tex.get_height()))
		spr.position = Vector2(0.0, 720.0 - VIEW.y)
	layer.add_child(spr)
	pb.add_child(layer)


## Dust drifting across the screen plus a soft vignette. Both sit under the HUD and stay very subtle.
func _build_atmosphere() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 3
	layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(layer)
	var dust := CPUParticles2D.new()
	dust.position = VIEW * 0.5
	dust.amount = 45
	dust.lifetime = 9.0
	dust.preprocess = 9.0
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(VIEW.x * 0.5 + 60.0, VIEW.y * 0.5 + 20.0)
	dust.direction = Vector2(-1.0, 0.15)
	dust.spread = 15.0
	dust.gravity = Vector2.ZERO
	dust.initial_velocity_min = 40.0
	dust.initial_velocity_max = 110.0
	dust.scale_amount_min = 1.5
	dust.scale_amount_max = 3.5
	dust.color = Color(1.0, 0.88, 0.65, 0.2)
	layer.add_child(dust)

	var vig := Image.create_empty(128, 72, false, Image.FORMAT_RGBA8)
	for y in 72:
		for x in 128:
			var nx := (float(x) / 127.0 - 0.5) * 2.0
			var ny := (float(y) / 71.0 - 0.5) * 2.0
			var d := sqrt(nx * nx + ny * ny)
			vig.set_pixel(x, y, Color(0.06, 0.03, 0.02, smoothstep(0.7, 1.45, d) * 0.45))
	var vignette := TextureRect.new()
	vignette.texture = ImageTexture.create_from_image(vig)
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.size = VIEW
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(vignette)


# ---- image helpers

func _blend_px(img: Image, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	img.set_pixel(x, y, img.get_pixel(x, y).blend(c))


func _blob(img: Image, cx: float, cy: float, rx: float, ry: float, c: Color, soft: bool = false) -> void:
	for y in range(int(cy - ry), int(cy + ry) + 1):
		for x in range(int(cx - rx), int(cx + rx) + 1):
			var nx := (x - cx) / rx
			var ny := (y - cy) / ry
			var d := nx * nx + ny * ny
			if d <= 1.0:
				var col := c
				if soft:
					col.a = c.a * (1.0 - d)
				_blend_px(img, x, y, col)


func _line_px(img: Image, a: Vector2, b: Vector2, col: Color, thick: int = 2) -> void:
	var steps := maxi(1, int(a.distance_to(b)))
	for i in steps + 1:
		var p := a.lerp(b, float(i) / float(steps))
		img.fill_rect(Rect2i(int(p.x), int(p.y), thick, thick), col)


func _wire(img: Image, a: Vector2, b: Vector2, sag: float, col: Color) -> void:
	for i in 41:
		var t := float(i) / 40.0
		var p := a.lerp(b, t)
		p.y += sin(t * PI) * sag
		img.fill_rect(Rect2i(int(p.x), int(p.y), 2, 1), col)


# ---- layer 0: gritty smoky sky

func _tex_sky() -> ImageTexture:
	var img := Image.create_empty(1280, 720, false, Image.FORMAT_RGBA8)
	var c0 := Color(0.16, 0.17, 0.21)
	var c1 := Color(0.46, 0.34, 0.30)
	var c2 := Color(0.86, 0.58, 0.32)
	var c3 := Color(0.97, 0.78, 0.47)
	for y in 720:
		var t := float(y) / 720.0
		var c := c0
		if t < 0.45:
			c = c0.lerp(c1, t / 0.45)
		elif t < 0.8:
			c = c1.lerp(c2, (t - 0.45) / 0.35)
		else:
			c = c2.lerp(c3, (t - 0.8) / 0.2)
		img.fill_rect(Rect2i(0, y, 1280, 1), c)
	_blob(img, 900, 470, 230, 230, Color(1.0, 0.8, 0.5, 0.35), true)
	_blob(img, 900, 470, 62, 62, Color(1.0, 0.93, 0.72, 0.95))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 9:
		_blob(img, rng.randi_range(0, 1280), rng.randi_range(90, 400), rng.randi_range(160, 300), rng.randi_range(9, 18), Color(0.22, 0.18, 0.2, 0.35), true)
	for k in 3:
		var px := 180.0 + k * 420.0
		for j in 14:
			_blob(img, px + sin(j * 0.7) * 16.0 + j * 7.0, 640.0 - j * 34.0, 24.0 + j * 3.0, 22.0 + j * 2.0, Color(0.1, 0.08, 0.08, 0.22), true)
	_blob(img, 330, 585, 70, 38, Color(1.0, 0.5, 0.1, 0.4), true)
	return ImageTexture.create_from_image(img)


# ---- layer 1: distant industrial silhouettes

func _tex_industry() -> ImageTexture:
	var img := Image.create_empty(1280, 720, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var col := Color(0.40, 0.30, 0.30)
	var x := 10
	while x < 1200:
		var kind := rng.randi_range(0, 3)
		var w := 0
		if kind == 0:
			w = rng.randi_range(170, 250)
			_sil_factory(img, x, w, rng.randi_range(90, 140), col)
		elif kind == 1:
			w = 130
			_sil_crane(img, x + 70, col)
		elif kind == 2:
			w = 90
			_sil_water_tower(img, x, col)
		else:
			w = 160
			_sil_gas_tank(img, x + 80, col)
		x += w + rng.randi_range(30, 110)
	return ImageTexture.create_from_image(img)


func _sil_factory(img: Image, x: int, w: int, h: int, col: Color) -> void:
	var top := HORIZON - h
	img.fill_rect(Rect2i(x, top, w, 720 - top), col)
	var tx := 0
	while tx < w - 30:
		for i in 30:
			var hh := int(i * 0.55)
			img.fill_rect(Rect2i(x + tx + i, top - hh, 1, hh + 1), col)
		tx += 30
	for cx in [x + 18, x + w - 40]:
		img.fill_rect(Rect2i(cx, top - 100, 14, 100), col)
		img.fill_rect(Rect2i(cx - 2, top - 106, 18, 7), col.darkened(0.15))
		for j in 3:
			_blob(img, cx + 7.0 + j * 14.0, top - 120.0 - j * 26.0, 18.0 + j * 6.0, 13.0 + j * 4.0, Color(0.18, 0.15, 0.15, 0.32), true)
	for wx in range(x + 12, x + w - 16, 22):
		img.fill_rect(Rect2i(wx, top + 18, 10, 8), col.lightened(0.12))


func _sil_crane(img: Image, x: int, col: Color) -> void:
	var base := HORIZON
	img.fill_rect(Rect2i(x, base - 240, 8, 320), col)
	img.fill_rect(Rect2i(x - 70, base - 240, 200, 7), col)
	img.fill_rect(Rect2i(x + 96, base - 234, 28, 20), col)
	img.fill_rect(Rect2i(x - 6, base - 262, 20, 22), col)
	_line_px(img, Vector2(x + 4, base - 240), Vector2(x - 66, base - 232), col, 2)
	_line_px(img, Vector2(x + 4, base - 262), Vector2(x + 110, base - 238), col, 2)
	_line_px(img, Vector2(x - 56, base - 233), Vector2(x - 56, base - 140), col.lightened(0.1), 1)
	img.fill_rect(Rect2i(x - 62, base - 140, 12, 10), col)
	for k in range(0, 240, 24):
		_line_px(img, Vector2(x, base - k), Vector2(x + 8, base - k - 24), col.lightened(0.1), 1)


func _sil_water_tower(img: Image, x: int, col: Color) -> void:
	_blob(img, x + 40.0, HORIZON - 110.0, 34.0, 26.0, col)
	_line_px(img, Vector2(x + 14, HORIZON - 92), Vector2(x + 4, HORIZON + 20), col, 4)
	_line_px(img, Vector2(x + 66, HORIZON - 92), Vector2(x + 76, HORIZON + 20), col, 4)
	_line_px(img, Vector2(x + 8, HORIZON - 60), Vector2(x + 72, HORIZON - 30), col.lightened(0.1), 2)
	for i in 40:
		var hh := int((1.0 - absf(i - 20.0) / 20.0) * 14.0)
		img.fill_rect(Rect2i(x + 20 + i, HORIZON - 136 - hh, 1, hh + 2), col)


func _sil_gas_tank(img: Image, cx: int, col: Color) -> void:
	_blob(img, cx, HORIZON - 70.0, 62.0, 62.0, col)
	_line_px(img, Vector2(cx - 40, HORIZON - 20), Vector2(cx - 50, HORIZON + 30), col, 5)
	_line_px(img, Vector2(cx + 40, HORIZON - 20), Vector2(cx + 50, HORIZON + 30), col, 5)
	_line_px(img, Vector2(cx + 20, HORIZON - 130), Vector2(cx + 20, HORIZON - 60), col.lightened(0.12), 1)


# ---- layer 2: far ridge with bunkers and watch towers

func _tex_ridge() -> ImageTexture:
	var w := 1280
	var img := Image.create_empty(w, 720, false, Image.FORMAT_RGBA8)
	var col := Color(0.34, 0.29, 0.25)
	for x in w:
		var a := TAU * x / float(w)
		var h := 40.0 * sin(a * 2.0 + 1.0) + 24.0 * sin(a * 5.0 + 2.0) + 12.0 * sin(a * 11.0)
		var top := int(500.0 - h)
		img.fill_rect(Rect2i(x, top, 1, 720 - top), col)
		img.fill_rect(Rect2i(x, top, 1, 3), col.lightened(0.2))
	for tx in [210, 760, 1110]:   # watch towers
		var ty := 470
		img.fill_rect(Rect2i(tx, ty, 5, 50), col.darkened(0.2))
		img.fill_rect(Rect2i(tx + 20, ty, 5, 50), col.darkened(0.2))
		img.fill_rect(Rect2i(tx - 6, ty - 14, 38, 14), col.darkened(0.25))
		img.fill_rect(Rect2i(tx - 10, ty - 18, 46, 4), col.darkened(0.3))
	return ImageTexture.create_from_image(img)


# ---- layer 3: ruined buildings (windows are real holes so you see the layers behind)

func _tex_ruins() -> ImageTexture:
	var img := Image.create_empty(1280, 720, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var col := Color(0.25, 0.21, 0.2)
	var x := 0
	while x < 1280:
		var bw := rng.randi_range(80, 150)
		var bh := rng.randi_range(110, 250)
		var top := HORIZON - bh
		var jag := 0
		for ix in bw:
			if ix % 7 == 0:
				jag = rng.randi_range(0, 34)
			img.fill_rect(Rect2i(x + ix, top + jag, 1, 720 - top - jag), col)
		for wy in range(top + 50, HORIZON - 20, 30):
			for wx in range(x + 12, x + bw - 18, 26):
				if rng.randf() < 0.55:
					img.fill_rect(Rect2i(wx, wy, 12, 16), Color(0, 0, 0, 0))
		for r in rng.randi_range(0, 3):
			var rx := x + rng.randi_range(4, bw - 6)
			_line_px(img, Vector2(rx, top + 20), Vector2(rx + rng.randi_range(-6, 6), top - rng.randi_range(10, 30)), col.darkened(0.25), 2)
		x += bw + rng.randi_range(-10, 24)
	return ImageTexture.create_from_image(img)


# ---- layer 4: front-line hills, telegraph poles, wrecked tank (kept below the action)

func _tex_frontline() -> ImageTexture:
	var img := Image.create_empty(1280, 720, false, Image.FORMAT_RGBA8)
	var col := Color(0.2, 0.18, 0.13)
	var base := 590
	for x in 1280:
		var a := TAU * x / 1280.0
		var top := int(float(base) - 12.0 * sin(a * 3.0) - 7.0 * sin(a * 8.0 + 1.0))
		img.fill_rect(Rect2i(x, top, 1, 720 - top), col)
		img.fill_rect(Rect2i(x, top, 1, 3), col.lightened(0.18))
	var pole_col := col.darkened(0.25)
	for px in [120, 520, 920]:
		img.fill_rect(Rect2i(px, base - 150, 6, 150), pole_col)
		img.fill_rect(Rect2i(px - 16, base - 148, 38, 5), pole_col)
		img.fill_rect(Rect2i(px - 10, base - 132, 26, 4), pole_col)
		for k in [-13, 19]:
			_wire(img, Vector2(px + k, base - 146), Vector2(px + 400 + k, base - 146), 26.0, pole_col)
	var tx := 700
	img.fill_rect(Rect2i(tx - 4, base - 14, 118, 14), pole_col)
	img.fill_rect(Rect2i(tx, base - 30, 110, 18), pole_col)
	_blob(img, tx + 55.0, base - 34.0, 28.0, 12.0, pole_col)
	_line_px(img, Vector2(tx + 70, base - 38), Vector2(tx + 128, base - 62), pole_col, 4)
	return ImageTexture.create_from_image(img)


# ---- ground: dusty strip with a trench band, plus non-colliding battlefield props

func _tex_ground() -> ImageTexture:
	var img := Image.create_empty(128, 200, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.52, 0.41, 0.27))
	img.fill_rect(Rect2i(0, 0, 128, 8), Color(0.68, 0.56, 0.34))
	img.fill_rect(Rect2i(0, 8, 128, 4), Color(0.38, 0.29, 0.18))
	img.fill_rect(Rect2i(0, 70, 128, 34), Color(0.36, 0.28, 0.18))      # trench band
	for px in range(0, 128, 16):
		img.fill_rect(Rect2i(px, 70, 3, 34), Color(0.28, 0.2, 0.12))    # trench planks
	img.fill_rect(Rect2i(0, 70, 128, 3), Color(0.25, 0.19, 0.11))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 90:
		var px := rng.randi_range(0, 125)
		var py := rng.randi_range(14, 195)
		var s := rng.randi_range(2, 5)
		img.fill_rect(Rect2i(px, py, s, maxi(1, s - 1)), Color(0.42, 0.32, 0.2) if rng.randf() < 0.6 else Color(0.62, 0.5, 0.31))
	for i in 10:   # tufts of dry grass on the lip
		var gx := rng.randi_range(2, 120)
		img.fill_rect(Rect2i(gx, 0, 1, 4), Color(0.5, 0.5, 0.25))
		img.fill_rect(Rect2i(gx + 2, 0, 1, 3), Color(0.45, 0.45, 0.22))
	return ImageTexture.create_from_image(img)


func _build_ground_details() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var x := 300.0
	while x < LEVEL_W + 300.0:
		var tex := _tex_decor(rng.randi_range(0, 3))
		var spr := Sprite2D.new()
		spr.texture = tex
		spr.centered = false
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.position = Vector2(x, GROUND_Y - tex.get_height() + 6.0)
		spr.z_index = -1
		spr.modulate = Color(0.85, 0.82, 0.78)   # slightly muted so characters stay readable
		world.add_child(spr)
		x += rng.randf_range(170.0, 390.0)
	var crater := _tex_decor(4)
	var cx := 500.0
	while cx < LEVEL_W:
		var cs := Sprite2D.new()
		cs.texture = crater
		cs.centered = false
		cs.position = Vector2(cx, GROUND_Y - 4.0)
		cs.z_index = -1
		world.add_child(cs)
		cx += rng.randf_range(420.0, 800.0)


func _tex_decor(kind: int) -> ImageTexture:
	var img: Image
	if kind == 0:     # tank trap (czech hedgehog)
		img = Image.create_empty(60, 44, false, Image.FORMAT_RGBA8)
		var c := Color(0.2, 0.2, 0.22)
		_line_px(img, Vector2(6, 40), Vector2(54, 4), c, 4)
		_line_px(img, Vector2(6, 4), Vector2(54, 40), c, 4)
		_line_px(img, Vector2(30, 2), Vector2(30, 42), c, 4)
	elif kind == 1:   # oil barrels
		img = Image.create_empty(64, 40, false, Image.FORMAT_RGBA8)
		for bx in [4, 34]:
			img.fill_rect(Rect2i(bx, 6, 24, 34), Color(0.5, 0.22, 0.15))
			img.fill_rect(Rect2i(bx, 12, 24, 3), Color(0.3, 0.12, 0.08))
			img.fill_rect(Rect2i(bx, 28, 24, 3), Color(0.3, 0.12, 0.08))
			img.fill_rect(Rect2i(bx, 6, 24, 3), Color(0.62, 0.3, 0.2))
	elif kind == 2:   # barbed wire
		img = Image.create_empty(130, 40, false, Image.FORMAT_RGBA8)
		var wc := Color(0.18, 0.16, 0.14)
		for px in [6, 62, 118]:
			img.fill_rect(Rect2i(px, 8, 4, 32), Color(0.3, 0.22, 0.14))
		for i in 65:
			var wx := 6 + i * 2
			var wy := 16 + int(sin(i * 0.9) * 6.0)
			img.fill_rect(Rect2i(wx, wy, 2, 2), wc)
			img.fill_rect(Rect2i(wx, 26 + int(sin(i * 0.9 + 1.5) * 5.0), 2, 2), wc)
			if i % 6 == 0:
				_line_px(img, Vector2(wx, wy - 3), Vector2(wx + 3, wy + 4), wc, 1)
	elif kind == 3:   # background sandbag mound
		img = Image.create_empty(120, 36, false, Image.FORMAT_RGBA8)
		for row in 3:
			var count := 5 - row
			for i in count:
				_blob(img, 60.0 + (i - (count - 1) * 0.5) * 22.0, 30.0 - row * 10.0, 12.0, 6.0, Color(0.55, 0.5, 0.36))
				_blob(img, 60.0 + (i - (count - 1) * 0.5) * 22.0, 28.0 - row * 10.0, 10.0, 3.0, Color(0.66, 0.6, 0.44, 0.8))
	else:             # crater shadow lying on the ground
		img = Image.create_empty(150, 14, false, Image.FORMAT_RGBA8)
		_blob(img, 75.0, 7.0, 74.0, 6.0, Color(0.15, 0.1, 0.06, 0.65), true)
	return ImageTexture.create_from_image(img)
