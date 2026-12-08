class_name Enemy
extends CharacterBody2D
## Rifle troopers, grenade throwers, supply crates, boss turrets and three boss variants
## (Warlord Tank, Shock Juggernaut, Siege Overlord).
## Create with Enemy.create(Enemy.Type.SOLDIER, position) and add to the world.

enum Type { SOLDIER, THROWER, CRATE, BOSS, TURRET }

signal died

const GRAVITY := 1800.0
const TROOPER_K := 1.25             # soldier / thrower scale (hitbox, head, muzzle, drawing)
const CRATE_K := 1.4                # keeps crates tall enough for the hero's standing shots
const FLOOR_Y := 620.0              # ground level (GameLevel.GROUND_Y), used for ground markers

## Boss variants. Enemy.create(Type.BOSS, pos) picks one from Global.boss_variant_for_stage(); Enemy.create_boss() forces one.
const BOSS_WARLORD := 0             # armored assault tank: gun bursts, mortar volleys, missiles, laser when enraged
const BOSS_JUGGERNAUT := 1          # fast shock trooper: dash, leap, ground slam and rocket salvos
const BOSS_SIEGE := 2               # siege artillery: aimed spreads, shell barrages and a heavy siege cannon
const BOSS_COUNT := 3
const BOSS_INFO := [
	{"name": "WARLORD TANK", "tag": "ARMORED ASSAULT", "color": Color(0.85, 0.2, 0.15), "hp": 140, "score": 5000, "speed": 60.0,
		"w": 224.0, "h": 150.0, "head": Vector2(0, -118), "head_px": 76.0, "turrets": [Vector2(-62, -76), Vector2(62, -76)]},
	{"name": "SHOCK JUGGERNAUT", "tag": "ROCKET & DASH", "color": Color(1.0, 0.5, 0.1), "hp": 120, "score": 5500, "speed": 90.0,
		"w": 120.0, "h": 176.0, "head": Vector2(0, -152), "head_px": 68.0, "turrets": []},
	{"name": "SIEGE OVERLORD", "tag": "HEAVY ARTILLERY", "color": Color(0.35, 0.55, 1.0), "hp": 190, "score": 6500, "speed": 45.0,
		"w": 250.0, "h": 170.0, "head": Vector2(0, -136), "head_px": 72.0, "turrets": [Vector2(-72, -96), Vector2(72, -96)]},
]

var type: int = Type.SOLDIER
var boss_ref: Enemy = null          # set on turrets
var hp := 3
var max_hp := 3
var score_value := 100
var speed := 100.0
var facing := -1
var body_w := 22.0
var body_h := 58.0
var dying := false
var die_t := 0.0
var spin := 0.0
var walk_t := 0.0
var cooldown := 1.0
var burst_left := 0
var burst_t := 0.0
var muzzle_t := 0.0
var windup := 0.0
var shoot_range := 380.0
var charge := 0.0
var aim_angle := PI

# boss state
var boss_state := "enter"
var boss_timer := 0.0
var turrets: Array = []
var phase2 := false
var warn_marks: Array = []
var laser_y := -14.0
var tier := 0                       # Endless: boss strength = stage number - 1
var flame_cd := 0.0                 # minimum gap between fire-breath hits
var burn_t := 0.0                   # seconds of burning left
var burn_tick := 0.0
var laser_charge_time := 1.2
var blast_t := 0.0

# boss variant state
var boss_variant := -1              # -1 = chosen from Global when the boss is added to the level
var boss_dmg_bonus := 0             # Endless: extra damage on every boss shot (+1 per 3 stages)
var boss_rest := 1.4                # pause after the current attack (seconds, before fire-rate scaling)
var boss_charge_total := 1.0        # length of the current telegraph
var last_attack := ""               # the same attack is never picked twice in a row
var dash_dir := -1
var dash_hit := false
var leap_x := 0.0                   # where the Juggernaut will land
var salvo_left := 0
var salvo_t := 0.0
var shock_t := 0.0                  # ground shockwave ring animation
var shock_radius := 0.0
var squash := 0.0                   # Juggernaut crouch (+) / stretch (-)

var _col: CollisionShape2D
var _head: Sprite2D
var _flash_tw: Tween


static func create(t: int, pos: Vector2) -> Enemy:
	var e := Enemy.new()
	e.type = t
	e.position = pos
	return e


## A boss of a specific variant (Enemy.create(Type.BOSS, pos) lets Global choose).
static func create_boss(variant: int, pos: Vector2) -> Enemy:
	var e := Enemy.create(Type.BOSS, pos)
	e.boss_variant = clampi(variant, 0, BOSS_COUNT - 1)
	return e


static func boss_name_of(variant: int) -> String:
	return str(BOSS_INFO[clampi(variant, 0, BOSS_COUNT - 1)]["name"])


static func boss_tag_of(variant: int) -> String:
	return str(BOSS_INFO[clampi(variant, 0, BOSS_COUNT - 1)]["tag"])


static func boss_color_of(variant: int) -> Color:
	return BOSS_INFO[clampi(variant, 0, BOSS_COUNT - 1)]["color"]


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1
	z_index = 1
	_apply_stats()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(body_w, body_h)
	_col = CollisionShape2D.new()
	_col.shape = shape
	_col.position = Vector2(0, -body_h * 0.5)
	add_child(_col)

	if type == Type.SOLDIER or type == Type.THROWER:
		_head = Sprite2D.new()
		_head.texture = Global.get_face("enemy")
		_head.scale = Vector2.ONE * (30.0 * TROOPER_K / float(Global.FACE_SIZE))
		add_child(_head)
	elif type == Type.BOSS:
		var info: Dictionary = BOSS_INFO[boss_variant]
		_head = Sprite2D.new()
		_head.texture = Global.get_face("boss")
		_head.scale = Vector2.ONE * (float(info["head_px"]) / float(Global.FACE_SIZE))
		_head.position = info["head"]
		add_child(_head)
		for off in info["turrets"]:
			var t := Enemy.create(Type.TURRET, off)
			t.boss_ref = self
			add_child(t)
			turrets.append(t)
	cooldown = randf_range(0.5, 1.5)


func _apply_stats() -> void:
	match type:
		Type.SOLDIER:
			body_w = 22.0 * TROOPER_K
			body_h = 58.0 * TROOPER_K
			hp = 3
			speed = randf_range(90.0, 130.0)
			score_value = 100
			shoot_range = randf_range(300.0, 460.0)
		Type.THROWER:
			body_w = 22.0 * TROOPER_K
			body_h = 58.0 * TROOPER_K
			hp = 4
			speed = 75.0
			score_value = 200
		Type.CRATE:
			hp = 4
			score_value = 50
			body_w = 40.0 * CRATE_K
			body_h = 38.0 * CRATE_K
		Type.BOSS:
			if boss_variant < 0:
				boss_variant = Global.boss_variant_for_stage()
			var info: Dictionary = BOSS_INFO[boss_variant]
			hp = int(info["hp"])
			score_value = int(info["score"])
			body_w = float(info["w"])
			body_h = float(info["h"])
			speed = float(info["speed"])
			tier = maxi(Global.stage - 1, 0) if Global.is_endless() else 0
			hp = roundi(hp * (1.0 + 0.2 * tier))
			boss_dmg_bonus = floori(tier / 3.0)
		Type.TURRET:
			hp = 14
			score_value = 300
			body_w = 36.0
			body_h = 28.0
	if type != Type.CRATE:
		hp = maxi(1, roundi(hp * Global.diff_value("enemy_hp")))
		speed *= Global.diff_value("enemy_speed")
	max_hp = hp


func _player() -> Player:
	if is_instance_valid(Global.level) and is_instance_valid(Global.level.player):
		return Global.level.player
	return null


func _on_screen(margin: float = -30.0) -> bool:
	return is_instance_valid(Global.level) and Global.level.is_on_screen(global_position.x, margin)


# ---------------------------------------------------------------- main loop

func _physics_process(delta: float) -> void:
	if dying:
		_process_dying(delta)
		return
	muzzle_t = maxf(0.0, muzzle_t - delta)
	flame_cd = maxf(0.0, flame_cd - delta)
	if burn_t > 0.0:
		burn_t -= delta
		burn_tick -= delta
		if burn_tick <= 0.0:
			burn_tick = 0.4
			take_damage(1, global_position)
			if dying:
				return
	match type:
		Type.SOLDIER:
			_ai_soldier(delta)
		Type.THROWER:
			_ai_thrower(delta)
		Type.CRATE:
			velocity.x = 0.0
		Type.BOSS:
			_ai_boss(delta)
		Type.TURRET:
			_ai_turret(delta)

	if type != Type.TURRET:
		if not is_on_floor():
			velocity.y += GRAVITY * delta
		move_and_slide()
		if type == Type.BOSS:
			_clamp_boss()

	if _head != null and (type == Type.SOLDIER or type == Type.THROWER):
		var neck := Vector2(0, -46.0 * TROOPER_K)
		if absf(velocity.x) > 20.0:
			neck.y += sin(walk_t * 2.0) * 1.5 * TROOPER_K
		_head.position = neck
		_head.flip_h = facing < 0
		_head.rotation = clampf(velocity.y / 2200.0, -0.3, 0.3) * facing
	elif _head != null and type == Type.BOSS:
		_update_boss_head()
	if absf(velocity.x) > 10.0:
		walk_t += absf(velocity.x) * delta * 0.07

	if type != Type.BOSS and type != Type.TURRET and is_instance_valid(Global.level):
		if global_position.x < Global.level.camera_left() - 500.0:
			queue_free()
	queue_redraw()


func _process_dying(delta: float) -> void:
	die_t -= delta
	position += velocity * delta
	velocity.y += GRAVITY * delta
	rotation += spin * delta
	modulate.a = clampf(die_t / 0.4, 0.0, 1.0)
	if die_t <= 0.0:
		queue_free()


# ---------------------------------------------------------------- soldiers

func _ai_soldier(delta: float) -> void:
	var pl := _player()
	cooldown -= delta
	if pl == null or pl.dead:
		burst_left = 0
		velocity.x = facing * speed * 0.4
		return
	var dx := pl.global_position.x - global_position.x
	facing = 1 if dx > 0.0 else -1
	var dist := absf(dx)
	if burst_left > 0:
		velocity.x = 0.0
		burst_t -= delta
		if burst_t <= 0.0:
			_fire_rifle(pl)
			burst_left -= 1
			burst_t = 0.22
			if burst_left == 0:
				cooldown = randf_range(1.2, 2.2) / Global.diff_value("fire_rate")
	elif _on_screen() and dist < shoot_range:
		velocity.x = -facing * speed * 0.6 if dist < 160.0 else 0.0
		if cooldown <= 0.0:
			burst_left = 3
			burst_t = 0.3 * Global.diff_value("telegraph")
	else:
		velocity.x = facing * speed
	if is_on_wall() and is_on_floor() and velocity.x != 0.0:
		velocity.y = -430.0


func _fire_rifle(pl: Player) -> void:
	var origin := global_position + Vector2(facing * 22.0, -34.0) * TROOPER_K
	var dir := (pl.get_center() - origin).normalized().rotated(randf_range(-0.07, 0.07))
	Global.level.spawn_projectile(Projectile.Kind.ENEMY_BULLET, origin, dir)
	muzzle_t = 0.06
	Global.play_sfx("enemy_shot")


func _ai_thrower(delta: float) -> void:
	var pl := _player()
	cooldown -= delta
	if pl == null or pl.dead:
		velocity.x = 0.0
		return
	var dx := pl.global_position.x - global_position.x
	facing = 1 if dx > 0.0 else -1
	var dist := absf(dx)
	if not _on_screen() or dist > 520.0:
		velocity.x = facing * speed
	elif dist < 300.0:
		velocity.x = -facing * speed * 0.8
	else:
		velocity.x = 0.0
	if is_on_wall() and is_on_floor() and velocity.x != 0.0:
		velocity.y = -430.0
	if windup > 0.0:
		windup -= delta
		velocity.x = 0.0
		if windup <= 0.0:
			_throw_grenade(pl)
			cooldown = randf_range(2.0, 3.2) / Global.diff_value("fire_rate")
	elif _on_screen() and cooldown <= 0.0:
		windup = 0.5 * Global.diff_value("telegraph")


func _throw_grenade(pl: Player) -> void:
	var origin := global_position + Vector2(facing * 10.0, -52.0) * TROOPER_K
	var flight := 0.95
	var target := pl.get_center() + Vector2(pl.velocity.x * 0.3, 0.0)
	var d := target - origin
	var vx := clampf(d.x / flight, -520.0, 520.0)
	var vy := (d.y - 0.5 * Projectile.GRENADE_GRAVITY * flight * flight) / flight
	var p = Global.level.spawn_projectile(Projectile.Kind.ENEMY_GRENADE, origin, Vector2(facing, -1))
	p.velocity = Vector2(vx, vy)
	Global.play_sfx("throw")


# ---------------------------------------------------------------- turrets

func _ai_turret(delta: float) -> void:
	var pl := _player()
	if pl == null or pl.dead:
		return
	var center := global_position + Vector2(0, -16)
	aim_angle = (pl.get_center() - center).angle()
	cooldown -= delta
	if charge > 0.0:
		charge -= delta
		if charge <= 0.0:
			var dir := Vector2.from_angle(aim_angle)
			Global.level.spawn_projectile(Projectile.Kind.TURRET_SHELL, center + dir * 36.0, dir)
			Global.play_sfx("rocket")
			var enraged := is_instance_valid(boss_ref) and boss_ref.phase2
			cooldown = randf_range(1.8, 2.8) * (0.7 if enraged else 1.0) / Global.diff_value("fire_rate")
	elif cooldown <= 0.0 and _on_screen():
		charge = 0.6 * Global.diff_value("telegraph")
		Global.play_sfx("charge")


# ---------------------------------------------------------------- boss

## Where the Juggernaut may stand (it never leaves the screen).
func _boss_limits() -> Vector2:
	if not is_instance_valid(Global.level):
		return Vector2(-100000.0, 100000.0)
	return Vector2(Global.level.camera_left() + 130.0, Global.level.camera_right() - 130.0)


func _clamp_boss() -> void:
	if boss_variant != BOSS_JUGGERNAUT or boss_state == "enter" or boss_state == "dying":
		return
	var lim := _boss_limits()
	global_position.x = clampf(global_position.x, lim.x, lim.y)


func _update_boss_head() -> void:
	var info: Dictionary = BOSS_INFO[boss_variant]
	var base: Vector2 = info["head"]
	if boss_variant == BOSS_JUGGERNAUT:
		_head.position = base + Vector2(facing * 6.0, squash * 22.0)
		_head.flip_h = facing < 0
	else:
		_head.position = base


## Shared boss shot spawner: applies the Endless damage bonus.
func _boss_shot(kind: int, origin: Vector2, dir: Vector2) -> Projectile:
	if not is_instance_valid(Global.level):
		return null
	var p: Projectile = Global.level.spawn_projectile(kind, origin, dir)
	if p != null and boss_dmg_bonus > 0:
		if p.aoe_damage > 0:
			p.aoe_damage += boss_dmg_bonus
		if p.damage > 0:
			p.damage += boss_dmg_bonus
	return p


func _to_idle() -> void:
	boss_state = "idle"
	boss_timer = boss_rest / Global.diff_value("fire_rate")


func _ai_boss(delta: float) -> void:
	var pl := _player()
	var alive := pl != null and not pl.dead
	boss_timer -= delta
	shock_t = maxf(0.0, shock_t - delta)
	var want_squash := 0.0
	if boss_variant == BOSS_JUGGERNAUT:
		if alive and boss_state != "dash" and boss_state != "leap" and boss_state != "dying":
			facing = 1 if pl.global_position.x > global_position.x else -1
	else:
		facing = -1
	match boss_state:
		"enter":
			velocity.x = -speed
			if is_instance_valid(Global.level) and global_position.x <= Global.level.camera_right() - 270.0:
				boss_state = "idle"
				boss_timer = 1.5
		"idle":
			velocity.x = 0.0
			if alive and boss_variant == BOSS_JUGGERNAUT and absf(pl.global_position.x - global_position.x) > 300.0:
				velocity.x = facing * speed * 0.55          # stalks the player to keep the pressure on
			if alive and boss_variant == BOSS_SIEGE:
				aim_angle = lerp_angle(aim_angle, _siege_clamp((pl.get_center() - _siege_pivot()).angle()), minf(1.0, 2.0 * delta))
			if boss_timer <= 0.0:
				_pick_attack(pl)
		"missiles", "mortar", "barrage":
			velocity.x = 0.0
			_update_marks(delta)
			if warn_marks.is_empty():
				_to_idle()
		"burst_charge":
			velocity.x = 0.0
			if boss_timer <= 0.0:
				boss_state = "burst_fire"
				burst_left = 9 if phase2 else 6
				burst_t = 0.0
		"burst_fire":
			velocity.x = 0.0
			burst_t -= delta
			if burst_t <= 0.0 and burst_left > 0:
				if alive:
					_fire_burst_shot(pl)
				burst_left -= 1
				burst_t = 0.13
			if burst_left <= 0:
				_to_idle()
		"laser_charge":
			velocity.x = 0.0
			if boss_timer <= 0.0:
				boss_state = "laser_fire"
				boss_timer = 0.7
				Global.play_sfx("laser")
		"laser_fire":
			velocity.x = 0.0
			Global.shake(1.2)
			if alive:
				var beam := Rect2(global_position.x - 1510.0, global_position.y + laser_y - 7.0, 1400.0, 14.0)
				if beam.intersects(pl.get_hit_rect()):
					pl.take_damage(2 + boss_dmg_bonus, global_position)
			if boss_timer <= 0.0:
				_to_idle()
		"dash_charge":
			velocity.x = 0.0
			want_squash = 1.0
			if boss_timer <= 0.0:
				boss_state = "dash"
				dash_dir = facing
				dash_hit = false
				boss_timer = 0.9
				Global.play_sfx("rocket")
		"dash":
			var lim := _boss_limits()
			velocity.x = dash_dir * _dash_speed()
			Global.shake(1.0)
			if alive and not dash_hit and _dash_rect().intersects(pl.get_hit_rect()):
				dash_hit = true
				pl.take_damage(2 + boss_dmg_bonus, global_position)
			var blocked := is_on_wall() or (dash_dir < 0 and global_position.x <= lim.x) or (dash_dir > 0 and global_position.x >= lim.y)
			if boss_timer <= 0.0 or blocked:
				velocity.x = 0.0
				_to_idle()
		"leap_charge":
			velocity.x = 0.0
			want_squash = 1.0
			if boss_timer <= 0.0:
				velocity = Vector2(clampf(leap_x - global_position.x, -650.0, 650.0), -900.0)   # about 1.0 s in the air
				boss_state = "leap"
				boss_timer = 0.25
				Global.play_sfx("jump")
		"leap":
			if boss_timer <= 0.0 and is_on_floor():
				velocity.x = 0.0
				_shockwave(210.0)
				_to_idle()
		"slam_charge":
			velocity.x = 0.0
			want_squash = -0.7
			if boss_timer <= 0.0:
				_shockwave(170.0)
				_to_idle()
		"salvo_charge":
			velocity.x = 0.0
			if boss_timer <= 0.0:
				boss_state = "salvo"
				salvo_left = 5 if phase2 else 3
				salvo_t = 0.0
		"salvo":
			velocity.x = 0.0
			salvo_t -= delta
			if salvo_t <= 0.0:
				if salvo_left > 0:
					if alive:
						_fire_salvo_rocket(pl)
					salvo_left -= 1
					salvo_t = 0.4 / Global.diff_value("fire_rate")
				else:
					_to_idle()
		"aim_charge", "siege_charge":
			velocity.x = 0.0
			if alive and boss_timer > 0.3:
				aim_angle = _siege_clamp((pl.get_center() - _siege_pivot()).angle())     # locks on for the last 0.3 s
			if boss_timer <= 0.0:
				if boss_state == "aim_charge":
					_fire_siege_fan()
				else:
					_fire_heavy_shell()
				_to_idle()
		"dying":
			velocity.x = 0.0
			blast_t -= delta
			if blast_t <= 0.0:
				blast_t = 0.18
				var p := global_position + Vector2(randf_range(-100.0, 100.0), randf_range(-140.0, -10.0))
				Global.explosion(p, randf_range(40.0, 80.0))
				Global.play_sfx("explosion")
				Global.shake(10.0)
			if boss_timer <= 0.0:
				Global.explosion(global_position + Vector2(0, -70), 160.0)
				Global.shake(22.0)
				died.emit()
				queue_free()
	squash = move_toward(squash, want_squash, 5.0 * delta)


func _pick_attack(pl: Player) -> void:
	if pl == null or pl.dead:
		boss_timer = 1.0
		return
	match boss_variant:
		BOSS_JUGGERNAUT:
			_pick_attack_juggernaut(pl)
		BOSS_SIEGE:
			_pick_attack_siege(pl)
		_:
			_pick_attack_warlord(pl)


func _choose(options: Array[String]) -> String:
	options.erase(last_attack)
	var pick: String = options[randi() % options.size()]
	last_attack = pick
	return pick


# ---- Variant 1: Warlord Tank (balanced armor: gun bursts, mortar volleys, missiles, laser)

func _pick_attack_warlord(pl: Player) -> void:
	var laser_chance := minf(0.5 + 0.06 * tier, 0.8)
	if (phase2 or tier >= 3) and randf() < (laser_chance if phase2 else 0.25):
		last_attack = "laser"
		laser_y = -14.0 if randf() < 0.5 else -(Player.CROUCH_H + 14.0)   # low: jump it, high: crouch under it
		boss_state = "laser_charge"
		boss_rest = 0.9 if phase2 else 1.6
		laser_charge_time = 1.2 * Global.diff_value("telegraph")
		boss_charge_total = laser_charge_time
		boss_timer = laser_charge_time
		Global.play_sfx("charge")
		return
	var options: Array[String] = ["burst", "mortar", "missiles"]
	match _choose(options):
		"burst":
			boss_state = "burst_charge"
			boss_rest = 0.8 if phase2 else 1.5
			boss_charge_total = 0.8 * Global.diff_value("telegraph")
			boss_timer = boss_charge_total
			Global.play_sfx("charge")
		"mortar":
			_start_mortar(pl)
		_:
			_start_missiles(pl)


func _start_missiles(pl: Player) -> void:
	boss_state = "missiles"
	boss_rest = 0.7 if phase2 else 1.4
	warn_marks.clear()
	var n := (6 if phase2 else 4) + mini(int(tier * 0.5), 4)
	var cam_l: float = Global.level.camera_left() + 40.0
	var cam_r: float = Global.level.camera_right() - 40.0
	for i in n:
		var x := clampf(pl.global_position.x + randf_range(-260.0, 260.0), cam_l, cam_r)
		var delay: float = 0.9 * Global.diff_value("telegraph") + i * 0.28 / Global.diff_value("fire_rate")
		warn_marks.append({"x": x, "delay": delay, "kind": "missile"})
	Global.play_sfx("alarm")


func _start_mortar(pl: Player) -> void:
	boss_state = "mortar"
	boss_rest = 1.0 if phase2 else 1.6
	warn_marks.clear()
	var n := 3 + mini(floori(tier * 0.5), 3) + (2 if phase2 else 0)
	var cam_l: float = Global.level.camera_left() + 40.0
	var cam_r: float = Global.level.camera_right() - 40.0
	for i in n:
		var x := clampf(pl.global_position.x + randf_range(-220.0, 220.0) + pl.velocity.x * 0.6, cam_l, cam_r)
		var delay: float = 1.4 * Global.diff_value("telegraph") + float(i) * 0.5 / Global.diff_value("fire_rate")
		warn_marks.append({"x": x, "delay": delay, "kind": "mortar", "fired": false})
	Global.play_sfx("alarm")


func _fire_burst_shot(pl: Player) -> void:
	var origin := global_position + Vector2(-224.0, -56.0)
	var dir := (pl.get_center() - origin).normalized().rotated(randf_range(-0.06, 0.06))
	_boss_shot(Projectile.Kind.ENEMY_BULLET, origin, dir)
	muzzle_t = 0.07
	Global.play_sfx("enemy_shot")


# ---- Variant 2: Shock Juggernaut (dash, leap, ground slam, rocket salvos)

func _dash_speed() -> float:
	return 560.0 * (1.0 + minf(tier * 0.04, 0.3)) * (1.25 if phase2 else 1.0) * Global.diff_value("enemy_speed")


## Only the legs and lower body hurt while dashing, so the dash can be jumped.
func _dash_rect() -> Rect2:
	return Rect2(global_position + Vector2(-body_w * 0.5 - 8.0, -110.0), Vector2(body_w + 16.0, 110.0))


func _pick_attack_juggernaut(pl: Player) -> void:
	var gap := absf(pl.global_position.x - global_position.x)
	var pick := ""
	if gap < 230.0 and last_attack != "slam" and randf() < 0.6:
		pick = "slam"
		last_attack = pick
	else:
		var options: Array[String] = ["dash", "leap", "salvo"]
		pick = _choose(options)
	var tele := Global.diff_value("telegraph")
	boss_rest = 0.7 if phase2 else 1.2
	match pick:
		"slam":
			boss_state = "slam_charge"
			boss_charge_total = 0.55 * tele
		"dash":
			boss_state = "dash_charge"
			boss_charge_total = 0.75 * tele
		"leap":
			var lim := _boss_limits()
			boss_state = "leap_charge"
			boss_charge_total = 0.7 * tele
			leap_x = clampf(pl.global_position.x, lim.x, lim.y)
		_:
			boss_state = "salvo_charge"
			boss_charge_total = 0.7 * tele
	boss_timer = boss_charge_total
	Global.play_sfx("charge")


## Ground shockwave: hurts a player who is standing on the ground within the radius (jump to avoid it).
func _shockwave(radius: float) -> void:
	shock_radius = radius
	shock_t = 0.5
	Global.shake(14.0)
	Global.explosion(global_position + Vector2(0, -8), 46.0)
	Global.play_sfx("explosion")
	var pl := _player()
	if pl != null and not pl.dead and pl.is_on_floor() and absf(pl.global_position.x - global_position.x) <= radius:
		pl.take_damage(2 + boss_dmg_bonus, global_position)


func _fire_salvo_rocket(pl: Player) -> void:
	var side := -1.0 if salvo_left % 2 == 0 else 1.0
	var origin := global_position + Vector2(side * 56.0, -190.0 + squash * 22.0)
	var toward := (pl.get_center() - origin).normalized()
	var dir := (toward + Vector2.UP * 0.9).normalized()      # pops up out of the pod, then homes in
	_boss_shot(Projectile.Kind.BOSS_ROCKET, origin, dir)
	muzzle_t = 0.1
	Global.play_sfx("rocket")


# ---- Variant 3: Siege Overlord (aimed spreads, shell barrages, heavy siege cannon)

func _siege_pivot() -> Vector2:
	return global_position + Vector2(-100.0, -108.0)


func _siege_clamp(angle: float) -> float:
	return PI + clampf(angle_difference(PI, angle), -1.15, 1.15)


func _siege_muzzle() -> Vector2:
	return _siege_pivot() + Vector2.from_angle(aim_angle) * 168.0


func _pick_attack_siege(pl: Player) -> void:
	var options: Array[String] = ["fan", "barrage", "shell"]
	var pick := _choose(options)
	var tele := Global.diff_value("telegraph")
	boss_rest = 1.0 if phase2 else 1.7
	if pick == "barrage":
		_start_barrage(pl)
		return
	aim_angle = _siege_clamp((pl.get_center() - _siege_pivot()).angle())
	if pick == "fan":
		boss_state = "aim_charge"
		boss_charge_total = 1.0 * tele
	else:
		boss_state = "siege_charge"
		boss_charge_total = 1.25 * tele
	boss_timer = boss_charge_total
	Global.play_sfx("charge")


## A row of mortar shells that sweeps across the arena; every landing spot is marked on the ground first.
func _start_barrage(pl: Player) -> void:
	boss_state = "barrage"
	boss_rest = 1.2 if phase2 else 2.0
	warn_marks.clear()
	var n := 5 + mini(floori(tier * 0.5), 3) + (3 if phase2 else 0)
	var cam_l: float = Global.level.camera_left() + 40.0
	var cam_r: float = Global.level.camera_right() - 40.0
	var step := 520.0 / float(maxi(n - 1, 1))
	var reverse := randf() < 0.5
	for i in n:
		var x := clampf(pl.global_position.x - 260.0 + step * float(i) + randf_range(-25.0, 25.0), cam_l, cam_r)
		var order := n - 1 - i if reverse else i
		var delay: float = 1.3 * Global.diff_value("telegraph") + float(order) * 0.32 / Global.diff_value("fire_rate")
		warn_marks.append({"x": x, "delay": delay, "kind": "mortar", "fired": false})
	Global.play_sfx("alarm")


func _fire_siege_fan() -> void:
	var origin := _siege_muzzle()
	var n := 7 if phase2 else 5
	var spread := 0.95 if phase2 else 0.7
	for i in n:
		var a := aim_angle + lerpf(-spread * 0.5, spread * 0.5, float(i) / float(n - 1))
		_boss_shot(Projectile.Kind.TURRET_SHELL, origin, Vector2.from_angle(a))
	muzzle_t = 0.2
	Global.play_sfx("rocket")
	Global.shake(5.0)


func _fire_heavy_shell() -> void:
	var origin := _siege_muzzle()
	var offsets := [-0.2, 0.0, 0.2] if phase2 else [0.0]
	for off in offsets:
		_boss_shot(Projectile.Kind.HEAVY_SHELL, origin, Vector2.from_angle(aim_angle + float(off)))
	muzzle_t = 0.2
	Global.play_sfx("explosion")
	Global.shake(9.0)


# ---- shared: mortar shells and ground markers

func _mortar_origin() -> Vector2:
	return Vector2(40.0, -176.0) if boss_variant == BOSS_SIEGE else Vector2(81.0, -112.0)


## Lobs a mortar shell that lands on (x, ground) after exactly `flight` seconds.
func _lob_mortar(x: float, flight: float) -> void:
	if not is_instance_valid(Global.level):
		return
	var origin := global_position + _mortar_origin()
	var d := Vector2(x, FLOOR_Y - 6.0) - origin
	var vx := clampf(d.x / flight, -900.0, 900.0)
	var vy := (d.y - 0.5 * Projectile.GRENADE_GRAVITY * flight * flight) / flight
	var p := _boss_shot(Projectile.Kind.MORTAR, origin, Vector2.UP)
	if p != null:
		p.velocity = Vector2(vx, vy)
	muzzle_t = 0.15
	Global.play_sfx("throw")


func _update_marks(delta: float) -> void:
	for m in warn_marks:
		m["delay"] -= delta
		if str(m.get("kind", "missile")) == "mortar":
			if not bool(m.get("fired", false)) and m["delay"] <= 1.1:
				m["fired"] = true
				_lob_mortar(float(m["x"]), maxf(float(m["delay"]), 0.35))
		elif m["delay"] <= 0.0:
			_boss_shot(Projectile.Kind.MISSILE, Vector2(m["x"], -60.0), Vector2.DOWN)
			Global.play_sfx("rocket")
	warn_marks = warn_marks.filter(func(m): return m["delay"] > 0.0)


func _on_turret_died(t: Enemy) -> void:
	turrets.erase(t)
	if turrets.is_empty() and not phase2:
		_enter_phase2()


func _enter_phase2() -> void:
	phase2 = true
	Global.popup("BOSS ENRAGED!", global_position + Vector2(0, -190), Color(1.0, 0.3, 0.2))
	Global.play_sfx("alarm")
	Global.shake(8.0)


# ---------------------------------------------------------------- damage

func get_hit_rect() -> Rect2:
	return Rect2(global_position + Vector2(-body_w * 0.5, -body_h), Vector2(body_w, body_h))


func get_center() -> Vector2:
	return global_position + Vector2(0, -body_h * 0.5)


func take_damage(amount: int, from_pos: Vector2 = Vector2.ZERO) -> void:
	if dying or boss_state == "dying":
		return
	hp -= amount
	_flash()
	Global.popup(str(amount), global_position + Vector2(randf_range(-10.0, 10.0), -body_h - 8.0), Color(1.0, 0.92, 0.3))
	Global.play_sfx("hit")
	if type == Type.BOSS and not phase2 and hp <= int(max_hp * 0.45):
		_enter_phase2()
	if hp <= 0:
		_die(from_pos)


## Fire breath: soldiers and throwers keep burning for a couple of seconds.
func ignite(seconds: float) -> void:
	if type != Type.SOLDIER and type != Type.THROWER:
		return
	if burn_t <= 0.0:
		burn_tick = 0.3
	burn_t = maxf(burn_t, seconds)


func _flash(tint: Color = Color(2.6, 2.6, 2.6)) -> void:
	modulate = tint
	if _flash_tw != null and _flash_tw.is_valid():
		_flash_tw.kill()
	_flash_tw = create_tween()
	_flash_tw.tween_property(self, "modulate", Color.WHITE, 0.12)


func _die(from_pos: Vector2) -> void:
	Global.add_score(score_value)
	if type != Type.CRATE:
		Global.add_kill()
	Global.popup("+%d" % score_value, global_position + Vector2(0, -body_h - 24.0), Color(0.6, 1.0, 0.6))
	if type == Type.CRATE:
		Global.explosion(global_position + Vector2(0, -20), 50.0)
		Global.play_sfx("explosion")
		_drop_pickup()
		queue_free()
	elif type == Type.TURRET:
		Global.explosion(global_position + Vector2(0, -14), 60.0)
		Global.play_sfx("explosion")
		if is_instance_valid(boss_ref):
			boss_ref._on_turret_died(self)
		queue_free()
	elif type == Type.BOSS:
		boss_state = "dying"
		boss_timer = 3.0
		blast_t = 0.0
		shock_t = 0.0
		warn_marks.clear()
		for t in turrets:
			if is_instance_valid(t):
				t.queue_free()
		turrets.clear()
		if is_instance_valid(Global.level):
			Global.level.on_boss_defeated()
	else:
		_maybe_drop_food()
		dying = true
		die_t = 0.7
		spin = (1 if global_position.x >= from_pos.x else -1) * 9.0
		velocity = Vector2(signf(global_position.x - from_pos.x) * 170.0, -300.0)
		_col.set_deferred("disabled", true)
		Global.explosion(global_position + Vector2(0, -30), 22.0)
		Global.play_sfx("hit")
	if type != Type.BOSS:
		died.emit()   # the boss emits it when its death sequence finishes


func _drop_pickup() -> void:
	if not is_instance_valid(Global.level):
		return
	var r := randf()
	var kind := "hmg"
	if r > 0.28 and r <= 0.46:
		kind = "rocket"
	elif r > 0.46 and r <= 0.64:
		kind = "grenade"
	elif r > 0.64:
		kind = _random_food()
	Global.level.spawn_pickup(kind, global_position + Vector2(0, -22))


## The Pinoy street food menu (Emergency Merienda).
func _random_food() -> String:
	var r := randf()
	if r < 0.38:
		return "kwekkwek"
	if r < 0.62:
		return "fishball"
	if r < 0.84:
		return "kikiam"
	return "spicy"


## Soldiers and throwers sometimes drop a snack.
func _maybe_drop_food() -> void:
	if not is_instance_valid(Global.level):
		return
	var chance := Global.diff_value("health_drop") * (1.3 if type == Type.THROWER else 0.8)
	if randf() < chance:
		Global.level.spawn_pickup(_random_food(), global_position + Vector2(0, -30))


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	match type:
		Type.SOLDIER, Type.THROWER:
			_draw_trooper()
		Type.CRATE:
			_draw_crate()
		Type.BOSS:
			_draw_boss()
		Type.TURRET:
			_draw_turret()
	if burn_t > 0.0:
		_draw_burning()


func _draw_burning() -> void:
	for i in 4:
		var ph := burn_t * 14.0 + i * 1.7
		var c := Vector2(sin(ph * 1.3) * body_w * 0.35, -body_h * (0.2 + 0.2 * i) + sin(ph) * 3.0)
		draw_circle(c, 8.0 - i, Color(1.0, 0.45, 0.08, 0.75))
		draw_circle(c + Vector2(0, -2), 3.8, Color(1.0, 0.9, 0.4, 0.9))


func _draw_trooper() -> void:
	var f := float(facing)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(f, 1.0) * TROOPER_K)
	var moving := absf(velocity.x) > 10.0 and is_on_floor()
	var swing := sin(walk_t) * 6.0 if moving else 0.0
	var skin := Color(0.88, 0.7, 0.55)
	var shirt := Color(0.42, 0.48, 0.25) if type == Type.SOLDIER else Color(0.6, 0.35, 0.2)
	var pants := Color(0.3, 0.35, 0.2)
	var boot := Color(0.12, 0.1, 0.08)
	var c1 := -4.0 + swing
	var c2 := 4.0 - swing
	draw_rect(Rect2(c1 - 3.5, -18, 7, 18), pants)
	draw_rect(Rect2(c2 - 3.5, -18, 7, 18), pants)
	draw_rect(Rect2(c1 - 4.5, -5, 9, 5), boot)
	draw_rect(Rect2(c2 - 4.5, -5, 9, 5), boot)
	draw_rect(Rect2(-10, -36, 20, 19), shirt)
	draw_rect(Rect2(-10, -21, 20, 3), Color(0.15, 0.12, 0.08))
	var shoulder := Vector2(2, -32)
	if type == Type.SOLDIER:
		var tip := shoulder + Vector2(34, 2)
		draw_line(shoulder, shoulder + Vector2(12, 2), skin, 5.0)
		draw_line(shoulder + Vector2(4, 2), tip, Color(0.2, 0.2, 0.22), 4.0)
		if muzzle_t > 0.0:
			draw_circle(tip, 7.0, Color(1.0, 0.7, 0.2, 0.9))
			draw_circle(tip, 3.5, Color.WHITE)
	else:
		var hand := shoulder + Vector2(6, -22) if windup > 0.0 else shoulder + Vector2(12, 6)
		draw_line(shoulder, hand, skin, 5.0)
		draw_circle(hand + Vector2(0, -5), 5.5, Color(0.55, 0.25, 0.15))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * TROOPER_K)   # unflipped for the warning
	# "!" warning while winding up a throw or before the first shot of a burst
	if windup > 0.0 or burst_left == 3:
		draw_rect(Rect2(-5, -86, 10, 22), Color(0.05, 0.05, 0.08))
		draw_rect(Rect2(-2.5, -84, 5, 11), Color(1.0, 0.85, 0.15))
		draw_rect(Rect2(-2.5, -71, 5, 5), Color(1.0, 0.85, 0.15))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_crate() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * CRATE_K)
	draw_rect(Rect2(-20, -38, 40, 38), Color(0.62, 0.42, 0.2))
	draw_rect(Rect2(-20, -38, 40, 38), Color(0.3, 0.18, 0.08), false, 3.0)
	draw_line(Vector2(-20, -38), Vector2(20, 0), Color(0.3, 0.18, 0.08), 3.0)
	draw_line(Vector2(20, -38), Vector2(-20, 0), Color(0.3, 0.18, 0.08), 3.0)
	draw_rect(Rect2(-6, -25, 12, 12), Color(1.0, 0.85, 0.2))
	draw_rect(Rect2(-6, -25, 12, 12), Color(0.3, 0.18, 0.08), false, 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_turret() -> void:
	draw_rect(Rect2(-18, -14, 36, 14), Color(0.28, 0.3, 0.26))
	draw_circle(Vector2(0, -16), 12.0, Color(0.4, 0.43, 0.36))
	var dir := Vector2.from_angle(aim_angle)
	draw_line(Vector2(0, -16), Vector2(0, -16) + dir * 34.0, Color(0.15, 0.15, 0.17), 9.0)
	if charge > 0.0:
		var a := 0.5 + 0.5 * sin(charge * 40.0)
		draw_circle(Vector2(0, -16) + dir * 36.0, 9.0, Color(1.0, 0.3, 0.1, a))


func _boss_heat() -> float:
	return clampf(tier * 0.12, 0.0, 0.6)   # later stages: the boss glows redder


func _draw_boss() -> void:
	match boss_variant:
		BOSS_JUGGERNAUT:
			_draw_juggernaut()
		BOSS_SIEGE:
			_draw_siege()
		_:
			_draw_warlord()
	_draw_boss_marks()
	_draw_boss_telegraphs()


## Warning sign over a boss that is charging an attack.
func _draw_warning(p: Vector2) -> void:
	if int(boss_timer * 8.0) % 2 == 0:
		return
	draw_rect(Rect2(p.x - 9, p.y - 20, 18, 44), Color(0.05, 0.05, 0.08))
	draw_rect(Rect2(p.x - 5, p.y - 16, 10, 22), Color(1.0, 0.85, 0.15))
	draw_rect(Rect2(p.x - 5, p.y + 10, 10, 8), Color(1.0, 0.85, 0.15))


## Variant 1: Warlord Tank - olive armor, command banner, plow and skirts.
func _draw_warlord() -> void:
	var heat := _boss_heat()
	var steel := Color(0.34, 0.38, 0.3).lerp(Color(0.55, 0.2, 0.17), heat)
	var steel_d := Color(0.22, 0.25, 0.2).lerp(Color(0.35, 0.1, 0.09), heat)
	var steel_l := Color(0.5, 0.55, 0.44).lerp(Color(0.75, 0.35, 0.28), heat)
	var gold := Color(0.85, 0.7, 0.2)
	# tracks + wheels
	draw_rect(Rect2(-114, -36, 228, 36), Color(0.1, 0.1, 0.12))
	for i in range(-5, 6):
		var c := Vector2(i * 20.0, -18)
		draw_circle(c, 12.0, Color(0.24, 0.24, 0.28))
		draw_line(c, c + Vector2.from_angle(walk_t * 2.0 + i) * 10.0, Color(0.5, 0.5, 0.55), 3.0)
	# side skirt + front plow
	draw_rect(Rect2(-112, -46, 224, 10), steel_d)
	for rx in range(-100, 110, 25):
		draw_circle(Vector2(rx, -41), 2.2, steel_l)
	draw_colored_polygon(PackedVector2Array([Vector2(-114, -4), Vector2(-146, 0), Vector2(-126, -34), Vector2(-114, -34)]), steel_d)
	# hull
	draw_rect(Rect2(-106, -78, 212, 44), steel)
	draw_rect(Rect2(-106, -78, 212, 7), steel_l)
	draw_rect(Rect2(-106, -62, 212, 4), gold)
	draw_colored_polygon(PackedVector2Array([Vector2(-106, -78), Vector2(-126, -52), Vector2(-106, -34)]), steel_d)
	for rx in range(-90, 100, 30):
		draw_circle(Vector2(rx, -54), 3.0, steel_d)
	# smoke stack = mortar
	draw_rect(Rect2(72, -108, 18, 30), steel_d)
	draw_rect(Rect2(69, -112, 24, 6), Color(0.1, 0.1, 0.12))
	if muzzle_t > 0.0 and boss_state != "burst_fire":
		draw_circle(Vector2(81, -116), 12.0, Color(1.0, 0.7, 0.2, 0.9))
	# command banner
	draw_line(Vector2(96, -112), Vector2(96, -176), Color(0.15, 0.15, 0.17), 3.0)
	draw_colored_polygon(PackedVector2Array([Vector2(96, -176), Vector2(128, -166 + sin(walk_t * 0.3) * 3.0), Vector2(96, -154)]), Color(0.75, 0.1, 0.1))
	draw_circle(Vector2(108, -165), 4.0, gold)
	# cabin + commander socket
	draw_rect(Rect2(-50, -116, 100, 40), steel)
	draw_rect(Rect2(-50, -116, 100, 6), steel_l)
	draw_circle(Vector2(0, -116), 40.0, Color(0.1, 0.08, 0.08))
	# main cannon
	draw_rect(Rect2(-214, -64, 106, 16), Color(0.16, 0.16, 0.18))
	draw_rect(Rect2(-222, -68, 12, 24), Color(0.1, 0.1, 0.12))
	if muzzle_t > 0.0 and boss_state == "burst_fire":
		draw_circle(Vector2(-228, -56), 11.0, Color(1.0, 0.75, 0.25, 0.9))
		draw_circle(Vector2(-228, -56), 5.0, Color.WHITE)
	if hp < max_hp * 0.5:
		for i in 3:
			draw_circle(Vector2(30 + i * 22.0, -110 - fmod(walk_t * 8.0 + i * 13.0, 40.0)), 8.0 + i * 2.0, Color(0.15, 0.15, 0.15, 0.55))


## Variant 2: Shock Juggernaut - crimson power armor with shoulder rocket pods. Drawn facing right, mirrored by `facing`.
func _draw_juggernaut() -> void:
	var f := float(facing)
	var heat := _boss_heat()
	var armor := Color(0.62, 0.14, 0.12).lerp(Color(0.92, 0.3, 0.1), heat)
	var armor_d := Color(0.34, 0.07, 0.07)
	var steel := Color(0.42, 0.44, 0.5)
	var steel_d := Color(0.2, 0.21, 0.25)
	var amber := Color(0.98, 0.62, 0.12)
	var oy := squash * 22.0
	var moving := absf(velocity.x) > 10.0 and is_on_floor()
	var swing := sin(walk_t) * 12.0 if moving else 0.0
	var air := not is_on_floor()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(f, 1.0))
	# legs + feet
	var l1 := -26.0 + swing
	var l2 := 26.0 - swing
	if air:
		l1 = -26.0
		l2 = 26.0
	var leg_top := -76.0 + oy * 0.5 - (22.0 if air else 0.0)
	var leg_h := -leg_top - (22.0 if air else 0.0)
	for lx in [l1, l2]:
		var x: float = lx
		draw_rect(Rect2(x - 15.0, leg_top, 30.0, leg_h), armor_d)
		draw_circle(Vector2(x, leg_top + 26.0), 13.0, steel)
		draw_rect(Rect2(x - 24.0, -14.0 - (22.0 if air else 0.0), 50.0, 14.0), steel_d)
	# pelvis + torso
	draw_rect(Rect2(-42, -92 + oy, 84, 22), steel_d)
	draw_colored_polygon(PackedVector2Array([Vector2(-44, -92 + oy), Vector2(44, -92 + oy), Vector2(58, -146 + oy), Vector2(-58, -146 + oy)]), armor)
	draw_rect(Rect2(-30, -128 + oy, 60, 10), steel)
	for i in 6:
		var sx := -36.0 + i * 14.0
		draw_colored_polygon(PackedVector2Array([Vector2(sx, -108 + oy), Vector2(sx + 7, -108 + oy), Vector2(sx + 2, -94 + oy), Vector2(sx - 5, -94 + oy)]), Color(0.95, 0.72, 0.1))
	var core := 0.55 + 0.45 * sin(walk_t * 0.5 + boss_timer * 6.0)
	draw_circle(Vector2(0, -112 + oy), 9.0, Color(amber, 0.55 + 0.4 * (1.0 if phase2 else core)))
	if phase2:
		draw_circle(Vector2(0, -110), 92.0, Color(1.0, 0.3, 0.1, 0.06 + 0.04 * sin(walk_t * 0.4)))
	# shoulders + rocket pods
	for sgn in [-1.0, 1.0]:
		var sd: float = sgn
		draw_circle(Vector2(sd * 54.0, -140 + oy), 24.0, steel)
		draw_circle(Vector2(sd * 54.0, -140 + oy), 24.0, armor_d, false, 3.0)
		var pod := Rect2(sd * 56.0 - 18.0, -192 + oy, 36, 42)
		draw_rect(pod, steel_d)
		draw_rect(pod, Color(0.08, 0.08, 0.1), false, 2.0)
		for k in 3:
			var tube := Vector2(pod.position.x + 9.0 + k * 9.0, pod.position.y + 8.0)
			var glow := 0.0
			if boss_state == "salvo_charge":
				glow = 0.5 + 0.5 * sin(boss_timer * 30.0)
			elif boss_state == "salvo" or muzzle_t > 0.0:
				glow = 1.0
			draw_circle(tube, 4.5, Color(0.06, 0.06, 0.08).lerp(Color(1.0, 0.45, 0.1), glow))
	# arms: the fist leads, raised for the slam
	var fist := Vector2(98, -96 + oy)
	if boss_state == "slam_charge":
		fist = Vector2(74, -212 + oy)
	draw_line(Vector2(54, -140 + oy), fist, armor_d, 16.0)
	draw_circle(fist, 19.0, steel)
	for k in 3:
		draw_circle(fist + Vector2(14.0, -9.0 + k * 9.0), 4.0, steel_d)
	draw_line(Vector2(-54, -140 + oy), Vector2(-88, -98 + oy), armor_d, 16.0)
	draw_circle(Vector2(-88, -98 + oy), 17.0, steel)
	# helmet collar + horns around the face
	draw_circle(Vector2(0, -152 + oy), 36.0, steel_d)
	draw_colored_polygon(PackedVector2Array([Vector2(-30, -178 + oy), Vector2(-52, -214 + oy), Vector2(-16, -190 + oy)]), steel)
	draw_colored_polygon(PackedVector2Array([Vector2(30, -178 + oy), Vector2(52, -214 + oy), Vector2(16, -190 + oy)]), steel)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if boss_state == "dash":
		for i in 4:
			var ly := -30.0 - i * 34.0
			draw_line(Vector2(-f * 70.0, ly), Vector2(-f * (150.0 + i * 20.0), ly), Color(1.0, 0.6, 0.3, 0.55), 4.0)


## Variant 3: Siege Overlord - slate-blue armored artillery crawler with brass plating, a long siege gun and mortar tubes.
func _draw_siege() -> void:
	var heat := _boss_heat()
	var hull := Color(0.26, 0.3, 0.42).lerp(Color(0.5, 0.22, 0.2), heat)
	var hull_d := Color(0.15, 0.17, 0.26)
	var hull_l := Color(0.42, 0.47, 0.6)
	var brass := Color(0.82, 0.62, 0.22)
	var iron := Color(0.09, 0.09, 0.11)
	# tracks + wheels + skirts
	draw_rect(Rect2(-126, -38, 252, 38), iron)
	for i in range(-3, 4):
		var c := Vector2(i * 36.0, -19)
		draw_circle(c, 15.0, Color(0.22, 0.23, 0.28))
		draw_line(c, c + Vector2.from_angle(walk_t * 2.0 + i) * 11.0, Color(0.5, 0.5, 0.58), 3.0)
	draw_rect(Rect2(-126, -48, 252, 12), hull_d)
	for rx in range(-114, 126, 28):
		draw_circle(Vector2(rx, -42), 2.4, brass)
	# hull with layered armor plates
	draw_rect(Rect2(-120, -96, 240, 50), hull)
	draw_rect(Rect2(-120, -96, 240, 7), hull_l)
	draw_colored_polygon(PackedVector2Array([Vector2(-120, -96), Vector2(-142, -66), Vector2(-120, -46)]), hull_d)
	for px in [-96.0, -30.0, 36.0, 92.0]:
		var plate := Rect2(px - 24.0, -86.0, 48.0, 34.0)
		draw_rect(plate, hull_l.darkened(0.12))
		draw_rect(plate, hull_d, false, 2.0)
		draw_circle(plate.position + Vector2(5, 5), 2.2, brass)
		draw_circle(plate.position + Vector2(43, 5), 2.2, brass)
		draw_circle(plate.position + Vector2(5, 29), 2.2, brass)
		draw_circle(plate.position + Vector2(43, 29), 2.2, brass)
	# ammo racks
	for i in 4:
		draw_rect(Rect2(66.0 + i * 14.0, -128, 10, 32), Color(0.35, 0.38, 0.45))
		draw_circle(Vector2(71.0 + i * 14.0, -128), 5.0, brass)
	# mortar tubes
	for tx in [28.0, 56.0]:
		var base := Vector2(tx, -96)
		var tip := Vector2(tx + 12.0, -164)
		draw_line(base, tip, hull_d, 15.0)
		draw_line(base, tip, hull_l, 7.0)
		draw_circle(tip, 9.0, iron)
		if muzzle_t > 0.0 and (boss_state == "barrage" or boss_state == "idle"):
			draw_circle(tip + Vector2(0, -6), 12.0, Color(1.0, 0.7, 0.2, 0.9))
	# armored cupola behind the commander
	draw_rect(Rect2(-52, -178, 104, 58), hull_d)
	draw_rect(Rect2(-52, -178, 104, 7), hull_l)
	draw_colored_polygon(PackedVector2Array([Vector2(-52, -178), Vector2(-66, -150), Vector2(-52, -120)]), hull)
	draw_colored_polygon(PackedVector2Array([Vector2(52, -178), Vector2(66, -150), Vector2(52, -120)]), hull)
	draw_circle(Vector2(0, -136), 40.0, iron)
	# siege cannon: pivots to follow the aim, kicks back when it fires
	var recoil := minf(muzzle_t / 0.2, 1.0) * 18.0
	var pivot := Vector2(-100, -108)
	draw_set_transform(pivot, aim_angle, Vector2.ONE)   # the barrel is drawn along +x, then rotated to the aim
	draw_circle(Vector2.ZERO, 24.0, hull_l)
	draw_circle(Vector2.ZERO, 24.0, hull_d, false, 3.0)
	draw_rect(Rect2(-recoil, -11, 150, 22), Color(0.14, 0.15, 0.18))
	draw_rect(Rect2(-recoil, -11, 150, 5), Color(0.3, 0.32, 0.38))
	draw_rect(Rect2(138 - recoil, -16, 24, 32), hull_d)
	draw_rect(Rect2(138 - recoil, -16, 24, 32), brass, false, 2.0)
	for bx in [36.0, 76.0, 112.0]:
		draw_rect(Rect2(bx - recoil, -13, 6, 26), brass)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if muzzle_t > 0.0 and (boss_state == "idle" or boss_state == "aim_charge" or boss_state == "siege_charge"):
		var tip2 := Vector2.from_angle(aim_angle) * 170.0 + pivot
		draw_circle(tip2, 16.0, Color(1.0, 0.7, 0.2, 0.9))
		draw_circle(tip2, 8.0, Color.WHITE)
	if hp < max_hp * 0.5:
		for i in 3:
			draw_circle(Vector2(20 + i * 24.0, -170 - fmod(walk_t * 8.0 + i * 13.0, 44.0)), 8.0 + i * 2.0, Color(0.15, 0.15, 0.15, 0.55))


## Ground markers: missile triangles (Warlord) and mortar landing circles (Warlord, Siege Overlord).
func _draw_boss_marks() -> void:
	for m in warn_marks:
		var lp := to_local(Vector2(m["x"], FLOOR_Y))
		var blink := 0.5 + 0.5 * sin(float(m["delay"]) * 30.0)
		if str(m.get("kind", "missile")) == "mortar":
			var ring := clampf(float(m["delay"]) / 1.4, 0.0, 1.0)
			draw_set_transform(lp, 0.0, Vector2(1.0, 0.3))
			draw_circle(Vector2.ZERO, 90.0, Color(1.0, 0.25, 0.1, 0.12 + 0.12 * blink))
			draw_arc(Vector2.ZERO, 90.0, 0.0, TAU, 36, Color(1.0, 0.3, 0.1, 0.55 + 0.4 * blink), 5.0)
			draw_arc(Vector2.ZERO, 22.0 + 68.0 * ring, 0.0, TAU, 36, Color(1.0, 0.9, 0.5, 0.9), 4.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_circle(lp + Vector2(0, -6), 3.0, Color.WHITE)
		else:
			draw_colored_polygon(PackedVector2Array([lp + Vector2(0, -34), lp + Vector2(-18, 0), lp + Vector2(18, 0)]), Color(1.0, 0.15, 0.1, 0.4 + 0.5 * blink))
			draw_rect(Rect2(lp.x - 2, lp.y - 26, 4, 14), Color.WHITE)
			draw_circle(lp + Vector2(0, -6), 2.5, Color.WHITE)


## Attack telegraphs: lasers, gun glows, aim lines, dash arrows, the leap landing circle and shockwave rings.
func _draw_boss_telegraphs() -> void:
	if boss_state.ends_with("_charge"):
		_draw_warning(Vector2(0, -body_h - 56.0))
	var pulse := 0.4 + 0.6 * (0.5 + 0.5 * sin(boss_timer * 30.0))
	var prog := 1.0 - boss_timer / maxf(boss_charge_total, 0.01)
	match boss_state:
		"laser_charge":
			draw_line(Vector2(-126, laser_y), Vector2(-1510, laser_y), Color(1.0, 0.15, 0.15, pulse), 2.0)
			draw_circle(Vector2(-126, laser_y), 10.0 * (1.3 - boss_timer / laser_charge_time) + 4.0, Color(1.0, 0.3, 0.2, 0.9))
		"laser_fire":
			draw_rect(Rect2(-1510, laser_y - 8, 1384, 16), Color(1.0, 0.1, 0.1, 0.7))
			draw_rect(Rect2(-1510, laser_y - 3, 1384, 6), Color(1.0, 0.95, 0.9))
			draw_circle(Vector2(-126, laser_y), 14.0, Color(1.0, 0.8, 0.7))
		"burst_charge":
			var mp := Vector2(-226, -56)
			draw_circle(mp, 8.0 + 14.0 * prog, Color(1.0, 0.4, 0.15, pulse))
			var pl := _player()
			if pl != null and not pl.dead:
				var dir := (pl.get_center() - to_global(mp)).normalized()
				draw_line(mp, mp + dir * 700.0, Color(1.0, 0.2, 0.1, 0.3 * pulse), 2.0)
		"dash_charge":
			var dx := float(facing)
			for i in 5:
				var x := dx * (90.0 + i * 70.0)
				var a := 0.3 + 0.55 * (0.5 + 0.5 * sin(boss_timer * 24.0 - i * 1.2))
				draw_colored_polygon(PackedVector2Array([Vector2(x + dx * 24.0, -18), Vector2(x - dx * 10.0, -3), Vector2(x - dx * 10.0, -33)]), Color(1.0, 0.2, 0.1, a))
		"leap_charge":
			var lp := to_local(Vector2(leap_x, FLOOR_Y))
			draw_set_transform(lp, 0.0, Vector2(1.0, 0.3))
			draw_circle(Vector2.ZERO, 210.0, Color(1.0, 0.25, 0.1, 0.08 + 0.1 * pulse))
			draw_arc(Vector2.ZERO, 210.0, 0.0, TAU, 48, Color(1.0, 0.3, 0.1, 0.5 + 0.4 * pulse), 5.0)
			draw_arc(Vector2.ZERO, 40.0 + 170.0 * (1.0 - prog), 0.0, TAU, 40, Color(1.0, 0.9, 0.5, 0.9), 4.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"slam_charge":
			draw_set_transform(Vector2(0, -4), 0.0, Vector2(1.0, 0.3))
			draw_arc(Vector2.ZERO, 170.0, 0.0, TAU, 40, Color(1.0, 0.3, 0.1, 0.35 + 0.5 * pulse), 5.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"aim_charge", "siege_charge":
			var mz := _siege_muzzle() - global_position
			draw_circle(mz, 10.0 + 16.0 * prog, Color(1.0, 0.35, 0.1, pulse))
			if boss_state == "siege_charge":
				draw_line(mz, mz + Vector2.from_angle(aim_angle) * 1500.0, Color(1.0, 0.15, 0.1, 0.25 + 0.55 * prog), 2.0 + 2.0 * prog)
			else:
				var half := (0.95 if phase2 else 0.7) * 0.5
				for k in [-1.0, 0.0, 1.0]:
					var edge: float = k
					draw_line(mz, mz + Vector2.from_angle(aim_angle + edge * half) * 1100.0, Color(1.0, 0.25, 0.1, 0.2 + 0.4 * prog), 2.0)
	if shock_t > 0.0:
		var k2 := 1.0 - shock_t / 0.5
		draw_set_transform(Vector2(0, -4), 0.0, Vector2(1.0, 0.28))
		draw_arc(Vector2.ZERO, shock_radius * k2, 0.0, TAU, 48, Color(1.0, 0.85, 0.4, shock_t / 0.5), 9.0)
		draw_arc(Vector2.ZERO, shock_radius * k2 * 0.7, 0.0, TAU, 40, Color(1.0, 0.5, 0.2, shock_t / 0.5 * 0.7), 6.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
