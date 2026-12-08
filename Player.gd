class_name Player
extends CharacterBody2D
## The hero. Origin is at the feet. Body is drawn with _draw(); the head is a Sprite2D
## pinned to the neck anchor (custom face from Global).

signal died
signal damaged

const SPEED := 235.0
const JUMP_V := -770.0               # apex about 156 px: enough for the 135 px catwalks
const GRAVITY := 1900.0
const MAX_HP := 8                   # Normal difficulty base; the live value is max_hp
const K := 1.65                     # overall character scale (body, hitbox, head, muzzle)
const BUFF_TIME := {"fishball": 10.0, "kikiam": 10.0, "spicy": 8.0}   # Emergency Merienda buff seconds
const ARM_L := 9.5                  # upper arm and forearm length, unscaled
const BODY_W := 20.0 * K
const STAND_H := 62.0 * K
const CROUCH_H := 46.0 * K
const HEAD_PX := 34.0 * K           # a touch larger than the body ratio so the face reads well
const EDGE_MARGIN := 11.0 * K       # how close to the screen edge the hero can walk
const POPUP_Y := -(STAND_H + 20.0)  # pickup text appears just above the head

var facing := 1
var aim_dir := Vector2.RIGHT
var crouching := false
var max_hp := MAX_HP
var hp := MAX_HP
var invuln := 0.0
var fire_cd := 0.0
var muzzle_t := 0.0
var recoil := 0.0
var walk_t := 0.0
var dead := false
var coyote := 0.0
var jump_buffer := 0.0

var _shape: RectangleShape2D
var _col: CollisionShape2D
var _head: Sprite2D
var _hurt_tw: Tween
var _death_tw: Tween
var buffs := {"fishball": 0.0, "kikiam": 0.0, "spicy": 0.0}   # seconds left per Merienda buff
var breath_t := 0.0
var _aura_t := 0.0
var _arms: Node2D                  # arms + weapon layer, drawn above the face sprite

# weapon drawing frame: origin at the shoulder, u along the barrel, n towards the underside
var _g_origin := Vector2.ZERO
var _g_u := Vector2.RIGHT
var _g_n := Vector2.DOWN


func _ready() -> void:
	add_to_group("player")
	max_hp = Global.player_max_hp()
	hp = max_hp
	collision_layer = 2
	collision_mask = 1
	z_index = 2
	_shape = RectangleShape2D.new()
	_shape.size = Vector2(BODY_W, STAND_H)
	_col = CollisionShape2D.new()
	_col.shape = _shape
	_col.position = Vector2(0, -STAND_H * 0.5)
	add_child(_col)
	_head = Sprite2D.new()
	_head.texture = Global.get_face("hero")
	_head.scale = Vector2.ONE * (HEAD_PX / float(Global.FACE_SIZE))
	_head.position = Vector2(0, -46.0 * K)
	_head.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # smooth even in pixel-art projects
	add_child(_head)
	_arms = Node2D.new()     # added after the head, so the gun is never hidden behind the face
	_arms.draw.connect(_draw_arms)
	add_child(_arms)


func _physics_process(delta: float) -> void:
	if dead:
		return
	invuln = maxf(0.0, invuln - delta)
	fire_cd -= delta
	_aura_t += delta
	breath_t = maxf(0.0, breath_t - delta)
	for key in buffs:
		if buffs[key] > 0.0:
			buffs[key] = maxf(0.0, buffs[key] - delta)
	muzzle_t = maxf(0.0, muzzle_t - delta)
	recoil = maxf(0.0, recoil - delta * 8.0)
	visible = invuln <= 0.0 or int(invuln * 18.0) % 2 == 0

	var on_floor := is_on_floor()
	if on_floor:
		coyote = 0.1
	else:
		coyote -= delta
	jump_buffer -= delta

	var dir := Input.get_axis("ui_left", "ui_right")
	var up := Input.is_action_pressed("ui_up")
	var down := Input.is_action_pressed("ui_down")

	var want_crouch := on_floor and down and not up
	if want_crouch != crouching:
		_set_crouch(want_crouch)
	if dir != 0.0:
		facing = 1 if dir > 0.0 else -1

	var speed_mult := 1.2 if buffs["fishball"] > 0.0 else 1.0   # Fishball Rush
	var target_vx := 0.0 if crouching else dir * SPEED * speed_mult
	var accel := 3200.0 if on_floor else 1800.0
	velocity.x = move_toward(velocity.x, target_vx, accel * delta)
	if not on_floor:
		velocity.y += GRAVITY * delta

	if Input.is_action_just_pressed("jump"):
		jump_buffer = 0.1
	if jump_buffer > 0.0 and coyote > 0.0:
		velocity.y = JUMP_V
		jump_buffer = 0.0
		coyote = 0.0
		Global.play_sfx("jump")
	if Input.is_action_just_released("jump") and velocity.y < -250.0:
		velocity.y *= 0.5

	# 8-way aim
	if up:
		aim_dir = Vector2(dir, -1.0).normalized() if dir != 0.0 else Vector2.UP
	elif down and not on_floor:
		aim_dir = Vector2(dir, 1.0).normalized() if dir != 0.0 else Vector2.DOWN
	else:
		aim_dir = Vector2(facing, 0.0)

	if Input.is_action_pressed("shoot") and fire_cd <= 0.0:
		_fire()
	if Input.is_action_just_pressed("grenade"):
		_throw_grenade()
	if Input.is_action_just_pressed("switch_weapon"):
		_switch_weapon()

	move_and_slide()

	if is_instance_valid(Global.level):
		position.x = clampf(position.x, Global.level.camera_left() + EDGE_MARGIN, Global.level.camera_right() - EDGE_MARGIN)

	if on_floor:
		walk_t += absf(velocity.x) * delta * 0.07
	_update_head(delta)
	queue_redraw()
	_arms.queue_redraw()


func _set_crouch(c: bool) -> void:
	crouching = c
	var h := CROUCH_H if c else STAND_H
	_shape.size = Vector2(BODY_W, h)
	_col.position = Vector2(0, -h * 0.5)


func _update_head(delta: float) -> void:
	var neck := Vector2(0, -32.0 * K) if crouching else Vector2(0, -46.0 * K)
	if is_on_floor() and absf(velocity.x) > 20.0 and not crouching:
		neck.y += sin(walk_t * 2.0) * 1.5 * K
	neck.x -= facing * 4.0 * K * recoil
	_head.position = neck
	_head.flip_h = facing < 0
	var target := clampf(velocity.y / 1800.0, -0.35, 0.35) * facing - recoil * 0.15 * facing
	_head.rotation = lerp_angle(_head.rotation, target, minf(1.0, 12.0 * delta))


# ---------------------------------------------------------------- weapons

func _shoulder() -> Vector2:
	if crouching:
		return Vector2(2, -20)
	return Vector2(2, -32)


## Barrel length past the 10 px offset used by muzzle_pos(); the drawn muzzle sits exactly there.
func _gun_len() -> float:
	if Global.current_weapon == Global.W_HMG:
		return 28.0
	if Global.current_weapon == Global.W_ROCKET:
		return 37.0
	return 20.0


func muzzle_pos() -> Vector2:
	var sh := _shoulder()
	return global_position + (Vector2(sh.x * facing, sh.y) + aim_dir * (_gun_len() + 10.0)) * K


func _fire() -> void:
	if not is_instance_valid(Global.level):
		return
	if buffs["spicy"] > 0.0:
		_breathe_fire()
		return
	var w := Global.current_weapon
	var pos := muzzle_pos()
	if w == Global.W_HMG:
		fire_cd = 0.075
		Global.level.spawn_projectile(Projectile.Kind.HMG, pos, aim_dir)
		Global.use_ammo()
		Global.play_sfx("hmg")
	elif w == Global.W_ROCKET:
		fire_cd = 0.55
		Global.level.spawn_projectile(Projectile.Kind.ROCKET, pos, aim_dir)
		Global.use_ammo()
		Global.play_sfx("rocket")
		Global.shake(3.0)
	else:
		fire_cd = 0.26
		Global.level.spawn_projectile(Projectile.Kind.PISTOL, pos, aim_dir)
		Global.play_sfx("shoot")
	if buffs["fishball"] > 0.0:
		fire_cd *= 0.7   # Fishball Rush: faster trigger finger
	muzzle_t = 0.06
	recoil = 1.0


## Spicy Merienda: hold SHOOT to breathe fire straight from the mouth (no ammo used, gun not involved).
func _breathe_fire() -> void:
	fire_cd = 0.08
	var mouth := global_position + _mouth_local()
	Global.level.spawn_projectile(Projectile.Kind.FLAME, mouth, aim_dir)
	breath_t = 0.14
	Global.play_sfx("flame")


## Mouth position in the player's local space: lower face, follows crouch, facing and recoil.
func _mouth_local() -> Vector2:
	return _head.position + Vector2(facing * 4.0, HEAD_PX * 0.3)


func _switch_weapon() -> void:
	if not Global.switch_weapon():
		Global.popup("NO SECOND WEAPON", global_position + Vector2(0, POPUP_Y), Color(0.8, 0.8, 0.85))
		return
	fire_cd = maxf(fire_cd, 0.15)
	muzzle_t = 0.0
	recoil = 0.5
	Global.play_sfx("swap")
	Global.popup(Global.weapon_name(Global.current_weapon), global_position + Vector2(0, POPUP_Y), Color(0.7, 0.9, 1.0))


func _throw_grenade() -> void:
	if Global.grenades <= 0 or not is_instance_valid(Global.level):
		return
	Global.grenades -= 1
	var origin := global_position + Vector2(facing * 8.0, -26.0 if crouching else -40.0) * K
	var p = Global.level.spawn_projectile(Projectile.Kind.GRENADE, origin, aim_dir)
	var v := Vector2(facing * 400.0 + velocity.x * 0.4, -420.0)
	if aim_dir.y < -0.9:
		v = Vector2(facing * 80.0 + velocity.x * 0.3, -720.0)
	p.velocity = v
	Global.play_sfx("throw")
	recoil = 0.6


## Restores a share of max HP (at least `minimum`). Returns the HP actually gained.
func heal(fraction: float, minimum: int) -> int:
	var amount := maxi(minimum, ceili(max_hp * fraction))
	var before := hp
	hp = mini(max_hp, hp + amount)
	return hp - before


## Endless mode: clearing a stage permanently raises max HP and restores most of it.
func grow_max_hp(amount: int) -> void:
	max_hp += amount
	Global.run_hp_bonus += amount
	hp = mini(max_hp, hp + ceili(max_hp * Global.STAGE_CLEAR_HEAL))
	Global.popup("MAX HP +%d" % amount, global_position + Vector2(0, POPUP_Y - 24.0), Color(0.5, 1.0, 0.6))


func _start_buff(key: String) -> void:
	buffs[key] = float(BUFF_TIME[key])


func pickup(kind: String) -> void:
	var at := global_position + Vector2(0, POPUP_Y)
	var food := true
	if kind == "hmg":
		food = false
		Global.give_weapon(Global.W_HMG, 150)
		Global.popup("HEAVY MACHINE GUN!", at, Color(1.0, 0.9, 0.3))
	elif kind == "rocket":
		food = false
		Global.give_weapon(Global.W_ROCKET, 20)
		Global.popup("ROCKET LAUNCHER!", at, Color(1.0, 0.5, 0.3))
	elif kind == "grenade":
		food = false
		Global.grenades += 6
		Global.popup("+6 GRENADES", at, Color(0.5, 1.0, 0.5))
	elif kind == "kwekkwek":
		Global.popup("KWEK-KWEK!  +%d HP" % heal(0.4, 3), at, Color(1.0, 0.7, 0.2))
	elif kind == "fishball":
		Global.popup("FISHBALL RUSH!  +%d HP" % heal(0.2, 2), at, Color(1.0, 0.92, 0.4))
		_start_buff("fishball")
	elif kind == "kikiam":
		Global.popup("KIKIAM SHIELD!  +%d HP" % heal(0.2, 2), at, Color(0.95, 0.72, 0.45))
		_start_buff("kikiam")
	elif kind == "spicy":
		Global.popup("FIRE BREATH!  +%d HP" % heal(0.12, 1), at, Color(1.0, 0.5, 0.2))
		_start_buff("spicy")
	elif kind == "health":   # legacy name, treated like a small snack
		hp = mini(max_hp, hp + int(Global.diff_value("heal")))
		Global.popup("+HP", at, Color(1.0, 0.6, 0.6))
	Global.play_sfx("buff" if food else "pickup")


# ---------------------------------------------------------------- damage

func get_hit_rect() -> Rect2:
	var h := CROUCH_H if crouching else STAND_H
	return Rect2(global_position + Vector2(-BODY_W * 0.5, -h), Vector2(BODY_W, h))


func get_center() -> Vector2:
	var h := CROUCH_H if crouching else STAND_H
	return global_position + Vector2(0, -h * 0.5)


func take_damage(amount: int, _from_pos: Vector2 = Vector2.ZERO) -> void:
	if dead or invuln > 0.0:
		return
	if is_instance_valid(Global.level) and Global.level.get("boss_down") == true:
		return   # the mission is already won while the boss is blowing up
	var taken := Global.scale_incoming(amount)
	if buffs["kikiam"] > 0.0:
		taken = floori(taken * 0.5)   # Kikiam Shield halves damage; weak hits are blocked completely
		if taken <= 0:
			invuln = 0.25
			Global.play_sfx("hit")
			Global.popup("BLOCKED!", global_position + Vector2(0, POPUP_Y), Color(0.5, 1.0, 0.9))
			return
	hp -= taken
	invuln = Global.diff_value("invuln")
	damaged.emit()
	Global.play_sfx("hurt")
	Global.shake(6.0)
	if _hurt_tw != null and _hurt_tw.is_valid():
		_hurt_tw.kill()
	modulate = Color(2.5, 1.2, 1.2)
	_hurt_tw = create_tween()
	_hurt_tw.tween_property(self, "modulate", Color.WHITE, 0.2)
	if hp <= 0:
		_die()


func _die() -> void:
	dead = true
	hp = 0
	visible = true
	_col.set_deferred("disabled", true)
	Global.play_sfx("explosion")
	Global.explosion(global_position + Vector2(0, -30.0 * K), 40.0)
	if _hurt_tw != null and _hurt_tw.is_valid():
		_hurt_tw.kill()   # otherwise it fights the fade-out below
	if _death_tw != null and _death_tw.is_valid():
		_death_tw.kill()
	_death_tw = create_tween()
	_death_tw.tween_property(self, "modulate:a", 0.0, 0.6)
	_death_tw.tween_callback(_hide_after_death)
	died.emit()


func _hide_after_death() -> void:
	if dead:
		visible = false


func respawn(pos: Vector2) -> void:
	if _death_tw != null and _death_tw.is_valid():
		_death_tw.kill()   # a late fade-out must not hide the respawned hero
	if _hurt_tw != null and _hurt_tw.is_valid():
		_hurt_tw.kill()
	dead = false
	hp = max_hp
	invuln = Global.diff_value("respawn_invuln")
	position = pos
	velocity = Vector2.ZERO
	coyote = 0.0
	jump_buffer = 0.0
	fire_cd = 0.0
	recoil = 0.0
	for key in buffs:
		buffs[key] = 0.0
	modulate = Color.WHITE
	visible = true
	_set_crouch(false)
	_col.set_deferred("disabled", false)


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	var f := float(facing)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(f * K, K))
	var air := not is_on_floor()
	var moving := absf(velocity.x) > 10.0 and not air
	var swing := sin(walk_t) * 6.0 if moving else 0.0
	var pants := Color(0.7, 0.62, 0.4)
	var boot := Color(0.35, 0.2, 0.12)
	var top := Color(0.2, 0.45, 0.9)
	var belt := Color(0.15, 0.12, 0.1)

	if crouching:
		draw_rect(Rect2(-13, -13, 26, 13), pants)
		draw_rect(Rect2(-15, -6, 11, 6), boot)
		draw_rect(Rect2(4, -6, 11, 6), boot)
		draw_rect(Rect2(-10, -26, 20, 15), top)
		draw_rect(Rect2(-10, -14, 20, 3), belt)
	elif air:
		draw_rect(Rect2(-10, -19, 7, 14), pants)
		draw_rect(Rect2(3, -16, 7, 11), pants)
		draw_rect(Rect2(-11, -7, 9, 5), boot)
		draw_rect(Rect2(3, -6, 9, 5), boot)
		draw_rect(Rect2(-10, -36, 20, 19), top)
		draw_rect(Rect2(-10, -21, 20, 3), belt)
	else:
		var c1 := -4.0 + swing
		var c2 := 4.0 - swing
		draw_rect(Rect2(c1 - 3.5, -18, 7, 18), pants)
		draw_rect(Rect2(c2 - 3.5, -18, 7, 18), pants)
		draw_rect(Rect2(c1 - 4.5, -5, 9, 5), boot)
		draw_rect(Rect2(c2 - 4.5, -5, 9, 5), boot)
		draw_rect(Rect2(-10, -36, 20, 19), top)
		draw_rect(Rect2(-10, -21, 20, 3), belt)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Called by the arms layer: both arms and the weapon, drawn in a frame that follows the aim direction.
func _draw_arms() -> void:
	var f := float(facing)
	_arms.draw_set_transform(Vector2.ZERO, 0.0, Vector2(f * K, K))
	var skin := Global.face_skin("hero")   # matches the Modular Face skin tone
	var top := Color(0.2, 0.45, 0.9)
	var shoulder := _shoulder()
	var aim_local := Vector2(aim_dir.x * f, aim_dir.y)
	var gl := _gun_len()
	_g_u = aim_local.normalized()
	_g_n = Vector2(-_g_u.y, _g_u.x)
	_g_origin = shoulder - _g_u * recoil * 2.5
	var far_skin := skin.darkened(0.2)
	if Global.current_weapon == Global.W_ROCKET:
		_draw_rocket()
		_draw_arm(shoulder, _gp(15.5, 7.0), top.darkened(0.25), far_skin)   # support hand
		_draw_arm(shoulder, _gp(7.0, 8.0), top, skin)                       # rear hand on the grip
	elif Global.current_weapon == Global.W_HMG:
		_draw_hmg()
		_draw_arm(shoulder, _gp(17.0, 4.5), top.darkened(0.25), far_skin)   # cradling the shroud
		_draw_arm(shoulder, _gp(5.0, 8.0), top, skin)                       # trigger grip
	else:
		_draw_pistol()
		_draw_arm(shoulder, _gp(15.5, 8.0), top.darkened(0.25), far_skin)   # support hand under the grip
		_draw_arm(shoulder, _gp(14.0, 6.5), top, skin)                      # shooting hand
	var tip := shoulder + _g_u * (10.0 + gl)
	if muzzle_t > 0.0:
		_arms.draw_circle(tip, 8.0, Color(1.0, 0.8, 0.2, 0.9))
		_arms.draw_circle(tip, 4.0, Color.WHITE)
		_arms.draw_line(tip, tip + aim_local * 16.0, Color(1.0, 0.9, 0.4), 3.0)
	_arms.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_mouth_fire()
	_draw_buff_aura()


## Layered fire stream leaving the mouth along the aim direction (drawn above the face).
func _draw_mouth_fire() -> void:
	if breath_t <= 0.0:
		return
	var mouth := _mouth_local()
	var d := aim_dir.normalized()
	var side := Vector2(-d.y, d.x)
	var t := _aura_t * 30.0
	_arms.draw_circle(mouth, 9.0, Color(1.0, 0.35, 0.05, 0.35))        # glow at the lips
	_arms.draw_circle(mouth, 5.0, Color(1.0, 0.9, 0.4, 0.9))
	for j in 3:                                                         # red-orange tongues
		var off := float(j - 1)
		var base := mouth + d * 10.0
		var tip := mouth + d * (60.0 + 18.0 * sin(t * 1.3 + j * 2.0)) + side * (off * 16.0 + sin(t + j) * 5.0)
		_arms.draw_colored_polygon(PackedVector2Array([base + side * 5.0, tip, base - side * 5.0]), Color(1.0, 0.3, 0.05, 0.65))
	for i in 8:                                                         # billowing body: red, orange, yellow core
		var k := float(i) / 7.0
		var c := mouth + d * (8.0 + k * 78.0) + side * sin(t + i * 1.9) * k * 7.0
		var r := 5.0 + k * 15.0
		var fade := 1.0 - k * 0.55
		_arms.draw_circle(c, r, Color(0.9, 0.12, 0.03, 0.34 * fade))
		_arms.draw_circle(c, r * 0.72, Color(1.0, 0.5, 0.08, 0.6 * fade))
		if k < 0.75:
			_arms.draw_circle(c, r * 0.4, Color(1.0, 0.93, 0.45, 0.9 * fade))
	for s in 6:                                                         # flying sparks
		var run := fmod(_aura_t * 260.0 + s * 41.0, 100.0)
		var sp := mouth + d * (14.0 + run) + side * sin(_aura_t * 14.0 + s * 2.3) * (4.0 + run * 0.12)
		_arms.draw_circle(sp, 2.2, Color(1.0, 0.75, 0.25, 1.0 - run / 110.0))


## Subtle glow around the hero while a Merienda buff runs (drawn in screen pixels, above everything).
func _draw_buff_aura() -> void:
	var body_h := CROUCH_H if crouching else STAND_H
	var centre := Vector2(0, -body_h * 0.5)
	var pulse := 0.5 + 0.5 * sin(_aura_t * 6.0)
	if buffs["kikiam"] > 0.0:
		var shield_r := 54.0 + pulse * 3.0
		_arms.draw_circle(centre, shield_r, Color(0.4, 1.0, 0.9, 0.1))
		_arms.draw_arc(centre, shield_r, 0.0, TAU, 40, Color(0.5, 1.0, 0.95, 0.55 + 0.2 * pulse), 3.0)
	if buffs["fishball"] > 0.0:
		for i in 3:
			var y := centre.y - 22.0 + i * 22.0
			var start := -facing * (30.0 + fmod(_aura_t * 120.0 + i * 17.0, 26.0))
			_arms.draw_line(Vector2(start, y), Vector2(start - facing * 22.0, y), Color(1.0, 0.9, 0.35, 0.6), 3.0)
	if buffs["spicy"] > 0.0:
		var head_top := -(32.0 if crouching else 46.0) * K - HEAD_PX * 0.5
		for i in 3:
			var ph := _aura_t * 9.0 + i * 2.1
			var flick := Vector2(sin(ph) * 6.0 - 20.0 + i * 20.0, head_top + cos(ph * 1.3) * 5.0)
			_arms.draw_circle(flick, 8.0 - i * 1.5, Color(1.0, 0.45, 0.08, 0.7))
			_arms.draw_circle(flick + Vector2(0, -2), 4.0, Color(1.0, 0.9, 0.4, 0.85))
		_arms.draw_arc(centre, 50.0, 0.0, TAU, 40, Color(1.0, 0.35, 0.1, 0.3 + 0.25 * pulse), 2.5)


# ---------------------------------------------------------------- weapon art (weapon frame: a = along barrel, b = underside)

func _gp(a: float, b: float) -> Vector2:
	return _g_origin + _g_u * a + _g_n * b


func _gpoly(points: Array, col: Color, outline: bool = true) -> void:
	var packed := PackedVector2Array()
	for pt in points:
		packed.append(_gp(pt.x, pt.y))
	_arms.draw_colored_polygon(packed, col)
	if outline:
		packed.append(packed[0])
		_arms.draw_polyline(packed, Color(0.04, 0.04, 0.05), 1.1)


func _gq(a0: float, b0: float, a1: float, b1: float, col: Color, outline: bool = true) -> void:
	_gpoly([Vector2(a0, b0), Vector2(a1, b0), Vector2(a1, b1), Vector2(a0, b1)], col, outline)


func _gline(a0: float, b0: float, a1: float, b1: float, col: Color, width: float) -> void:
	_arms.draw_line(_gp(a0, b0), _gp(a1, b1), col, width)


func _gdot(a: float, b: float, radius: float, col: Color) -> void:
	_arms.draw_circle(_gp(a, b), radius, col)


## Two-bone arm: the elbow bends towards the underside of the aim line, so the arm never detaches.
func _draw_arm(shoulder_pt: Vector2, hand_pt: Vector2, sleeve: Color, skin_col: Color) -> void:
	var span := hand_pt - shoulder_pt
	var axis := span.normalized() if span.length() > 0.01 else Vector2.RIGHT
	var dist := clampf(span.length(), 3.0, ARM_L * 1.96)
	var hand_end := shoulder_pt + axis * dist
	var half := dist * 0.5
	var bend := sqrt(maxf(ARM_L * ARM_L - half * half, 0.0))
	var elbow := shoulder_pt + axis * half + Vector2(-axis.y, axis.x) * bend
	_arms.draw_line(shoulder_pt, elbow, sleeve, 5.5)
	_arms.draw_line(elbow, hand_end, skin_col, 4.5)
	_arms.draw_circle(elbow, 2.5, skin_col)
	_arms.draw_circle(hand_end, 3.0, skin_col)


func _draw_pistol() -> void:
	var steel := Color(0.5, 0.52, 0.58)
	var dark := Color(0.12, 0.12, 0.14)
	_gpoly([Vector2(11.0, 2.0), Vector2(18.0, 2.0), Vector2(16.0, 10.5), Vector2(9.5, 9.5)], Color(0.22, 0.18, 0.15))   # angled grip
	for k in 3:
		_gline(11.5 - k * 0.5, 4.5 + k * 2.0, 16.5 - k * 0.5, 4.5 + k * 2.0, Color(0.1, 0.08, 0.07), 1.0)
	_arms.draw_polyline(PackedVector2Array([_gp(18.5, 2.5), _gp(20.0, 5.5), _gp(16.5, 6.0)]), dark, 1.3)   # trigger guard
	_gq(10.0, -3.5, 28.0, 2.0, steel)                      # slide
	_gq(10.0, -3.5, 28.0, -2.4, Color(0.82, 0.84, 0.9), false)   # bevel highlight
	_gq(18.0, -2.0, 23.0, -0.6, dark, false)               # ejection port
	for k in 3:
		_gline(11.5 + k * 1.5, -3.0, 11.5 + k * 1.5, 1.0, dark, 1.0)   # rear serrations
	_gq(28.0, -2.2, 30.0, 0.0, Color(0.2, 0.2, 0.23))      # short barrel
	_gq(26.8, -5.0, 28.2, -3.5, dark, false)               # front sight
	_gq(10.5, -5.0, 12.0, -3.5, dark, false)               # rear sight


func _draw_hmg() -> void:
	var gunmetal := Color(0.2, 0.21, 0.25)
	var wood := Color(0.5, 0.31, 0.16)
	var olive := Color(0.32, 0.36, 0.2)
	var dark := Color(0.1, 0.1, 0.12)
	var brass := Color(0.95, 0.75, 0.25)
	_gpoly([Vector2(-9.0, -1.5), Vector2(1.5, -3.0), Vector2(1.5, 4.5), Vector2(-8.0, 6.5)], wood)   # stock
	_gline(-7.0, 1.0, 0.5, 0.2, wood.darkened(0.4), 1.0)
	_gq(-10.0, -2.0, -8.6, 7.0, dark, false)                # butt plate
	_gq(1.0, -4.5, 15.0, 3.5, gunmetal)                     # receiver
	_gq(1.0, -4.5, 15.0, -3.4, Color(0.55, 0.57, 0.63), false)
	_gq(4.0, -7.0, 13.0, -4.5, olive)                       # feed cover
	_gq(8.0, -1.8, 13.0, 0.4, dark, false)                  # ejection slot
	_gpoly([Vector2(3.5, 3.5), Vector2(7.5, 3.5), Vector2(6.5, 11.5), Vector2(2.5, 11.0)], Color(0.15, 0.12, 0.1))   # pistol grip
	_arms.draw_polyline(PackedVector2Array([_gp(8.0, 3.8), _gp(9.5, 7.0), _gp(6.8, 7.5)]), dark, 1.2)   # trigger guard
	_gq(15.0, -3.2, 32.0, 1.6, Color(0.3, 0.31, 0.36))      # perforated barrel shroud
	_gq(15.0, -3.2, 32.0, -2.2, Color(0.6, 0.62, 0.68), false)
	for k in 6:
		_gdot(17.5 + k * 2.6, -0.5, 0.75, dark)
	_gq(32.0, -1.4, 36.0, 0.4, dark)                        # barrel
	_gq(35.0, -2.6, 38.0, 1.6, Color(0.14, 0.14, 0.17))     # muzzle brake
	_gq(30.5, -5.2, 31.9, -3.2, dark, false)                # front sight
	_gq(17.0, 1.4, 19.5, 6.5, dark, false)                  # foregrip post
	_gdot(11.5, 9.0, 5.8, dark)                             # drum magazine
	_gdot(11.5, 9.0, 4.6, olive)
	_gdot(11.5, 9.0, 1.8, Color(0.55, 0.57, 0.62))
	_gdot(10.0, 7.4, 1.2, Color(0.7, 0.75, 0.5))
	_gq(11.0, 3.4, 12.2, 5.2, brass, false)                 # ammo belt
	_gq(13.0, 3.4, 14.2, 5.2, brass, false)


func _draw_rocket() -> void:
	var olive := Color(0.32, 0.37, 0.2)
	var dark := Color(0.17, 0.17, 0.2)
	_gq(-12.0, -4.5, 34.0, 3.5, olive)                      # launch tube
	_gq(-12.0, -4.5, 34.0, -3.2, Color(0.52, 0.58, 0.34), false)
	_gq(-12.0, 2.2, 34.0, 3.5, olive.darkened(0.4), false)
	_gq(3.0, -4.5, 5.0, 3.5, dark, false)                   # bands
	_gq(21.0, -4.5, 23.0, 3.5, dark, false)
	_gq(27.0, -4.5, 29.0, 3.5, Color(0.85, 0.75, 0.2), false)
	_gpoly([Vector2(-12.0, -4.5), Vector2(-17.0, -7.5), Vector2(-17.0, 6.5), Vector2(-12.0, 3.5)], dark)   # rear bell
	_gpoly([Vector2(34.0, -4.5), Vector2(38.0, -6.5), Vector2(38.0, 5.5), Vector2(34.0, 3.5)], dark)       # front bell
	_gpoly([Vector2(38.0, -3.2), Vector2(47.0, -0.5), Vector2(38.0, 2.2)], Color(0.8, 0.15, 0.1))          # warhead tip
	_gq(14.0, -9.0, 24.0, -4.5, dark)                       # optical sight
	_gq(16.0, -5.6, 18.0, -4.4, dark, false)
	_gdot(24.4, -6.8, 1.9, Color(0.45, 0.9, 1.0))
	_gq(5.0, 3.5, 8.8, 9.5, dark)                           # rear grip
	_gq(14.5, 3.5, 17.0, 8.5, dark)                         # front grip
