class_name BoardingPlayer
extends CharacterBody2D
## Side-scrolling boarding combat hero inside hostile capital ships.
## Handles movement, coyote/buffered jumping, one-way platform drop-through,
## invincible dodges, a 3-hit katana combo, and Backstab / Dodge-Counter CRITs.

## Emitted whenever the player's HP initializes or changes.
signal health_changed(current_hp: int, max_hp_value: int)
## Emitted once when the player's HP reaches zero.
signal died

@export_group("Health")
## Maximum health points at the start of a boarding encounter.
@export var max_hp: int = 5
## Post-hit invulnerability duration in seconds.
@export var hurt_invincibility_time: float = 0.6

@export_group("Movement & Jump")
## Horizontal running speed in pixels per second.
@export var move_speed: float = 310.0
## Upward initial jump velocity in pixels per second (negative = up).
@export var jump_velocity: float = -720.0
## Downward gravitational acceleration in pixels per second squared.
@export var gravity: float = 1400.0
## Grace period in seconds allowing a jump shortly after walking off a ledge.
@export var coyote_time: float = 0.10
## Input buffer window in seconds for queuing a jump before landing.
@export var jump_buffer_time: float = 0.10

@export_group("Dodge")
## Horizontal burst speed during a dodge roll in pixels per second.
@export var dodge_speed: float = 680.0
## Duration of the invincible dodge state in seconds.
@export var dodge_duration: float = 0.20
## Cooldown in seconds before another dodge can begin.
@export var dodge_cooldown: float = 0.52

@export_group("Katana Combo")
## Base damage dealt by combo hits 1 and 2 in HP.
@export var attack_damage: int = 2
## Heavy damage dealt by combo hit 3 (finisher) in HP.
@export var finisher_damage: int = 4
## Bonus damage added to Backstab or Dodge-Counter critical hits in HP.
@export var crit_bonus_damage: int = 2
## Base duration of combo swings 1 and 2 in seconds.
@export var attack_duration: float = 0.21
## Cooldown after combo hits 1 and 2 in seconds.
@export var attack_cooldown: float = 0.24
## Recovery cooldown after combo hit 3 in seconds.
@export var finisher_cooldown: float = 0.30
## Time window in seconds to chain the next combo hit after a swing.
@export var combo_window_time: float = 0.36

var hp: int = 5
var facing_dir: int = 1 # 1 = right, -1 = left

var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _is_dodging: bool = false
var _dodge_timer: float = 0.0
var _dodge_cooldown_timer: float = 0.0
var _dodge_dir: float = 1.0
var _ghost_timer: float = 0.0
var _hurt_invuln_timer: float = 0.0
var _victory_invincible: bool = false
var _was_on_floor: bool = true

var _is_attacking: bool = false
var _attack_timer: float = 0.0
var _attack_duration_active: float = 0.21
var _attack_cooldown_timer: float = 0.0
var _combo_step: int = 0 # 1, 2, 3 (3 = Heavy Finisher)
var _combo_reset_timer: float = 0.0
var _post_dodge_crit_timer: float = 0.0
var _attack_lunge_vx: float = 0.0
var _base_sword_scale: Vector2 = Vector2.ONE
var _hit_enemies_this_swing: Array[Node] = []
var _non_mouse_attack_queued: bool = false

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
	_base_sword_scale = sword_shape.scale
	sword_hitbox.body_entered.connect(_on_sword_hitbox_body_entered)
	health_changed.emit(hp, max_hp)


func _unhandled_input(event: InputEvent) -> void:
	if hp <= 0:
		return
	# Capture edge-triggered keyboard/gamepad attack events separately from mouse so
	# touch mode ignores emulated LMB clicks without losing keyboard/controller support.
	if not (event is InputEventMouseButton) and event.is_action_pressed(&"attack", false):
		_non_mouse_attack_queued = true


func _physics_process(delta: float) -> void:
	if hp <= 0:
		return

	_update_timers(delta)

	var input_dir := Input.get_axis(&"move_left", &"move_right")
	if input_dir != 0.0 and not _is_dodging and not _is_attacking:
		facing_dir = 1 if input_dir > 0.0 else -1
		_apply_facing()

	# Buffer jump input or drop through one-way platforms when holding down.
	if Input.is_action_just_pressed(&"jump"):
		if Input.is_action_pressed(&"move_down") and is_on_floor() and global_position.y < 520.0:
			position.y += 2.0
		else:
			_jump_buffer_timer = jump_buffer_time

	# Dodge cancels active attack recovery (including the 3rd-hit finisher).
	var touch_dodge := TouchControls.consume_boarding_dodge()
	var wants_dodge := Input.is_action_just_pressed(&"dodge") or touch_dodge
	if wants_dodge and _can_dodge():
		if _is_attacking:
			_end_attack()
		_attack_cooldown_timer = 0.0
		_start_dodge(input_dir)

	# Always drain queued touch/non-mouse attack latches so stale presses never leak across modes.
	var touch_attack := TouchControls.consume_boarding_attack()
	var non_mouse_attack := _non_mouse_attack_queued
	_non_mouse_attack_queued = false
	var wants_attack := (touch_attack or non_mouse_attack) if TouchControls.is_touch_active() else Input.is_action_just_pressed(&"attack")
	if wants_attack and _can_attack():
		_start_attack()

	if _is_dodging:
		_attack_lunge_vx = 0.0
		velocity.x = _dodge_dir * dodge_speed
		velocity.y = 0.0
		_spawn_dodge_ghost_tick(delta)
	else:
		var speed_mult := 0.58 if _is_attacking and is_on_floor() else 1.0
		velocity.x = input_dir * move_speed * speed_mult + _attack_lunge_vx

		if not is_on_floor():
			velocity.y += gravity * delta

		if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
			velocity.y = jump_velocity
			_jump_buffer_timer = 0.0
			_coyote_timer = 0.0
			_apply_squash_stretch(Vector2(0.84, 1.18))
			_play_sfx(jump_sfx)

		if Input.is_action_just_released(&"jump") and velocity.y < 0.0:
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


## Advances coyote, jump-buffer, invulnerability, combo, dodge, and active hitbox timers.
func _update_timers(delta: float) -> void:
	if is_on_floor():
		_coyote_timer = coyote_time
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)

	_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)
	_dodge_cooldown_timer = maxf(0.0, _dodge_cooldown_timer - delta)
	_attack_cooldown_timer = maxf(0.0, _attack_cooldown_timer - delta)
	_hurt_invuln_timer = maxf(0.0, _hurt_invuln_timer - delta)
	_post_dodge_crit_timer = maxf(0.0, _post_dodge_crit_timer - delta)
	_attack_lunge_vx = move_toward(_attack_lunge_vx, 0.0, 1250.0 * delta)

	if not _is_attacking and _combo_reset_timer > 0.0:
		_combo_reset_timer -= delta
		if _combo_reset_timer <= 0.0:
			_combo_step = 0

	if _is_dodging:
		_dodge_timer -= delta
		if _dodge_timer <= 0.0:
			_end_dodge()

	if _is_attacking:
		_attack_timer -= delta
		var slash_active := _attack_timer <= (_attack_duration_active * 0.68) and _attack_timer > 0.02
		if sword_hitbox.monitoring != slash_active:
			sword_hitbox.monitoring = slash_active
		if _attack_timer <= 0.0:
			_end_attack()


func _can_dodge() -> bool:
	return not _is_dodging and _dodge_cooldown_timer <= 0.0


func _can_attack() -> bool:
	return not _is_dodging and not _is_attacking and _attack_cooldown_timer <= 0.0


## Starts the next step in the 3-hit katana combo, configuring reach, animation, and lunge.
func _start_attack() -> void:
	if _combo_reset_timer > 0.0 and _combo_step > 0 and _combo_step < 3:
		_combo_step += 1
	else:
		_combo_step = 1

	var is_finisher := (_combo_step == 3)
	_is_attacking = true
	_attack_duration_active = attack_duration * (1.28 if is_finisher else 1.0)
	_attack_timer = _attack_duration_active
	_attack_cooldown_timer = finisher_cooldown if is_finisher else attack_cooldown
	_combo_reset_timer = 0.0 if is_finisher else combo_window_time
	_hit_enemies_this_swing.clear()

	# Finisher extends blade reach and vertical coverage.
	sword_shape.scale = _base_sword_scale * (Vector2(1.36, 1.24) if is_finisher else Vector2.ONE)

	if _combo_step == 1:
		anim_sprite.play(&"attack")
		_apply_squash_stretch(Vector2(1.12, 0.92))
		sword_slash_sfx.pitch_scale = randf_range(0.94, 1.02)
	elif _combo_step == 2:
		anim_sprite.play(&"attack2")
		_apply_squash_stretch(Vector2(0.94, 1.14))
		sword_slash_sfx.pitch_scale = randf_range(1.10, 1.20)
	else:
		anim_sprite.play(&"attack3")
		_apply_squash_stretch(Vector2(1.24, 0.88))
		sword_slash_sfx.pitch_scale = randf_range(0.74, 0.82)
		_attack_lunge_vx = float(facing_dir) * 260.0

	sword_slash_sfx.play()


## Ends the current swing, disables the sword hitbox, and restores its base scale.
func _end_attack() -> void:
	_is_attacking = false
	_attack_lunge_vx = 0.0
	sword_hitbox.monitoring = false
	sword_shape.scale = _base_sword_scale
	_hit_enemies_this_swing.clear()


func _on_sword_hitbox_body_entered(body: Node) -> void:
	if hp <= 0 or not _is_attacking or body in _hit_enemies_this_swing:
		return
	if body.has_method("take_damage"):
		_hit_enemies_this_swing.append(body)
		var is_finisher := (_combo_step == 3)
		var dmg := finisher_damage if is_finisher else attack_damage

		# Backstab (striking from behind) or Dodge-Counter CRIT check.
		var is_backstab := ("facing_dir" in body and int(body.facing_dir) == facing_dir)
		var is_dodge_counter := _post_dodge_crit_timer > 0.0
		var is_crit := is_backstab or is_dodge_counter
		if is_crit:
			dmg += crit_bonus_damage
			_post_dodge_crit_timer = 0.0
			_spawn_crit_popup.call_deferred((body as Node2D).global_position + Vector2(0.0, -108.0))

		body.take_damage(dmg, float(facing_dir), is_finisher or is_crit)
		hit_sfx.pitch_scale = randf_range(1.22, 1.34) if is_crit else randf_range(0.90, 1.06)
		hit_sfx.play()
		var main_node := get_tree().current_scene
		if is_crit or is_finisher:
			if main_node and main_node.has_method("trigger_hit_stop"):
				main_node.trigger_hit_stop(0.060 if is_finisher else 0.045, 0.05)
			if main_node and main_node.has_method("trigger_rumble"):
				main_node.trigger_rumble(0.45, 0.70 if is_finisher else 0.50, 0.14, 30)
		elif main_node and main_node.has_method("trigger_rumble"):
			main_node.trigger_rumble(0.20, 0.0, 0.07, 14)


func _spawn_crit_popup(world_pos: Vector2) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var lbl := Label.new()
	lbl.text = "CRIT!"
	lbl.z_index = 15
	lbl.add_theme_font_size_override("font_size", 22)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.25, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color(0.14, 0.04, 0.0, 1.0))
	lbl.add_theme_constant_override("outline_size", 5)
	parent.add_child(lbl)
	lbl.global_position = world_pos - Vector2(36.0, 14.0)

	var tw := lbl.create_tween().set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 34.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.45).set_delay(0.15)
	tw.chain().tween_callback(lbl.queue_free)


## Launches an invincible horizontal dodge in [param input_dir] (or current facing direction).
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
	_post_dodge_crit_timer = 0.72
	velocity.x *= 0.4


func _spawn_dodge_ghost_tick(delta: float) -> void:
	_ghost_timer -= delta
	if _ghost_timer > 0.0:
		return
	_ghost_timer = 0.045

	var parent := get_parent()
	if parent == null:
		return
	var tex := anim_sprite.sprite_frames.get_frame_texture(anim_sprite.animation, anim_sprite.frame)
	if tex == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = tex
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	ghost.flip_h = anim_sprite.flip_h
	ghost.scale = anim_sprite.global_scale
	ghost.modulate = Color(0.25, 0.9, 1.0, 0.55)
	ghost.z_index = z_index - 1
	parent.add_child(ghost)
	ghost.global_position = anim_sprite.global_position

	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.18)
	tween.tween_callback(ghost.queue_free)


## Smooths squash-and-stretch, sword light energy, status tinting, and locomotion animations.
func _update_visuals(delta: float, input_dir: float) -> void:
	var blend := 1.0 - exp(-14.0 * delta)
	visual.scale = visual.scale.lerp(Vector2.ONE, blend)

	if sword_light:
		var target_energy := (3.1 if _combo_step == 3 else 2.4) if _is_attacking else (1.55 if _is_dodging else 1.0)
		var target_scale := (3.4 if _combo_step == 3 else 2.8) if _is_attacking else (2.3 if _is_dodging else 2.0)
		sword_light.energy = lerpf(sword_light.energy, target_energy, blend)
		sword_light.texture_scale = lerpf(sword_light.texture_scale, target_scale, blend)

	if _is_dodging:
		anim_sprite.modulate = Color(0.55, 0.95, 1.0, 0.78)
		if anim_sprite.animation != &"dodge":
			anim_sprite.play(&"dodge")
	elif _is_attacking:
		anim_sprite.modulate = Color(1.25, 1.15, 0.85, 1.0) if _combo_step == 3 else Color.WHITE
	else:
		if _hurt_invuln_timer > 0.0:
			anim_sprite.modulate = Color(1.0, 0.5, 0.5, 0.75)
		elif _post_dodge_crit_timer > 0.0:
			anim_sprite.modulate = Color(1.15, 1.12, 0.92, 1.0)
		else:
			anim_sprite.modulate = Color.WHITE

		if not is_on_floor():
			if anim_sprite.animation != &"jump":
				anim_sprite.play(&"jump")
		elif absf(input_dir) > 0.05:
			if anim_sprite.animation != &"run":
				anim_sprite.play(&"run")
		else:
			if anim_sprite.animation != &"idle":
				anim_sprite.play(&"idle")


func _apply_squash_stretch(target_scale: Vector2) -> void:
	visual.scale = target_scale


func _play_sfx(player_node: AudioStreamPlayer) -> void:
	player_node.pitch_scale = randf_range(0.92, 1.08)
	player_node.play()


## Enables or disables post-victory invulnerability (used during the deck-cleared banner).
func set_victory_invincible(enabled: bool) -> void:
	_victory_invincible = enabled


## Returns true while the player is protected by dodge i-frames, hurt i-frames, or deck victory.
func is_invincible() -> bool:
	return _is_dodging or _hurt_invuln_timer > 0.0 or _victory_invincible


## Applies [param amount] HP damage with optional horizontal [param knockback_dir] unless invincible or dead.
func take_damage(amount: int, knockback_dir: float = 0.0) -> void:
	if hp <= 0 or is_invincible() or is_queued_for_deletion():
		return

	hp = maxi(0, hp - amount)
	_hurt_invuln_timer = hurt_invincibility_time
	health_changed.emit(hp, max_hp)
	var main_node := get_tree().current_scene
	if main_node and main_node.has_method("trigger_rumble"):
		main_node.trigger_rumble(0.40, 0.70, 0.16, 35)

	if knockback_dir != 0.0:
		velocity.x = signf(knockback_dir) * 260.0
		velocity.y = -220.0

	if hp <= 0:
		_is_attacking = false
		_is_dodging = false
		_attack_lunge_vx = 0.0
		velocity = Vector2.ZERO
		sword_hitbox.set_deferred("monitoring", false)
		var tw := create_tween()
		tw.tween_property(anim_sprite, "modulate", Color(1.0, 0.25, 0.25, 0.25), 0.35)
		died.emit()
