class_name Projectile
extends Area2D
## Bullets, HMG rounds, rockets, grenades and enemy ordnance. Create with:
##   var p := Projectile.new(); p.setup(Projectile.Kind.PISTOL, pos, dir); world.add_child(p)
## (GameLevel.spawn_projectile does this for you.)

enum Kind { PISTOL, HMG, ROCKET, GRENADE, ENEMY_BULLET, ENEMY_GRENADE, TURRET_SHELL, MISSILE, FLAME, MORTAR, BOSS_ROCKET, HEAVY_SHELL }

const GRENADE_GRAVITY := 1300.0

var kind: int = Kind.PISTOL
var velocity := Vector2.ZERO
var dir := Vector2.RIGHT
var damage := 1
var aoe_radius := 0.0
var aoe_damage := 0
var hostile := false
var life := 1.0
var life_max := 1.0
var fall_gravity := 0.0   # not "gravity": Area2D already has that property
var bounces := 0
var resting := false
var exploded := false
var consumed := false
var spin := 0.0
var smoke_t := 0.0


func setup(k: int, pos: Vector2, d: Vector2) -> void:
	kind = k
	position = pos
	dir = d.normalized() if d != Vector2.ZERO else Vector2.RIGHT
	match kind:
		Kind.PISTOL:
			velocity = dir * 900.0
			damage = 2
			life = 0.9
		Kind.HMG:
			dir = dir.rotated(randf_range(-0.09, 0.09))
			velocity = dir * 1000.0
			damage = 1
			life = 0.8
		Kind.ROCKET:
			velocity = dir * 420.0
			aoe_radius = 95.0
			aoe_damage = 9
			life = 2.2
		Kind.GRENADE:
			fall_gravity = GRENADE_GRAVITY
			aoe_radius = 110.0
			aoe_damage = 12
			life = 1.5
		Kind.ENEMY_BULLET:
			velocity = dir * 360.0
			damage = 1
			hostile = true
			life = 3.0
		Kind.ENEMY_GRENADE:
			fall_gravity = GRENADE_GRAVITY
			aoe_radius = 80.0
			aoe_damage = 2
			hostile = true
			life = 1.7
		Kind.TURRET_SHELL:
			velocity = dir * 320.0
			aoe_radius = 50.0
			aoe_damage = 2
			hostile = true
			life = 4.0
		Kind.MISSILE:
			dir = Vector2.DOWN
			velocity = Vector2(0, 520)
			aoe_radius = 85.0
			aoe_damage = 2
			hostile = true
			life = 3.0
		Kind.FLAME:   # Spicy Merienda fire breath: short-lived, passes through enemies
			velocity = dir.rotated(randf_range(-0.1, 0.1)) * 520.0
			damage = 1
			life = 0.42
		Kind.MORTAR:   # boss mortar: lobbed in an arc, explodes where it lands (the boss draws a ground marker first)
			fall_gravity = GRENADE_GRAVITY
			aoe_radius = 90.0
			aoe_damage = 2
			hostile = true
			life = 3.5
		Kind.BOSS_ROCKET:   # Shock Juggernaut salvo: starts slow, speeds up and steers gently towards the player
			velocity = dir * 260.0
			aoe_radius = 75.0
			aoe_damage = 2
			hostile = true
			life = 3.6
		Kind.HEAVY_SHELL:   # Siege Overlord main gun: big, fast, hits hard
			velocity = dir * 430.0
			aoe_radius = 105.0
			aoe_damage = 3
			hostile = true
			life = 3.0
	# difficulty scaling: player weapons hit harder on Easy, enemy shots fly slower / faster
	if not hostile:
		if damage > 0:
			damage = Global.scale_outgoing(damage)
		if aoe_damage > 0:
			aoe_damage = Global.scale_outgoing(aoe_damage)
	elif kind == Kind.ENEMY_BULLET or kind == Kind.TURRET_SHELL or kind == Kind.BOSS_ROCKET or kind == Kind.HEAVY_SHELL:
		velocity *= Global.diff_value("bullet_speed")
		life /= Global.diff_value("bullet_speed")
	life_max = life
	rotation = dir.angle()


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 | (2 if hostile else 4)   # world + (player | enemies)
	monitorable = false
	z_index = 5
	add_to_group("shots")
	if hostile:
		add_to_group("hostile_shots")
	var cs := CollisionShape2D.new()
	var sh := CircleShape2D.new()
	sh.radius = _radius()
	cs.shape = sh
	add_child(cs)
	body_entered.connect(_on_body_entered)
	if kind == Kind.GRENADE or kind == Kind.ENEMY_GRENADE:
		spin = randf_range(-9.0, 9.0)


func _radius() -> float:
	match kind:
		Kind.PISTOL, Kind.HMG, Kind.ENEMY_BULLET:
			return 4.0
		Kind.TURRET_SHELL, Kind.MISSILE, Kind.MORTAR, Kind.BOSS_ROCKET:
			return 8.0
		Kind.HEAVY_SHELL:
			return 12.0
		Kind.FLAME:
			return 9.0
	return 7.0


func _is_grenade() -> bool:
	return kind == Kind.GRENADE or kind == Kind.ENEMY_GRENADE


func _on_body_entered(body: Node) -> void:
	if consumed:
		return
	if kind == Kind.FLAME:
		_flame_touch(body)
		return
	if body.has_method("take_damage"):
		if aoe_radius > 0.0:
			explode()
		else:
			body.take_damage(damage, global_position)
			_impact()
		return
	if body.is_in_group("oneway"):
		return
	if _is_grenade():
		return   # grenades bounce (handled by ray cast in _step_grenade)
	if aoe_radius > 0.0:
		explode()
	else:
		_impact()


## Flames pass through enemies (each is hit at most every 0.18 s and set on fire) and die on solid walls.
func _flame_touch(body: Node) -> void:
	if body is Enemy:
		var foe := body as Enemy
		if foe.dying or foe.flame_cd > 0.0:
			return
		foe.flame_cd = 0.18
		foe.take_damage(damage, global_position)
		foe.ignite(2.0)
	elif not body.is_in_group("oneway") and not body.has_method("take_damage"):
		consumed = true
		queue_free()


func _impact() -> void:
	if consumed:
		return
	consumed = true
	if is_instance_valid(Global.level):
		make_sparks(Global.level.world, global_position, Color(1.0, 0.85, 0.4))
	queue_free()


func _physics_process(delta: float) -> void:
	if exploded or consumed:
		return
	life -= delta
	if life <= 0.0:
		if aoe_radius > 0.0:
			explode()
		else:
			queue_free()
		return
	if _is_grenade():
		_step_grenade(delta)
		if life < 0.6:
			modulate = Color(1.6, 0.7, 0.7) if int(life * 12.0) % 2 == 0 else Color.WHITE
	elif kind == Kind.ROCKET:
		velocity = velocity.move_toward(dir * 850.0, 900.0 * delta)
		position += velocity * delta
		smoke_t -= delta
		if smoke_t <= 0.0 and is_instance_valid(Global.level):
			smoke_t = 0.03
			make_smoke(Global.level.world, global_position - dir * 14.0)
	elif kind == Kind.MORTAR:
		velocity.y += fall_gravity * delta
		position += velocity * delta
		rotation = velocity.angle()
		_trail(delta, 0.05)
	elif kind == Kind.BOSS_ROCKET:
		_step_boss_rocket(delta)
	elif kind == Kind.FLAME:
		position += velocity * delta
		scale = Vector2.ONE * (0.6 + 1.7 * (1.0 - life / maxf(life_max, 0.01)))   # the puff grows as it flies
		if life < 0.15:
			modulate.a = life / 0.15
	else:
		position += velocity * delta
		if kind == Kind.HEAVY_SHELL:
			_trail(delta, 0.035)
	if position.y > 900.0 or position.y < -600.0:
		queue_free()


## Smoke puffs behind boss ordnance.
func _trail(delta: float, interval: float) -> void:
	smoke_t -= delta
	if smoke_t <= 0.0 and is_instance_valid(Global.level):
		smoke_t = interval
		make_smoke(Global.level.world, global_position - velocity.normalized() * 12.0)


## Accelerates, and for the first second steers (at a limited turn rate, so it can be dodged) towards the player.
func _step_boss_rocket(delta: float) -> void:
	var speed_now := minf(velocity.length() + 520.0 * delta, 640.0)
	var heading := velocity.angle()
	if life_max - life < 1.1 and is_instance_valid(Global.level) and is_instance_valid(Global.level.player) and not Global.level.player.dead:
		var want: float = (Global.level.player.get_center() - global_position).angle()
		heading += clampf(angle_difference(heading, want), -2.0 * delta, 2.0 * delta)
	velocity = Vector2.from_angle(heading) * speed_now
	position += velocity * delta
	rotation = heading
	_trail(delta, 0.03)


func _step_grenade(delta: float) -> void:
	if resting:
		return
	velocity.y += fall_gravity * delta
	var from := global_position
	var to := from + velocity * delta
	var q := PhysicsRayQueryParameters2D.create(from, to, 1)
	var hit := get_world_2d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var col = hit.collider
		var ignore: bool = col != null and col.is_in_group("oneway") and velocity.y < 0.0
		if not ignore:
			var n: Vector2 = hit.normal
			velocity = velocity.bounce(n) * 0.5
			global_position = hit.position + n * 3.0
			bounces += 1
			spin = randf_range(-8.0, 8.0)
			if bounces >= 4 or (velocity.length() < 90.0 and n.y < -0.5):
				resting = true
				velocity = Vector2.ZERO
			return
	global_position = to
	rotation += spin * delta


func explode() -> void:
	if exploded:
		return
	exploded = true
	consumed = true
	var group := "player" if hostile else "enemies"
	for t in get_tree().get_nodes_in_group(group):
		if not is_instance_valid(t) or not t.has_method("get_hit_rect"):
			continue
		var r: Rect2 = t.get_hit_rect()
		var cp := Vector2(clampf(global_position.x, r.position.x, r.end.x), clampf(global_position.y, r.position.y, r.end.y))
		var d := cp.distance_to(global_position)
		if d <= aoe_radius:
			var dmg := int(round(aoe_damage * (1.0 - 0.5 * d / aoe_radius)))
			t.take_damage(maxi(dmg, 1), global_position)
	if is_instance_valid(Global.level):
		make_explosion(Global.level.world, global_position, aoe_radius)
	Global.shake(aoe_radius * 0.09)
	Global.play_sfx("explosion")
	queue_free()


func _draw() -> void:
	match kind:
		Kind.FLAME:
			var fl := sin(life * 60.0 + float(int(get_instance_id()) % 7)) * 2.0   # flicker
			draw_circle(Vector2.ZERO, 12.0, Color(0.9, 0.12, 0.03, 0.30))         # red-orange haze
			draw_colored_polygon(PackedVector2Array([Vector2(-8, -8), Vector2(10 + fl, -3), Vector2(19 + fl, 0), Vector2(10 + fl, 3), Vector2(-8, 8)]), Color(1.0, 0.3, 0.05, 0.7))
			draw_circle(Vector2(-2, 0), 8.0, Color(1.0, 0.55, 0.1, 0.85))          # orange body
			draw_circle(Vector2(-3, 0), 4.5, Color(1.0, 0.95, 0.45, 0.95))         # yellow core
			draw_circle(Vector2(7, -7 + fl), 1.8, Color(1.0, 0.7, 0.2))            # sparks
			draw_circle(Vector2(3, 8 - fl), 1.5, Color(1.0, 0.8, 0.3))
		Kind.PISTOL:
			draw_line(Vector2(-14, 0), Vector2(4, 0), Color(1.0, 0.95, 0.5), 3.0)
			draw_circle(Vector2(4, 0), 2.5, Color.WHITE)
		Kind.HMG:
			draw_line(Vector2(-11, 0), Vector2(3, 0), Color(1.0, 0.7, 0.2), 2.5)
			draw_circle(Vector2(3, 0), 2.0, Color(1.0, 1.0, 0.8))
		Kind.ROCKET:
			draw_colored_polygon(PackedVector2Array([Vector2(-14, -3), Vector2(-26, 0), Vector2(-14, 3)]), Color(1.0, 0.6, 0.1))
			draw_rect(Rect2(-14, -4, 22, 8), Color(0.62, 0.62, 0.68))
			draw_colored_polygon(PackedVector2Array([Vector2(8, -4), Vector2(16, 0), Vector2(8, 4)]), Color(0.85, 0.2, 0.15))
			draw_rect(Rect2(-14, -7, 5, 3), Color(0.4, 0.4, 0.45))
			draw_rect(Rect2(-14, 4, 5, 3), Color(0.4, 0.4, 0.45))
		Kind.GRENADE:
			draw_circle(Vector2.ZERO, 6.5, Color(0.2, 0.45, 0.2))
			draw_rect(Rect2(-2, -10, 4, 5), Color(0.7, 0.7, 0.7))
		Kind.ENEMY_GRENADE:
			draw_circle(Vector2.ZERO, 6.5, Color(0.55, 0.25, 0.15))
			draw_rect(Rect2(-2, -10, 4, 5), Color(0.7, 0.7, 0.7))
		Kind.ENEMY_BULLET:
			draw_circle(Vector2.ZERO, 4.5, Color(1.0, 0.3, 0.3))
			draw_circle(Vector2.ZERO, 2.0, Color.WHITE)
		Kind.TURRET_SHELL:
			draw_circle(Vector2.ZERO, 10.0, Color(1.0, 0.5, 0.1, 0.4))
			draw_circle(Vector2.ZERO, 7.0, Color(1.0, 0.6, 0.15))
			draw_circle(Vector2.ZERO, 3.5, Color(1.0, 1.0, 0.7))
		Kind.MORTAR:
			draw_circle(Vector2.ZERO, 11.0, Color(1.0, 0.5, 0.1, 0.25))
			draw_colored_polygon(PackedVector2Array([Vector2(-9, -6), Vector2(-17, -9), Vector2(-17, 9), Vector2(-9, 6)]), Color(0.3, 0.32, 0.36))
			draw_rect(Rect2(-9, -6, 14, 12), Color(0.34, 0.36, 0.4))
			draw_circle(Vector2(5, 0), 6.0, Color(0.34, 0.36, 0.4))
			draw_rect(Rect2(-2, -6, 3, 12), Color(1.0, 0.7, 0.2))
			draw_circle(Vector2(9, 0), 2.5, Color(1.0, 0.4, 0.15))
		Kind.BOSS_ROCKET:
			draw_colored_polygon(PackedVector2Array([Vector2(-14, -4), Vector2(-32, 0), Vector2(-14, 4)]), Color(1.0, 0.7, 0.15))
			draw_colored_polygon(PackedVector2Array([Vector2(-14, -3), Vector2(-24, 0), Vector2(-14, 3)]), Color(1.0, 0.95, 0.6))
			draw_rect(Rect2(-14, -5, 26, 10), Color(0.9, 0.38, 0.08))
			draw_rect(Rect2(-4, -5, 4, 10), Color(0.15, 0.12, 0.1))
			draw_colored_polygon(PackedVector2Array([Vector2(12, -5), Vector2(22, 0), Vector2(12, 5)]), Color(0.95, 0.9, 0.85))
			draw_rect(Rect2(-14, -9, 6, 4), Color(0.45, 0.15, 0.05))
			draw_rect(Rect2(-14, 5, 6, 4), Color(0.45, 0.15, 0.05))
		Kind.HEAVY_SHELL:
			draw_colored_polygon(PackedVector2Array([Vector2(-12, -9), Vector2(-46, 0), Vector2(-12, 9)]), Color(1.0, 0.45, 0.1, 0.55))
			draw_circle(Vector2.ZERO, 17.0, Color(1.0, 0.4, 0.1, 0.3))
			draw_circle(Vector2.ZERO, 12.0, Color(0.95, 0.5, 0.12))
			draw_circle(Vector2.ZERO, 7.5, Color(1.0, 0.85, 0.4))
			draw_circle(Vector2.ZERO, 3.5, Color.WHITE)
		Kind.MISSILE:
			draw_colored_polygon(PackedVector2Array([Vector2(-14, -4), Vector2(-30, 0), Vector2(-14, 4)]), Color(1.0, 0.6, 0.1))
			draw_rect(Rect2(-14, -5, 26, 10), Color(0.8, 0.15, 0.15))
			draw_colored_polygon(PackedVector2Array([Vector2(12, -5), Vector2(22, 0), Vector2(12, 5)]), Color(0.95, 0.9, 0.9))
			draw_rect(Rect2(-14, -9, 6, 4), Color(0.5, 0.1, 0.1))
			draw_rect(Rect2(-14, 5, 6, 4), Color(0.5, 0.1, 0.1))


# ---------------------------------------------------------------- effects (static so anyone can call them)

static func make_explosion(parent: Node, pos: Vector2, radius: float) -> void:
	if not is_instance_valid(parent):
		return
	var fire := CPUParticles2D.new()
	fire.position = pos
	fire.z_index = 20
	fire.one_shot = true
	fire.amount = int(clampf(radius * 0.5, 14.0, 60.0))
	fire.lifetime = 0.6
	fire.explosiveness = 1.0
	fire.direction = Vector2(0, -1)
	fire.spread = 180.0
	fire.initial_velocity_min = radius * 0.8
	fire.initial_velocity_max = radius * 3.0
	fire.gravity = Vector2(0, 260)
	fire.scale_amount_min = maxf(radius * 0.08, 3.0)
	fire.scale_amount_max = maxf(radius * 0.22, 6.0)
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	fire.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 1.0, 0.7))
	grad.set_color(1, Color(0.25, 0.1, 0.05, 0.0))
	grad.add_point(0.3, Color(1.0, 0.55, 0.1))
	fire.color_ramp = grad
	parent.add_child(fire)
	fire.emitting = true
	fire.finished.connect(fire.queue_free)

	# bright flash disc
	var flash := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 20:
		pts.append(Vector2.from_angle(TAU * i / 20.0) * radius * 0.7)
	flash.polygon = pts
	flash.position = pos
	flash.color = Color(1.0, 0.95, 0.7, 0.9)
	flash.z_index = 19
	parent.add_child(flash)
	var tw := flash.create_tween()
	tw.tween_property(flash, "scale", Vector2(1.6, 1.6), 0.2)
	tw.parallel().tween_property(flash, "modulate:a", 0.0, 0.2)
	tw.tween_callback(flash.queue_free)


static func make_sparks(parent: Node, pos: Vector2, color: Color) -> void:
	if not is_instance_valid(parent):
		return
	var p := CPUParticles2D.new()
	p.position = pos
	p.z_index = 20
	p.one_shot = true
	p.amount = 6
	p.lifetime = 0.25
	p.explosiveness = 1.0
	p.spread = 180.0
	p.initial_velocity_min = 80.0
	p.initial_velocity_max = 180.0
	p.gravity = Vector2(0, 400)
	p.scale_amount_min = 2.0
	p.scale_amount_max = 3.5
	p.color = color
	parent.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


static func make_smoke(parent: Node, pos: Vector2) -> void:
	if not is_instance_valid(parent):
		return
	var p := CPUParticles2D.new()
	p.position = pos
	p.z_index = 4
	p.one_shot = true
	p.amount = 2
	p.lifetime = 0.5
	p.explosiveness = 1.0
	p.spread = 30.0
	p.initial_velocity_min = 5.0
	p.initial_velocity_max = 25.0
	p.gravity = Vector2(0, -30)
	p.scale_amount_min = 3.0
	p.scale_amount_max = 6.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	p.color = Color(0.75, 0.75, 0.75, 0.6)
	parent.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
