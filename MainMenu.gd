extends Control
## Title screen: pilot name, difficulty, START, sound toggle, leaderboard, plus the
## "Customize Face" and "How to Play" popups. All artwork is drawn in code.
## Optional fonts: drop .ttf / .otf files into res://assets/fonts/. A file with "title" in its
## name is used for headings and buttons; any other file is used for body text.
## Attach to the Control root of res://Main.tscn. Every control below is created in code - no extra nodes needed.

const SLOTS := [
	["hero", "HERO FACE"],
	["enemy", "ENEMY SOLDIER FACE"],
	["boss", "FINAL BOSS FACE"],
]
const BOARD_ROWS := 10
const DIFFICULTY_COLORS := [Color(0.15, 0.55, 0.3), Color(0.2, 0.4, 0.8), Color(0.75, 0.22, 0.18), Color(0.5, 0.2, 0.7)]
const DIFFICULTY_TAGS := ["EZY", "NRM", "HRD", "END"]
const FONT_DIRS := ["res://assets/fonts/", "res://fonts/"]
const STEEL := Color(0.16, 0.17, 0.19)
const BRASS := Color(0.78, 0.6, 0.25)
const BRASS_LIGHT := Color(1.0, 0.86, 0.5)
const IRON := Color(0.06, 0.06, 0.07)
const SIDE_MARGIN := 162          # space left free at both sides for the artwork
## Modular face builder tabs: [tab id, caption, [[option key, row title], ...]]
const FACE_TABS := [
	["head", "HEAD", [["head", "HEAD SHAPE"]]],
	["skin", "SKIN", [["skin", "SKIN TONE"]]],
	["eyes", "EYES", [["eyes", "EYES"], ["brows", "EYEBROWS"]]],
	["mouth", "MOUTH", [["mouth", "EXPRESSION"]]],
	["hair", "HAIR", [["hair", "HAIR STYLE"], ["hair_color", "HAIR COLOR"], ["gear", "HEADGEAR"], ["gear_color", "GEAR COLOR"]]],
	["extras", "EXTRAS", [["detail", "FACE DETAIL"]]],
]
## In-game Terms and Conditions (plain text, shown in a scrollable popup). Bump Global.TERMS_VERSION after editing.
const TERMS_SUMMARY := "Face and Fury is a free, offline game made for your personal fun. Play fair, don't copy or hack it, and only use photos you have permission to use."
const TERMS_SECTIONS := [
	["1. LICENSE TO PLAY", "We give you a personal, non-commercial, non-transferable license to play Face and Fury on your own Android device. You do not own the game."],
	["2. OWNERSHIP", "All code, art, characters, generated visuals, audio and the name \"Face and Fury\" belong to the Developers, Kent Ivan Agno and Piolo Comiso. Photos you choose stay yours."],
	["3. YOUR PHOTOS", "Only use photos you own or have permission to use, and only of people who agree to appear in the game. No unlawful, hateful or explicit images."],
	["4. FAIR PLAY", "Do not modify, crack or repackage the APK. Do not reverse engineer the game, cheat, tamper with scores or save files, or exploit bugs on purpose (please report them instead). Do not share or sell the game outside official channels. We may reset your scores or end your license if you break these rules."],
	["5. ADS AND PURCHASES", "The game currently has no ads, no in-app purchases and needs no account. If that ever changes, we will update these Terms and the store listing first."],
	["6. YOUR DATA", "Your name, scores, settings, custom faces and photos stay on your device. We do not collect them. Clearing the game's data or uninstalling removes them."],
	["7. UPDATES AND AVAILABILITY", "The game is provided \"AS IS\", without warranties. Features, balance and availability may change with updates. We cannot promise it will be bug-free or that your progress will never be lost."],
	["8. LIABILITY", "To the fullest extent allowed by law, the Developers are not liable for indirect or consequential damages, lost data or device problems from playing. Your consumer rights under Philippine law that cannot be waived are not affected. Play safely and take breaks."],
	["9. AGE", "The game has cartoon action violence. If you are under 18, ask a parent or guardian before playing."],
	["10. LAW AND CONTACT", "These Terms follow the laws of the Republic of the Philippines. We may update them, and continuing to play means you accept the changes.\nQuestions: kentagno9@gmail.com or comisopiolo4@gmail.com"],
]
const TERMS_ACCEPT := "By tapping \"Accept\" or playing Face and Fury, you agree to these Terms and Conditions."

const DIFFICULTY_HINTS := [
	"More HP, slower enemies, longer warnings.",
	"The standard mission.",
	"Tougher, faster enemies that hit harder.",
	"One life. Endless stages, a Boss each; +15 max HP per stage.",
]

var _status: Label
var _dialog: FileDialog
var _name_edit: LineEdit
var _best_label: Label
var _last_label: Label
var _board_grid: GridContainer
var _mute_btn: Button
var _difficulty_buttons: Array[Button] = []
var _difficulty_hint: Label
var _bar_label: Label            # bottom status / mode bar
var _title_font: Font
var _starting := false          # a mission start is in progress (the loading screen is up)
var _body_font: Font

# popups
var _face_popup: Control
var _help_popup: Control
var _terms_popup: Control
var _terms_scroll: ScrollContainer
var _terms_accept_btn: Button
var _terms_decline_btn: Button
var _terms_required := false     # first launch / updated Terms: the player must accept
var _slot_buttons := {}          # slot -> Button (thumbnail + name)
var _preview: TextureRect
var _zoom_slider: HSlider
var _x_slider: HSlider
var _y_slider: HSlider
var _strength_slider: HSlider
var _bg_toggle: CheckButton
var _rebuild_timer: Timer

# modular face builder + controls editor
var _face_mode := "photo"
var _modular_cfg := {}
var _modular_dirty := false
var _mode_buttons := {}          # face mode -> Button
var _photo_panel: Control        # photo controls (right side of the face popup)
var _modular_panel: Control      # modular builder (right side of the face popup)
var _mod_tab := "head"
var _mod_tab_buttons := {}       # tab id -> Button
var _mod_content: VBoxContainer
var _mod_value_labels := {}      # option key -> Label
var _mod_swatches := {}          # option key -> Array of Buttons
var _controls_editor: ControlsEditor

# face being edited
var _slot := "hero"
var _pending_slot := ""
var _source: Image               # untouched photo (null = nothing adjustable)
var _prepared: Image             # photo after optional background removal
var _dirty := false


func _ready() -> void:
	add_to_group("menu")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if OS.get_name() == "Android":
		OS.request_permissions()
	_title_font = _load_font(true)
	Global.ui_title_font = _title_font      # the loading screen reuses the arcade font
	_body_font = _load_font(false)
	var menu_theme := Theme.new()
	menu_theme.default_font = _body_font      # inherited by every child control
	theme = menu_theme
	_build_ui()
	_build_face_popup()
	_build_help_popup()
	_build_dialog()
	_build_terms_popup()      # built last so it sits on top of every other popup
	_refresh_previews()
	_refresh_leaderboard()
	_refresh_mute()
	_refresh_difficulty()
	if Global.needs_terms():
		_open_terms(true)
	if not Global.boot_done:
		Global.run_boot_screen()      # app-start boot screen: covers the menu now, fades out when ready


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if is_instance_valid(_controls_editor):
		return      # the layout editor closes itself
	if _terms_popup.visible:
		if not _terms_required:
			_on_terms_accept()      # just closes the popup
		return
	if _face_popup.visible:
		_close_face_popup()
	elif _help_popup.visible:
		_close_help()


# ================================================================ artwork (inner classes)

## Static war-zone backdrop. Drawn once, so it costs almost nothing per frame.
class Backdrop extends Control:
	# Shapes are in 1280x720 screen space. Polygons must not cross themselves.
	const SKY := [[0.0, Color(0.08, 0.07, 0.13)], [250.0, Color(0.34, 0.14, 0.17)], [470.0, Color(0.82, 0.34, 0.13)], [590.0, Color(1.0, 0.68, 0.26)], [720.0, Color(0.35, 0.16, 0.08)]]
	const FAR := Color(0.27, 0.11, 0.12)
	const NEAR := Color(0.13, 0.07, 0.08)
	const INK := Color(0.045, 0.035, 0.045)
	const RIM := Color(1.0, 0.55, 0.18, 0.9)
	const GLOW := Color(0.4, 1.0, 0.85)
	const BRASS_RIM := Color(0.6, 0.42, 0.16)

	const GROUND := [Vector2(0, 640), Vector2(90, 622), Vector2(200, 650), Vector2(420, 636), Vector2(640, 658), Vector2(860, 634), Vector2(1080, 652), Vector2(1190, 624), Vector2(1280, 638), Vector2(1280, 720), Vector2(0, 720)]
	# trooper on the left, facing the menu
	const T_BACK_LEG := [Vector2(52, 548), Vector2(80, 552), Vector2(62, 612), Vector2(40, 668), Vector2(14, 664), Vector2(34, 604)]
	const T_FRONT_LEG := [Vector2(72, 546), Vector2(106, 548), Vector2(128, 600), Vector2(126, 662), Vector2(100, 662), Vector2(98, 608)]
	const T_BACK_BOOT := [Vector2(10, 660), Vector2(42, 664), Vector2(50, 684), Vector2(8, 682)]
	const T_FRONT_BOOT := [Vector2(98, 658), Vector2(128, 658), Vector2(150, 676), Vector2(148, 684), Vector2(98, 684)]
	const T_TORSO := [Vector2(46, 468), Vector2(96, 458), Vector2(112, 486), Vector2(106, 552), Vector2(50, 556), Vector2(38, 506)]
	const T_PACK := [Vector2(16, 470), Vector2(46, 466), Vector2(44, 538), Vector2(18, 532)]
	const T_HELMET := [Vector2(54, 438), Vector2(60, 418), Vector2(78, 408), Vector2(98, 414), Vector2(108, 432), Vector2(120, 442), Vector2(52, 446)]
	const T_SCARF := [Vector2(58, 460), Vector2(30, 452), Vector2(6, 466), Vector2(28, 468), Vector2(14, 482), Vector2(56, 474)]
	const T_RIFLE := [Vector2(70, 504), Vector2(98, 494), Vector2(156, 478), Vector2(160, 488), Vector2(118, 504), Vector2(112, 524), Vector2(100, 522), Vector2(100, 510), Vector2(74, 520)]
	# two-legged walker on the right, cannon pointing at the menu
	const M_HULL := [Vector2(1150, 420), Vector2(1186, 388), Vector2(1250, 392), Vector2(1272, 430), Vector2(1266, 500), Vector2(1218, 518), Vector2(1160, 500), Vector2(1140, 462)]
	const M_VISOR := [Vector2(1152, 428), Vector2(1186, 408), Vector2(1196, 436), Vector2(1156, 452)]
	const M_CANNON := [Vector2(1120, 462), Vector2(1190, 458), Vector2(1196, 490), Vector2(1120, 486)]
	const M_MUZZLE := [Vector2(1108, 456), Vector2(1124, 456), Vector2(1124, 492), Vector2(1108, 492)]
	const M_POD := [Vector2(1204, 354), Vector2(1262, 350), Vector2(1266, 390), Vector2(1208, 392)]
	const M_HIP := [Vector2(1174, 510), Vector2(1244, 510), Vector2(1232, 542), Vector2(1184, 542)]
	const M_LEFT_FOOT := [Vector2(1130, 662), Vector2(1180, 662), Vector2(1190, 684), Vector2(1120, 684)]
	const M_RIGHT_FOOT := [Vector2(1220, 662), Vector2(1268, 662), Vector2(1278, 684), Vector2(1210, 684)]
	# small gunship in the upper left
	const SHIP := [Vector2(62, 102), Vector2(88, 88), Vector2(128, 90), Vector2(146, 102), Vector2(204, 96), Vector2(212, 80), Vector2(220, 82), Vector2(216, 108), Vector2(144, 116), Vector2(118, 126), Vector2(82, 122)]

	var _off := 0.0      # half of the extra width on wide screens

	func _init() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		var extra := maxf(size.x - 1280.0, 0.0)
		var dy := maxf(size.y - 720.0, 0.0)
		_off = extra * 0.5
		# centre layer: sky, sun, skyline, bunkers, ground (sky and ground reach both screen edges)
		draw_set_transform(Vector2(_off, dy), 0.0, Vector2.ONE)
		if dy > 0.0:
			var first: Color = SKY[0][1]
			draw_rect(Rect2(-_off, -dy, 1280.0 + extra, dy + 1.0), first)
		for i in SKY.size() - 1:
			var top: float = SKY[i][0]
			var bottom: float = SKY[i + 1][0]
			var a: Color = SKY[i][1]
			var b: Color = SKY[i + 1][1]
			draw_polygon(PackedVector2Array([Vector2(-_off, top), Vector2(1280.0 + _off, top), Vector2(1280.0 + _off, bottom), Vector2(-_off, bottom)]), PackedColorArray([a, a, b, b]))
		# low sun
		for ring in 5:
			draw_circle(Vector2(640, 570), 210.0 - ring * 30.0, Color(1.0, 0.75, 0.35, 0.07))
		draw_circle(Vector2(640, 570), 70.0, Color(1.0, 0.9, 0.62))
		_draw_skyline()
		_draw_bunkers()
		var ground := PackedVector2Array([Vector2(-_off - 10.0, 640)])
		for k in GROUND.size() - 2:
			ground.append(GROUND[k])
		ground.append(Vector2(1280.0 + _off + 10.0, 638))
		ground.append(Vector2(1280.0 + _off + 10.0, 720))
		ground.append(Vector2(-_off - 10.0, 720))
		_poly(Array(ground), INK)
		# left edge: gunship and trooper
		draw_set_transform(Vector2(0, dy), 0.0, Vector2.ONE)
		_poly(SHIP, INK)
		draw_line(Vector2(50, 78), Vector2(170, 78), INK, 4.0)
		draw_line(Vector2(110, 78), Vector2(110, 90), INK, 4.0)
		draw_circle(Vector2(216, 94), 15.0, Color(0.05, 0.04, 0.05, 0.45))
		_draw_trooper()
		# right edge: walker
		draw_set_transform(Vector2(extra, dy), 0.0, Vector2.ONE)
		_draw_walker()
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _poly(points: Array, color: Color, rim: bool = false) -> void:
		var packed := PackedVector2Array(points)
		draw_colored_polygon(packed, color)
		if rim:
			packed.append(packed[0])
			draw_polyline(packed, RIM, 2.0, true)

	func _draw_skyline() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 42
		var x := -_off - 10.0
		while x < 1280.0 + _off:
			var w := rng.randf_range(60.0, 130.0)
			var h := rng.randf_range(60.0, 170.0)
			draw_rect(Rect2(x, 590.0 - h, w, h + 70.0), FAR)
			if rng.randf() < 0.55:   # chimney with smoke
				var cx := x + w * 0.3
				draw_rect(Rect2(cx, 590.0 - h - 70.0, 14.0, 72.0), FAR)
				for j in 5:
					draw_circle(Vector2(cx + 8.0 + j * 15.0, 505.0 - h - j * 25.0), 13.0 + j * 5.0, Color(0.12, 0.07, 0.09, 0.4 - j * 0.06))
			for k in 3:
				draw_rect(Rect2(x + 10.0 + k * 20.0, 604.0 - h, 8.0, 6.0), Color(1.0, 0.7, 0.3, 0.55))
			x += w + rng.randf_range(6.0, 40.0)

	func _draw_bunkers() -> void:
		for bx in [250.0, 520.0, 830.0, 1010.0]:
			draw_circle(Vector2(bx, 640), 52.0, NEAR)
			draw_rect(Rect2(bx - 70.0, 634, 140, 40), NEAR)
			draw_rect(Rect2(bx - 24.0, 610, 48, 7), Color(1.0, 0.5, 0.15, 0.7))
		for tx in [190.0, 1085.0]:   # watch towers
			draw_line(Vector2(tx - 22.0, 650), Vector2(tx - 8.0, 520), NEAR, 5.0)
			draw_line(Vector2(tx + 22.0, 650), Vector2(tx + 8.0, 520), NEAR, 5.0)
			draw_line(Vector2(tx - 18.0, 610), Vector2(tx + 12.0, 560), NEAR, 3.0)
			draw_rect(Rect2(tx - 24.0, 494, 48, 28), NEAR)
			draw_rect(Rect2(tx - 30.0, 486, 60, 8), NEAR)

	func _draw_trooper() -> void:
		_poly(T_SCARF, Color(0.7, 0.12, 0.08), true)
		_poly(T_PACK, Color(0.12, 0.13, 0.08), true)
		_poly(T_BACK_LEG, INK, true)
		_poly(T_BACK_BOOT, INK, true)
		_poly(T_FRONT_LEG, INK, true)
		_poly(T_FRONT_BOOT, INK, true)
		_poly(T_TORSO, Color(0.1, 0.09, 0.08), true)
		draw_circle(Vector2(82, 448), 19.0, Color(0.24, 0.12, 0.09))
		_poly(T_HELMET, Color(0.14, 0.17, 0.1), true)
		draw_line(Vector2(86, 446), Vector2(102, 446), GLOW, 3.0)
		_poly(T_RIFLE, INK, true)
		draw_line(Vector2(66, 482), Vector2(86, 514), INK, 14.0)
		draw_line(Vector2(86, 514), Vector2(118, 500), INK, 12.0)
		draw_line(Vector2(40, 549), Vector2(110, 546), BRASS_RIM, 4.0)

	func _draw_walker() -> void:
		for leg in [[Vector2(1190, 532), Vector2(1140, 590), Vector2(1156, 668)], [Vector2(1228, 532), Vector2(1266, 592), Vector2(1244, 668)]]:
			draw_polyline(PackedVector2Array(leg), RIM, 24.0)
			draw_polyline(PackedVector2Array(leg), INK, 19.0)
			draw_circle(leg[1], 14.0, INK)
			draw_circle(leg[1], 5.0, BRASS_RIM)
		_poly(M_LEFT_FOOT, INK, true)
		_poly(M_RIGHT_FOOT, INK, true)
		_poly(M_POD, Color(0.14, 0.12, 0.11), true)
		for i in 3:
			draw_circle(Vector2(1218.0 + i * 17.0, 371), 6.0, Color(0.9, 0.3, 0.1))
		_poly(M_HIP, INK, true)
		_poly(M_HULL, Color(0.11, 0.11, 0.1), true)
		_poly(M_VISOR, GLOW)
		_poly(M_CANNON, INK, true)
		_poly(M_MUZZLE, INK, true)
		draw_line(Vector2(1244, 390), Vector2(1256, 322), INK, 3.0)
		draw_circle(Vector2(1256, 320), 4.0, Color(1.0, 0.2, 0.15))
		for i in 4:
			draw_circle(Vector2(1210.0 + i * 15.0, 486), 3.0, BRASS_RIM)


## Rising embers and a pulsing fire glow. Redrawn every frame, so it is kept small.
class Embers extends Control:
	const COUNT := 55
	var _bits: Array = []
	var _clock := 0.0

	func _ready() -> void:
		for i in COUNT:
			_bits.append(_new_bit(randf_range(0.0, 720.0)))

	func _new_bit(start_y: float) -> Dictionary:
		return {"p": Vector2(randf_range(0.0, maxf(size.x, 1280.0)), start_y), "speed": randf_range(22.0, 75.0), "r": randf_range(1.0, 2.8), "phase": randf_range(0.0, TAU)}

	func _process(delta: float) -> void:
		_clock += delta
		for i in _bits.size():
			var bit: Dictionary = _bits[i]
			var p: Vector2 = bit["p"]
			p.y -= float(bit["speed"]) * delta
			p.x += sin(_clock * 1.4 + float(bit["phase"])) * 18.0 * delta
			bit["p"] = p
			if p.y < -10.0:
				_bits[i] = _new_bit(730.0)
		queue_redraw()

	func _draw() -> void:
		var pulse := 0.5 + 0.5 * sin(_clock * 2.3)
		var shift := maxf(size.x - 1280.0, 0.0) * 0.5
		for spot in [Vector2(190.0 + shift, 660), Vector2(1085.0 + shift, 662)]:
			for ring in 4:
				draw_circle(spot, 70.0 - ring * 15.0 + pulse * 8.0, Color(1.0, 0.42, 0.08, 0.07))
		for bit in _bits:
			var p: Vector2 = bit["p"]
			var alpha := clampf(p.y / 720.0, 0.15, 0.9)
			draw_circle(p, float(bit["r"]), Color(1.0, 0.65, 0.2, alpha))


## Stacked, tilted, extruded logo.
class ArcadeTitle extends Control:
	var face: Font

	func _draw() -> void:
		if face == null:
			return
		var mid := size.x * 0.5
		_word("FACE", Vector2(mid - 150.0, 62), -0.07, 76, Color(1.0, 0.9, 0.55))
		_word("FURY", Vector2(mid + 120.0, 112), -0.07, 98, Color(1.0, 0.55, 0.1))
		# "&" on a brass medallion between the two words
		var badge := Vector2(mid - 52.0, 106)
		draw_circle(badge, 31.0, Color(0.05, 0.04, 0.04))
		draw_circle(badge, 27.0, Color(0.78, 0.6, 0.25))
		draw_circle(badge, 21.0, Color(0.5, 0.1, 0.07))
		_word("&", badge, 0.0, 38, Color.WHITE)

	func _word(text: String, centre: Vector2, angle: float, font_size: int, color: Color) -> void:
		var width := face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var base := Vector2(-width * 0.5, font_size * 0.35)
		draw_set_transform(centre, angle, Vector2.ONE)
		draw_string_outline(face, base + Vector2(7, 10), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 18, Color(0, 0, 0, 0.55))
		draw_string_outline(face, base + Vector2(0, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 16, Color(0.04, 0.02, 0.02))
		draw_string_outline(face, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 16, Color(0.04, 0.02, 0.02))
		for depth in range(6, 0, -1):
			draw_string(face, base + Vector2(0, depth), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.55, 0.1, 0.05))
		draw_string(face, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ================================================================ fonts and hardware styling

## First matching font file in FONT_DIRS, or a heavy system font. Never fails if none exist.
func _load_font(want_title: bool) -> Font:
	var fallback_path := ""
	for dir_path in FONT_DIRS:
		for file_name: String in ResourceLoader.list_directory(dir_path):
			var ext := file_name.get_extension().to_lower()
			if ext != "ttf" and ext != "otf":
				continue
			var path: String = dir_path + file_name
			if file_name.to_lower().contains("title") == want_title:
				var found := load(path) as Font
				if found != null:
					return found
			elif fallback_path == "":
				fallback_path = path
	if fallback_path != "":
		var other := load(fallback_path) as Font
		if other != null:
			return other
	var system := SystemFont.new()
	if want_title:
		system.font_names = PackedStringArray(["Impact", "Arial Black", "Roboto", "sans-serif"])
		system.font_weight = 900
	else:
		system.font_names = PackedStringArray(["Arial", "Roboto", "sans-serif"])
		system.font_weight = 700
	system.fallbacks = [ThemeDB.fallback_font]
	return system


## Bold label with dark outline and drop shadow.
func _arcade_label(text: String, font_size: int, color: Color, heading: bool = false) -> Label:
	var l := Global.make_label(text, font_size, color, 6)
	if heading:
		l.add_theme_font_override("font", _title_font)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.add_theme_constant_override("shadow_outline_size", 6)
	return l


func _metal_box(fill: Color, edge: Color, margin: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(6)
	sb.set_border_width_all(4)
	sb.border_width_bottom = 7
	sb.border_color = edge
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 4)
	sb.set_content_margin_all(margin)
	return sb


## Painted on top of a panel or button: brushed highlights, bevel, corner brackets and bolts.
func _draw_hardware(item: Control, bolt: float, arm: float) -> void:
	var w := item.size.x
	var h := item.size.y
	var y := 9.0
	while y < h - 9.0:
		item.draw_line(Vector2(6, y), Vector2(w - 6.0, y), Color(1, 1, 1, 0.025), 1.0)
		y += 5.0
	item.draw_rect(Rect2(5, 5, w - 10.0, 2), Color(1, 1, 1, 0.22))
	item.draw_rect(Rect2(5, h - 10.0, w - 10.0, 3), Color(0, 0, 0, 0.4))
	for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var p := Vector2(corner.x * w, corner.y * h)
		var sx := 1.0 if corner.x == 0.0 else -1.0
		var sy := 1.0 if corner.y == 0.0 else -1.0
		item.draw_rect(Rect2(p, Vector2(sx * arm, sy * 6.0)).abs(), BRASS)
		item.draw_rect(Rect2(p, Vector2(sx * 6.0, sy * arm)).abs(), BRASS)
		var c := p + Vector2(sx, sy) * (bolt + 3.0)
		item.draw_circle(c + Vector2(1, 1), bolt, IRON)
		item.draw_circle(c, bolt - 1.0, BRASS)
		item.draw_circle(c - Vector2(1, 1), bolt * 0.35, BRASS_LIGHT)
	if item.get_meta("selected", false):
		item.draw_rect(Rect2(2, 2, w - 4.0, h - 4.0), BRASS_LIGHT, false, 3.0)
		item.draw_circle(Vector2(w * 0.5, 4), 6.0, Color(0.35, 1.0, 0.45))


func _plate_button(accent: Color, min_size: Vector2) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	var fill := STEEL.lerp(accent, 0.62)
	b.add_theme_stylebox_override("normal", _metal_box(fill, IRON, 14.0))
	b.add_theme_stylebox_override("hover", _metal_box(fill.lightened(0.14), BRASS, 14.0))
	b.add_theme_stylebox_override("pressed", _metal_box(fill.darkened(0.3), BRASS, 14.0))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.draw.connect(_draw_hardware.bind(b, 4.0, 15.0))
	return b


## Plate button whose caption is a child label (Button itself cannot draw a drop shadow).
func _arcade_button(text: String, accent: Color, min_size: Vector2, font_size: int) -> Button:
	var b := _plate_button(accent, min_size)
	var l := _arcade_label(text.to_upper(), font_size, Color(1.0, 0.97, 0.88), true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.set_meta("caption", l)
	return b


func _set_caption(b: Button, text: String) -> void:
	var l: Label = b.get_meta("caption")
	l.text = text


func _metal_panel(margin: float = 18.0) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(margin))
	panel.draw.connect(_draw_hardware.bind(panel, 5.0, 26.0))
	return panel


# ---------------------------------------------------------------- UI construction

func _panel_style(margin: float = 18.0) -> StyleBoxFlat:
	return _metal_box(Color(STEEL, 0.93), Color(0.33, 0.31, 0.28), margin)


func _build_ui() -> void:
	var backdrop := Backdrop.new()
	var embers := Embers.new()
	for layer in [backdrop, embers]:
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(layer)
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var insets := Global.safe_insets()      # keep the menu out of a camera notch on phones
	margin.add_theme_constant_override("margin_left", SIDE_MARGIN + int(insets.x))
	margin.add_theme_constant_override("margin_right", SIDE_MARGIN + int(insets.y))
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 38)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	var logo := ArcadeTitle.new()
	logo.face = _title_font
	logo.custom_minimum_size = Vector2(0, 164)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(logo)

	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 16)
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(mid)
	mid.add_child(_build_options_panel())
	mid.add_child(_build_board_panel())

	# bottom row: name | START | sound
	var bar := _metal_panel(10.0)
	root.add_child(bar)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	bar.add_child(row)

	var name_box := VBoxContainer.new()
	name_box.add_theme_constant_override("separation", 0)
	row.add_child(name_box)
	name_box.add_child(_arcade_label("PILOT NAME", 15, BRASS_LIGHT, true))
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = Global.DEFAULT_NAME
	_name_edit.max_length = Global.MAX_NAME_LEN
	_name_edit.custom_minimum_size = Vector2(220, 46)
	_name_edit.add_theme_font_size_override("font_size", 24)
	_name_edit.add_theme_color_override("font_color", Color(0.6, 1.0, 0.65))
	_name_edit.add_theme_stylebox_override("normal", _metal_box(IRON, Color(0.4, 0.33, 0.2), 6.0))
	_name_edit.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	if Global.player_name != Global.DEFAULT_NAME:
		_name_edit.text = Global.player_name
	_name_edit.text_changed.connect(_on_name_changed)
	_name_edit.text_submitted.connect(_on_name_submitted)
	name_box.add_child(_name_edit)

	var start := _arcade_button("START MISSION", Color(0.2, 0.75, 0.2), Vector2(330, 72), 32)
	start.pressed.connect(_on_start)
	row.add_child(start)

	_mute_btn = _arcade_button("", Color(0.35, 0.38, 0.45), Vector2(160, 58), 20)
	_mute_btn.pressed.connect(_on_mute)
	row.add_child(_mute_btn)

	var terms_btn := _arcade_button("TERMS", Color(0.3, 0.35, 0.42), Vector2(110, 58), 20)
	terms_btn.pressed.connect(_open_terms.bind(false))
	row.add_child(terms_btn)

	_build_status_bar()

	# gentle logo pulse
	logo.resized.connect(_centre_pivot.bind(logo))
	var tw := logo.create_tween().set_loops()
	tw.tween_property(logo, "scale", Vector2(1.025, 1.025), 0.9).set_trans(Tween.TRANS_SINE)
	tw.tween_property(logo, "scale", Vector2.ONE, 0.9).set_trans(Tween.TRANS_SINE)


func _centre_pivot(item: Control) -> void:
	item.pivot_offset = item.size * 0.5


func _build_status_bar() -> void:
	var strip := ColorRect.new()
	strip.color = Color(IRON, 0.96)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip)
	strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	strip.offset_top = -32.0
	var line := ColorRect.new()
	line.color = BRASS
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	line.offset_bottom = 3.0
	_bar_label = _arcade_label("", 17, BRASS_LIGHT, true)
	_bar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	strip.add_child(_bar_label)
	_bar_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _refresh_status() -> void:
	if not is_instance_valid(_bar_label):
		return
	var me := _current_name()
	_bar_label.text = "MODE: %s     //     PILOT: %s     //     BEST: %06d     //     SOUND: %s" % [
		Global.difficulty_name(), me, Global.personal_best(me), "OFF" if Global.muted else "ON"]


func _build_options_panel() -> Control:
	var panel := _metal_panel()
	panel.custom_minimum_size = Vector2(404, 0)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)

	v.add_child(_centered_label("DIFFICULTY", 24, BRASS_LIGHT, true))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	for i in Global.DIFFICULTY_NAMES.size():
		var b := _arcade_button(Global.DIFFICULTY_NAMES[i], DIFFICULTY_COLORS[i], Vector2(86, 62), 16)
		b.pressed.connect(_on_difficulty.bind(i))
		row.add_child(b)
		_difficulty_buttons.append(b)
	_difficulty_hint = _centered_label("", 15, Color(0.88, 0.9, 0.95))
	_difficulty_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_difficulty_hint.custom_minimum_size = Vector2(350, 40)
	v.add_child(_difficulty_hint)

	var face_btn := _arcade_button("CUSTOMIZE FACE", Color(0.6, 0.25, 0.65), Vector2(364, 62), 28)
	face_btn.pressed.connect(_open_face_popup)
	v.add_child(face_btn)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	v.add_child(bottom)
	var help_btn := _arcade_button("HOW TO PLAY", Color(0.9, 0.5, 0.05), Vector2(178, 62), 19)
	help_btn.pressed.connect(_open_help)
	bottom.add_child(help_btn)
	var controls_btn := _arcade_button("CONTROLS", Color(0.2, 0.5, 0.55), Vector2(178, 62), 19)
	controls_btn.pressed.connect(_open_controls_editor)
	bottom.add_child(controls_btn)
	return panel


# ---------------------------------------------------------------- Controls Layout editor

func _open_controls_editor() -> void:
	if is_instance_valid(_controls_editor):
		return
	get_viewport().gui_release_focus()
	Global.play_sfx("click")
	_controls_editor = ControlsEditor.new()
	add_child(_controls_editor)


func _centered_label(text: String, font_size: int, color: Color, heading: bool = false) -> Label:
	var l := _arcade_label(text, font_size, color, heading)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## Full-screen dimmed overlay with a centred panel. Returns [overlay, content box].
func _make_popup(title_text: String) -> Array:
	var overlay := Control.new()
	overlay.visible = false
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.8)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := _metal_panel(20.0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	v.add_child(_centered_label(title_text, 36, Color(1.0, 0.65, 0.15), true))
	return [overlay, v]


# ---------------------------------------------------------------- Customize Face popup

func _build_face_popup() -> void:
	var parts := _make_popup("CUSTOMIZE FACE")
	_face_popup = parts[0]
	var v: VBoxContainer = parts[1]

	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 12)
	v.add_child(tabs)
	for s in SLOTS:
		var b := _plate_button(Color(0.2, 0.3, 0.55), Vector2(300, 66))
		b.text = s[1]
		b.add_theme_font_override("font", _title_font)
		b.add_theme_font_size_override("font_size", 17)
		b.add_theme_color_override("font_outline_color", Color.BLACK)
		b.add_theme_constant_override("outline_size", 5)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 50)
		b.pressed.connect(_select_slot.bind(s[0]))
		tabs.add_child(b)
		_slot_buttons[s[0]] = b

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 24)
	v.add_child(body)

	# left: live preview + Photo / Modular switch
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	body.add_child(left)
	var frame := _metal_panel()
	frame.add_theme_stylebox_override("panel", _metal_box(Color(0.35, 0.45, 0.6), IRON, 18.0))   # mid tone shows transparency
	left.add_child(frame)
	_preview = TextureRect.new()
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.custom_minimum_size = Vector2(280, 280)
	frame.add_child(_preview)
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	left.add_child(mode_row)
	var photo_btn := _arcade_button("PHOTO FACE", Color(0.2, 0.4, 0.8), Vector2(154, 52), 17)
	photo_btn.pressed.connect(_on_face_mode.bind(Global.FACE_MODE_PHOTO))
	mode_row.add_child(photo_btn)
	_mode_buttons[Global.FACE_MODE_PHOTO] = photo_btn
	var modular_btn := _arcade_button("MODULAR FACE", Color(0.2, 0.55, 0.35), Vector2(154, 52), 17)
	modular_btn.pressed.connect(_on_face_mode.bind(Global.FACE_MODE_MODULAR))
	mode_row.add_child(modular_btn)
	_mode_buttons[Global.FACE_MODE_MODULAR] = modular_btn

	# right: photo controls or the modular builder (only one is visible)
	var right := VBoxContainer.new()
	body.add_child(right)

	var controls := VBoxContainer.new()
	controls.add_theme_constant_override("separation", 8)
	right.add_child(controls)
	_photo_panel = controls

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	controls.add_child(buttons)
	var choose := _arcade_button("PICK PHOTO", Color(0.2, 0.4, 0.8), Vector2(200, 58), 22)
	choose.pressed.connect(_on_choose)
	buttons.add_child(choose)
	var rotate_btn := _arcade_button("ROTATE", Color(0.3, 0.45, 0.55), Vector2(140, 58), 22)
	rotate_btn.pressed.connect(_on_rotate)
	buttons.add_child(rotate_btn)
	var reset := _arcade_button("RESET", Color(0.4, 0.4, 0.45), Vector2(140, 58), 22)
	reset.pressed.connect(_on_reset)
	buttons.add_child(reset)

	_zoom_slider = _add_slider(controls, "ZOOM", 1.0, 4.0, 1.0)
	_x_slider = _add_slider(controls, "MOVE X", -1.5, 1.5, 0.0)
	_y_slider = _add_slider(controls, "MOVE Y", -1.5, 1.5, 0.0)
	_zoom_slider.value_changed.connect(_on_framing_changed)
	_x_slider.value_changed.connect(_on_framing_changed)
	_y_slider.value_changed.connect(_on_framing_changed)

	_bg_toggle = CheckButton.new()
	_bg_toggle.text = "Remove Corner Background"
	_bg_toggle.add_theme_font_size_override("font_size", 22)
	_bg_toggle.custom_minimum_size = Vector2(0, 48)
	_bg_toggle.focus_mode = Control.FOCUS_NONE
	_bg_toggle.toggled.connect(_on_bg_toggled)
	controls.add_child(_bg_toggle)
	_strength_slider = _add_slider(controls, "STRENGTH", 0.04, 0.45, Global.DEFAULT_TOLERANCE)
	_strength_slider.value_changed.connect(_on_strength_changed)

	_modular_panel = _build_modular_panel()
	right.add_child(_modular_panel)

	_status = _centered_label("", 17, Color(0.7, 1.0, 0.8))
	v.add_child(_status)
	var done := _arcade_button("DONE / BACK", Color(0.15, 0.6, 0.25), Vector2(340, 56), 26)
	done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	done.pressed.connect(_close_face_popup)
	v.add_child(done)

	# background removal is the slow step, so wait until the slider settles
	_rebuild_timer = Timer.new()
	_rebuild_timer.one_shot = true
	_rebuild_timer.wait_time = 0.2
	_rebuild_timer.timeout.connect(_rebuild_prepared)
	add_child(_rebuild_timer)


func _add_slider(parent: Control, text: String, low: float, high: float, value: float) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var l := _arcade_label(text, 18, BRASS_LIGHT, true)
	l.custom_minimum_size = Vector2(110, 0)
	row.add_child(l)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.01
	slider.value = value
	slider.custom_minimum_size = Vector2(390, 40)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	row.add_child(slider)
	return slider


func _open_face_popup() -> void:
	get_viewport().gui_release_focus()
	Global.play_sfx("click")
	_face_popup.visible = true
	_load_slot(_slot)


func _close_face_popup() -> void:
	_commit_face()
	_face_popup.visible = false
	_pending_slot = ""
	get_viewport().gui_release_focus()
	Global.play_sfx("click")


func _select_slot(slot: String) -> void:
	_commit_face()
	Global.play_sfx("click")
	_load_slot(slot)


func _load_slot(slot: String) -> void:
	_rebuild_timer.stop()
	_slot = slot
	_dirty = false
	_modular_dirty = false
	_face_mode = Global.get_face_mode(slot)
	_modular_cfg = Global.get_modular_config(slot)
	_source = Global.get_face_source(slot)
	var settings := Global.get_face_settings(slot)
	_zoom_slider.set_value_no_signal(float(settings["zoom"]))
	_x_slider.set_value_no_signal(float(settings["x"]))
	_y_slider.set_value_no_signal(float(settings["y"]))
	_strength_slider.set_value_no_signal(float(settings["tolerance"]))
	_bg_toggle.set_pressed_no_signal(bool(settings["remove_bg"]))
	_prepared = null
	if _source != null:
		_prepared = Global.prepare_face_source(_source, _bg_toggle.button_pressed, _strength_slider.value)
	if _face_mode == Global.FACE_MODE_MODULAR:
		_status.text = "Pick a part from the tabs, then tap DONE."
	elif _source != null:
		_status.text = "Adjust the photo, then tap DONE."
	elif Global.has_custom(slot):
		_status.text = "Pick the photo again to adjust this face."
	else:
		_status.text = "Pick a photo, or switch to MODULAR FACE to build one."
	_set_controls_enabled(_source != null)
	_preview.texture = Global.get_face(slot)
	_apply_mode_visibility()
	_populate_mod_tab()
	_refresh_previews()


func _set_controls_enabled(enabled: bool) -> void:
	for slider in [_zoom_slider, _x_slider, _y_slider, _strength_slider]:
		slider.editable = enabled
		slider.modulate.a = 1.0 if enabled else 0.4
	_bg_toggle.disabled = not enabled
	_strength_slider.editable = enabled and _bg_toggle.button_pressed
	_strength_slider.modulate.a = 1.0 if _strength_slider.editable else 0.4


func _update_preview() -> void:
	if _prepared == null:
		return
	var offset := Vector2(_x_slider.value, _y_slider.value)
	var portrait := Global.compose_portrait(_prepared, _zoom_slider.value, offset)
	_preview.texture = ImageTexture.create_from_image(portrait)


func _rebuild_prepared() -> void:
	if _source == null:
		return
	_prepared = Global.prepare_face_source(_source, _bg_toggle.button_pressed, _strength_slider.value)
	_update_preview()


func _commit_face() -> void:
	_rebuild_timer.stop()
	if _face_mode == Global.FACE_MODE_MODULAR:
		if _modular_dirty:
			Global.set_modular_face(_slot, _modular_cfg, true)
			_modular_dirty = false
			_refresh_previews()
		return
	if not _dirty or _source == null:
		return
	var offset := Vector2(_x_slider.value, _y_slider.value)
	Global.set_face(_slot, _source, true, _zoom_slider.value, offset, _bg_toggle.button_pressed, _strength_slider.value)
	_dirty = false
	_refresh_previews()


func _on_framing_changed(_value: float) -> void:
	_dirty = true
	_update_preview()


func _on_bg_toggled(_pressed: bool) -> void:
	_dirty = true
	_set_controls_enabled(_source != null)
	_rebuild_prepared()


func _on_strength_changed(_value: float) -> void:
	_dirty = true
	_rebuild_timer.start()


func _on_rotate() -> void:
	if _source == null:
		_status.text = "Pick a photo first."
		return
	_source.rotate_90(CLOCKWISE)
	_dirty = true
	_rebuild_prepared()
	Global.play_sfx("click")


# ---------------------------------------------------------------- Modular face builder

func _on_face_mode(mode: String) -> void:
	if mode == _face_mode:
		return
	_commit_face()
	Global.play_sfx("click")
	if mode == Global.FACE_MODE_MODULAR:
		Global.set_modular_face(_slot, Global.get_modular_config(_slot), true)
	else:
		Global.use_photo_face(_slot)
	_load_slot(_slot)


func _apply_mode_visibility() -> void:
	var modular := _face_mode == Global.FACE_MODE_MODULAR
	_photo_panel.visible = not modular
	_modular_panel.visible = modular
	for mode in _mode_buttons:
		var b: Button = _mode_buttons[mode]
		var selected: bool = mode == _face_mode
		b.set_meta("selected", selected)
		b.modulate = Color.WHITE if selected else Color(0.55, 0.55, 0.6)
		b.queue_redraw()


func _build_modular_panel() -> Control:
	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 10)

	# side category tabs
	var tabs := VBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	root.add_child(tabs)
	for t in FACE_TABS:
		var b := _arcade_button(str(t[1]), Color(0.2, 0.42, 0.34), Vector2(128, 54), 18)
		b.pressed.connect(_on_mod_tab.bind(str(t[0])))
		tabs.add_child(b)
		_mod_tab_buttons[str(t[0])] = b

	# dark-green tactical card
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _metal_box(Color(0.09, 0.15, 0.13), Color(0.3, 0.4, 0.34), 12.0))
	panel.custom_minimum_size = Vector2(394, 0)
	root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	col.add_child(top)
	var random_btn := _arcade_button("RANDOM", Color(0.55, 0.4, 0.15), Vector2(178, 46), 17)
	random_btn.pressed.connect(_on_mod_random)
	top.add_child(random_btn)
	var preset_btn := _arcade_button("RESET LOOK", Color(0.4, 0.4, 0.45), Vector2(178, 46), 17)
	preset_btn.pressed.connect(_on_mod_reset)
	top.add_child(preset_btn)
	_mod_content = VBoxContainer.new()
	_mod_content.add_theme_constant_override("separation", 6)
	col.add_child(_mod_content)
	return root


func _on_mod_tab(tab: String) -> void:
	_mod_tab = tab
	Global.play_sfx("click")
	_populate_mod_tab()


## Rebuilds the option rows of the selected tab.
func _populate_mod_tab() -> void:
	if _mod_content == null:
		return
	for c in _mod_content.get_children():
		_mod_content.remove_child(c)
		c.queue_free()
	_mod_value_labels.clear()
	_mod_swatches.clear()
	for t in FACE_TABS:
		var selected: bool = str(t[0]) == _mod_tab
		var tab_button: Button = _mod_tab_buttons[str(t[0])]
		tab_button.set_meta("selected", selected)
		tab_button.modulate = Color.WHITE if selected else Color(0.6, 0.6, 0.65)
		tab_button.queue_redraw()
		if not selected:
			continue
		for row in t[2]:
			_add_mod_row(str(row[0]), str(row[1]))
	_refresh_modular_ui()


func _add_mod_row(key: String, title: String) -> void:
	_mod_content.add_child(_arcade_label(title, 16, BRASS_LIGHT, true))
	if FaceBuilder.COLOR_PALETTES.has(key):
		_add_swatch_row(key)
	else:
		_add_stepper_row(key)


func _add_stepper_row(key: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_mod_content.add_child(row)
	var prev := _arcade_button("<", Color(0.3, 0.42, 0.38), Vector2(54, 48), 24)
	prev.pressed.connect(_on_mod_step.bind(key, -1))
	row.add_child(prev)
	var value := _arcade_label("", 21, Color.WHITE, true)
	value.custom_minimum_size = Vector2(230, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(value)
	var next := _arcade_button(">", Color(0.3, 0.42, 0.38), Vector2(54, 48), 24)
	next.pressed.connect(_on_mod_step.bind(key, 1))
	row.add_child(next)
	_mod_value_labels[key] = value


func _add_swatch_row(key: String) -> void:
	var palette: Array = FaceBuilder.COLOR_PALETTES[key]
	var names: Array = FaceBuilder.LISTS[key]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_mod_content.add_child(row)
	var list: Array[Button] = []
	for i in palette.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(40, 40)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = str(names[i])
		b.pressed.connect(_on_mod_option.bind(key, i))
		row.add_child(b)
		list.append(b)
	_mod_swatches[key] = list
	var value := _arcade_label("", 21, Color.WHITE, true)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mod_content.add_child(value)
	_mod_value_labels[key] = value


func _swatch_style(color: Color, selected: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(6)
	sb.set_border_width_all(4 if selected else 2)
	sb.border_color = BRASS_LIGHT if selected else Color(0, 0, 0, 0.6)
	return sb


## Updates the value captions and the selected swatch of the visible rows.
func _refresh_modular_ui() -> void:
	for key in _mod_value_labels:
		var names: Array = FaceBuilder.LISTS[key]
		var index := int(_modular_cfg.get(key, 0))
		var label: Label = _mod_value_labels[key]
		if FaceBuilder.COLOR_PALETTES.has(key):
			label.text = str(names[index])
		else:
			label.text = "%s  %d/%d" % [names[index], index + 1, names.size()]
	for key in _mod_swatches:
		var palette: Array = FaceBuilder.COLOR_PALETTES[key]
		var list: Array = _mod_swatches[key]
		for i in list.size():
			var b: Button = list[i]
			var style := _swatch_style(palette[i], i == int(_modular_cfg.get(key, 0)))
			b.add_theme_stylebox_override("normal", style)
			b.add_theme_stylebox_override("hover", style)
			b.add_theme_stylebox_override("pressed", style)
			b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _on_mod_step(key: String, delta: int) -> void:
	_on_mod_option(key, posmod(int(_modular_cfg.get(key, 0)) + delta, FaceBuilder.option_count(key)))


func _on_mod_option(key: String, index: int) -> void:
	_modular_cfg[key] = clampi(index, 0, FaceBuilder.option_count(key) - 1)
	_modular_dirty = true
	_refresh_modular_ui()
	_update_modular_preview()
	Global.play_sfx("click")


func _on_mod_random() -> void:
	_modular_cfg = FaceBuilder.random_config()
	_modular_dirty = true
	_refresh_modular_ui()
	_update_modular_preview()
	Global.play_sfx("swap")


func _on_mod_reset() -> void:
	_modular_cfg = FaceBuilder.default_config(_slot)
	_modular_dirty = true
	_refresh_modular_ui()
	_update_modular_preview()
	Global.play_sfx("click")


func _update_modular_preview() -> void:
	_preview.texture = ImageTexture.create_from_image(FaceBuilder.render(_modular_cfg))


# ---------------------------------------------------------------- Terms and Conditions popup

func _build_terms_popup() -> void:
	var parts := _make_popup("TERMS AND CONDITIONS")
	_terms_popup = parts[0]
	var v: VBoxContainer = parts[1]
	_terms_scroll = ScrollContainer.new()
	_terms_scroll.custom_minimum_size = Vector2(1000, 420)
	_terms_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_terms_scroll)
	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.add_theme_constant_override("separation", 6)
	_terms_scroll.add_child(text_box)

	# quick summary box
	var summary_panel := PanelContainer.new()
	summary_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_panel.add_theme_stylebox_override("panel", _metal_box(Color(0.09, 0.15, 0.13), BRASS, 10.0))
	text_box.add_child(summary_panel)
	var summary_col := VBoxContainer.new()
	summary_col.add_theme_constant_override("separation", 2)
	summary_panel.add_child(summary_col)
	summary_col.add_child(_arcade_label("QUICK SUMMARY", 20, BRASS_LIGHT, true))
	var summary := Global.make_label(TERMS_SUMMARY, 20, Color.WHITE, 3)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_col.add_child(summary)

	for section in TERMS_SECTIONS:
		text_box.add_child(_arcade_label(section[0], 21, BRASS_LIGHT, true))
		var l := Global.make_label(section[1], 18, Color.WHITE, 3)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_box.add_child(l)

	var agree := Global.make_label(TERMS_ACCEPT, 18, Color(0.6, 1.0, 0.65), 3)
	agree.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	agree.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(agree)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	v.add_child(row)
	_terms_decline_btn = _arcade_button("DECLINE", Color(0.55, 0.2, 0.2), Vector2(240, 60), 24)
	_terms_decline_btn.pressed.connect(_on_terms_decline)
	row.add_child(_terms_decline_btn)
	_terms_accept_btn = _arcade_button("ACCEPT", Color(0.15, 0.6, 0.25), Vector2(340, 60), 26)
	_terms_accept_btn.pressed.connect(_on_terms_accept)
	row.add_child(_terms_accept_btn)


## required = true on first launch (or after the Terms change): the player must accept to continue.
func _open_terms(required: bool = false) -> void:
	_terms_required = required
	_set_caption(_terms_accept_btn, "ACCEPT" if required else "CLOSE")
	_terms_decline_btn.visible = required
	_terms_scroll.scroll_vertical = 0
	get_viewport().gui_release_focus()
	_terms_popup.visible = true
	if not required:
		Global.play_sfx("click")


func _on_terms_accept() -> void:
	if _terms_required:
		Global.accept_terms()
	_terms_required = false
	_terms_popup.visible = false
	get_viewport().gui_release_focus()
	Global.play_sfx("click")


## Declining closes the game (the player can reopen it and decide again).
func _on_terms_decline() -> void:
	get_tree().quit()


# ---------------------------------------------------------------- How to Play popup

func _build_help_popup() -> void:
	var parts := _make_popup("HOW TO PLAY")
	_help_popup = parts[0]
	var v: VBoxContainer = parts[1]
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1000, 480)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.add_theme_constant_override("separation", 6)
	scroll.add_child(text_box)

	var sections := [
		["MISSION", "Fight to the end of the level and destroy the Boss Tank. A yellow ! means an enemy is about to attack."],
		["TOUCH CONTROLS", "Left side arrows: left / right to run, up to aim up, down to crouch (aim down in mid-air).\nRight side: SHOOT (hold), JUMP (hold for higher), GRENADE, SWAP (switch weapon).\nTop right: sound and PAUSE."],
		["KEYBOARD", "Arrows / WASD move  |  Z or J shoot  |  X or K jump  |  C or L grenade  |  Q or Tab swap weapon  |  P pause  |  M mute"],
		["WEAPONS AND PICKUPS", "You carry two weapons: [1] the unlimited HEAVY PISTOL and [2] a special weapon (shown as gun pictures at the top left). SWAP switches between them at once.\nH: Heavy Machine Gun, 150 rounds.  R: Rocket Launcher, 20 rockets.  Picking one up fills slot 2.\nG: 6 grenades.  Shoot supply crates and enemies for pickups."],
		["PINOY STREET FOOD", "KWEK-KWEK: restores a big chunk of health.\nFISHBALL: health, plus a speed and rapid-fire boost.\nKIKIAM: health, plus a shield that cuts damage in half.\nSPICY FOOD: a little health, plus FIRE BREATH: hold SHOOT to breathe flames from your mouth that burn enemies.\nActive boosts and their timers show on the left of the screen."],
		["BOSS", "Get clear of the red ground markers. Jump the low laser and crouch under the high one.\nDestroying both turrets enrages the tank."],
		["DIFFICULTY", "EASY: more health, stronger shots, slower enemies.  NORMAL: the standard mission.\nHARD: more enemies that are tougher, faster and hit harder.\nENDLESS: one life and no respawn. Beat the Boss to clear a stage and start the next one: more enemies, tougher and faster, with a stronger Boss each time. Every stage cleared adds 15 max HP and restores most of your health. The run ends when you fall, and your score is saved."],
		["YOUR FACES", "Open CUSTOMIZE FACE, choose Hero, Enemy or Boss, pick a PNG, JPG or WEBP photo, then zoom and centre it.\nRemove Corner Background works best against a plain wall."],
	]
	for section in sections:
		text_box.add_child(_arcade_label(section[0], 22, BRASS_LIGHT, true))
		var l := Global.make_label(section[1], 18, Color.WHITE, 3)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_box.add_child(l)

	var back := _arcade_button("BACK", Color(0.25, 0.35, 0.6), Vector2(340, 60), 26)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_close_help)
	v.add_child(back)


func _open_help() -> void:
	get_viewport().gui_release_focus()
	_help_popup.visible = true
	Global.play_sfx("click")


func _close_help() -> void:
	_help_popup.visible = false
	get_viewport().gui_release_focus()
	Global.play_sfx("click")


func _build_board_panel() -> Control:
	var panel := _metal_panel()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	panel.add_child(v)
	v.add_child(_centered_label("LEADERBOARD  -  TOP %d" % BOARD_ROWS, 22, BRASS_LIGHT, true))
	_best_label = _centered_label("", 18, Color(1.0, 0.7, 0.25), true)
	v.add_child(_best_label)
	_last_label = _centered_label("", 13, Color(0.7, 1.0, 0.8))
	v.add_child(_last_label)
	_board_grid = GridContainer.new()
	_board_grid.columns = 3
	_board_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_board_grid.add_theme_constant_override("h_separation", 16)
	_board_grid.add_theme_constant_override("v_separation", 0)
	v.add_child(_board_grid)
	return panel


func _build_dialog() -> void:
	_dialog = FileDialog.new()
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.use_native_dialog = true
	_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Images"])
	_dialog.title = "Choose a face photo"
	_dialog.file_selected.connect(_on_file_selected)
	add_child(_dialog)


# ---------------------------------------------------------------- leaderboard

func _current_name() -> String:
	return Global.sanitize_name(_name_edit.text) if _name_edit != null else Global.player_name


func _refresh_leaderboard() -> void:
	var me := _current_name()
	var best := Global.personal_best(me)
	if best > 0:
		_best_label.text = "%s  -  RECORD TO BEAT: %06d" % [me, best]
	else:
		_best_label.text = "%s  -  no record yet, set one!" % me

	var lr: Dictionary = Global.last_result
	if lr.is_empty():
		_last_label.text = ""
	else:
		var stage_text := "  -  STAGE %d" % int(lr["stage"]) if int(lr.get("stage", 0)) > 0 else ""
		var suffix := "  -  NEW RECORD!" if bool(lr["new_record"]) else "  (record: %06d)" % int(lr["previous_best"])
		_last_label.text = "LAST RUN (%s): %06d pts, %d kills%s%s" % [lr["name"], int(lr["score"]), int(lr["kills"]), stage_text, suffix]

	for c in _board_grid.get_children():
		_board_grid.remove_child(c)
		c.queue_free()
	for i in BOARD_ROWS:
		var rank_text := "%d." % (i + 1)
		var name_text := "---"
		var score_text := "------"
		var color := Color(0.55, 0.6, 0.7)
		if i < Global.entries.size():
			var e: Dictionary = Global.entries[i]
			name_text = str(e["name"]).to_upper()
			var tag := " [%s]" % DIFFICULTY_TAGS[clampi(int(e.get("diff", Global.Difficulty.NORMAL)), 0, DIFFICULTY_TAGS.size() - 1)]
			if int(e.get("stage", 0)) > 0:
				tag = " [END S%d]" % int(e["stage"])
			score_text = "%06d" % int(e["score"])
			color = Color.WHITE
			if name_text == me:
				color = Color(0.5, 1.0, 0.6)
				name_text += " (YOU)"
			elif i == 0:
				color = Color(1.0, 0.85, 0.3)
			name_text += tag
		_add_board_cell(rank_text, color, 40, HORIZONTAL_ALIGNMENT_RIGHT)
		_add_board_cell(name_text, color, 330, HORIZONTAL_ALIGNMENT_LEFT)
		_add_board_cell(score_text, color, 90, HORIZONTAL_ALIGNMENT_RIGHT)
	_refresh_status()


func _add_board_cell(text: String, color: Color, min_w: float, align: HorizontalAlignment) -> void:
	var l := Global.make_label(text, 16, color, 4)
	l.add_theme_font_override("font", _title_font)
	l.custom_minimum_size = Vector2(min_w, 0)
	l.horizontal_alignment = align
	_board_grid.add_child(l)


func _on_name_changed(_new_text: String) -> void:
	_refresh_leaderboard()


func _on_name_submitted(_submitted: String) -> void:
	_name_edit.release_focus()


# ---------------------------------------------------------------- actions

func _refresh_previews() -> void:
	for slot in _slot_buttons:
		var b: Button = _slot_buttons[slot]
		b.icon = Global.get_face(slot)
		b.modulate = Color.WHITE if slot == _slot else Color(0.6, 0.6, 0.65)


func _refresh_difficulty() -> void:
	for i in _difficulty_buttons.size():
		var selected: bool = i == Global.difficulty
		var b := _difficulty_buttons[i]
		b.set_meta("selected", selected)
		b.modulate = Color.WHITE if selected else Color(0.55, 0.55, 0.6)
		b.queue_redraw()
	_difficulty_hint.text = DIFFICULTY_HINTS[Global.difficulty]
	_refresh_status()


func _on_difficulty(value: int) -> void:
	Global.set_difficulty(value)
	_refresh_difficulty()
	Global.play_sfx("click")


func _refresh_mute() -> void:
	_set_caption(_mute_btn, "SOUND: OFF" if Global.muted else "SOUND: ON")
	_refresh_status()


func _on_mute() -> void:
	Global.set_muted(not Global.muted)
	_refresh_mute()
	Global.play_sfx("click")


func _on_choose() -> void:
	_pending_slot = _slot
	Global.play_sfx("click")
	_dialog.popup_centered_ratio(0.85)


func _on_reset() -> void:
	Global.reset_face(_slot)
	_load_slot(_slot)
	_status.text = "Restored the default cartoon face."
	Global.play_sfx("click")


func _on_file_selected(path: String) -> void:
	var img := _load_image_any(path)
	if img == null or img.is_empty() or _pending_slot == "":
		_status.text = "Could not read that image. Try a PNG, JPG or WEBP."
		return
	_commit_face()
	var slot := _pending_slot
	_pending_slot = ""
	Global.set_face(slot, Global.shrink_image(img, Global.SOURCE_MAX))
	_load_slot(slot)
	_status.text = "Face saved! Zoom and centre it, then tap DONE."


## Reads the raw bytes (works for normal paths and Android content:// paths) and picks
## the decoder from the file signature, so a wrong extension does not matter.
func _load_image_any(path: String) -> Image:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var bytes := f.get_buffer(f.get_length())
	f.close()
	if bytes.size() < 12:
		return null
	var img := Image.new()
	var err: Error = ERR_FILE_UNRECOGNIZED
	if bytes[0] == 0x89 and bytes[1] == 0x50:
		err = img.load_png_from_buffer(bytes)
	elif bytes[0] == 0xFF and bytes[1] == 0xD8:
		err = img.load_jpg_from_buffer(bytes)
	elif bytes.slice(0, 4).get_string_from_ascii() == "RIFF" and bytes.slice(8, 12).get_string_from_ascii() == "WEBP":
		err = img.load_webp_from_buffer(bytes)
	return img if err == OK else null


func _on_start() -> void:
	if not visible or _starting:
		return
	if Global.needs_terms():
		_open_terms(true)      # the Terms must be accepted before the first mission
		return
	_starting = true
	Global.set_player_name(_name_edit.text)
	Global.last_result = {}
	Global.play_sfx("click")
	set_process_input(false)
	# The loading screen covers this menu and frees it. If the transition ever fails, this menu stays usable.
	Global.screen_revealed.connect(_on_start_finished, CONNECT_ONE_SHOT)
	Global.goto_game(self)


func _on_start_finished() -> void:
	if is_instance_valid(self) and is_inside_tree():
		_starting = false
		set_process_input(true)
