extends CharacterBody2D
class_name BoardingPlayer
## Boss gemisi içindeki 2D side-scroller karakterimiz.
## Hareket, yerçekimi, zıplama (Coyote Time + Jump Buffer), Ctrl dodge ve kılıç saldırısını yönetir.

signal health_changed(current_hp: int, max_hp_value: int)
signal died

@export_group("Can")
@export var max_hp: int = 5
@export var hurt_invincibility_time: float = 0.6

@export_group("Hareket & Zıplama")
@export var move_speed: float = 290.0
@export var jump_velocity: float = -700.0
@export var gravity: float = 1400.0
@export var coyote_time: float = 0.10
@export var jump_buffer_time: float = 0.10

@export_group("Dodge (Ctrl)")
@export var dodge_speed: float = 660.0
@export var dodge_duration: float = 0.20
@export var dodge_cooldown: float = 0.55

@export_group("Kılıç Saldırısı")
@export var attack_damage: int = 2
@export var attack_duration: float = 0.24
@export var attack_cooldown: float = 0.30

var hp: int
var facing_dir: int = 1 # 1 = sağ, -1 = sol

var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _is_dodging: bool = false
var _dodge_timer: float = 0.0
var _dodge_cooldown_timer: float = 0.0
var _dodge_dir: float = 1.0
var _ghost_timer: float = 0.0
var _hurt_invuln_timer: float = 0.0
var _was_on_floor: bool = true

var _is_attacking: bool = false
var _attack_timer: float = 0.0
var _attack_cooldown_timer: float = 0.0
var _hit_enemies_this_swing: Array[Node] = []

@onready var visual: Node2D = $Visual
@onready var anim_sprite: AnimatedSprite2D = $Visual/AnimatedSprite2D
@onready var sword_hitbox: Area2D = $SwordHitbox
@onready var sword_shape: CollisionShape2D = $SwordHitbox/CollisionShape2D
@onready var sword_slash_sfx: AudioStreamPlayer = $SwordSlashSFX
@onready var jump_sfx: AudioStreamPlayer = $JumpSFX
@onready var dodge_sfx: AudioStreamPlayer = $DodgeSFX
@onready var land_sfx: AudioStreamPlayer = $LandSFX
@onready var hit_sfx: AudioStreamPlayer = $HitSFX
@onready var sword_light: PointLight2D = get_node_or_null("SwordLight")


func _ready() -> void:
	hp = max_hp
	sword_hitbox.body_entered.connect(_on_sword_hitbox_body_entered)
	health_changed.emit(hp, max_hp)


func _physics_process(delta: float) -> void:
	if hp <= 0:
		return

	_update_timers(delta)

	var input_dir := Input.get_axis("move_left", "move_right")
	if input_dir != 0.0 and not _is_dodging and not _is_attacking:
		facing_dir = 1 if input_dir > 0.0 else -1
		_apply_facing()

	# Zıplama isteğini kısa süreliğine tamponla (Jump Buffer)
	if Input.is_action_just_pressed("jump"):
		if Input.is_action_pressed("move_down") and is_on_floor() and global_position.y < 520.0:
			position.y += 2.0
		else:
			_jump_buffer_timer = jump_buffer_time

	# Ctrl veya mobil DODGE butonu ile Dodge başlat (saldırıyı da iptal edebilir - dodge cancel!)
	var wants_dodge := Input.is_action_just_pressed("dodge") or TouchControls.consume_boarding_dodge()
	if wants_dodge and _can_dodge():
		if _is_attacking:
			_end_attack()
		_start_dodge(input_dir)

	# Sol Tık veya J ile Kılıç Saldırısı (mobilde sadece SLASH butonu veya klavye J tetikler, boş ekrana basınca vurmaz!)
	var wants_attack := TouchControls.consume_boarding_attack() or Input.is_key_pressed(KEY_J) if TouchControls.is_touch_active() else Input.is_action_just_pressed("attack")
	if wants_attack and _can_attack():
		_start_attack()

	if _is_dodging:
		velocity.x = _dodge_dir * dodge_speed
		velocity.y = 0.0
		_spawn_dodge_ghost_tick(delta)
	else:
		# Saldırı sırasında hafif yavaşla ama hareket kontrolünü kaybetme
		var speed_mult := 0.55 if _is_attacking and is_on_floor() else 1.0
		velocity.x = input_dir * move_speed * speed_mult

		# Yerçekimi
		if not is_on_floor():
			velocity.y += gravity * delta

		# Zıplama (Coyote Time + Jump Buffer)
		if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
			velocity.y = jump_velocity
			_jump_buffer_timer = 0.0
			_coyote_timer = 0.0
			_apply_squash_stretch(Vector2(0.84, 1.18))
			_play_sfx(jump_sfx)

		# Variable Jump Height
		if Input.is_action_just_released("jump") and velocity.y < 0.0:
			velocity.y *= 0.5

	move_and_slide()

	if is_on_floor() and not _was_on_floor:
		_apply_squash_stretch(Vector2(1.18, 0.84))
		_play_sfx(land_sfx)
	_was_on_floor = is_on_floor()

	_update_visuals(delta, input_dir)


func _apply_facing() -> void:
	anim_sprite.flip_h = facing_dir < 0
	sword_shape.position.x = absf(sword_shape.position.x) * facing_dir
	if sword_light:
		sword_light.position.x = 28.0 * facing_dir


func _update_timers(delta: float) -> void:
	if is_on_floor():
		_coyote_timer = coyote_time
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)

	_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)
	_dodge_cooldown_timer = maxf(0.0, _dodge_cooldown_timer - delta)
	_attack_cooldown_timer = maxf(0.0, _attack_cooldown_timer - delta)
	_hurt_invuln_timer = maxf(0.0, _hurt_invuln_timer - delta)

	if _is_dodging:
		_dodge_timer -= delta
		if _dodge_timer <= 0.0:
			_end_dodge()

	if _is_attacking:
		_attack_timer -= delta
		# Hitbox yalnızca savurma (frame 1) anında aktif olsun
		var slash_active := _attack_timer <= (attack_duration * 0.65) and _attack_timer > 0.02
		sword_hitbox.monitoring = slash_active
		if _attack_timer <= 0.0:
			_end_attack()


func _can_dodge() -> bool:
	return not _is_dodging and _dodge_cooldown_timer <= 0.0


func _can_attack() -> bool:
	return not _is_dodging and not _is_attacking and _attack_cooldown_timer <= 0.0


func _start_attack() -> void:
	_is_attacking = true
	_attack_timer = attack_duration
	_attack_cooldown_timer = attack_cooldown
	_hit_enemies_this_swing.clear()
	anim_sprite.play("attack")
	_apply_squash_stretch(Vector2(1.12, 0.92))
	_play_sfx(sword_slash_sfx)


func _end_attack() -> void:
	_is_attacking = false
	sword_hitbox.monitoring = false
	_hit_enemies_this_swing.clear()


func _on_sword_hitbox_body_entered(body: Node) -> void:
	if not _is_attacking or body in _hit_enemies_this_swing:
		return
	if body.has_method("take_damage"):
		_hit_enemies_this_swing.append(body)
		body.take_damage(attack_damage, float(facing_dir))
		_play_sfx(hit_sfx)


func _start_dodge(input_dir: float) -> void:
	_is_dodging = true
	_dodge_timer = dodge_duration
	_dodge_cooldown_timer = dodge_cooldown
	_dodge_dir = signf(input_dir) if input_dir != 0.0 else float(facing_dir)
	facing_dir = 1 if _dodge_dir > 0.0 else -1
	_apply_facing()
	_ghost_timer = 0.0
	_apply_squash_stretch(Vector2(1.22, 0.80))
	_play_sfx(dodge_sfx)


func _end_dodge() -> void:
	_is_dodging = false
	velocity.x *= 0.4


func _spawn_dodge_ghost_tick(delta: float) -> void:
	_ghost_timer -= delta
	if _ghost_timer > 0.0:
		return
	_ghost_timer = 0.045

	var tex := anim_sprite.sprite_frames.get_frame_texture(anim_sprite.animation, anim_sprite.frame)
	if tex == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = tex
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ghost.flip_h = anim_sprite.flip_h
	ghost.scale = anim_sprite.global_scale
	ghost.global_position = anim_sprite.global_position
	ghost.modulate = Color(0.25, 0.9, 1.0, 0.55)
	ghost.z_index = z_index - 1
	get_parent().add_child(ghost)

	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.18)
	tween.tween_callback(ghost.queue_free)


func _update_visuals(delta: float, input_dir: float) -> void:
	visual.scale = visual.scale.lerp(Vector2.ONE, minf(1.0, delta * 14.0))

	if sword_light:
		var target_energy := 2.4 if _is_attacking else (1.55 if _is_dodging else 1.0)
		var target_scale := 2.8 if _is_attacking else (2.3 if _is_dodging else 2.0)
		var blend := minf(1.0, delta * 14.0)
		sword_light.energy = lerpf(sword_light.energy, target_energy, blend)
		sword_light.texture_scale = lerpf(sword_light.texture_scale, target_scale, blend)

	if _is_dodging:
		anim_sprite.modulate = Color(0.55, 0.95, 1.0, 0.78)
		if anim_sprite.animation != "dodge":
			anim_sprite.play("dodge")
	elif _is_attacking:
		anim_sprite.modulate = Color.WHITE
	else:
		if _hurt_invuln_timer > 0.0:
			anim_sprite.modulate = Color(1.0, 0.5, 0.5, 0.75)
		else:
			anim_sprite.modulate = Color.WHITE

		if not is_on_floor():
			if anim_sprite.animation != "jump":
				anim_sprite.play("jump")
		elif absf(input_dir) > 0.05:
			if anim_sprite.animation != "run":
				anim_sprite.play("run")
		else:
			if anim_sprite.animation != "idle":
				anim_sprite.play("idle")


func _apply_squash_stretch(target_scale: Vector2) -> void:
	visual.scale = target_scale


func _play_sfx(player_node: AudioStreamPlayer) -> void:
	player_node.pitch_scale = randf_range(0.92, 1.08)
	player_node.play()


func is_invincible() -> bool:
	return _is_dodging or _hurt_invuln_timer > 0.0


func take_damage(amount: int, knockback_dir: float = 0.0) -> void:
	if hp <= 0 or is_invincible():
		return

	hp = maxi(0, hp - amount)
	_hurt_invuln_timer = hurt_invincibility_time
	health_changed.emit(hp, max_hp)

	if knockback_dir != 0.0:
		velocity.x = signf(knockback_dir) * 260.0
		velocity.y = -220.0

	if hp <= 0:
		velocity = Vector2.ZERO
		sword_hitbox.set_deferred("monitoring", false)
		var tw := create_tween()
		tw.tween_property(anim_sprite, "modulate", Color(1.0, 0.25, 0.25, 0.25), 0.35)
		died.emit()
