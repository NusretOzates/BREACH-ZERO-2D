extends Node
## Automated headless regression test suite for BREACH ZERO.
## Boots Main in an isolated temporary APPDATA directory and verifies persistence,
## progression, Godot 4.8 upgrades, input/pause safety, space & boarding fixes, and mobile layout.

const MAIN_SCENE := preload("res://scenes/main.tscn")
const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const ENEMY_BULLET_SCENE := preload("res://scenes/enemy_bullet.tscn")
const PICKUP_SCENE := preload("res://scenes/pickup.tscn")
const PLAYER_SCENE := preload("res://scenes/player.tscn")

var _failures: int = 0
var _main := MAIN_SCENE.instantiate() as Node2D


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var app_data := OS.get_environment("APPDATA").replace("\\", "/").trim_suffix("/")
	var user_dir := OS.get_user_data_dir().replace("\\", "/")
	if not app_data.get_file().begins_with("first-shooter-test-") or not user_dir.begins_with(app_data + "/"):
		push_error("Run with a temporary APPDATA directory as shown in docs/README.md.")
		_main.free()
		get_tree().quit(1)
		return

	get_tree().create_timer(20.0).timeout.connect(func() -> void:
		push_error("Regression tests timed out.")
		get_tree().quit(1)
	)
	_check_settings()
	get_tree().root.add_child(_main)
	get_tree().current_scene = _main
	await _check_start_button_up_scale()
	_check_score_gaps()
	_main._on_start_pressed()
	_main.spawn_timer.stop()
	_main.pickup_spawn_timer.stop()
	_check_dash()
	_check_weapon_progression_and_overclock()
	_check_godot48_upgrades()
	_check_ui_and_input_hardening()
	await _check_space_combat_fixes()
	await _check_boarding_transitions()
	await _check_mobile_layout()
	print("Regression checks complete. Failures: %d" % _failures)
	get_tree().quit(1 if _failures else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failures += 1


func _check_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music_muted", true)
	cfg.set_value("other", "keep", 42)
	_check(cfg.save(Locale.SETTINGS_PATH) == OK, "Could not write test settings.")
	Locale.toggle_language()
	var saved := ConfigFile.new()
	_check(saved.load(Locale.SETTINGS_PATH) == OK, "Could not reload test settings.")
	_check(saved.get_value("general", "language", "") == Locale.current_lang, "Language was not saved.")
	_check(saved.get_value("audio", "music_muted", false), "Language change reset music mute.")
	_check(saved.get_value("other", "keep", 0) == 42, "Language change replaced another settings section.")


func _check_score_gaps() -> void:
	for fast: bool in [false, true]:
		_main.debug_fast_bosses = fast
		var use_fast := fast and OS.is_debug_build()
		_check(_main._get_boss_score_gap(0) == (20 if use_fast else 85), "Unexpected first boss gap.")
		_check(_main._get_boss_score_gap(5) == (85 if use_fast else 430), "Unexpected loop boss gap.")


func _check_dash() -> void:
	var direction := Vector2(0.3, 0.4)
	_main.player._start_dash(direction)
	_check(_main.player.dash_direction.is_equal_approx(direction.normalized()), "Partial joystick input reduced dash speed.")
	_check(_main.player.scale.is_equal_approx(Vector2.ONE), "Space dash scaled physics body instead of ShipVisual.")
	_check(not _main.player.ship_visual.scale.is_equal_approx(Vector2.ONE), "Space dash did not squash-stretch ShipVisual.")
	_main.player._on_dash_ended()
	_check(_main.player.ship_visual.scale.is_equal_approx(Vector2.ONE), "Space dash did not restore ShipVisual scale.")


func _check_godot48_upgrades() -> void:
	# 1. Physics interpolation & floating motion mode on Space CharacterBody2Ds
	_check(bool(ProjectSettings.get_setting("physics/common/physics_interpolation", false)), "2D physics interpolation is not enabled.")
	_check(_main.player.motion_mode == CharacterBody2D.MOTION_MODE_FLOATING, "Space player should use MOTION_MODE_FLOATING.")

	# 2. Audio buses, Master HardLimiter & SFX mute persistence
	var master_idx := AudioServer.get_bus_index(&"Master")
	var music_idx := AudioServer.get_bus_index(&"Music")
	var sfx_idx := AudioServer.get_bus_index(&"SFX")
	var ui_idx := AudioServer.get_bus_index(&"UI")
	_check(music_idx >= 0 and sfx_idx >= 0 and ui_idx >= 0, "Missing Music/SFX/UI audio buses.")
	_check(AudioServer.get_bus_effect_count(master_idx) > 0 and AudioServer.get_bus_effect(master_idx, 0) is AudioEffectHardLimiter, "Master bus is missing AudioEffectHardLimiter.")
	_main.set_sfx_muted(true)
	_check(_main.is_sfx_muted() and AudioServer.is_bus_mute(sfx_idx) and AudioServer.is_bus_mute(ui_idx), "SFX mute did not mute SFX and UI buses.")
	var saved := ConfigFile.new()
	_check(saved.load(Locale.SETTINGS_PATH) == OK and bool(saved.get_value("audio", "sfx_muted", false)), "SFX mute did not persist in settings.cfg.")
	_main.set_sfx_muted(false)
	_check(not AudioServer.is_bus_mute(sfx_idx), "SFX unmute did not restore SFX bus.")

	# 3. Zero-allocation pre-built plasma bullet visuals
	var b := (_main.player.bullet_scene as PackedScene).instantiate()
	var child_count_before := b.get_child_count()
	b.configure_visual(Color(1.0, 0.62, 0.12, 1.0), 1.18)
	_check(b.get_child_count() == child_count_before, "Tier 2+ bullet dynamically allocated extra nodes instead of using prebuilt PlasmaOuter/PlasmaCore.")
	var outer := b.get_node_or_null("PlasmaOuter") as CanvasItem
	_check(outer != null and outer.visible, "Prebuilt PlasmaOuter was not shown for plasma bullet.")
	b.free()

	# 4. Trauma camera shake stays stable under large delta spikes
	_main.camera.shake(12.0)
	_main.camera._process(0.25)
	_check(_main.camera.shake_strength >= 0.0, "Camera shake overshot negative on lag spike.")
	for _i in range(10):
		_main.camera._process(0.25)
	_check(_main.camera.offset.is_equal_approx(Vector2.ZERO), "Camera shake did not settle back to Vector2.ZERO.")

	# 5. Godot 4.8 UI Theme Sounds & offset_transform button juice
	_check(_main.start_button.offset_transform_enabled, "OverlayHUD buttons do not have 4.8 offset_transform_enabled.")
	var start_theme: Theme = _main.start_panel.theme
	_check(start_theme != null and start_theme.has_sound(&"pressed_sound", &"Button"), "OverlayHUD is missing 4.8 Button pressed_sound theme item.")

	# 6. Gamepad bindings registered on core actions
	for act: StringName in [&"move_left", &"shoot", &"dash", &"jump", &"dodge", &"attack"]:
		var has_joy := false
		for ev in InputMap.action_get_events(act):
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				has_joy = true
				break
		_check(has_joy, "Action '%s' is missing a gamepad binding." % act)


func _check_weapon_progression_and_overclock() -> void:
	var p: CharacterBody2D = _main.player
	var base_cd: float = p.shoot_timer.wait_time
	p.set_ship_tier(2)
	_check(int(p.SHIP_TIERS[2]["damage"]) == 2, "Tier 2 should deal 2 damage overcharged plasma.")
	var test_bullet: Node = (p.bullet_scene as PackedScene).instantiate()
	test_bullet.configure_visual(p.SHIP_TIERS[2]["bullet_color"], float(p.SHIP_TIERS[2]["bullet_scale"]))
	var base_poly := test_bullet.get_node_or_null("Polygon2D") as CanvasItem
	_check(base_poly != null and not base_poly.visible, "Tier 2+ plasma bullet did not hide base cyan Polygon2D.")
	test_bullet.free()
	p.set_ship_tier(3)
	_check(is_instance_valid(p._drone_node) and p._drone_node.visible, "Tier 3 did not deploy the Wingman Drone.")
	p.set_ship_tier(4)
	_check(float(p.SHIP_TIERS[4]["emp_interval"]) > 0.0, "Tier 4 did not unlock the EMP pulse wave.")
	var tier4_cd: float = p.shoot_timer.wait_time
	_check(tier4_cd < base_cd - 0.01, "Tier 4 shot_interval did not reduce shoot_timer.wait_time (clamped too high).")
	p.apply_upgrade("overclock")
	var oc1_cd: float = p.shoot_timer.wait_time
	_check(oc1_cd < tier4_cd - 0.005, "Overclock stack 1 did not reduce shoot_timer.wait_time.")
	for _i in range(4):
		p.apply_upgrade("overclock")
	_check(p.overclock_stacks == p.MAX_OVERCLOCK_STACKS, "Overclock exceeded max stack cap.")
	_check(p.shoot_timer.wait_time < oc1_cd - 0.005, "Additional Overclock stacks did not further reduce shoot_timer.wait_time.")
	_check(p.shoot_timer.wait_time >= p.MIN_SHOOT_COOLDOWN - 0.0001, "Shoot cooldown dropped below minimum floor.")
	p.set_ship_tier(0)
	p.overclock_stacks = 0
	p.overclock_fire_mult = 1.0
	p.overclock_speed_mult = 1.0
	p._update_shoot_cooldown()


func _check_start_button_up_scale() -> void:
	# S-1: button_up must evaluate hover/focus dynamically rather than capturing Vector2.ONE in _ready().
	_main.start_button.grab_focus()
	_main.start_button.button_down.emit()
	_main.start_button.button_up.emit()
	await get_tree().create_timer(0.14, true).timeout
	_check(_main.start_button.offset_transform_scale.is_equal_approx(Vector2(1.05, 1.05)), "Focused UI button did not return to 1.05 scale on button_up (S-1).")


func _check_ui_and_input_hardening() -> void:
	var pause_panel: Control = _main.get_node("OverlayHUD/PausePanel")

	# U-1: Gamepad B (dodge) must NOT pause during gameplay; Start opens pause; B resumes when open.
	var joy_b := InputEventJoypadButton.new()
	joy_b.button_index = JOY_BUTTON_B
	joy_b.pressed = true
	pause_panel._unhandled_input(joy_b)
	_check(not get_tree().paused and not pause_panel.visible, "Gamepad B (dodge) paused gameplay (U-1).")

	var joy_start := InputEventJoypadButton.new()
	joy_start.button_index = JOY_BUTTON_START
	joy_start.pressed = true
	pause_panel._unhandled_input(joy_start)
	_check(get_tree().paused and pause_panel.visible, "Gamepad Start failed to open pause menu (U-1).")

	# U-2: Resuming pause must release held overlapping gameplay actions.
	Input.action_press(&"dash")
	Input.action_press(&"attack")
	pause_panel._unhandled_input(joy_b)
	_check(not get_tree().paused and not pause_panel.visible, "Gamepad B failed to close open pause menu (U-1).")
	_check(not Input.is_action_pressed(&"dash") and not Input.is_action_pressed(&"attack"), "Unpausing PauseMenu leaked held gameplay actions (U-2).")

	# U-3: PauseMenu must not unpause external pause states (e.g. post-boss-intro frame window).
	get_tree().paused = true
	_try_pause()
	_check(get_tree().paused and not pause_panel.visible, "PauseMenu toggled an external pause state (U-3).")
	get_tree().paused = false

	# U-4 & U-10: BossIntroOverlay routes audio to SFX bus and disconnects TouchControls on _exit_tree().
	_check(_main.boss_intro_overlay.video_player.bus == &"SFX", "BossIntroOverlay VideoPlayer is not routed to the SFX bus (U-10).")
	var tmp_intro := _main.boss_intro_overlay.duplicate() as Control
	_main.overlay_hud.add_child(tmp_intro)
	var cb := Callable(tmp_intro, "_on_orientation_block_changed")
	_check(TouchControls.orientation_block_changed.is_connected(cb), "BossIntroOverlay did not connect orientation_block_changed.")
	_main.overlay_hud.remove_child(tmp_intro)
	_check(not TouchControls.orientation_block_changed.is_connected(cb), "BossIntroOverlay leaked TouchControls signal after _exit_tree() (U-4).")
	tmp_intro.free()

	# U-6: TouchControls must not pin the 4K rotation backdrop texture while unblocked.
	_check(TouchControls._rotation_backdrop != null and TouchControls._rotation_backdrop.texture == null, "TouchControls pinned rotation backdrop texture while hidden (U-6).")


func _check_space_combat_fixes() -> void:
	# S-6: Space physics layer separation (layer 6 = 32 space_player, layer 7 = 64 space_enemy) & monitorable=false.
	_check(_main.player.collision_layer == 32 and _main.player.collision_mask == 96, "Space Player has wrong physics layer/mask (S-6).")
	_check(_main.player.hitbox.collision_layer == 0 and _main.player.hitbox.collision_mask == 64 and not _main.player.hitbox.monitorable, "Space Player Hitbox has wrong layer/mask/monitorable (S-6).")
	var tmp_enemy := ENEMY_SCENE.instantiate() as Enemy
	_check(tmp_enemy.collision_layer == 64 and tmp_enemy.collision_mask == 96, "Space Enemy has wrong physics layer/mask (S-6).")
	tmp_enemy.free()
	var tmp_bullet := (_main.player.bullet_scene as PackedScene).instantiate() as Bullet
	_check(tmp_bullet.collision_layer == 0 and tmp_bullet.collision_mask == 64 and not tmp_bullet.monitorable, "Player Bullet has wrong layer/mask/monitorable (S-6).")
	tmp_bullet.free()
	var tmp_ebullet := ENEMY_BULLET_SCENE.instantiate() as EnemyBullet
	_check(tmp_ebullet.collision_layer == 0 and tmp_ebullet.collision_mask == 32 and not tmp_ebullet.monitorable, "EnemyBullet has wrong layer/mask/monitorable (S-6).")
	tmp_ebullet.free()
	var tmp_rocket := (_main.player.rocket_scene as PackedScene).instantiate() as Rocket
	var blast_area := tmp_rocket.get_node("BlastArea") as Area2D
	_check(tmp_rocket.collision_layer == 0 and tmp_rocket.collision_mask == 64 and not tmp_rocket.monitorable, "Rocket has wrong layer/mask/monitorable (S-6).")
	_check(blast_area.collision_layer == 0 and blast_area.collision_mask == 64 and not blast_area.monitorable, "Rocket BlastArea has wrong layer/mask/monitorable (S-6).")
	tmp_rocket.free()

	# S-7: Pickup pulses sprite only (not physics root) and prevents double collection.
	var tmp_pickup := PICKUP_SCENE.instantiate() as Pickup
	_check(tmp_pickup.collision_layer == 0 and tmp_pickup.collision_mask == 32 and not tmp_pickup.monitorable, "Pickup has wrong layer/mask/monitorable (S-6).")
	add_child(tmp_pickup)
	tmp_pickup._process(0.15)
	_check(tmp_pickup.scale.is_equal_approx(Vector2.ONE), "Pickup._process() scaled root Area2D instead of Sprite2D (S-7).")
	var start_hp: int = _main.player.hp
	tmp_pickup._on_body_entered(_main.player)
	tmp_pickup._on_body_entered(_main.player)
	_check(_main.player.hp == start_hp + 1, "Pickup allowed double collection in same frame (S-7).")
	_main.player.hp = start_hp
	_main.player.health_changed.emit(start_hp)
	await get_tree().process_frame

	# S-7: Player.take_hit() queues deletion before emitting died and ignores repeat hits.
	var tmp_player := PLAYER_SCENE.instantiate() as Player
	add_child(tmp_player)
	tmp_player.hp = 1
	tmp_player.visible = true
	var queued_on_died := [false]
	tmp_player.died.connect(func() -> void:
		queued_on_died[0] = tmp_player.is_queued_for_deletion()
	)
	_check(tmp_player.take_hit(), "Player.take_hit() failed to apply lethal hit.")
	_check(queued_on_died[0], "Player.take_hit() emitted died before queue_free() (S-7).")
	_check(not tmp_player.take_hit(), "Player.take_hit() applied hit while queued for deletion (S-7).")
	await get_tree().process_frame

	# S-10 & S-8: Boss lazy-loads active textures, isolates local-to-scene ShaderMaterial, and respects enemy cap.
	var boss_a := (_main.boss_scene as PackedScene).instantiate() as Boss
	boss_a.setup(0, _main.player, 1.0)
	add_child(boss_a)
	var boss_b := (_main.boss_scene as PackedScene).instantiate() as Boss
	boss_b.setup(0, _main.player, 1.0)
	add_child(boss_b)
	var active_vis := boss_a.get_active_visual()
	var active_spr := active_vis.get_node_or_null("Sprite2D") as Sprite2D if active_vis != null else null
	_check(active_vis == boss_a.visuals[0], "Boss.get_active_visual() did not return active boss visual (S-10).")
	_check(active_spr != null and active_spr.texture is CanvasTexture, "Boss did not lazy-load CanvasTexture on _ready() (S-10/B-9).")
	_check(boss_a._active_shader_material != null and boss_b._active_shader_material != null, "Boss failed to cache active ShaderMaterial (S-9/S-10).")
	_check(boss_a._active_shader_material != boss_b._active_shader_material, "Boss ShaderMaterial is shared across instances (missing resource_local_to_scene, S-10).")
	_check(boss_a._active_shader_material.get_shader_parameter(&"normal_map_tex") != null, "Boss lazy-load did not bind normal_map_tex (S-10/B-3).")
	boss_a._active_shader_material.set_shader_parameter(&"rage_amount", 0.9)
	_check(is_equal_approx(float(boss_b._active_shader_material.get_shader_parameter(&"rage_amount")), 0.0), "Boss rage_amount leaked across instances (S-10).")

	var dummies: Array[Node] = []
	while get_tree().get_node_count_in_group(&"enemies") < Enemy.MAX_ACTIVE_ENEMIES:
		var d := Node.new()
		d.add_to_group(&"enemies")
		add_child(d)
		dummies.append(d)
	var count_before := get_tree().get_node_count_in_group(&"enemies")
	boss_a._spawn_flanking_minions(2)
	_check(get_tree().get_node_count_in_group(&"enemies") == count_before, "Boss minion spawn bypassed Enemy.MAX_ACTIVE_ENEMIES cap (S-8).")
	for d: Node in dummies:
		d.queue_free()
	boss_a.queue_free()
	boss_b.queue_free()
	await get_tree().process_frame


func _check_max_tier() -> void:
	var max_tier: int = _main.player.ship_tiers.size() - 1
	Input.action_press(&"dash")
	_main.upgrade_panel.cards[0].pressed.emit()
	_check(not Input.is_action_pressed(&"dash"), "UpgradePanel card selection leaked held dash action on unpause (U-2).")
	_check(_main.player.current_tier == max_tier, "Upgrade moved the player past the final ship tier.")
	var upgrades: int = _main.player.bonus_pierce + _main.player.bonus_ricochet
	_check(upgrades == 1, "The card effect was skipped at the final ship tier.")
	_check(not _main.spawn_timer.is_stopped(), "Wave restart waited for an evolution at the final ship tier.")
	_main.spawn_timer.stop()


func _try_pause() -> void:
	var pause_event := InputEventAction.new()
	pause_event.action = &"ui_cancel"
	pause_event.pressed = true
	_main.get_node("OverlayHUD/PausePanel")._unhandled_input(pause_event)


func _check_boarding_transitions() -> void:
	_try_pause()
	_check(get_tree().paused, "Pausing failed in space.")
	_try_pause()
	_check(not get_tree().paused, "Resuming failed in space.")

	_main.player.set_ship_tier(_main.player.ship_tiers.size() - 1)
	_main.player.has_dash_nova = true
	_main.player.rocket_chance = 0.80
	_main.player.overclock_stacks = _main.player.MAX_OVERCLOCK_STACKS
	_main.player.nano_repair_active = true
	_main.next_boss_index = 10
	for won: bool in [true, false]:
		_main._finish_boss_defeat(Vector2.ZERO, 25, null, "THE SENTINEL", 0)
		while not _main.is_boarding_transition_active():
			await get_tree().process_frame
		_try_pause()
		_check(not get_tree().paused, "Pause opened during the fade out of space.")
		# Add a projectile after the space fade has already begun.
		var projectile := Area2D.new()
		_main.add_child(projectile)
		while _main.active_boarding == null:
			await get_tree().process_frame
		await get_tree().process_frame
		_check(not is_instance_valid(projectile), "A late space projectile survived into boarding.")
		_try_pause()
		_check(not get_tree().paused, "Pause opened during the fade into boarding.")
		while _main.is_boarding_transition_active():
			await get_tree().process_frame
		_try_pause()
		_check(get_tree().paused, "Pausing failed on the deck.")
		_try_pause()
		_check(not get_tree().paused, "Resuming failed on the deck.")

		_main.active_boarding.boarding_finished.emit(won)
		while _main.active_boarding != null:
			await get_tree().process_frame
		_try_pause()
		_check(not get_tree().paused, "Pause opened during the return fade (won: %s)." % won)
		if won:
			while not _main.upgrade_panel.visible:
				await get_tree().process_frame
			_check_max_tier()
			_main.pickup_spawn_timer.stop()
		else:
			while not _main.game_over_panel.visible:
				await get_tree().process_frame
		_check(not _main.is_boarding_transition_active(), "The pause guard persisted after the fade.")


func _check_mobile_layout() -> void:
	var window := get_window()
	var original_size := window.size
	window.mode = Window.MODE_WINDOWED
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.size = Vector2i(1152, 648)
	TouchControls.force_show_desktop = true
	TouchControls.touch_state_changed.emit(true)
	TouchControls.set_mode(TouchControls.Mode.BOARDING)
	await get_tree().process_frame

	var control_top := window.get_visible_rect().size.y - TouchControls.BOARDING_CONTROL_HEIGHT
	for action: String in ["slash", "jump", "dodge"]:
		var button: Dictionary = TouchControls._buttons[action]
		var center: Vector2 = button["pos"]
		_check(center.y - button["radius"] >= control_top, "%s overlaps the deck." % action)
	var joystick_press := Vector2(100.0, control_top + 64.0)
	_check(TouchControls._handle_pointer(0, joystick_press, true, false), "Could not start the boarding stick in its control band.")
	TouchControls._handle_pointer(0, joystick_press + Vector2(0.0, 44.0), true, true)
	_check(Input.is_action_pressed("move_down"), "Boarding stick did not hold down for dropping.")

	_main._fade_screen(1.0, 0.35)
	window.size = Vector2i(390, 844)
	await get_tree().process_frame
	_check(TouchControls.is_orientation_blocked() and get_tree().paused, "Touch portrait did not show the prompt and pause.")
	_check(TouchControls._rotation_backdrop.texture != null, "TouchControls did not lazy-load rotation backdrop when portrait-blocked (U-6).")
	_check(not Input.is_action_pressed("move_down"), "Entering portrait did not release the touch actions.")
	var fade_alpha: float = _main.transition_fade.color.a
	await get_tree().create_timer(0.12).timeout
	_check(is_equal_approx(_main.transition_fade.color.a, fade_alpha), "The boarding fade continued behind the portrait prompt.")
	window.size = Vector2i(1152, 648)
	await get_tree().process_frame
	_check(not TouchControls.is_orientation_blocked() and not get_tree().paused, "Returning to landscape did not restore active play.")
	_check(TouchControls._rotation_backdrop.texture == null, "TouchControls did not unload rotation backdrop texture on landscape return (U-6).")
	await get_tree().create_timer(0.4).timeout
	_check(is_equal_approx(_main.transition_fade.color.a, 1.0), "The boarding fade did not resume in landscape.")
	_main.transition_fade.color.a = 0.0

	# U-5: Paused TouchControls must ignore touch input instead of latching actions.
	var prev_touch_detected := TouchControls.touch_detected
	get_tree().paused = true
	var paused_touch := InputEventScreenTouch.new()
	paused_touch.index = 3
	paused_touch.pressed = true
	paused_touch.position = TouchControls._buttons["slash"]["pos"]
	TouchControls._input(paused_touch)
	_check(not TouchControls.consume_boarding_attack(), "TouchControls latched slash input while scene tree was paused (U-5).")
	TouchControls.touch_detected = prev_touch_detected
	window.size = Vector2i(390, 844)
	await get_tree().process_frame
	window.size = Vector2i(1152, 648)
	await get_tree().process_frame
	_check(get_tree().paused, "Returning to landscape unpaused a paused game.")
	get_tree().paused = false

	var tested_boarding_fixes := false
	for path: String in _main.BOARDING_LEVEL_PATHS:
		var arena := (load(path) as PackedScene).instantiate() as BoardingArena
		if path.ends_with("boarding_hive.tscn"):
			arena.enemy_hp_bonus = 4
		add_child(arena)
		arena.camera.make_current()
		await get_tree().process_frame

		# B-8: Zero dead legacy platforms / EnemySpawn markers; duplicated background ShaderMaterials.
		var env_node := arena.get_node("Environment")
		for env_child: Node in env_node.get_children():
			if env_child is StaticBody2D:
				var ok_name := env_child.name in ["Floor", "Ceiling", "LeftWall", "RightWall"] or env_child.name.begins_with("DeckPlat_")
				_check(ok_name, "Legacy StaticBody2D '%s' remained in %s (B-8)." % [env_child.name, path])
		for arena_child: Node in arena.get_children():
			_check(not arena_child.name.begins_with("EnemySpawn") and not arena_child.name.begins_with("EliteSpawn"), "Unused spawn marker '%s' remained in %s (B-8)." % [arena_child.name, path])
		_check(arena._bg_mat != null and arena._bg_mirror_mat != null and arena._bg_mat != arena._bg_mirror_mat, "Deck background ShaderMaterials were not duplicated/isolated in %s (B-8)." % path)

		var transform := arena.get_canvas_transform()
		var floor_screen := transform * Vector2(arena.player.global_position.x, BoardingArena.FLOOR_Y)
		_check(floor_screen.y < control_top, "Touch framing covered the playable floor in %s." % path)
		_check(floor_screen.x >= 0.0 and floor_screen.x <= window.get_visible_rect().size.x, "Player was outside horizontal screen bounds in %s." % path)
		arena.player.set_physics_process(false)
		arena.player.position = Vector2(1400.0, 135.0)
		await get_tree().process_frame
		arena.camera.force_update_scroll()
		var hero_screen := arena.get_canvas_transform() * arena.player.global_position
		_check(hero_screen.y >= BoardingArena.TOUCH_JUMP_MARGIN - 1.0, "Touch framing clipped a high jump in %s." % path)
		_check(arena.camera.position.x > 600.0, "Wide boarding camera did not scroll horizontally in %s." % path)
		arena.player.position = Vector2(180.0, BoardingArena.FLOOR_Y)
		TouchControls.force_show_desktop = false
		TouchControls.touch_state_changed.emit(false)
		_check(arena.camera.position.is_equal_approx(Vector2(576.0, 324.0)), "Desktop camera did not reset in %s." % path)
		_check(arena.deck_label.get_theme_font_size("font_size") == 18, "Desktop HUD font did not reset in %s." % path)

		# B-6: Touch attack latch must be drained even while touch mode is off.
		if not tested_boarding_fixes and path.ends_with("boarding_hive.tscn"):
			TouchControls._boarding_attack_queued = true
			arena.player._physics_process(0.016)
			_check(not TouchControls.consume_boarding_attack(), "Stale touch attack latch was not drained in desktop mode (B-6).")

		TouchControls.force_show_desktop = true
		TouchControls.touch_state_changed.emit(true)

		var jetpack_count := 0
		var tested_jetpack_fire := false
		var tested_normal_stagger := false
		var first_enemy: BoardingEnemy = null
		for child: Node in arena.get_children():
			if child is BoardingEnemy:
				var enemy := child as BoardingEnemy
				if first_enemy == null:
					first_enemy = enemy
				if enemy.is_jetpack:
					jetpack_count += 1
					if not tested_jetpack_fire:
						tested_jetpack_fire = true
						var before_children := arena.get_child_count()
						enemy._jetpack_aim_dir = Vector2.ZERO
						enemy._fire_jetpack_bolt()
						_check(arena.get_child_count() == before_children + 1, "Jetpack trooper bolt did not spawn synchronously in %s." % path)
						_check(get_tree().get_node_count_in_group(&"boarding_projectiles") >= 1, "Jetpack bolt was not tagged in boarding_projectiles group (B-5).")
				elif enemy.is_elite:
					var before_hp := enemy.hp
					enemy.take_damage(1, 1.0, false)
					_check(enemy.hp == before_hp - 1 and enemy.state != BoardingEnemy.State.HURT, "Elite enemy was stunlocked by basic hit in %s." % path)
				else:
					if not tested_normal_stagger:
						tested_normal_stagger = true
						_check(enemy.hurt_stagger_time > arena.player.attack_cooldown + 0.08, "Normal enemy stagger (%.2fs) is shorter than combo cadence in %s." % [enemy.hurt_stagger_time, path])
						enemy.state = BoardingEnemy.State.CHASE
						enemy.take_damage(1, 1.0, false)
						_check(enemy.state == BoardingEnemy.State.HURT, "Normal enemy (max_hp=%d) failed to stagger in %s." % [enemy.max_hp, path])
					enemy._enter_windup()
					enemy.take_damage(1, 1.0, false)
					_check(enemy.state == BoardingEnemy.State.WINDUP, "Normal enemy windup was interrupted in %s." % path)
				if path.ends_with("boarding_overlord.tscn"):
					var material := enemy.anim_sprite.material as ShaderMaterial
					_check(material != null and material.get_shader_parameter("rim_strength") > 0.0, "Apex enemy is missing the contrast rim.")

		# B-5, B-6, B-7: Post-victory bolt clear + victory invincibility, post-death sword guard, queued-deletion damage guard.
		if not tested_boarding_fixes and path.ends_with("boarding_hive.tscn") and first_enemy != null:
			tested_boarding_fixes = true
			arena._enemies_remaining = 1
			arena._on_enemy_defeated(first_enemy)
			_check(arena.player.is_invincible(), "Deck clear did not grant post-victory invincibility (B-5).")
			var surviving_bolts := 0
			for proj: Node in get_tree().get_nodes_in_group(&"boarding_projectiles"):
				if is_instance_valid(proj) and not proj.is_queued_for_deletion():
					surviving_bolts += 1
			_check(surviving_bolts == 0, "Deck clear left active jetpack bolts in flight (B-5).")
			var pre_hp := first_enemy.hp
			arena.player.hp = 0
			arena.player._is_attacking = true
			arena.player._hit_enemies_this_swing.clear()
			arena.player._on_sword_hitbox_body_entered(first_enemy)
			_check(first_enemy.hp == pre_hp, "Dead BoardingPlayer still landed sword hit (B-6).")
			first_enemy.queue_free()
			first_enemy.take_damage(2, 1.0, false)
			_check(first_enemy.hp == pre_hp, "BoardingEnemy took damage while queued for deletion (B-7).")

		var expect_jetpack := path.ends_with("boarding_hive.tscn") or path.ends_with("boarding_prism.tscn") or path.ends_with("boarding_overlord.tscn")
		_check((jetpack_count > 0) == expect_jetpack, "Unexpected Jetpack trooper count (%d) in %s." % [jetpack_count, path])
		arena.queue_free()
		await get_tree().process_frame

	TouchControls.force_show_desktop = false
	TouchControls.set_mode(TouchControls.Mode.HIDDEN)
	window.size = original_size
