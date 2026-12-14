extends Node

const MAIN_SCENE := preload("res://scenes/main.tscn")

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

	get_tree().create_timer(15.0).timeout.connect(func() -> void:
		push_error("Regression tests timed out.")
		get_tree().quit(1)
	)
	_check_settings()
	get_tree().root.add_child(_main)
	get_tree().current_scene = _main
	_check_score_gaps()
	_main._on_start_pressed()
	_main.spawn_timer.stop()
	_main.pickup_spawn_timer.stop()
	_check_dash()
	_check_weapon_progression_and_overclock()
	_check_godot48_upgrades()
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


func _check_max_tier() -> void:
	var max_tier: int = _main.player.ship_tiers.size() - 1
	_main.upgrade_panel.cards[0].pressed.emit()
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
	_main.player.overclock_stacks = 5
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
	_check(not Input.is_action_pressed("move_down"), "Entering portrait did not release the touch actions.")
	var fade_alpha: float = _main.transition_fade.color.a
	await get_tree().create_timer(0.12).timeout
	_check(is_equal_approx(_main.transition_fade.color.a, fade_alpha), "The boarding fade continued behind the portrait prompt.")
	window.size = Vector2i(1152, 648)
	await get_tree().process_frame
	_check(not TouchControls.is_orientation_blocked() and not get_tree().paused, "Returning to landscape did not restore active play.")
	await get_tree().create_timer(0.4).timeout
	_check(is_equal_approx(_main.transition_fade.color.a, 1.0), "The boarding fade did not resume in landscape.")
	_main.transition_fade.color.a = 0.0

	get_tree().paused = true
	window.size = Vector2i(390, 844)
	await get_tree().process_frame
	window.size = Vector2i(1152, 648)
	await get_tree().process_frame
	_check(get_tree().paused, "Returning to landscape unpaused a paused game.")
	get_tree().paused = false

	for path: String in _main.BOARDING_LEVEL_PATHS:
		var arena := (load(path) as PackedScene).instantiate() as BoardingArena
		if path.ends_with("boarding_hive.tscn"):
			arena.enemy_hp_bonus = 4
		add_child(arena)
		arena.camera.make_current()
		await get_tree().process_frame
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
		TouchControls.force_show_desktop = true
		TouchControls.touch_state_changed.emit(true)

		var jetpack_count := 0
		var tested_jetpack_fire := false
		var tested_normal_stagger := false
		for child: Node in arena.get_children():
			if child is BoardingEnemy:
				var enemy := child as BoardingEnemy
				if enemy.is_jetpack:
					jetpack_count += 1
					if not tested_jetpack_fire:
						tested_jetpack_fire = true
						var before_children := arena.get_child_count()
						enemy._fire_jetpack_bolt()
						_check(arena.get_child_count() == before_children + 1, "Jetpack trooper bolt did not spawn synchronously in %s." % path)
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
		var expect_jetpack := path.ends_with("boarding_hive.tscn") or path.ends_with("boarding_prism.tscn") or path.ends_with("boarding_overlord.tscn")
		_check((jetpack_count > 0) == expect_jetpack, "Unexpected Jetpack trooper count (%d) in %s." % [jetpack_count, path])
		arena.queue_free()
		await get_tree().process_frame

	TouchControls.force_show_desktop = false
	TouchControls.set_mode(TouchControls.Mode.HIDDEN)
	window.size = original_size
