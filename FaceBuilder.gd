class_name FaceBuilder
extends RefCounted
## Modular, procedural face renderer used by "Modular Face" mode (Mini Militia style).
## Each portrait is drawn at 2x size with flat colours and a dark outline, then shrunk to
## FACE x FACE (= Global.FACE_SIZE) so the edges stay smooth. The result is an RGBA8 image with a
## transparent background, ready for ImageTexture.create_from_image().
## All coordinates below are in a 96 x 96 design space.

const FACE := 96                 # must match Global.FACE_SIZE
const SS := 2                    # supersampling factor
const INK := Color(0.07, 0.06, 0.09)
const OUT_W := 2.2               # outline thickness

## Option keys in the order they are stored / shown.
const KEYS := ["head", "skin", "eyes", "brows", "mouth", "hair", "hair_color", "gear", "gear_color", "detail"]

const HEAD_NAMES := ["ROUND", "OVAL", "SQUARE", "POINTY", "WIDE"]
const SKIN_NAMES := ["PALE", "LIGHT", "TAN", "BROWN", "DARK", "DEEP", "ZOMBIE", "DEMON"]
const EYE_NAMES := ["NORMAL", "BIG", "NARROW", "ANGRY", "HAPPY", "COOL", "DOTS"]
const BROW_NAMES := ["NONE", "THIN", "THICK", "ANGRY", "RAISED", "UNIBROW", "WORRIED"]
const MOUTH_NAMES := ["SMILE", "GRIN", "NEUTRAL", "SHOUT", "SMIRK", "FROWN", "TONGUE", "GRITTED", "OH"]
const HAIR_NAMES := ["BALD", "SHORT", "SPIKY", "MOHAWK", "LONG", "AFRO", "BUZZ"]
const HAIR_COLOR_NAMES := ["BLACK", "DARK BROWN", "BROWN", "BLONDE", "GINGER", "WHITE", "BLUE", "PINK"]
const GEAR_NAMES := ["NONE", "CAP", "HELMET", "HEADBAND", "VISOR", "GOGGLES", "BERET"]
const GEAR_COLOR_NAMES := ["OLIVE", "RED", "NAVY", "BLACK", "TAN", "WHITE", "ORANGE", "PURPLE"]
const DETAIL_NAMES := ["NONE", "SCAR", "GLASSES", "SHADES", "EYE PATCH", "MOUSTACHE", "BEARD", "FRECKLES", "BANDAGE", "BLUSH"]

const SKIN_TONES := [
	Color(1.0, 0.87, 0.74), Color(0.96, 0.76, 0.58), Color(0.87, 0.66, 0.45), Color(0.72, 0.5, 0.33),
	Color(0.53, 0.35, 0.22), Color(0.34, 0.21, 0.14), Color(0.58, 0.76, 0.42), Color(0.82, 0.3, 0.24),
]
const HAIR_COLORS := [
	Color(0.1, 0.08, 0.08), Color(0.3, 0.17, 0.08), Color(0.5, 0.3, 0.14), Color(0.93, 0.78, 0.3),
	Color(0.8, 0.38, 0.12), Color(0.92, 0.92, 0.92), Color(0.2, 0.4, 0.9), Color(0.95, 0.4, 0.7),
]
const GEAR_COLORS := [
	Color(0.35, 0.42, 0.2), Color(0.85, 0.12, 0.12), Color(0.15, 0.25, 0.5), Color(0.15, 0.15, 0.17),
	Color(0.76, 0.65, 0.4), Color(0.9, 0.9, 0.92), Color(0.95, 0.55, 0.1), Color(0.5, 0.25, 0.7),
]

## Option key -> list of display names.
const LISTS := {
	"head": HEAD_NAMES, "skin": SKIN_NAMES, "eyes": EYE_NAMES, "brows": BROW_NAMES, "mouth": MOUTH_NAMES,
	"hair": HAIR_NAMES, "hair_color": HAIR_COLOR_NAMES, "gear": GEAR_NAMES, "gear_color": GEAR_COLOR_NAMES,
	"detail": DETAIL_NAMES,
}
## Option key -> colour swatches (these options are picked from a palette instead of a stepper).
const COLOR_PALETTES := {"skin": SKIN_TONES, "hair_color": HAIR_COLORS, "gear_color": GEAR_COLORS}

const PRESETS := {
	"hero": {"head": 0, "skin": 1, "eyes": 0, "brows": 2, "mouth": 1, "hair": 1, "hair_color": 1, "gear": 3, "gear_color": 1, "detail": 9},
	"enemy": {"head": 2, "skin": 2, "eyes": 3, "brows": 3, "mouth": 7, "hair": 0, "hair_color": 1, "gear": 2, "gear_color": 0, "detail": 5},
	"boss": {"head": 4, "skin": 7, "eyes": 3, "brows": 5, "mouth": 3, "hair": 3, "hair_color": 5, "gear": 0, "gear_color": 3, "detail": 1},
}

# Per head shape: width factor, vertical shift of the top / chin (relative to the round head), ear offset.
const HEAD_WX := [1.0, 0.86, 0.97, 0.95, 1.12]
const HEAD_TOP := [0.0, -4.0, -1.0, -4.0, 5.0]
const HEAD_CHIN := [0.0, 4.0, 1.0, 4.0, -1.0]
const EAR_DX := [33.0, 28.0, 32.0, 31.0, 37.0]

# Hair silhouettes (design space, drawn for the round head and adapted per head shape).
const HAIR_SHORT := [Vector2(16, 48), Vector2(17, 34), Vector2(26, 23), Vector2(48, 17), Vector2(70, 23), Vector2(79, 34), Vector2(80, 48), Vector2(72, 42), Vector2(62, 37), Vector2(48, 34), Vector2(34, 37), Vector2(24, 42)]
const HAIR_BUZZ := [Vector2(19, 44), Vector2(22, 32), Vector2(32, 24), Vector2(48, 20), Vector2(64, 24), Vector2(74, 32), Vector2(77, 44), Vector2(68, 38), Vector2(48, 34), Vector2(28, 38)]
const HAIR_SPIKY := [Vector2(17, 46), Vector2(14, 28), Vector2(25, 31), Vector2(26, 11), Vector2(38, 24), Vector2(48, 7), Vector2(58, 24), Vector2(70, 11), Vector2(71, 31), Vector2(82, 28), Vector2(79, 46), Vector2(70, 40), Vector2(60, 35), Vector2(48, 33), Vector2(36, 35), Vector2(26, 40)]
const HAIR_MOHAWK := [Vector2(40, 34), Vector2(37, 15), Vector2(43, 5), Vector2(53, 5), Vector2(59, 15), Vector2(56, 34), Vector2(48, 29)]
const HAIR_LONG_BACK := [Vector2(14, 50), Vector2(12, 30), Vector2(24, 14), Vector2(48, 10), Vector2(72, 14), Vector2(84, 30), Vector2(82, 50), Vector2(86, 84), Vector2(72, 90), Vector2(70, 60), Vector2(26, 60), Vector2(24, 90), Vector2(10, 84)]
const HAIR_LONG_FRONT := [Vector2(17, 46), Vector2(19, 31), Vector2(31, 19), Vector2(48, 15), Vector2(65, 19), Vector2(77, 31), Vector2(79, 46), Vector2(67, 35), Vector2(52, 30), Vector2(36, 38), Vector2(26, 46)]

var _img: Image
var _cfg: Dictionary = {}
var _size := FACE * SS
var _wx := 1.0
var _top_dy := 0.0
var _chin_dy := 0.0
var _skin := Color.WHITE
var _hair := Color.BLACK
var _gear := Color.GRAY


# ---------------------------------------------------------------- public API

static func option_count(key: String) -> int:
	var names: Array = LISTS[key]
	return names.size()


static func skin_color(index: int) -> Color:
	return SKIN_TONES[clampi(index, 0, SKIN_TONES.size() - 1)]


static func default_config(slot: String) -> Dictionary:
	var preset: Dictionary = PRESETS.get(slot, PRESETS["hero"])
	return preset.duplicate()


## Returns a safe config: every key present and every index inside its list.
static func sanitize(cfg: Dictionary, fallback: Dictionary) -> Dictionary:
	var out := {}
	for key in KEYS:
		var value := int(cfg.get(key, fallback.get(key, 0)))
		out[key] = clampi(value, 0, option_count(key) - 1)
	return out


static func random_config() -> Dictionary:
	var out := {}
	for key in KEYS:
		out[key] = randi() % option_count(key)
	return out


## Renders a portrait (FACE x FACE, RGBA8, transparent background).
static func render(cfg: Dictionary) -> Image:
	var fb := FaceBuilder.new()
	return fb._render(sanitize(cfg, {}))


# ---------------------------------------------------------------- rendering

func _render(cfg: Dictionary) -> Image:
	_cfg = cfg
	_size = FACE * SS
	var head := int(cfg["head"])
	_wx = HEAD_WX[head]
	_top_dy = HEAD_TOP[head]
	_chin_dy = HEAD_CHIN[head]
	_skin = SKIN_TONES[int(cfg["skin"])]
	_hair = HAIR_COLORS[int(cfg["hair_color"])]
	_gear = GEAR_COLORS[int(cfg["gear_color"])]
	_img = Image.create_empty(_size, _size, false, Image.FORMAT_RGBA8)
	_img.fill(Color(INK.r, INK.g, INK.b, 0.0))   # transparent, but the same colour as the outline (no dark halo)

	_hair_back()
	_ears()
	_head_shape(OUT_W, INK)
	_head_shape(0.0, _skin)
	_ellipse(48.0, 62.0, 3.2, 2.4, _skin.darkened(0.22))    # nose
	_detail_back()
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var cx := 48.0 + side * 13.0
		_eye(cx, 52.0, side)
		_brow(cx, side)
	if int(cfg["brows"]) == 5:
		_capsule(Vector2(43.5, 41.0), Vector2(52.5, 41.0), 4.2, _hair.darkened(0.1))
	_mouth()
	_detail_front()
	_hair_front()
	_gear_layer()

	_img.resize(FACE, FACE, Image.INTERPOLATE_BILINEAR)
	return _img


# ---------------------------------------------------------------- head

func _head_shape(g: float, col: Color) -> void:
	match int(_cfg["head"]):
		0:
			_ellipse(48.0, 54.0, 33.0 + g, 33.0 + g, col)
		1:
			_ellipse(48.0, 54.0, 28.0 + g, 37.0 + g, col)
		2:
			_rrect(16.0 - g, 20.0 - g, 80.0 + g, 88.0 + g, 12.0 + g, col)
		3:
			_ellipse(48.0, 47.0, 31.0 + g, 30.0 + g, col)
			_poly(PackedVector2Array([Vector2(17.0 - g, 47.0), Vector2(79.0 + g, 47.0), Vector2(60.0 + g, 82.0 + g), Vector2(36.0 - g, 82.0 + g)]), col)
			_ellipse(48.0, 82.0, 12.0 + g, 9.0 + g, col)
		_:
			_ellipse(48.0, 56.0, 37.0 + g, 30.0 + g, col)


func _ears() -> void:
	var dx: float = EAR_DX[int(_cfg["head"])]
	_ellipse_o(48.0 - dx, 57.0, 5.0, 7.0, _skin, OUT_W)
	_ellipse_o(48.0 + dx, 57.0, 5.0, 7.0, _skin, OUT_W)


# ---------------------------------------------------------------- eyes and brows

func _eye(cx: float, cy: float, side: float) -> void:
	var dark := Color(0.1, 0.08, 0.08)
	var look := -side * 1.2
	var outer := cx + side * 7.5
	var inner := cx - side * 7.5
	match int(_cfg["eyes"]):
		0:
			_ellipse_o(cx, cy, 6.5, 7.5, Color.WHITE, 1.6)
			_ellipse(cx + look, cy + 0.8, 3.4, 4.4, dark)
		1:
			_ellipse_o(cx, cy, 8.5, 9.5, Color.WHITE, 1.6)
			_ellipse(cx + look, cy + 0.8, 4.6, 5.6, dark)
			_ellipse(cx + look - 1.6, cy - 1.8, 1.6, 1.6, Color.WHITE)
		2:
			_ellipse_o(cx, cy, 7.0, 3.8, Color.WHITE, 1.6)
			_ellipse(cx + look, cy, 3.0, 3.0, dark)
		3:
			_ellipse_o(cx, cy, 6.5, 6.5, Color.WHITE, 1.6)
			_ellipse(cx + look, cy + 1.5, 3.4, 3.8, dark)
			_poly(PackedVector2Array([Vector2(outer - side, cy - 9.0), Vector2(inner + side, cy - 9.0), Vector2(inner + side, cy - 0.5), Vector2(outer - side, cy - 5.5)]), _skin)
			_capsule(Vector2(outer, cy - 5.5), Vector2(inner, cy - 0.5), 2.2, dark)
		4:
			var prev := Vector2(cx - 6.0, cy + 2.0)
			for i in range(1, 9):
				var t := float(i) / 8.0
				var p := Vector2(cx - 6.0 + 12.0 * t, cy + 2.0 - 6.0 * sin(PI * t))
				_capsule(prev, p, 2.6, dark)
				prev = p
		5:
			_ellipse_o(cx, cy, 6.5, 6.5, Color.WHITE, 1.6)
			_ellipse(cx + look, cy + 1.0, 3.4, 3.8, dark)
			_rect(cx - 8.5, cy - 9.0, cx + 8.5, cy - 0.5, _skin)
			_capsule(Vector2(cx - 7.0, cy - 0.5), Vector2(cx + 7.0, cy - 0.5), 2.2, dark)
		_:
			_ellipse(cx, cy, 3.6, 4.6, dark)
			_ellipse(cx - 1.0, cy - 1.5, 1.1, 1.1, Color.WHITE)


func _brow(cx: float, side: float) -> void:
	var style := int(_cfg["brows"])
	if style == 0:
		return
	var col := _hair.darkened(0.1)
	var outer := cx + side * 8.5
	var inner := cx - side * 8.5
	match style:
		1:
			_capsule(Vector2(outer, 41.0), Vector2(inner, 40.5), 2.4, col)
		2:
			_capsule(Vector2(outer, 41.0), Vector2(inner, 41.0), 4.8, col)
		3:
			_capsule(Vector2(outer, 37.0), Vector2(inner, 43.0), 4.2, col)
		4:
			_bezier(Vector2(outer, 39.0), Vector2(cx, 33.0), Vector2(inner, 39.0), 3.0, col)
		5:
			_capsule(Vector2(outer, 40.0), Vector2(inner, 41.5), 4.2, col)
		_:
			_capsule(Vector2(outer, 42.0), Vector2(inner, 37.5), 3.2, col)


# ---------------------------------------------------------------- mouth

func _mouth() -> void:
	var dark := Color(0.14, 0.05, 0.06)
	match int(_cfg["mouth"]):
		0:
			_bezier(Vector2(38.0, 70.0), Vector2(48.0, 78.0), Vector2(58.0, 70.0), 3.0, dark)
		1:
			_ellipse_o(48.0, 72.0, 12.0, 7.5, dark, 1.6)
			_rect(40.0, 66.5, 56.0, 70.5, Color.WHITE)
		2:
			_capsule(Vector2(40.0, 73.0), Vector2(56.0, 73.0), 3.0, dark)
		3:
			_ellipse_o(48.0, 75.0, 9.0, 10.0, dark, 1.6)
			_rect(43.5, 66.5, 52.5, 69.5, Color.WHITE)
			_ellipse(48.0, 80.0, 5.0, 3.5, Color(0.9, 0.3, 0.35))
		4:
			_capsule(Vector2(40.0, 74.0), Vector2(50.0, 74.5), 3.0, dark)
			_capsule(Vector2(50.0, 74.5), Vector2(58.0, 69.5), 3.0, dark)
		5:
			_bezier(Vector2(38.0, 77.0), Vector2(48.0, 68.0), Vector2(58.0, 77.0), 3.0, dark)
		6:
			_ellipse_o(53.0, 77.5, 4.2, 5.5, Color(0.95, 0.4, 0.5), 1.2)
			_bezier(Vector2(38.0, 70.0), Vector2(48.0, 77.0), Vector2(58.0, 70.0), 3.0, dark)
		7:
			_rect_o(37.0, 67.0, 59.0, 77.0, Color.WHITE, 1.4)
			for x in [43.5, 49.0, 54.5]:
				_capsule(Vector2(x, 68.0), Vector2(x, 76.0), 1.2, dark)
			_capsule(Vector2(38.0, 72.0), Vector2(58.0, 72.0), 1.2, dark)
		_:
			_ellipse_o(48.0, 73.0, 4.8, 6.0, dark, 1.4)


# ---------------------------------------------------------------- hair

func _hair_back() -> void:
	match int(_cfg["hair"]):
		4:
			_poly_o(_hpoly(HAIR_LONG_BACK), _hair, OUT_W)
		5:
			_ellipse_o(48.0, 36.0 + _top_dy, 38.0 * _wx, 31.0, _hair, OUT_W)


func _hair_front() -> void:
	match int(_cfg["hair"]):
		1:
			_poly_o(_hpoly(HAIR_SHORT), _hair, OUT_W)
		2:
			_poly_o(_hpoly(HAIR_SPIKY), _hair, OUT_W)
		3:
			_poly_o(_hpoly(HAIR_MOHAWK), _hair, OUT_W)
		4:
			_poly_o(_hpoly(HAIR_LONG_FRONT), _hair, OUT_W)
		5, 6:
			_poly_o(_hpoly(HAIR_BUZZ), _hair, OUT_W)


# ---------------------------------------------------------------- headgear

func _gear_layer() -> void:
	match int(_cfg["gear"]):
		1:   # cap
			_poly_o(_hpoly(_arc(48.0, 34.0, 33.0, 22.0, 180.0, 360.0, 16)), _gear, OUT_W)
			var rim := _hp(48.0, 34.5)
			_ellipse_o(rim.x, rim.y, 36.0 * _wx, 5.5, _gear.darkened(0.25), OUT_W)
			var bill := _hp(48.0, 39.5)
			_ellipse_o(bill.x, bill.y, 22.0 * _wx, 3.6, _gear.darkened(0.45), OUT_W)
			var knob := _hp(48.0, 12.5)
			_ellipse(knob.x, knob.y, 2.6, 2.6, _gear.darkened(0.3))
		2:   # helmet
			_poly_o(_hpoly(_arc(48.0, 38.0, 38.0, 28.0, 180.0, 360.0, 18)), _gear, OUT_W)
			var band := _hp(48.0, 39.0)
			_ellipse_o(band.x, band.y, 40.0 * _wx, 5.5, _gear.darkened(0.2), OUT_W)
			_capsule(_hp(14.0, 44.0), _hp(18.0, 68.0), 2.4, INK)
			_capsule(_hp(82.0, 44.0), _hp(78.0, 68.0), 2.4, INK)
			var shine := _hp(36.0, 22.0)
			_ellipse(shine.x, shine.y, 9.0, 3.6, _gear.lightened(0.35))
		3:   # headband
			_poly_o(_hpoly([Vector2(16, 36), Vector2(80, 36), Vector2(81, 43), Vector2(15, 43)]), _gear, OUT_W)
			_poly_o(_hpoly([Vector2(79, 38), Vector2(90, 33), Vector2(91, 38.5)]), _gear, 1.6)
			_poly_o(_hpoly([Vector2(79, 42), Vector2(90, 47), Vector2(88, 41)]), _gear, 1.6)
		4:   # visor over the eyes
			var x0 := 48.0 - 35.0 * _wx
			var x1 := 48.0 + 35.0 * _wx
			_rrect(x0 - 1.8, 42.2, x1 + 1.8, 62.8, 7.0, INK)
			_rrect(x0, 44.0, x1, 61.0, 6.0, _gear)
			_rrect(x0 + 3.0, 47.0, x1 - 3.0, 58.0, 4.0, Color(0.1, 0.2, 0.28))
			_capsule(Vector2(x0 + 9.0, 50.0), Vector2(x0 + 19.0, 50.0), 1.8, Color(0.6, 0.92, 1.0))
			_capsule(Vector2(x0 + 22.0, 50.0), Vector2(x0 + 25.0, 50.0), 1.8, Color(0.6, 0.92, 1.0))
		5:   # goggles pushed up on the forehead
			_poly_o(_hpoly([Vector2(13, 27), Vector2(83, 27), Vector2(83, 34), Vector2(13, 34)]), Color(0.16, 0.16, 0.18), OUT_W)
			for x in [34.0, 62.0]:
				var c := _hp(x, 31.0)
				_ellipse_o(c.x, c.y, 8.5, 7.5, _gear, OUT_W)
				_ellipse(c.x, c.y, 5.8, 4.8, Color(0.1, 0.2, 0.28))
				_capsule(c + Vector2(-3.0, -1.5), c + Vector2(0.0, -1.5), 1.4, Color(0.6, 0.92, 1.0))
		6:   # beret
			var c2 := _hp(45.0, 28.0)
			_ellipse_o(c2.x, c2.y, 35.0 * _wx, 13.0, _gear, OUT_W)
			var stem := _hp(66.0, 17.0)
			_ellipse_o(stem.x, stem.y, 3.0, 2.2, _gear.darkened(0.3), 1.4)


# ---------------------------------------------------------------- face details

## Details that sit on the skin, underneath the eyes and mouth.
func _detail_back() -> void:
	match int(_cfg["detail"]):
		6:   # beard: chin and sideburns (the mouth stays on bare skin)
			var beard := _hair
			_poly_o(_bpoly([Vector2(24, 70), Vector2(32, 78), Vector2(48, 82), Vector2(64, 78), Vector2(72, 70), Vector2(70, 82), Vector2(60, 90), Vector2(48, 92), Vector2(36, 90), Vector2(26, 82)]), beard, OUT_W)
			_poly_o(_hpoly([Vector2(15, 50), Vector2(21, 50), Vector2(24, 68), Vector2(19, 64)]), beard, 1.6)
			_poly_o(_hpoly([Vector2(81, 50), Vector2(75, 50), Vector2(72, 68), Vector2(77, 64)]), beard, 1.6)
		7:   # freckles
			var dot := _skin.darkened(0.28)
			for p in [Vector2(28, 62), Vector2(33, 65), Vector2(31, 59), Vector2(68, 62), Vector2(63, 65), Vector2(65, 59)]:
				var v: Vector2 = p
				_ellipse(v.x, v.y, 1.1, 1.1, dot)
		9:   # blush
			var pink := _skin.lerp(Color(1.0, 0.3, 0.3), 0.4)
			_ellipse(26.0, 64.0, 6.0, 3.8, pink)
			_ellipse(70.0, 64.0, 6.0, 3.8, pink)


## Details drawn over the eyes and mouth.
func _detail_front() -> void:
	match int(_cfg["detail"]):
		1:   # scar
			var red := Color(0.55, 0.15, 0.15)
			_capsule(Vector2(27.0, 38.0), Vector2(41.0, 62.0), 2.2, red)
			for t in [0.3, 0.5, 0.7]:
				var c := Vector2(27.0, 38.0).lerp(Vector2(41.0, 62.0), t)
				_capsule(c + Vector2(-3.0, 1.8), c + Vector2(3.0, -1.8), 1.4, red)
		2:   # glasses
			_ring(35.0, 52.0, 9.5, 8.5, 2.4, INK)
			_ring(61.0, 52.0, 9.5, 8.5, 2.4, INK)
			_capsule(Vector2(44.0, 50.0), Vector2(52.0, 50.0), 2.2, INK)
			_capsule(Vector2(25.5, 50.0), Vector2(18.0, 49.0), 2.0, INK)
			_capsule(Vector2(70.5, 50.0), Vector2(78.0, 49.0), 2.0, INK)
		3:   # shades
			_ellipse_o(35.0, 52.0, 10.0, 7.5, Color(0.05, 0.05, 0.07), 1.4)
			_ellipse_o(61.0, 52.0, 10.0, 7.5, Color(0.05, 0.05, 0.07), 1.4)
			_capsule(Vector2(44.0, 49.5), Vector2(52.0, 49.5), 2.6, INK)
			_capsule(Vector2(25.0, 50.0), Vector2(17.0, 49.0), 2.0, INK)
			_capsule(Vector2(71.0, 50.0), Vector2(79.0, 49.0), 2.0, INK)
			_capsule(Vector2(29.0, 49.0), Vector2(33.0, 47.0), 1.4, Color(0.75, 0.85, 1.0))
			_capsule(Vector2(55.0, 49.0), Vector2(59.0, 47.0), 1.4, Color(0.75, 0.85, 1.0))
		4:   # eye patch
			_capsule(Vector2(53.0, 46.0), Vector2(18.0, 34.0), 2.0, INK)
			_capsule(Vector2(69.0, 46.0), Vector2(80.0, 35.0), 2.0, INK)
			_ellipse_o(61.0, 52.0, 9.0, 8.5, Color(0.08, 0.08, 0.1), 1.4)
		5:   # moustache
			_ellipse_o(40.5, 67.5, 8.5, 3.6, _hair, 1.4)
			_ellipse_o(55.5, 67.5, 8.5, 3.6, _hair, 1.4)
		8:   # plaster
			var tape := Color(0.95, 0.85, 0.7)
			_poly_o(_rot_rect(66.0, 64.0, 15.0, 5.0, 40.0), tape, 1.3)
			_poly_o(_rot_rect(66.0, 64.0, 15.0, 5.0, -40.0), tape, 1.3)


# ---------------------------------------------------------------- design-space transforms

## Maps a point drawn for the round head onto the current head shape (top of the head).
func _hp(x: float, y: float) -> Vector2:
	return Vector2(48.0 + (x - 48.0) * _wx, y + _top_dy)


## Same, for points near the chin.
func _bp(x: float, y: float) -> Vector2:
	return Vector2(48.0 + (x - 48.0) * _wx, y + _chin_dy)


func _hpoly(raw: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in raw:
		var v: Vector2 = p
		out.append(_hp(v.x, v.y))
	return out


func _bpoly(raw: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in raw:
		var v: Vector2 = p
		out.append(_bp(v.x, v.y))
	return out


func _arc(cx: float, cy: float, rx: float, ry: float, a0: float, a1: float, n: int) -> Array:
	var out: Array = []
	for i in n + 1:
		var a := deg_to_rad(lerpf(a0, a1, float(i) / float(n)))
		out.append(Vector2(cx + rx * cos(a), cy + ry * sin(a)))
	return out


func _rot_rect(cx: float, cy: float, w: float, h: float, deg: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var rot := deg_to_rad(deg)
	for corner in [Vector2(-w, -h), Vector2(w, -h), Vector2(w, h), Vector2(-w, h)]:
		var c: Vector2 = corner * 0.5
		out.append(Vector2(cx, cy) + c.rotated(rot))
	return out


# ---------------------------------------------------------------- tiny software rasteriser (design-space inputs)

func _row(y: int, x0: float, x1: float, col: Color) -> void:
	if y < 0 or y >= _size:
		return
	var a := maxi(0, roundi(x0))
	var b := mini(_size, roundi(x1))
	if b > a:
		_img.fill_rect(Rect2i(a, y, b - a, 1), col)


func _rect(x0: float, y0: float, x1: float, y1: float, col: Color) -> void:
	var s := float(SS)
	var ix0 := clampi(roundi(x0 * s), 0, _size)
	var iy0 := clampi(roundi(y0 * s), 0, _size)
	var ix1 := clampi(roundi(x1 * s), 0, _size)
	var iy1 := clampi(roundi(y1 * s), 0, _size)
	if ix1 > ix0 and iy1 > iy0:
		_img.fill_rect(Rect2i(ix0, iy0, ix1 - ix0, iy1 - iy0), col)


func _rect_o(x0: float, y0: float, x1: float, y1: float, fill: Color, out: float) -> void:
	_rect(x0 - out, y0 - out, x1 + out, y1 + out, INK)
	_rect(x0, y0, x1, y1, fill)


func _rrect(x0: float, y0: float, x1: float, y1: float, r: float, col: Color) -> void:
	_rect(x0 + r, y0, x1 - r, y1, col)
	_rect(x0, y0 + r, x1, y1 - r, col)
	_ellipse(x0 + r, y0 + r, r, r, col)
	_ellipse(x1 - r, y0 + r, r, r, col)
	_ellipse(x0 + r, y1 - r, r, r, col)
	_ellipse(x1 - r, y1 - r, r, r, col)


func _ellipse(cx: float, cy: float, rx: float, ry: float, col: Color) -> void:
	if rx <= 0.0 or ry <= 0.0:
		return
	var s := float(SS)
	var px := cx * s
	var py := cy * s
	var qx := rx * s
	var qy := ry * s
	var y0 := maxi(0, floori(py - qy))
	var y1 := mini(_size - 1, ceili(py + qy))
	for y in range(y0, y1 + 1):
		var dy := (float(y) + 0.5 - py) / qy
		var k := 1.0 - dy * dy
		if k <= 0.0:
			continue
		var half := qx * sqrt(k)
		_row(y, px - half, px + half, col)


## Ellipse with a dark outline of the given thickness.
func _ellipse_o(cx: float, cy: float, rx: float, ry: float, fill: Color, out: float) -> void:
	_ellipse(cx, cy, rx + out, ry + out, INK)
	_ellipse(cx, cy, rx, ry, fill)


func _poly(pts: PackedVector2Array, col: Color) -> void:
	var n := pts.size()
	if n < 3:
		return
	var s := float(SS)
	var min_y := INF
	var max_y := -INF
	for p in pts:
		min_y = minf(min_y, p.y * s)
		max_y = maxf(max_y, p.y * s)
	for y in range(maxi(0, floori(min_y)), mini(_size - 1, ceili(max_y)) + 1):
		var sy := float(y) + 0.5
		var xs: Array[float] = []
		for i in n:
			var a := pts[i] * s
			var b := pts[(i + 1) % n] * s
			if (a.y <= sy and b.y > sy) or (b.y <= sy and a.y > sy):
				xs.append(a.x + (sy - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		var k := 0
		while k + 1 < xs.size():
			_row(y, xs[k], xs[k + 1], col)
			k += 2


## Polygon with a dark outline (the outline is stroked along every edge first).
func _poly_o(pts: PackedVector2Array, fill: Color, out: float) -> void:
	var n := pts.size()
	for i in n:
		_capsule(pts[i], pts[(i + 1) % n], out * 2.0, INK)
	_poly(pts, fill)


func _capsule(a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var dist := a.distance_to(b)
	var step := maxf(1.0, w * float(SS) * 0.35)
	var steps := maxi(1, ceili(dist * float(SS) / step))
	for i in steps + 1:
		var p := a.lerp(b, float(i) / float(steps))
		_ellipse(p.x, p.y, w * 0.5, w * 0.5, col)


func _bezier(a: Vector2, b: Vector2, c: Vector2, w: float, col: Color) -> void:
	var prev := a
	for i in range(1, 11):
		var t := float(i) / 10.0
		var p := a.lerp(b, t).lerp(b.lerp(c, t), t)
		_capsule(prev, p, w, col)
		prev = p


func _ring(cx: float, cy: float, rx: float, ry: float, w: float, col: Color) -> void:
	var prev := Vector2(cx + rx, cy)
	for i in range(1, 25):
		var a := TAU * float(i) / 24.0
		var p := Vector2(cx + rx * cos(a), cy + ry * sin(a))
		_capsule(prev, p, w, col)
		prev = p
