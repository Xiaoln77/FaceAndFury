extends Node
## Autoload singleton (name it "Global").
## Holds run state, face textures (default + custom), procedural audio and shared helpers.

signal score_changed(value: int)
signal screen_revealed        # the loading screen has finished fading out; the new screen is visible

const W_PISTOL := 0
const W_HMG := 1
const W_ROCKET := 2
const W_NONE := -1            # an empty weapon slot

const SLOT_HERO := "hero"
const SLOT_ENEMY := "enemy"
const SLOT_BOSS := "boss"
const SLOTS := ["hero", "enemy", "boss"]
const FACE_SIZE := 96
const SAVE_PATHS := {
	"hero": "user://custom_hero.png",
	"enemy": "user://custom_enemy.png",
	"boss": "user://custom_boss.png",
}
const MIX_RATE := 22050

## Touch control layout. Positions are button centres in the 1280x720 view; players can move them
## (Controls Layout editor) and the custom positions are stored in the ConfigFile.
const VIEW_SIZE := Vector2(1280, 720)
const TOUCH_EDGE_MARGIN := 6.0
const TOUCH_SCALE_MIN := 0.7
const TOUCH_SCALE_MAX := 1.5
const TOUCH_TEX_OVERSAMPLE := 1.5     # button textures are drawn at the biggest size and only ever scaled down (always crisp)
const TOUCH_ORDER := ["left", "right", "up", "down", "shoot", "jump", "grenade", "swap"]
const TOUCH_BUTTONS := {
	"left": {"label": "LEFT", "action": "ui_left", "glyph": "left", "text": "", "radius": 45, "color": Color(0.7, 0.8, 1.0), "pos": Vector2(90, 550)},
	"right": {"label": "RIGHT", "action": "ui_right", "glyph": "right", "text": "", "radius": 45, "color": Color(0.7, 0.8, 1.0), "pos": Vector2(290, 550)},
	"up": {"label": "UP", "action": "ui_up", "glyph": "up", "text": "", "radius": 45, "color": Color(0.7, 0.8, 1.0), "pos": Vector2(190, 450)},
	"down": {"label": "DOWN", "action": "ui_down", "glyph": "down", "text": "", "radius": 45, "color": Color(0.7, 0.8, 1.0), "pos": Vector2(190, 640)},
	"shoot": {"label": "SHOOT", "action": "shoot", "glyph": "", "text": "SHOOT", "radius": 58, "color": Color(1.0, 0.35, 0.25), "pos": Vector2(1035, 610)},
	"jump": {"label": "JUMP", "action": "jump", "glyph": "", "text": "JUMP", "radius": 55, "color": Color(0.3, 0.85, 0.4), "pos": Vector2(1170, 585)},
	"grenade": {"label": "GRENADE", "action": "grenade", "glyph": "", "text": "GRENADE", "radius": 46, "color": Color(1.0, 0.75, 0.2), "pos": Vector2(1100, 460)},
	"swap": {"label": "WEAPON SWITCH", "action": "switch_weapon", "glyph": "", "text": "SWAP", "radius": 42, "color": Color(0.4, 0.7, 1.0), "pos": Vector2(965, 500)},
}

## Face modes: a real photo (Customize Face > Photo) or the procedural Modular Face builder.
const FACE_MODE_PHOTO := "photo"
const FACE_MODE_MODULAR := "modular"
const DEFAULT_SKIN := Color(0.96, 0.78, 0.62)

## Loading screen (war-zone deployment screen shown between the menu and the game).
const GAME_SCRIPT := "res://GameLevel.gd"
const LOAD_MIN_GAME := 2.2            # seconds the screen stays up when deploying, so tips can be read
const LOAD_MIN_MENU := 1.2
const LOAD_MIN_BOOT := 2.8            # app-start boot screen
const LOAD_BUILD_START := 0.24        # progress after the resource phase; the level build fills the rest
const LOAD_TIMEOUT_MS := 15000        # fail-safe: never leave the player stuck on the loading screen
const LOADING_TIPS: Array[String] = [
	"Hold SHOOT and use the arrows to aim in 8 directions. Crouch under high lasers, jump over low ones.",
	"Tap SWAP to switch between your Heavy Pistol and your special weapon.",
	"The Heavy Pistol never runs dry. Special weapons do, so grab fresh ones from supply crates.",
	"Rockets and grenades deal heavy area damage. Grenades bounce, so use them on the catwalks.",
	"Troopers sometimes drop Pinoy street food: Kwek-Kwek, Fishballs, Kikiam and Spicy for Emergency Merienda buffs.",
	"Spicy Merienda turns you into a fire-breather for about 8 seconds. Burn everything that moves.",
	"Kikiam Shield cuts incoming damage in half. Fishball and Kikiam buffs last about 10 seconds.",
	"You can press JUMP a hair early or late. Coyote time and jump buffering have your back.",
	"At the end of the stage a boss rolls in. Destroy its shoulder turrets to push it into a rage.",
	"Warlord Tank: a glowing barrel means a gun burst. Red rings on the ground mark where mortar shells will land.",
	"Shock Juggernaut: when the red arrows flash, jump the dash. Get away from the marked circle before it leaps.",
	"Siege Overlord: a red sight line means a heavy shell is coming. Move before the line locks on.",
	"Boss lasers come in two heights. Jump the low beam, crouch under the high one.",
	"Endless mode is one life and ever tougher stages. Each stage cleared restores HP and gives bonus grenades.",
]

const DEFAULT_NAME := "PLAYER"
const CFG_PATH := "user://leaderboard.cfg"
const MAX_ENTRIES := 10
const MAX_NAME_LEN := 12

## In-game Terms and Conditions. Raise TERMS_VERSION whenever the text in MainMenu.gd changes:
## every player is then asked to accept again.
const TERMS_VERSION := 1
const MENU_SCENE := "res://Main.tscn"

enum Difficulty { EASY, NORMAL, HARD, ENDLESS }
const DIFFICULTY_NAMES := ["EASY", "NORMAL", "HARD", "ENDLESS"]
## Tuning table, indexed by Difficulty. NORMAL is the original game balance.
const DIFFICULTY_STATS := [
	{ # EASY: forgiving, good for demos
		"player_hp": 12, "damage_taken": 0.5, "damage_dealt": 1.5, "invuln": 1.8, "heal": 4,
		"enemy_hp": 0.7, "enemy_speed": 0.85, "fire_rate": 0.65, "bullet_speed": 0.8, "telegraph": 1.4,
		"ambient_interval": 11.0, "ambient_cap": 2, "health_drop": 0.25, "respawn_invuln": 2.5,
	},
	{ # NORMAL
		"player_hp": 8, "damage_taken": 1.0, "damage_dealt": 1.0, "invuln": 1.3, "heal": 2,
		"enemy_hp": 1.0, "enemy_speed": 1.0, "fire_rate": 1.0, "bullet_speed": 1.0, "telegraph": 1.0,
		"ambient_interval": 7.0, "ambient_cap": 4, "health_drop": 0.1, "respawn_invuln": 2.5,
	},
	{ # HARD: intense
		"player_hp": 8, "damage_taken": 1.5, "damage_dealt": 1.0, "invuln": 1.0, "heal": 2,
		"enemy_hp": 1.4, "enemy_speed": 1.2, "fire_rate": 1.4, "bullet_speed": 1.15, "telegraph": 0.8,
		"ambient_interval": 4.5, "ambient_cap": 6, "health_drop": 0.1, "respawn_invuln": 2.5,
	},
	{ # ENDLESS: one life, infinite stages. Stage 1 is close to NORMAL; STAGE_RAMP raises it every stage.
		"player_hp": 8, "damage_taken": 1.0, "damage_dealt": 1.0, "invuln": 1.3, "heal": 2,
		"enemy_hp": 1.0, "enemy_speed": 1.0, "fire_rate": 1.0, "bullet_speed": 1.0, "telegraph": 1.0,
		"ambient_interval": 6.5, "ambient_cap": 4, "health_drop": 0.12, "respawn_invuln": 2.5,
	},
]

## Endless mode: [growth per stage cleared, limit]. The multiplier is 1 + growth * (stage - 1), stopped at the limit.
const STAGE_RAMP := {
	"enemy_hp": [0.18, 4.0], "enemy_speed": [0.05, 1.6], "fire_rate": [0.08, 2.4],
	"damage_taken": [0.12, 3.0], "bullet_speed": [0.03, 1.5], "ambient_cap": [0.1, 2.0],
	"telegraph": [-0.04, 0.55], "ambient_interval": [-0.06, 0.45],
}
const ENDLESS_HP_PER_STAGE := 15     # permanent max HP gained for every stage cleared
const STAGE_CLEAR_HEAL := 0.75       # share of the new max HP restored on a stage clear

## Untouched (downscaled) uploads, kept so zoom / centering can be re-edited later.
const SOURCE_PATHS := {
	"hero": "user://source_hero.png",
	"enemy": "user://source_enemy.png",
	"boss": "user://source_boss.png",
}
const SOURCE_MAX := 512        # longest side of a stored source photo
const CUTOUT_MAX := 256        # longest side used for background removal
const DEFAULT_TOLERANCE := 0.18

var score := 0
var kills := 0
var player_name := DEFAULT_NAME
var muted := false
var terms_accepted_version := 0     # version of the Terms the player accepted (0 = never)
var difficulty: int = Difficulty.NORMAL
var face_settings := {}         # slot -> {zoom, x, y, remove_bg, tolerance}
var _switching := false          # true while a screen swap is pending (blocks double taps)
var entries: Array = []        # leaderboard rows: {name, score, kills, won, t}
var bests := {}                # lower-case name -> personal best score
var last_result := {}          # filled by submit_score(); shown once on the menu
var stage := 1                 # Endless mode stage number (always 1 in the other modes)
var run_hp_bonus := 0          # max HP earned by clearing stages in this run

# Two weapon slots. Slot 0 is the Heavy Pistol (unlimited). Slot 1 holds a special weapon with ammo.
var active_slot := 0
var slot_weapon: Array[int] = [W_PISTOL, W_HMG]
var slot_ammo: Array[int] = [0, 60]
var current_weapon: int:
	get:
		return slot_weapon[active_slot]
var ammo: int:
	get:
		return slot_ammo[active_slot]
var grenades := 10

var faces := {}            # slot -> ImageTexture currently in use
var default_faces := {}    # slot -> ImageTexture (procedural cartoon)
var custom_flags := {}     # slot -> bool
var face_modes := {}       # slot -> FACE_MODE_PHOTO / FACE_MODE_MODULAR (missing = photo / default face)
var modular_faces := {}    # slot -> modular face config (see FaceBuilder.KEYS)
var touch_layout := {}     # touch button id -> anchored offset (see _view_to_anchored); missing = default spot
var touch_scales := {}     # touch button id -> size multiplier (missing = 1.0)
var boot_done := false     # the app-start boot screen has been shown this session

var level: Node = null     # set by GameLevel while a mission is running
var boss_seed := 0         # picked every run: decides which boss variant comes first
var ui_title_font: Font = null   # set by MainMenu; the loading screen reuses the arcade font

var _transitioning := false      # a loading-screen transition is running (blocks double taps)
var _loading: LoadingScreen = null
var _load_done := false          # the next screen finished building

var _players: Array = []
var _pool_idx := 0
var _sounds := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # keep UI sounds alive while the game is paused
	randomize()
	_load_config()
	_setup_window()
	_setup_input()
	_build_default_faces()
	load_saved_faces()
	_build_audio()
	AudioServer.set_bus_mute(0, muted)


# ---------------------------------------------------------------- setup

func _setup_window() -> void:
	var win := get_window()
	win.content_scale_size = Vector2i(1280, 720)
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND      # wide phones show more of the level instead of black bars
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE)
	Input.set_use_accumulated_input(false)


func _add_action(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.5)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _setup_input() -> void:
	# ui_left / ui_right / ui_up / ui_down already exist; WASD is added on top of the arrow keys.
	_add_action("ui_left", [KEY_A])
	_add_action("ui_right", [KEY_D])
	_add_action("ui_up", [KEY_W])
	_add_action("ui_down", [KEY_S])
	_add_action("shoot", [KEY_Z, KEY_J])
	_add_action("jump", [KEY_X, KEY_K])
	_add_action("grenade", [KEY_C, KEY_L])
	_add_action("pause", [KEY_P])
	_add_action("mute", [KEY_M])
	_add_action("switch_weapon", [KEY_Q, KEY_TAB])


# ---------------------------------------------------------------- difficulty

func set_difficulty(value: int) -> void:
	difficulty = clampi(value, Difficulty.EASY, Difficulty.ENDLESS)
	_save_config()


func difficulty_name(value: int = -1) -> String:
	var index := difficulty if value < 0 else value
	return DIFFICULTY_NAMES[clampi(index, 0, DIFFICULTY_NAMES.size() - 1)]


func is_endless() -> bool:
	return difficulty == Difficulty.ENDLESS


func diff_value(key: String) -> float:
	var value := float(DIFFICULTY_STATS[difficulty][key])
	if difficulty == Difficulty.ENDLESS and stage > 1 and STAGE_RAMP.has(key):
		value *= _stage_mult(key)
	return value


func _stage_mult(key: String) -> float:
	var ramp: Array = STAGE_RAMP[key]
	var step := float(ramp[0])
	var limit := float(ramp[1])
	var mult := 1.0 + step * float(stage - 1)
	return minf(mult, limit) if step > 0.0 else maxf(mult, limit)


func player_max_hp() -> int:
	return int(diff_value("player_hp")) + run_hp_bonus


## Damage the player receives from one hit.
func scale_incoming(amount: int) -> int:
	return maxi(1, roundi(amount * diff_value("damage_taken")))


## Damage dealt by the player's weapons.
func scale_outgoing(amount: int) -> int:
	return maxi(1, roundi(amount * diff_value("damage_dealt")))


# ---------------------------------------------------------------- run state

func reset_run() -> void:
	boss_seed = randi() % 3
	score = 0
	kills = 0
	stage = 1
	run_hp_bonus = 0
	active_slot = 0
	slot_weapon[0] = W_PISTOL
	slot_weapon[1] = W_HMG       # a starter machine gun in the second slot
	slot_ammo[0] = 0
	slot_ammo[1] = 60
	grenades = 10
	score_changed.emit(score)


func add_score(n: int) -> void:
	score += n
	score_changed.emit(score)


func add_kill() -> void:
	kills += 1


func weapon_name(w: int) -> String:
	if w == W_HMG:
		return "HEAVY MACHINE GUN"
	if w == W_ROCKET:
		return "ROCKET LAUNCHER"
	if w == W_NONE:
		return "EMPTY"
	return "HEAVY PISTOL"


## A special weapon always goes into slot 2 and is equipped at once. Picking up the same weapon refills it.
func give_weapon(w: int, rounds: int) -> void:
	if w == W_PISTOL or w == W_NONE:
		return
	if slot_weapon[1] == w:
		slot_ammo[1] = maxi(slot_ammo[1], rounds)
	else:
		slot_weapon[1] = w
		slot_ammo[1] = rounds
	active_slot = 1


func use_ammo() -> void:
	if current_weapon == W_PISTOL or current_weapon == W_NONE:
		return
	slot_ammo[active_slot] -= 1
	if slot_ammo[active_slot] <= 0:
		slot_ammo[active_slot] = 0
		slot_weapon[active_slot] = W_NONE   # out of ammo: back to the pistol
		active_slot = 0


## Toggles between slot 1 and slot 2. Returns false when the other slot is empty.
func switch_weapon() -> bool:
	var other := 1 - active_slot
	if slot_weapon[other] == W_NONE:
		return false
	active_slot = other
	return true


# ---------------------------------------------------------------- scene switching

func goto_game(from: Node = null) -> void:
	if _transitioning or _switching:
		return
	reset_run()
	_run_transition(true, from)


## Returns to res://Main.tscn (falls back to building the menu from MainMenu.gd if the scene is missing).
## Run stats are reset; the scene swap frees every enemy, projectile and the player.
func goto_menu(from: Node = null) -> void:
	if _transitioning or _switching:
		return
	reset_run()
	_run_transition(false, from)


## Which boss variant (0 Warlord Tank, 1 Shock Juggernaut, 2 Siege Overlord) fights at the current stage.
## Normal modes have a single stage, so the variant changes from run to run; Endless cycles every stage.
func boss_variant_for_stage() -> int:
	return posmod(boss_seed + stage - 1, 3)


# ---------------------------------------------------------------- loading screen flow

func is_transitioning() -> bool:
	return _transitioning


## Overall progress 0..1 plus a status line (shown under the gauge).
func loading_report(fraction: float, status: String = "") -> void:
	if is_instance_valid(_loading):
		_loading.set_target(fraction, status)


## GameLevel reports its own build steps (0..1); they fill the part of the bar after the resource phase.
func loading_step(fraction: float, status: String = "") -> void:
	loading_report(lerpf(LOAD_BUILD_START, 0.98, clampf(fraction, 0.0, 1.0)), status)


## GameLevel calls this when everything is built.
func loading_finished() -> void:
	_load_done = true


func _pick_tips() -> Array[String]:
	var tips: Array[String] = []
	for t in LOADING_TIPS:
		tips.append(t)
	tips.shuffle()
	return tips


func _loadout_text() -> String:
	return "LOADOUT   %s  +  %s   |   GRENADES %d" % [weapon_name(slot_weapon[0]), weapon_name(slot_weapon[1]), grenades]


## Cover the screen, load + build the next screen behind the loading overlay, then reveal it.
## Every exit path ends in _end_transition(), so no overlay or input block can linger.
func _run_transition(to_game: bool, from: Node) -> void:
	_transitioning = true
	_load_done = false
	var tree := get_tree()
	var started := Time.get_ticks_msec()
	if not is_instance_valid(_loading):
		_loading = LoadingScreen.new()
		add_child(_loading)
	var from_level := from != null and from.is_in_group("level")
	var title := "RETURNING TO BASE"
	var subtitle := "LOADING MAIN MENU"
	if to_game:
		title = "REDEPLOYING" if from_level else "DEPLOYING TO FRONT LINE"
		subtitle = "LOADING STAGE %d   -   %s" % [stage, difficulty_name()]
	_loading.begin(title, subtitle, get_face(SLOT_HERO), player_name, _pick_tips(), _loadout_text(), LOAD_MIN_GAME if to_game else LOAD_MIN_MENU, ui_title_font)
	_loading.set_target(0.02, "CHECKING EQUIPMENT")
	await _loading.cover(0.22)

	# resource phase (real threaded loading progress)
	var path := GAME_SCRIPT if to_game else MENU_SCENE
	var res: Resource = await _load_resource(path, 0.02, LOAD_BUILD_START - 0.02)
	var next: Node = _make_screen(to_game, res)
	if next == null:
		push_error("Loading screen: could not build the next screen from %s" % path)
		await _loading.reveal(0.2)
		_end_transition()
		return

	_switch_to(next, from)
	await tree.process_frame
	await tree.process_frame
	if not to_game:
		_load_done = true           # the menu builds itself synchronously
	while not _load_done and Time.get_ticks_msec() - started < LOAD_TIMEOUT_MS:
		await tree.process_frame
	if is_instance_valid(next) and not _load_done:
		push_warning("Loading screen: the level did not finish loading in time, starting it anyway.")
		if next.has_method("finish_loading"):
			next.call("finish_loading")
	_loading.set_target(1.0, "READY - GOOD LUCK, SOLDIER!" if to_game else "WELCOME BACK")
	while not _loading.is_complete() and Time.get_ticks_msec() - started < LOAD_TIMEOUT_MS + 6000:
		await tree.process_frame
	await _loading.reveal(0.3)
	_end_transition()


## App-start boot screen (shown once per launch, over the Main Menu). Real progress: the game script is
## loaded in the background while the gauge runs, so the first mission starts faster too.
func run_boot_screen() -> void:
	if boot_done or _transitioning:
		return
	boot_done = true
	_transitioning = true
	if not is_instance_valid(_loading):
		_loading = LoadingScreen.new()
		add_child(_loading)
	_loading.begin_boot(LOAD_MIN_BOOT, ui_title_font)
	_loading.show_now()                   # covers the menu before its first frame
	_loading.set_target(0.05)
	await get_tree().process_frame
	await _load_resource(GAME_SCRIPT, 0.05, 0.75, "")
	for id in TOUCH_ORDER:                # validate the saved control layout against this screen
		get_touch_pos(id)
	_loading.set_target(1.0)
	var started := Time.get_ticks_msec()
	while not _loading.is_complete() and Time.get_ticks_msec() - started < LOAD_TIMEOUT_MS:
		await get_tree().process_frame
	await _loading.reveal(0.5)
	_end_transition()


func _end_transition() -> void:
	if is_instance_valid(_loading):
		_loading.hide_now()
	_transitioning = false
	_switching = false
	get_tree().paused = false
	screen_revealed.emit()


## Threaded load with progress. Falls back to a normal load if the threaded request fails.
func _load_resource(path: String, from_f: float, span: float, label: String = "LOADING RESOURCES") -> Resource:
	if not ResourceLoader.exists(path):
		return null
	var started := Time.get_ticks_msec()
	if ResourceLoader.load_threaded_request(path) == OK:
		var progress: Array = []
		while Time.get_ticks_msec() - started < LOAD_TIMEOUT_MS:
			var status := ResourceLoader.load_threaded_get_status(path, progress)
			if progress.size() > 0:
				loading_report(from_f + span * float(progress[0]), label)
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				return ResourceLoader.load_threaded_get(path)
			if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				break
			await get_tree().process_frame
	loading_report(from_f + span, label)
	return load(path)


func _make_screen(to_game: bool, res: Resource) -> Node:
	if to_game:
		if not (res is Script):
			return null
		var level_node: Node = ClassDB.instantiate("Node2D")
		level_node.set_script(res)
		return level_node
	if res is PackedScene:
		return (res as PackedScene).instantiate()
	var menu_node: Node = ClassDB.instantiate("Control")      # Main.tscn is missing: build the menu from its script
	var menu_script = load("res://MainMenu.gd")
	if menu_script == null:
		return null
	menu_node.set_script(menu_script)
	return menu_node


## Swaps the active screen. The caller, the current scene and every node in the "menu" / "level"
## groups are hidden and freed, so a stale menu can never stay on top of the game.
func _switch_to(next: Node, from: Node) -> void:
	if _switching:
		next.free()      # a swap is already queued; drop the duplicate screen
		return
	_switching = true
	var tree := get_tree()
	tree.paused = false
	var doomed: Array[Node] = []
	if from != null:
		doomed.append(from)
	if tree.current_scene != null and not doomed.has(tree.current_scene):
		doomed.append(tree.current_scene)
	for group_name in ["menu", "level"]:
		for n in tree.get_nodes_in_group(group_name):
			if not doomed.has(n):
				doomed.append(n)
	for n in doomed:
		if n is CanvasItem:
			(n as CanvasItem).visible = false
		n.queue_free()
	tree.root.add_child.call_deferred(next)
	_finish_switch.call_deferred(next)


func _finish_switch(next: Node) -> void:
	_switching = false
	if is_instance_valid(next) and next.is_inside_tree():
		get_tree().current_scene = next


# ---------------------------------------------------------------- player name, leaderboard, settings (ConfigFile)

func sanitize_name(raw: String) -> String:
	var cleaned := ""
	for ch in raw.strip_edges():
		if ch.unicode_at(0) >= 32:
			cleaned += ch
	cleaned = cleaned.left(MAX_NAME_LEN).strip_edges().to_upper()
	return DEFAULT_NAME if cleaned.is_empty() else cleaned


func set_player_name(raw: String) -> void:
	player_name = sanitize_name(raw)
	_save_config()


func personal_best(for_name: String) -> int:
	return int(bests.get(sanitize_name(for_name).to_lower(), 0))


## Records a finished run. Returns {name, score, kills, new_record, previous_best, rank (0 = not on board)}.
func submit_score(final_score: int, final_kills: int, won: bool) -> Dictionary:
	var key := player_name.to_lower()
	var previous := int(bests.get(key, 0))
	var new_record := final_score > previous
	var rank := 0
	if final_score > 0:
		if new_record:
			bests[key] = final_score
		var stamp := int(Time.get_unix_time_from_system() * 1000.0)
		entries.append({"name": player_name, "score": final_score, "kills": final_kills, "won": won, "t": stamp, "diff": difficulty, "stage": stage if is_endless() else 0})
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["score"]) > int(b["score"]))
		if entries.size() > MAX_ENTRIES:
			entries.resize(MAX_ENTRIES)
		for i in entries.size():
			if int(entries[i]["t"]) == stamp:
				rank = i + 1
				break
		_save_config()
	last_result = {
		"name": player_name, "score": final_score, "kills": final_kills, "won": won,
		"new_record": new_record and final_score > 0, "previous_best": previous, "rank": rank,
		"difficulty": difficulty, "stage": stage if is_endless() else 0,
	}
	return last_result


func set_muted(value: bool) -> void:
	muted = value
	AudioServer.set_bus_mute(0, muted)
	_save_config()


func _load_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CFG_PATH) != OK:
		return
	player_name = sanitize_name(str(cfg.get_value("player", "name", DEFAULT_NAME)))
	muted = bool(cfg.get_value("settings", "muted", false))
	terms_accepted_version = int(cfg.get_value("legal", "terms_version", 0))
	difficulty = clampi(int(cfg.get_value("settings", "difficulty", Difficulty.NORMAL)), Difficulty.EASY, Difficulty.ENDLESS)
	for slot in SLOTS:
		var stored = cfg.get_value("faces", slot, {})
		if stored is Dictionary and not stored.is_empty():
			face_settings[slot] = stored
	touch_layout.clear()
	touch_scales.clear()
	for id in TOUCH_ORDER:
		var stored_scale = cfg.get_value("control_scale", id, null)
		if stored_scale != null:
			touch_scales[id] = clampf(float(stored_scale), TOUCH_SCALE_MIN, TOUCH_SCALE_MAX)
		var stored_pos = cfg.get_value("control_layout", id, null)
		if stored_pos is Vector2:
			touch_layout[id] = stored_pos
	for slot in SLOTS:
		var stored_modular = cfg.get_value("modular", slot, {})
		if stored_modular is Dictionary and not stored_modular.is_empty():
			modular_faces[slot] = FaceBuilder.sanitize(stored_modular, FaceBuilder.default_config(slot))
		var mode := str(cfg.get_value("face_mode", slot, FACE_MODE_PHOTO))
		if mode == FACE_MODE_MODULAR and modular_faces.has(slot):
			face_modes[slot] = FACE_MODE_MODULAR
	entries.clear()
	var raw_entries = cfg.get_value("board", "entries", [])
	if raw_entries is Array:
		for e in raw_entries:
			if e is Dictionary and e.has("name") and e.has("score"):
				entries.append({
					"name": str(e["name"]), "score": int(e["score"]), "kills": int(e.get("kills", 0)),
					"won": bool(e.get("won", false)), "t": int(e.get("t", 0)),
					"diff": clampi(int(e.get("diff", Difficulty.NORMAL)), Difficulty.EASY, Difficulty.ENDLESS),
					"stage": maxi(0, int(e.get("stage", 0))),
				})
	bests.clear()
	var raw_bests = cfg.get_value("board", "bests", {})
	if raw_bests is Dictionary:
		for k in raw_bests:
			bests[str(k)] = int(raw_bests[k])


## True until the player has accepted the current Terms and Conditions.
func needs_terms() -> bool:
	return terms_accepted_version < TERMS_VERSION


func accept_terms() -> void:
	terms_accepted_version = TERMS_VERSION
	_save_config()


func _save_config() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "name", player_name)
	cfg.set_value("settings", "muted", muted)
	cfg.set_value("legal", "terms_version", terms_accepted_version)
	cfg.set_value("settings", "difficulty", difficulty)
	for slot in face_settings:
		cfg.set_value("faces", slot, face_settings[slot])
	cfg.set_value("board", "entries", entries)
	cfg.set_value("board", "bests", bests)
	for id in touch_layout:
		cfg.set_value("control_layout", id, touch_layout[id])
	for id in touch_scales:
		cfg.set_value("control_scale", id, touch_scales[id])
	for slot in modular_faces:
		cfg.set_value("modular", slot, modular_faces[slot])
	for slot in face_modes:
		cfg.set_value("face_mode", slot, face_modes[slot])
	cfg.save(CFG_PATH)


# ---------------------------------------------------------------- screen size and touch control layout

## The visible screen in view units. Always at least 1280x720: wider phones get extra width, not black bars.
func get_view_size() -> Vector2:
	var v := get_viewport().get_visible_rect().size
	return Vector2(maxf(v.x, VIEW_SIZE.x), maxf(v.y, VIEW_SIZE.y))


## Notch / rounded-corner insets in view units: x = left, y = right (zero on desktop and on phones without a cutout).
func safe_insets() -> Vector2:
	if not OS.has_feature("mobile"):
		return Vector2.ZERO
	var win := get_window()
	var scale_f := minf(float(win.size.x) / VIEW_SIZE.x, float(win.size.y) / VIEW_SIZE.y)
	if scale_f <= 0.0:
		return Vector2.ZERO
	var safe := DisplayServer.get_display_safe_area()
	var screen := DisplayServer.screen_get_size()
	var left := maxf(float(safe.position.x), 0.0) / scale_f
	var right := maxf(float(screen.x - safe.end.x), 0.0) / scale_f
	return Vector2(minf(left, 120.0), minf(right, 120.0))


func touch_default_pos(id: String) -> Vector2:
	return _anchored_to_view(touch_default_anchor(id))


func get_touch_scale(id: String) -> float:
	return float(touch_scales.get(id, 1.0))


## Button radius in view units, including the player's size setting.
func touch_radius(id: String) -> float:
	return float(TOUCH_BUTTONS[id]["radius"]) * get_touch_scale(id)


func set_touch_scale(id: String, value: float, save: bool = true) -> void:
	if not TOUCH_BUTTONS.has(id):
		return
	touch_scales[id] = clampf(snappedf(value, 0.05), TOUCH_SCALE_MIN, TOUCH_SCALE_MAX)
	if touch_layout.has(id):
		set_touch_pos(id, get_touch_pos(id), false)      # a bigger button must still fit on screen
	if save:
		_save_config()


## Positions are stored anchored to the screen edge they are closest to, so the left cluster stays on the
## left and the right cluster on the right on every screen width: x >= 0 is the offset from the left edge,
## x < 0 the offset from the right edge, y is the (negative) offset from the bottom.
func _anchored_to_view(a: Vector2) -> Vector2:
	var v := get_view_size()
	var ins := safe_insets()
	var x := a.x + ins.x if a.x >= 0.0 else v.x + a.x - ins.y
	return Vector2(x, v.y + a.y)


func _view_to_anchored(p: Vector2) -> Vector2:
	var v := get_view_size()
	var ins := safe_insets()
	var ax := p.x - ins.x if p.x < v.x * 0.5 else p.x - v.x + ins.y
	return Vector2(ax, p.y - v.y)


func touch_default_anchor(id: String) -> Vector2:
	var p: Vector2 = TOUCH_BUTTONS[id]["pos"]
	return Vector2(p.x if p.x <= VIEW_SIZE.x * 0.5 else p.x - VIEW_SIZE.x, p.y - VIEW_SIZE.y)


## Keeps a button (at its current size) fully on screen and out of the notch.
func clamp_touch_pos(id: String, pos: Vector2) -> Vector2:
	var v := get_view_size()
	var ins := safe_insets()
	var r := touch_radius(id) + TOUCH_EDGE_MARGIN
	return Vector2(clampf(pos.x, ins.x + r, v.x - ins.y - r), clampf(pos.y, r, v.y - r))


## Centre of a touch button in view space: the player's saved position, or the default.
func get_touch_pos(id: String) -> Vector2:
	var anchor: Vector2 = touch_layout.get(id, touch_default_anchor(id))
	return clamp_touch_pos(id, _anchored_to_view(anchor))


func set_touch_pos(id: String, pos: Vector2, save: bool = true) -> void:
	if not TOUCH_BUTTONS.has(id):
		return
	touch_layout[id] = _view_to_anchored(clamp_touch_pos(id, pos))
	if save:
		_save_config()


func save_touch_layout() -> void:
	_save_config()


## Reset Size & Position: every button back to its default spot and size 1.0x.
func reset_touch_layout() -> void:
	touch_layout.clear()
	touch_scales.clear()
	_save_config()


func has_custom_touch_layout() -> bool:
	return not touch_layout.is_empty() or not touch_scales.is_empty()


# ---------------------------------------------------------------- guarded helpers (safe to call anywhere)

func shake(amount: float) -> void:
	if is_instance_valid(level):
		level.add_shake(amount)


func popup(text: String, pos: Vector2, color: Color = Color.WHITE) -> void:
	if is_instance_valid(level):
		level.spawn_popup(text, pos, color)


func explosion(pos: Vector2, radius: float) -> void:
	if is_instance_valid(level):
		Projectile.make_explosion(level.world, pos, radius)


# ---------------------------------------------------------------- UI helpers

func make_label(text: String, font_size: int = 24, color: Color = Color.WHITE, outline: int = 6) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _box(c: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(10)
	s.set_border_width_all(3)
	s.border_color = c.darkened(0.55)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


func make_button(text: String, color: Color, min_size: Vector2 = Vector2(220, 60), font_size: int = 24) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", font_size)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color.WHITE)
	b.add_theme_stylebox_override("normal", _box(color))
	b.add_theme_stylebox_override("hover", _box(color.lightened(0.18)))
	b.add_theme_stylebox_override("pressed", _box(color.darkened(0.25)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


## Round translucent touch button (optionally with an arrow glyph). Used by GameLevel and ControlsEditor.
func touch_button_texture(radius: int, color: Color, pressed: bool, glyph: String) -> ImageTexture:
	var s := radius * 2
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGBA8)
	var c := Vector2(radius, radius) - Vector2(0.5, 0.5)
	var fill := color
	fill.a = 0.6 if pressed else 0.3
	var ring := Color(1, 1, 1, 0.85 if pressed else 0.55)
	var g := radius * 0.42
	for y in s:
		for x in s:
			var d := Vector2(x, y).distance_to(c)
			if d > radius - 1.0:
				continue
			img.set_pixel(x, y, ring if d > radius - 5.0 else fill)
			if glyph != "" and _touch_glyph_hit(glyph, x - c.x, y - c.y, g):
				img.set_pixel(x, y, Color(1, 1, 1, 0.9))
	return ImageTexture.create_from_image(img)


func _touch_glyph_hit(glyph: String, dx: float, dy: float, g: float) -> bool:
	var u := 0.0
	var v := 0.0
	if glyph == "up":
		u = dx
		v = dy
	elif glyph == "down":
		u = dx
		v = -dy
	elif glyph == "left":
		u = dy
		v = dx
	else:
		u = dy
		v = -dx
	if v < -g or v > g * 0.6:
		return false
	return absf(u) <= (v + g) / (1.6 * g) * g * 0.9


# ---------------------------------------------------------------- faces

func get_face(slot: String) -> Texture2D:
	return faces.get(slot, default_faces.get(slot))


func has_custom(slot: String) -> bool:
	return custom_flags.get(slot, false)


func default_face_settings() -> Dictionary:
	return {"zoom": 1.0, "x": 0.0, "y": 0.0, "remove_bg": false, "tolerance": DEFAULT_TOLERANCE}


func get_face_settings(slot: String) -> Dictionary:
	var result := default_face_settings()
	result.merge(face_settings.get(slot, {}), true)
	return result


## The stored upload for a slot, or null (default face, or a face saved by an older version).
func get_face_source(slot: String) -> Image:
	var p: String = SOURCE_PATHS[slot]
	if not custom_flags.get(slot, false) or not FileAccess.file_exists(p):
		return null
	var img := Image.new()
	if img.load(p) != OK:
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


## Returns an RGBA8 copy of src whose longest side is at most max_side.
func shrink_image(src: Image, max_side: int) -> Image:
	var img: Image = src.duplicate()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	var longest := maxi(img.get_width(), img.get_height())
	if longest > max_side:
		var ratio := float(max_side) / float(longest)
		img.resize(maxi(1, roundi(img.get_width() * ratio)), maxi(1, roundi(img.get_height() * ratio)), Image.INTERPOLATE_LANCZOS)
	return img


## Slow step (background removal). Cache the result while only zoom / X / Y are changing.
func prepare_face_source(src: Image, remove_bg: bool, tolerance: float = DEFAULT_TOLERANCE) -> Image:
	if not remove_bg:
		return shrink_image(src, SOURCE_MAX)
	var img := shrink_image(src, CUTOUT_MAX)
	_remove_corner_background(img, tolerance)
	return img


## Fast step: zoom / pan a prepared image into a FACE_SIZE head-shaped, feathered portrait.
## offset is -1..1 on each axis; positive moves the photo right / down inside the head.
func compose_portrait(prepared: Image, zoom: float = 1.0, offset: Vector2 = Vector2.ZERO) -> Image:
	var w := prepared.get_width()
	var h := prepared.get_height()
	var side := maxi(8, roundi(mini(w, h) / clampf(zoom, 1.0, 4.0)))
	var centre := Vector2(w, h) * 0.5 - offset * (side * 0.5)
	var origin := Vector2i((centre - Vector2(side, side) * 0.5).round())
	var canvas := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	var overlap := Rect2i(origin, Vector2i(side, side)).intersection(Rect2i(0, 0, w, h))
	if overlap.has_area():
		canvas.blit_rect(prepared, overlap, overlap.position - origin)
	canvas.resize(FACE_SIZE, FACE_SIZE, Image.INTERPOLATE_LANCZOS)
	_apply_head_mask(canvas)
	return canvas


func make_portrait(src: Image, zoom: float = 1.0, offset: Vector2 = Vector2.ZERO, remove_bg: bool = false, tolerance: float = DEFAULT_TOLERANCE) -> Image:
	return compose_portrait(prepare_face_source(src, remove_bg, tolerance), zoom, offset)


## Flood-fills inwards from the image border, clearing pixels close to any of the four corner
## colours. Similar colours enclosed by the face (eyes, teeth) are left alone.
func _remove_corner_background(img: Image, tolerance: float) -> void:
	var w := img.get_width()
	var h := img.get_height()
	if w < 8 or h < 8:
		return
	var samples: Array[Color] = []
	for corner in [Vector2i(0, 0), Vector2i(w - 4, 0), Vector2i(0, h - 4), Vector2i(w - 4, h - 4)]:
		var total := Color(0, 0, 0, 0)
		for dy in 4:
			for dx in 4:
				total += img.get_pixel(corner.x + dx, corner.y + dy)
		samples.append(total / 16.0)
	var limit := tolerance * tolerance * 3.0   # squared RGB distance
	var visited := PackedByteArray()
	visited.resize(w * h)
	var stack: Array[Vector2i] = []
	for x in w:
		stack.append(Vector2i(x, 0))
		stack.append(Vector2i(x, h - 1))
	for y in h:
		stack.append(Vector2i(0, y))
		stack.append(Vector2i(w - 1, y))
	var cleared: Array[Vector2i] = []
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h:
			continue
		var index := p.y * w + p.x
		if visited[index] != 0:
			continue
		visited[index] = 1
		var c := img.get_pixel(p.x, p.y)
		var matches := c.a < 0.05
		for s in samples:
			var dr := c.r - s.r
			var dg := c.g - s.g
			var db := c.b - s.b
			if dr * dr + dg * dg + db * db <= limit:
				matches = true
				break
		if not matches:
			continue
		cleared.append(p)
		stack.append(p + Vector2i.LEFT)
		stack.append(p + Vector2i.RIGHT)
		stack.append(p + Vector2i.UP)
		stack.append(p + Vector2i.DOWN)
	for p in cleared:
		var c := img.get_pixel(p.x, p.y)
		c.a = 0.0
		img.set_pixel(p.x, p.y, c)


## Egg-shaped head mask (slightly narrower towards the chin) with a soft feathered edge.
func _apply_head_mask(img: Image) -> void:
	var s := img.get_width()
	var half := s * 0.5
	for y in s:
		var ny := (y + 0.5 - half) / (half * 0.98)
		var width := 0.84
		if ny > 0.0:
			width *= 1.0 - 0.16 * ny * ny
		for x in s:
			var nx := (x + 0.5 - half) / (half * width)
			var d := sqrt(nx * nx + ny * ny)
			var c := img.get_pixel(x, y)
			c.a *= 1.0 - smoothstep(0.86, 1.0, d)
			img.set_pixel(x, y, c)


## Circle mask with a dark outline, used by the built-in cartoon faces.
func _apply_circle_mask(img: Image) -> void:
	var s := img.get_width()
	var c := Vector2(s, s) * 0.5 - Vector2(0.5, 0.5)
	var r := s * 0.5 - 0.5
	var outline := Color(0.05, 0.05, 0.08, 1.0)
	var border := 4.0
	for y in s:
		for x in s:
			var d := Vector2(x, y).distance_to(c)
			if d > r:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			elif d > r - border:
				var col := outline
				if d > r - 1.0:
					col.a = clampf(r - d + 1.0, 0.0, 1.0)
				img.set_pixel(x, y, col)


func set_face(slot: String, img: Image, persist: bool = true, zoom: float = 1.0, offset: Vector2 = Vector2.ZERO, remove_bg: bool = false, tolerance: float = DEFAULT_TOLERANCE) -> void:
	var portrait := make_portrait(img, zoom, offset, remove_bg, tolerance)
	faces[slot] = ImageTexture.create_from_image(portrait)
	custom_flags[slot] = true
	face_modes[slot] = FACE_MODE_PHOTO
	if persist:
		portrait.save_png(SAVE_PATHS[slot])
		shrink_image(img, SOURCE_MAX).save_png(SOURCE_PATHS[slot])
		face_settings[slot] = {"zoom": zoom, "x": offset.x, "y": offset.y, "remove_bg": remove_bg, "tolerance": tolerance}
		_save_config()


func reset_face(slot: String) -> void:
	faces[slot] = default_faces[slot]
	custom_flags[slot] = false
	face_settings.erase(slot)
	face_modes.erase(slot)    # the modular design is kept, so it is still there if the player switches back
	for p in [SAVE_PATHS[slot], SOURCE_PATHS[slot]]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	_save_config()


func load_saved_faces() -> void:
	for slot in SLOTS:
		faces[slot] = default_faces[slot]
		custom_flags[slot] = false
		if face_modes.get(slot, FACE_MODE_PHOTO) == FACE_MODE_MODULAR and modular_faces.has(slot):
			faces[slot] = ImageTexture.create_from_image(_render_modular(modular_faces[slot]))
			custom_flags[slot] = true
			continue
		var p: String = SAVE_PATHS[slot]
		if FileAccess.file_exists(p):
			var img := Image.new()
			if img.load(p) == OK:
				img.convert(Image.FORMAT_RGBA8)
				faces[slot] = ImageTexture.create_from_image(img)
				custom_flags[slot] = true


# ---------------------------------------------------------------- modular (Mini Militia style) faces

func get_face_mode(slot: String) -> String:
	return str(face_modes.get(slot, FACE_MODE_PHOTO))


func is_modular(slot: String) -> bool:
	return get_face_mode(slot) == FACE_MODE_MODULAR


## A safe copy of the slot's modular design (or the slot's preset when none is saved yet).
func get_modular_config(slot: String) -> Dictionary:
	var preset := FaceBuilder.default_config(slot)
	return FaceBuilder.sanitize(modular_faces.get(slot, preset), preset)


func _render_modular(cfg: Dictionary) -> Image:
	var portrait := FaceBuilder.render(cfg)
	if portrait.get_width() != FACE_SIZE or portrait.get_height() != FACE_SIZE:
		portrait.resize(FACE_SIZE, FACE_SIZE, Image.INTERPOLATE_LANCZOS)
	return portrait


## Renders the design into the slot and makes Modular Face the active mode for it.
func set_modular_face(slot: String, cfg: Dictionary, persist: bool = true) -> void:
	var clean := FaceBuilder.sanitize(cfg, FaceBuilder.default_config(slot))
	var portrait := _render_modular(clean)
	faces[slot] = ImageTexture.create_from_image(portrait)
	custom_flags[slot] = true
	modular_faces[slot] = clean
	face_modes[slot] = FACE_MODE_MODULAR
	if persist:
		portrait.save_png(SAVE_PATHS[slot])
		_save_config()


## Switches a slot back to Photo mode: re-applies the stored photo if there is one, else the default cartoon.
func use_photo_face(slot: String) -> void:
	var src := get_face_source(slot)
	if src != null:
		var st := get_face_settings(slot)
		set_face(slot, src, true, float(st["zoom"]), Vector2(float(st["x"]), float(st["y"])), bool(st["remove_bg"]), float(st["tolerance"]))
		return
	faces[slot] = default_faces[slot]
	custom_flags[slot] = false
	face_modes.erase(slot)
	if FileAccess.file_exists(SAVE_PATHS[slot]):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATHS[slot]))
	_save_config()


## Skin colour for the slot's arms: the modular skin tone, or the standard tone for photo / default faces.
func face_skin(slot: String) -> Color:
	if is_modular(slot) and modular_faces.has(slot):
		var cfg: Dictionary = modular_faces[slot]
		return FaceBuilder.skin_color(int(cfg.get("skin", 1)))
	return DEFAULT_SKIN


# ---------------------------------------------------------------- procedural default faces

func _ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, col: Color) -> void:
	var x0 := maxi(0, int(cx - rx))
	var x1 := mini(img.get_width() - 1, int(cx + rx))
	var y0 := maxi(0, int(cy - ry))
	var y1 := mini(img.get_height() - 1, int(cy + ry))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var nx := (x - cx) / rx
			var ny := (y - cy) / ry
			if nx * nx + ny * ny <= 1.0:
				img.set_pixel(x, y, col)


func _rect(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h), col)


func _line(img: Image, a: Vector2, b: Vector2, thick: float, col: Color) -> void:
	var steps := int(a.distance_to(b)) + 1
	for i in steps + 1:
		var p := a.lerp(b, float(i) / float(steps))
		_ellipse(img, p.x, p.y, thick * 0.5, thick * 0.5, col)


func _build_default_faces() -> void:
	default_faces[SLOT_HERO] = ImageTexture.create_from_image(_face_hero())
	default_faces[SLOT_ENEMY] = ImageTexture.create_from_image(_face_enemy())
	default_faces[SLOT_BOSS] = ImageTexture.create_from_image(_face_boss())


func _blank() -> Image:
	var img := Image.create_empty(FACE_SIZE, FACE_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.55, 0.75, 0.95, 1.0))
	return img


func _face_hero() -> Image:
	var img := _blank()
	var skin := Color(0.96, 0.76, 0.58)
	var dark := Color(0.12, 0.08, 0.08)
	_ellipse(img, 48, 40, 41, 42, Color(0.35, 0.2, 0.1))              # hair
	_ellipse(img, 48, 56, 35, 36, skin)                               # face
	_rect(img, 6, 28, 84, 9, Color(0.85, 0.12, 0.12))                 # headband
	_rect(img, 76, 30, 18, 4, Color(0.85, 0.12, 0.12))
	_ellipse(img, 34, 52, 9, 11, Color.WHITE)
	_ellipse(img, 62, 52, 9, 11, Color.WHITE)
	_ellipse(img, 36, 54, 4.5, 5.5, dark)
	_ellipse(img, 60, 54, 4.5, 5.5, dark)
	_line(img, Vector2(24, 40), Vector2(42, 43), 4, Color(0.3, 0.17, 0.08))
	_line(img, Vector2(72, 40), Vector2(54, 43), 4, Color(0.3, 0.17, 0.08))
	_ellipse(img, 48, 74, 15, 9, dark)                                # grin
	_rect(img, 36, 68, 24, 5, Color.WHITE)
	_ellipse(img, 48, 84, 12, 3, skin)
	_ellipse(img, 24, 66, 5, 3, Color(1.0, 0.55, 0.5))                # blush
	_ellipse(img, 72, 66, 5, 3, Color(1.0, 0.55, 0.5))
	_apply_circle_mask(img)
	return img


func _face_enemy() -> Image:
	var img := _blank()
	var skin := Color(0.88, 0.7, 0.55)
	var dark := Color(0.1, 0.08, 0.06)
	_ellipse(img, 48, 60, 33, 34, skin)
	_ellipse(img, 48, 32, 42, 30, Color(0.35, 0.42, 0.2))             # helmet
	_rect(img, 4, 40, 88, 9, Color(0.25, 0.3, 0.14))                  # brim
	_ellipse(img, 34, 58, 7, 7, Color.WHITE)
	_ellipse(img, 62, 58, 7, 7, Color.WHITE)
	_ellipse(img, 35, 59, 3.5, 3.5, dark)
	_ellipse(img, 61, 59, 3.5, 3.5, dark)
	_line(img, Vector2(24, 48), Vector2(42, 54), 5, dark)             # angry brows
	_line(img, Vector2(72, 48), Vector2(54, 54), 5, dark)
	_ellipse(img, 39, 74, 11, 4, Color(0.3, 0.18, 0.08))              # moustache
	_ellipse(img, 57, 74, 11, 4, Color(0.3, 0.18, 0.08))
	_rect(img, 38, 80, 20, 6, dark)
	_rect(img, 42, 80, 4, 4, Color.WHITE)
	_rect(img, 50, 80, 4, 4, Color.WHITE)
	_apply_circle_mask(img)
	return img


func _face_boss() -> Image:
	var img := _blank()
	var skin := Color(0.78, 0.32, 0.25)
	var dark := Color(0.08, 0.05, 0.05)
	_ellipse(img, 48, 52, 41, 43, skin)
	_ellipse(img, 48, 20, 16, 7, Color(0.9, 0.9, 0.9))                # white mohawk tuft
	_line(img, Vector2(16, 36), Vector2(44, 48), 8, dark)             # huge brows
	_line(img, Vector2(80, 36), Vector2(52, 48), 8, dark)
	_ellipse(img, 31, 54, 9, 9, Color(1.0, 0.95, 0.6))
	_ellipse(img, 32, 55, 4, 4, Color(0.8, 0.0, 0.0))
	_ellipse(img, 65, 52, 14, 13, dark)                               # eye patch
	_line(img, Vector2(2, 30), Vector2(65, 52), 3, dark)
	_line(img, Vector2(20, 66), Vector2(30, 90), 3, Color(0.95, 0.75, 0.7))  # scar
	_ellipse(img, 48, 78, 22, 11, dark)                               # roaring mouth
	_rect(img, 30, 70, 36, 5, Color(1.0, 0.85, 0.2))                  # gold teeth
	_rect(img, 34, 83, 28, 4, Color(1.0, 0.85, 0.2))
	_ellipse(img, 48, 66, 5, 3, Color(0.6, 0.2, 0.15))                # nose
	_apply_circle_mask(img)
	return img


# ---------------------------------------------------------------- procedural audio (AudioStreamGenerator)

func _build_audio() -> void:
	for i in 10:
		var p := AudioStreamPlayer.new()
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = MIX_RATE
		gen.buffer_length = 0.5
		p.stream = gen
		p.volume_db = -7.0
		add_child(p)
		_players.append(p)
	_sounds["shoot"] = _synth(0.12, 1400, 300, 0, 0.25, 0.30, 2.0)
	_sounds["hmg"] = _synth(0.06, 900, 400, 0, 0.45, 0.28, 1.5)
	_sounds["rocket"] = _synth(0.35, 220, 60, 1, 0.7, 0.5, 1.2, 0.2)
	_sounds["explosion"] = _synth(0.45, 120, 40, 1, 0.9, 0.7, 1.6, 0.12)
	_sounds["pickup"] = _synth_arp([523.0, 659.0, 784.0, 1047.0], 0.06, 0.3)
	_sounds["jump"] = _synth(0.16, 250, 700, 2, 0.0, 0.3, 1.0)
	_sounds["hit"] = _synth(0.07, 300, 100, 0, 0.8, 0.35, 1.0)
	_sounds["enemy_shot"] = _synth(0.1, 700, 200, 0, 0.35, 0.2, 2.0)
	_sounds["throw"] = _synth(0.14, 300, 150, 2, 0.4, 0.25, 1.5)
	_sounds["hurt"] = _synth(0.25, 500, 90, 1, 0.3, 0.4, 1.3)
	_sounds["alarm"] = _synth_arp([440.0, 330.0, 440.0, 330.0], 0.12, 0.3)
	_sounds["laser"] = _synth(0.5, 300, 80, 1, 0.15, 0.4, 0.6)
	_sounds["charge"] = _synth(0.5, 100, 700, 3, 0.0, 0.3, 0.25)
	_sounds["click"] = _synth(0.05, 800, 1200, 0, 0.0, 0.25, 1.0)
	_sounds["gameover"] = _synth_arp([392.0, 330.0, 262.0, 196.0], 0.12, 0.3)
	_sounds["victory"] = _synth_arp([523.0, 659.0, 784.0, 1047.0, 1319.0], 0.09, 0.3)
	_sounds["record"] = _synth_arp([784.0, 988.0, 1175.0, 1568.0], 0.1, 0.3)
	_sounds["flame"] = _synth(0.12, 220, 140, 1, 0.85, 0.22, 1.1, 0.25)
	_sounds["swap"] = _synth_arp([700.0, 1000.0], 0.035, 0.25)
	_sounds["buff"] = _synth_arp([392.0, 523.0, 659.0, 784.0], 0.06, 0.28)


func _synth(dur: float, f0: float, f1: float, wave: int, noise: float, vol: float, decay: float, lp: float = 0.0) -> PackedVector2Array:
	var n := mini(int(dur * MIX_RATE), 11000)
	var out := PackedVector2Array()
	out.resize(n)
	var phase := 0.0
	var lpv := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f := lerpf(f0, f1, t)
		phase = fmod(phase + f / MIX_RATE, 1.0)
		var s := 0.0
		if wave == 0:
			s = 1.0 if phase < 0.5 else -1.0
		elif wave == 1:
			s = phase * 2.0 - 1.0
		elif wave == 2:
			s = absf(phase * 4.0 - 2.0) - 1.0
		else:
			s = sin(phase * TAU)
		var nz := randf() * 2.0 - 1.0
		if lp > 0.0:
			lpv += (nz - lpv) * lp
			nz = lpv * 2.5
		s = lerpf(s, nz, noise)
		var v := s * pow(1.0 - t, decay) * vol
		out[i] = Vector2(v, v)
	return out


func _synth_arp(freqs: Array, note_dur: float, vol: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for f in freqs:
		out.append_array(_synth(note_dur, f, f, 0, 0.0, vol, 1.0))
	return out


func play_sfx(sfx_name: String) -> void:
	if muted or not _sounds.has(sfx_name) or _players.is_empty():
		return
	var p: AudioStreamPlayer = _players[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _players.size()
	p.stop()
	p.play()
	var pb := p.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb != null:
		pb.push_buffer(_sounds[sfx_name])


# ================================================================ loading screen artwork (inner classes)

## War-zone backdrop: sunset sky, ruined skyline, smoke, embers and hazard-striped borders (redrawn ~30 fps).
## The artwork is centred and bottom-anchored; the sky and ground simply extend on wide / tall screens.
class LoadBackdrop extends Control:
	const SKY := [[0.0, Color(0.08, 0.07, 0.13)], [250.0, Color(0.34, 0.14, 0.17)], [470.0, Color(0.82, 0.34, 0.13)], [590.0, Color(1.0, 0.68, 0.26)], [720.0, Color(0.35, 0.16, 0.08)]]
	const BRASS := Color(0.78, 0.6, 0.25)
	var _t := 0.0
	var _acc := 0.0
	var _towers: Array[Rect2] = []
	var _embers: Array[Vector3] = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)
		var rng := RandomNumberGenerator.new()
		rng.seed = 4242
		var x := -700.0
		while x < 2000.0:
			var w := rng.randf_range(36.0, 90.0)
			var h := rng.randf_range(40.0, 170.0)
			_towers.append(Rect2(x, 610.0 - h, w, h))
			x += w + rng.randf_range(0.0, 14.0)
		for i in 60:
			_embers.append(Vector3(rng.randf_range(-700.0, 2000.0), rng.randf_range(0.0, 720.0), rng.randf_range(25.0, 80.0)))

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_t += delta
		_acc += delta
		if _acc >= 0.033:
			_acc = 0.0
			queue_redraw()

	func _sky_color(y: float) -> Color:
		for i in range(SKY.size() - 1):
			var a: Array = SKY[i]
			var b: Array = SKY[i + 1]
			if y <= float(b[0]):
				var f := inverse_lerp(float(a[0]), float(b[0]), y)
				return (a[1] as Color).lerp(b[1] as Color, f)
		var last: Array = SKY[SKY.size() - 1]
		return last[1]

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var off := maxf(w - 1280.0, 0.0) * 0.5
		var dy := maxf(h - 720.0, 0.0)
		var y := 0.0
		while y < h:
			draw_rect(Rect2(0, y, w, 7), _sky_color((y + 3.0) * 720.0 / h))
			y += 7.0
		draw_set_transform(Vector2(off, dy), 0.0, Vector2.ONE)
		var flick := 0.85 + 0.15 * sin(_t * 3.0)
		draw_circle(Vector2(880, 575), 150.0, Color(1.0, 0.6, 0.2, 0.12 * flick))
		draw_circle(Vector2(880, 575), 105.0, Color(1.0, 0.75, 0.3, 0.2 * flick))
		draw_circle(Vector2(880, 575), 70.0, Color(1.0, 0.9, 0.55, 0.55 * flick))
		for r in _towers:
			if r.end.x < -off or r.position.x > 1280.0 + off:
				continue
			draw_rect(r, Color(0.27, 0.11, 0.12))
			draw_colored_polygon(PackedVector2Array([r.position, r.position + Vector2(r.size.x, 0), r.position + Vector2(r.size.x * 0.4, -14.0)]), Color(0.27, 0.11, 0.12))
		draw_rect(Rect2(-off, 608, w, 112), Color(0.07, 0.045, 0.05))
		draw_rect(Rect2(-off, 606, w, 4), Color(1.0, 0.55, 0.18, 0.5))
		for i in 16:
			var f := fposmod(_t * 0.07 + float(i) / 16.0, 1.0)
			var sx := lerpf(-off, 1280.0 + off, (float(i) + 0.5) / 16.0) + sin(_t * 0.4 + float(i)) * 26.0
			draw_circle(Vector2(sx, 610.0 - f * 520.0), 26.0 + f * 70.0, Color(0.09, 0.07, 0.08, 0.34 * (1.0 - f)))
		for e in _embers:
			if e.x < -off or e.x > 1280.0 + off:
				continue
			var py := fposmod(e.y - _t * e.z, 720.0)
			var px := e.x + sin(_t * 1.3 + e.y) * 12.0
			draw_circle(Vector2(px, py), 2.0, Color(1.0, 0.6, 0.15, 0.35 + 0.35 * sin(_t * 4.0 + e.x)))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for i in 10:
			var a := 0.05 * float(10 - i)
			draw_rect(Rect2(i * 14, 0, 14, h), Color(0, 0, 0, a))
			draw_rect(Rect2(w - (i + 1) * 14, 0, 14, h), Color(0, 0, 0, a))
		_hazard_bar(0.0, w)
		_hazard_bar(h - 28.0, w)

	func _hazard_bar(y0: float, w: float) -> void:
		var h := 28.0
		draw_rect(Rect2(0, y0, w, h), Color(0.06, 0.06, 0.07))
		var x := -56.0 + fposmod(_t * 24.0, 56.0)
		while x < w + 10.0:
			draw_colored_polygon(PackedVector2Array([Vector2(x, y0), Vector2(x + 28.0, y0), Vector2(x + 28.0 - h, y0 + h), Vector2(x - h, y0 + h)]), Color(0.95, 0.72, 0.1))
			x += 56.0
		var trim_y := y0 + h - 4.0 if y0 < 100.0 else y0
		draw_rect(Rect2(0, trim_y, w, 4), BRASS)
		var rx := 40.0
		while rx < w:
			draw_circle(Vector2(rx, y0 + h * 0.5), 5.0, Color(0.05, 0.04, 0.04))
			draw_circle(Vector2(rx, y0 + h * 0.5), 3.5, BRASS)
			rx += 96.0


## Corner brackets and bolts painted over a panel (riveted steel / brass look).
class LoadRivets extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var brass := Color(0.78, 0.6, 0.25)
		var light := Color(1.0, 0.86, 0.5)
		var iron := Color(0.06, 0.06, 0.07)
		var w := size.x
		var h := size.y
		draw_rect(Rect2(6, 6, w - 12.0, 2), Color(1, 1, 1, 0.18))
		for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var p := Vector2(corner.x * w, corner.y * h)
			var sx := 1.0 if corner.x == 0.0 else -1.0
			var sy := 1.0 if corner.y == 0.0 else -1.0
			draw_rect(Rect2(p, Vector2(sx * 28.0, sy * 6.0)).abs(), brass)
			draw_rect(Rect2(p, Vector2(sx * 6.0, sy * 28.0)).abs(), brass)
			var c := p + Vector2(sx, sy) * 16.0
			draw_circle(c + Vector2(1, 1), 6.0, iron)
			draw_circle(c, 5.0, brass)
			draw_circle(c - Vector2(1, 1), 2.0, light)


## Segmented arcade progress gauge.
class LoadGauge extends Control:
	var value := 0.0
	var font: Font = null
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if is_visible_in_tree():
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), Color(0.03, 0.03, 0.04))
		var segs := 36
		var gap := 4.0
		var inner := Rect2(10, 10, w - 20.0, h - 20.0)
		var sw := (inner.size.x - gap * float(segs - 1)) / float(segs)
		var lit := value * float(segs)
		for i in segs:
			var x := inner.position.x + float(i) * (sw + gap)
			var col := Color(0.16, 0.14, 0.1)
			if float(i) + 1.0 <= floorf(lit):
				col = Color(0.95, 0.55, 0.1).lerp(Color(1.0, 0.88, 0.3), float(i) / float(segs))
			elif float(i) < lit:
				var part := lit - floorf(lit)
				col = Color(1.0, 0.8, 0.25, 0.4 + 0.6 * part).lerp(Color(1.0, 0.95, 0.6), 0.5 + 0.5 * sin(_t * 14.0))
			draw_rect(Rect2(x, inner.position.y, sw, inner.size.y), col)
		draw_rect(Rect2(0, 0, w, h), Color(0.78, 0.6, 0.25), false, 4.0)
		var f: Font = font if font != null else ThemeDB.fallback_font
		var text := "%d%%" % roundi(value * 100.0)
		var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		var pos := Vector2((w - tw) * 0.5, h * 0.5 + 11.0)
		draw_string_outline(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 8, Color(0, 0, 0, 0.95))
		draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color.WHITE)


## Brass stars flanking the boot-screen title.
class LoadEmblem extends Control:
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if is_visible_in_tree():
			_t += delta
			queue_redraw()

	func _star(center: Vector2, radius: float, col: Color) -> void:
		var pts := PackedVector2Array()
		for i in 10:
			var r := radius if i % 2 == 0 else radius * 0.42
			var a := -PI * 0.5 + TAU * float(i) / 10.0
			pts.append(center + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, col)

	func _draw() -> void:
		var pulse := 1.0 + 0.06 * sin(_t * 3.0)
		for cx in [236.0, 1044.0]:
			var c := Vector2(cx, 212.0)
			_star(c + Vector2(3, 4), 52.0 * pulse, Color(0, 0, 0, 0.55))
			_star(c, 52.0 * pulse, Color(0.78, 0.6, 0.25))
			_star(c, 36.0 * pulse, Color(1.0, 0.86, 0.5))
			draw_circle(c, 8.0, Color(0.55, 0.12, 0.08))


## The tactical deployment screen (also used as the app-start boot screen). Lives on its own CanvasLayer above
## everything and is created once by Global. Foreground widgets sit on a 1280x720 "stage" that is centred on wide
## or tall screens; the backdrop fills the whole screen.
class LoadingScreen extends CanvasLayer:
	const GOLD := Color(1.0, 0.86, 0.5)
	const BRASS := Color(0.78, 0.6, 0.25)
	const TIP_SECONDS := 3.6
	const BOOT_TEXTS := [[0.0, "INITIALIZING SYSTEMS..."], [0.3, "LOADING ARSENAL..."], [0.62, "CALIBRATING TOUCH CONTROLS..."], [0.85, "WARMING UP THE FRONT LINE..."], [0.99, "READY!"]]

	var target := 0.0
	var shown := 0.0
	var elapsed := 0.0
	var min_time := 2.0
	var _active := false
	var _boot := false
	var _tips: Array[String] = []
	var _tip_index := 0
	var _tip_t := 0.0
	var _dots_t := 0.0
	var _title_base := ""
	var _root: Control
	var _stage: Control
	var _back: LoadBackdrop
	var _title: Label
	var _sub: Label
	var _header: Label
	var _status: Label
	var _loadout: Label
	var _tip_head: Label
	var _tip_count: Label
	var _tip_label: Label
	var _pilot: Label
	var _badge: TextureRect
	var _gauge: LoadGauge
	var _boot_title: Label
	var _boot_sub: Label
	var _emblem: LoadEmblem
	var _plaque: Panel
	var _regular: Array[Control] = []      # hidden while the boot screen is shown
	var _boot_only: Array[Control] = []    # shown only on the boot screen
	var _fade_tw: Tween
	var _tip_tw: Tween

	func _init() -> void:
		layer = 100
		process_mode = Node.PROCESS_MODE_ALWAYS
		visible = false
		_build()

	func _label(text: String, font_size: int, color: Color, rect: Rect2, align: HorizontalAlignment) -> Label:
		var l := Label.new()
		l.text = text
		l.position = rect.position
		l.size = rect.size
		l.horizontal_alignment = align
		l.add_theme_font_size_override("font_size", font_size)
		l.add_theme_color_override("font_color", color)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
		l.add_theme_constant_override("outline_size", 8)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stage.add_child(l)
		return l

	func _panel(rect: Rect2, fill: Color) -> Panel:
		var p := Panel.new()
		p.position = rect.position
		p.size = rect.size
		var sb := StyleBoxFlat.new()
		sb.bg_color = fill
		sb.set_corner_radius_all(6)
		sb.set_border_width_all(4)
		sb.border_width_bottom = 7
		sb.border_color = Color(0.33, 0.31, 0.28)
		sb.shadow_color = Color(0, 0, 0, 0.55)
		sb.shadow_size = 8
		sb.shadow_offset = Vector2(0, 4)
		p.add_theme_stylebox_override("panel", sb)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stage.add_child(p)
		var rivets := LoadRivets.new()
		rivets.size = rect.size
		p.add_child(rivets)
		return p

	func _build() -> void:
		_root = Control.new()
		_root.size = Vector2(1280, 720)
		_root.mouse_filter = Control.MOUSE_FILTER_STOP     # swallows taps while the screen is up
		add_child(_root)
		_back = LoadBackdrop.new()
		_back.size = Vector2(1280, 720)
		_root.add_child(_back)
		_stage = Control.new()
		_stage.size = Vector2(1280, 720)
		_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(_stage)

		_title = _label("", 54, GOLD, Rect2(0, 54, 1280, 70), HORIZONTAL_ALIGNMENT_CENTER)
		_title.add_theme_constant_override("outline_size", 14)
		_sub = _label("", 26, Color(1.0, 0.65, 0.15), Rect2(0, 122, 1280, 36), HORIZONTAL_ALIGNMENT_CENTER)
		_regular.append(_title)
		_regular.append(_sub)

		_regular.append(_panel(Rect2(140, 170, 1000, 340), Color(0.12, 0.13, 0.15, 0.93)))
		_regular.append(_panel(Rect2(172, 202, 220, 232), Color(0.35, 0.45, 0.6, 1.0)))
		_badge = TextureRect.new()
		_badge.position = Vector2(182, 212)
		_badge.size = Vector2(200, 200)
		_badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stage.add_child(_badge)
		_regular.append(_badge)
		_pilot = _label("", 20, Color.WHITE, Rect2(172, 440, 220, 30), HORIZONTAL_ALIGNMENT_CENTER)
		_regular.append(_pilot)

		_header = _label("MISSION BRIEFING", 22, GOLD, Rect2(430, 196, 670, 30), HORIZONTAL_ALIGNMENT_LEFT)
		_regular.append(_header)
		_status = _label("", 30, Color.WHITE, Rect2(430, 234, 670, 44), HORIZONTAL_ALIGNMENT_LEFT)
		_gauge = LoadGauge.new()
		_gauge.position = Vector2(430, 300)
		_gauge.size = Vector2(670, 64)
		_stage.add_child(_gauge)
		_loadout = _label("", 19, Color(0.85, 0.9, 0.95), Rect2(430, 386, 670, 60), HORIZONTAL_ALIGNMENT_LEFT)
		_loadout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_loadout.add_theme_constant_override("outline_size", 5)
		_regular.append(_loadout)

		_regular.append(_panel(Rect2(140, 528, 1000, 122), Color(0.1, 0.11, 0.12, 0.93)))
		_tip_head = _label("FIELD TIP", 18, GOLD, Rect2(172, 538, 300, 26), HORIZONTAL_ALIGNMENT_LEFT)
		_tip_count = _label("", 18, Color(0.7, 0.7, 0.75), Rect2(900, 538, 208, 26), HORIZONTAL_ALIGNMENT_RIGHT)
		_tip_label = _label("", 26, Color.WHITE, Rect2(172, 568, 936, 74), HORIZONTAL_ALIGNMENT_LEFT)
		_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_tip_label.add_theme_constant_override("outline_size", 6)
		_regular.append(_tip_head)
		_regular.append(_tip_count)
		_regular.append(_tip_label)

		# boot screen extras: brass plaque, big emblem title and stars
		_plaque = _panel(Rect2(150, 110, 980, 200), Color(0.1, 0.11, 0.13, 0.9))
		_boot_only.append(_plaque)
		_emblem = LoadEmblem.new()
		_emblem.size = Vector2(1280, 720)
		_stage.add_child(_emblem)
		_boot_only.append(_emblem)
		_boot_title = _label("FACE & FURY", 118, GOLD, Rect2(0, 128, 1280, 150), HORIZONTAL_ALIGNMENT_CENTER)
		_boot_title.add_theme_constant_override("outline_size", 22)
		_boot_only.append(_boot_title)
		_boot_sub = _label("ARCADE WAR-ZONE", 26, Color(1.0, 0.65, 0.15), Rect2(0, 262, 1280, 36), HORIZONTAL_ALIGNMENT_CENTER)
		_boot_only.append(_boot_sub)
		_set_boot_layout(false)

	func _set_boot_layout(on: bool) -> void:
		for n in _regular:
			n.visible = not on
		for n in _boot_only:
			n.visible = on
		if on:
			_status.position = Vector2(0, 392)
			_status.size = Vector2(1280, 44)
			_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_gauge.position = Vector2(310, 450)
			_gauge.size = Vector2(660, 64)
		else:
			_status.position = Vector2(430, 234)
			_status.size = Vector2(670, 44)
			_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			_gauge.position = Vector2(430, 300)
			_gauge.size = Vector2(670, 64)

	## Sizes the backdrop to the visible screen and centres the 1280x720 stage on it.
	func _fit() -> void:
		var vs := get_viewport().get_visible_rect().size
		_root.size = vs
		_back.size = vs
		_stage.position = ((vs - Vector2(1280, 720)) * 0.5).floor()

	func _apply_font(f: Font) -> void:
		if f == null:
			return
		for l in [_title, _sub, _header, _status, _tip_head, _pilot, _boot_title, _boot_sub]:
			(l as Label).add_theme_font_override("font", f)
		_gauge.font = f

	func _reset_progress(min_secs: float) -> void:
		target = 0.0
		shown = 0.0
		elapsed = 0.0
		min_time = maxf(0.4, min_secs)
		_dots_t = 0.0
		_tip_t = 0.0
		_gauge.value = 0.0

	## Prepares the screen for a mission / menu transition (it stays hidden until cover() is called).
	func begin(title: String, subtitle: String, hero: Texture2D, pilot: String, tips: Array[String], loadout: String, min_secs: float, title_font: Font) -> void:
		_boot = false
		_set_boot_layout(false)
		_reset_progress(min_secs)
		_title_base = title
		_title.text = title + "   "
		_sub.text = subtitle
		_badge.texture = hero
		_pilot.text = "PILOT  %s" % pilot
		_status.text = "STANDING BY"
		_loadout.text = loadout
		_tips = tips
		_tip_index = 0
		_tip_label.text = tips[0] if not tips.is_empty() else ""
		_tip_label.modulate.a = 1.0
		_update_tip_count()
		_apply_font(title_font)
		_active = true

	## Prepares the app-start boot screen: big emblem title, gauge and system status lines.
	func begin_boot(min_secs: float, title_font: Font) -> void:
		_boot = true
		_set_boot_layout(true)
		_reset_progress(min_secs)
		_tips = []
		_status.text = str(BOOT_TEXTS[0][1])
		_apply_font(title_font)
		_active = true

	func set_target(value: float, text: String = "") -> void:
		target = maxf(target, clampf(value, 0.0, 1.0))
		if not text.is_empty() and not _boot:
			_status.text = text

	## Shows the screen immediately (no fade), e.g. over the Main Menu at app start.
	func show_now() -> void:
		_fit()
		visible = true
		_root.visible = true
		_root.mouse_filter = Control.MOUSE_FILTER_STOP
		_root.modulate.a = 1.0

	## Fades the screen in over the running game / menu.
	func cover(secs: float) -> void:
		_fit()
		visible = true
		_root.visible = true
		_root.mouse_filter = Control.MOUSE_FILTER_STOP
		_root.modulate.a = 0.0
		if _fade_tw != null and _fade_tw.is_valid():
			_fade_tw.kill()
		_fade_tw = create_tween()
		_fade_tw.tween_property(_root, "modulate:a", 1.0, secs)
		await get_tree().create_timer(secs + 0.03, true, false, true).timeout

	## Fades out. Input is released at once so taps reach the new screen right away.
	func reveal(secs: float) -> void:
		_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if _fade_tw != null and _fade_tw.is_valid():
			_fade_tw.kill()
		_fade_tw = create_tween()
		_fade_tw.tween_property(_root, "modulate:a", 0.0, secs)
		await get_tree().create_timer(secs + 0.03, true, false, true).timeout

	func is_complete() -> bool:
		return target >= 1.0 and elapsed >= min_time and shown >= 0.995

	func hide_now() -> void:
		_active = false
		if _fade_tw != null and _fade_tw.is_valid():
			_fade_tw.kill()
		if _tip_tw != null and _tip_tw.is_valid():
			_tip_tw.kill()
		_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.modulate.a = 0.0
		visible = false

	func _update_tip_count() -> void:
		_tip_count.text = "%d / %d" % [_tip_index + 1, _tips.size()] if not _tips.is_empty() else ""

	func _process(delta: float) -> void:
		if not _active:
			return
		elapsed += delta
		# real progress, eased, and never faster than the minimum display time allows
		var desired := minf(target, elapsed / min_time)
		shown = move_toward(shown, desired, maxf((desired - shown) * 7.0, 0.3) * delta)
		_gauge.value = shown
		if _boot:
			var line := str(BOOT_TEXTS[0][1])
			for entry in BOOT_TEXTS:
				if shown >= float(entry[0]):
					line = str(entry[1])
			if _status.text != line:
				_status.text = line
			return
		_dots_t += delta
		var dots := int(_dots_t * 2.5) % 4
		_title.text = _title_base + ".".repeat(dots) + " ".repeat(3 - dots)
		_tip_t += delta
		if _tip_t >= TIP_SECONDS and _tips.size() > 1:
			_tip_t = 0.0
			_next_tip()

	func _next_tip() -> void:
		if _tip_tw != null and _tip_tw.is_valid():
			_tip_tw.kill()
		_tip_tw = create_tween()
		_tip_tw.tween_property(_tip_label, "modulate:a", 0.0, 0.18)
		_tip_tw.tween_callback(_swap_tip)
		_tip_tw.tween_property(_tip_label, "modulate:a", 1.0, 0.18)

	func _swap_tip() -> void:
		_tip_index = (_tip_index + 1) % _tips.size()
		_tip_label.text = _tips[_tip_index]
		_update_tip_count()
