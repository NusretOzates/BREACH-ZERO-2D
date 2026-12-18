extends CanvasLayer
## Dual-mode touch control overlay (Autoload: `TouchControls`).
## Provides a floating movement joystick, auto-aim/manual-aim stick, and action buttons for Space and Boarding modes,
## plus a portrait orientation blocker that pauses active gameplay until rotated back to landscape.

## Active control layout mode matching the current gameplay phase.
enum Mode { HIDDEN, SPACE, BOARDING }

## Emitted whenever [method is_touch_active] changes between touch and desktop/gamepad input.
signal touch_state_changed(active: bool)
## Emitted whenever the portrait orientation blocker turns on or off.
signal orientation_block_changed(blocked: bool)

## Height in viewport pixels reserved at the bottom of the screen for Boarding mode touch controls.
const BOARDING_CONTROL_HEIGHT := 160.0
## Background fill color for the Boarding control band and portrait orientation overlay.
const CONTROL_PANEL_COLOR := Color(0.025, 0.055, 0.10)
## Resource path for the portrait orientation backdrop, lazy-loaded only while blocked to avoid pinning 4K VRAM.
const ROTATION_BACKDROP_PATH: String = "res://assets/sprites/space/space_bg.png"

## Current touch control layout mode (`HIDDEN`, `SPACE`, or `BOARDING`).
var mode: Mode = Mode.HIDDEN
## True when running on a mobile pointer device or after touch input has been detected.
var touch_detected: bool = false
## Desktop preview override toggled via `F9` (and used by headless regression tests).
var force_show_desktop: bool = false

## Normalized movement stick vector (`[-1..1]` per axis) read by Space mode player movement.
var move_vector: Vector2 = Vector2.ZERO
## Normalized manual-aim stick vector (`[-1..1]` per axis) read by Space mode aiming.
var aim_vector: Vector2 = Vector2.ZERO

# Frame-rate-independent single-tap latches consumed in _physics_process.
var _boarding_attack_queued: bool = false
var _boarding_dodge_queued: bool = false
var _space_dash_queued: bool = false

# Multi-touch finger tracking.
var _move_finger: int = -1
var _aim_finger: int = -1
var _button_fingers: Dictionary[int, String] = {}
var _active_actions: Dictionary[String, bool] = {}

# Dynamic layout geometry.
var _move_home: Vector2 = Vector2(150, 500)
var _move_center: Vector2 = Vector2(150, 500)
var _aim_center: Vector2 = Vector2(1002, 500)
var _stick_radius: float = 64.0
var _knob_radius: float = 26.0
var _buttons: Dictionary[String, Dictionary] = {}

var _draw_layer: Control = null
var _rotation_panel: ColorRect
var _rotation_backdrop: TextureRect = null
var _rotation_title: Label
var _rotation_body: Label
var _paused_before_rotation := false
var _has_mobile_pointer := false
var _last_orientation_vp := Vector2.ZERO


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Enable at startup only on mobile pointers so touchscreen Windows laptops keep mouse/KB control;
	# mobile web browsers also auto-enable on the first InputEventScreenTouch.
	_has_mobile_pointer = OS.has_feature("mobile")
	if OS.has_feature("web"):
		_has_mobile_pointer = OS.has_feature("web_android") or OS.has_feature("web_ios") or bool(JavaScriptBridge.eval("typeof matchMedia === 'function' && matchMedia('(pointer: coarse)').matches", true))
	touch_detected = _has_mobile_pointer

	_draw_layer = Control.new()
	_draw_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw_layer.draw.connect(_on_draw_controls)
	add_child(_draw_layer)
	_create_rotation_panel()

	get_viewport().size_changed.connect(_on_viewport_size_changed)
	Locale.language_changed.connect(_on_language_changed)
	_rebuild_layout()
	_update_visibility()
	_update_orientation.call_deferred()


func _exit_tree() -> void:
	if Locale.language_changed.is_connected(_on_language_changed):
		Locale.language_changed.disconnect(_on_language_changed)
	var vp := get_viewport()
	if vp != null and vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.disconnect(_on_viewport_size_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_all_inputs()


func _on_language_changed(_lang: String) -> void:
	if _draw_layer != null:
		_draw_layer.queue_redraw()
	_rotation_title.text = Locale.t("rotate_title")
	_rotation_body.text = Locale.t("rotate_body")


## Returns true while the portrait orientation blocker is visible and pausing gameplay.
func is_orientation_blocked() -> bool:
	return is_instance_valid(_rotation_panel) and _rotation_panel.visible


func _create_rotation_panel() -> void:
	_rotation_panel = ColorRect.new()
	_rotation_panel.color = CONTROL_PANEL_COLOR
	_rotation_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rotation_panel.hide()
	add_child(_rotation_panel)

	_rotation_backdrop = TextureRect.new()
	_rotation_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rotation_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_rotation_backdrop.modulate = Color(0.37, 0.45, 0.61)
	_rotation_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rotation_panel.add_child(_rotation_backdrop)
	_rotation_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_rotation_panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 22)
	center.add_child(stack)

	var icon := Control.new()
	icon.custom_minimum_size = Vector2(248.0, 210.0)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(_draw_rotation_icon.bind(icon))
	stack.add_child(icon)

	_rotation_title = Label.new()
	_rotation_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rotation_title.add_theme_font_size_override("font_size", 66)
	_rotation_title.add_theme_color_override("font_outline_color", CONTROL_PANEL_COLOR)
	_rotation_title.add_theme_constant_override("outline_size", 10)
	stack.add_child(_rotation_title)
	_rotation_body = Label.new()
	_rotation_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rotation_body.add_theme_font_size_override("font_size", 44)
	_rotation_body.add_theme_color_override("font_color", Color(0.68, 0.84, 0.94))
	_rotation_body.add_theme_color_override("font_outline_color", CONTROL_PANEL_COLOR)
	_rotation_body.add_theme_constant_override("outline_size", 8)
	stack.add_child(_rotation_body)
	_on_language_changed("")


func _draw_rotation_icon(icon: Control) -> void:
	var cyan := Color(0.42, 0.90, 1.0)
	var phone_center := Vector2(icon.size.x * 0.5, 143.0)
	var phone_size := Vector2(224.0, 108.0)
	var phone := StyleBoxFlat.new()
	phone.bg_color = Color(0.025, 0.055, 0.10, 0.65)
	phone.border_color = cyan
	phone.set_border_width_all(7)
	phone.set_corner_radius_all(19)
	icon.draw_style_box(phone, Rect2(phone_center - phone_size * 0.5, phone_size))
	icon.draw_line(phone_center + Vector2(83.0, -14.0), phone_center + Vector2(83.0, 14.0), cyan, 6.0, true)

	var arc_center := phone_center - Vector2(0.0, 25.0)
	var arc_radius := 104.0
	var end_angle := -0.68
	icon.draw_arc(arc_center, arc_radius, -2.70, end_angle, 32, cyan, 7.0, true)
	var arc_radial := Vector2.from_angle(end_angle)
	var arrow_direction := Vector2(-arc_radial.y, arc_radial.x)
	var arrow_tip := arc_center + arc_radial * arc_radius
	var arrow_tail := arrow_tip - arrow_direction * 22.0
	icon.draw_line(arrow_tail - arc_radial * 11.0, arrow_tip, cyan, 7.0, true)
	icon.draw_line(arrow_tip, arrow_tail + arc_radial * 11.0, cyan, 7.0, true)


## Toggles the portrait orientation blocker, preserving prior pause state and lazy-loading the 4K backdrop.
func _update_orientation() -> void:
	var frame := get_viewport().get_visible_rect().size
	var blocked := is_touch_active() and frame.y > frame.x
	if blocked == is_orientation_blocked():
		return

	_release_all_inputs()
	if blocked:
		_paused_before_rotation = get_tree().paused
		get_tree().paused = true
	else:
		get_tree().paused = _paused_before_rotation
	if is_instance_valid(_rotation_backdrop):
		_rotation_backdrop.texture = load(ROTATION_BACKDROP_PATH) as Texture2D if blocked else null
	_rotation_panel.visible = blocked
	orientation_block_changed.emit(blocked)
	_update_visibility()


func _on_viewport_size_changed() -> void:
	_release_all_inputs()
	_rebuild_layout()
	_update_orientation()


## Returns true when touch controls are enabled via touch detection or the desktop `F9` override.
func is_touch_active() -> bool:
	return touch_detected or force_show_desktop


## Consumes and returns the latched Boarding sword-slash tap for the current physics tick.
func consume_boarding_attack() -> bool:
	if _boarding_attack_queued:
		_boarding_attack_queued = false
		return true
	return false


## Consumes and returns the latched Boarding dodge tap for the current physics tick.
func consume_boarding_dodge() -> bool:
	if _boarding_dodge_queued:
		_boarding_dodge_queued = false
		return true
	return false


## Consumes and returns the latched Space dash tap for the current physics tick.
func consume_space_dash() -> bool:
	if _space_dash_queued:
		_space_dash_queued = false
		return true
	return false


## Switches the active touch layout to [param new_mode], releasing held inputs and rebuilding button geometry.
func set_mode(new_mode: Mode) -> void:
	if mode == new_mode:
		return
	_release_all_inputs()
	mode = new_mode
	_rebuild_layout()
	_update_visibility()


func _update_visibility() -> void:
	if _draw_layer == null:
		return
	_draw_layer.visible = is_touch_active() and mode != Mode.HIDDEN and not get_tree().paused
	_draw_layer.queue_redraw()


func _process(_delta: float) -> void:
	var cur_vp := get_viewport().get_visible_rect().size
	if cur_vp != _last_orientation_vp:
		_last_orientation_vp = cur_vp
		_rebuild_layout()
		_update_orientation()
	if _draw_layer == null:
		return
	var should_show := is_touch_active() and mode != Mode.HIDDEN and not get_tree().paused
	if _draw_layer.visible != should_show:
		if not should_show:
			_release_all_inputs()
		_draw_layer.visible = should_show
		_draw_layer.queue_redraw()


func _get_safe_insets(vp: Vector2) -> Dictionary[String, float]:
	var zero: Dictionary[String, float] = {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if DisplayServer.get_name() == "headless":
		return zero
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var screen := Vector2(DisplayServer.screen_get_size())
	if safe.size.x <= 0.0 or safe.size.y <= 0.0 or screen.x <= 0.0 or screen.y <= 0.0:
		return zero
	var to_ui := vp / screen
	var result: Dictionary[String, float] = {
		"left": maxf(0.0, safe.position.x * to_ui.x),
		"top": maxf(0.0, safe.position.y * to_ui.y),
		"right": maxf(0.0, (screen.x - safe.end.x) * to_ui.x),
		"bottom": maxf(0.0, (screen.y - safe.end.y) * to_ui.y),
	}
	return result


## Recomputes stick and button hitboxes for the current viewport size, safe-area insets, and [member mode].
func _rebuild_layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 0 or vp.y <= 0:
		vp = Vector2(1152, 648)

	var insets := _get_safe_insets(vp)
	var pad_l := maxf(36.0, vp.x * 0.04) + insets["left"]
	var pad_r := maxf(36.0, vp.x * 0.04) + insets["right"]
	var pad_t := insets["top"]
	var pad_b := insets["bottom"]
	var pad_y := maxf(30.0, vp.y * 0.05) + pad_b
	_stick_radius = clampf(minf(vp.x, vp.y) * 0.105, 54.0, 74.0)
	_knob_radius = _stick_radius * 0.42

	_move_home = Vector2(pad_l + _stick_radius + 26.0, vp.y - pad_y - _stick_radius - 12.0)
	if _move_finger == -1:
		_move_center = _move_home
	_aim_center = Vector2(vp.x - pad_r - _stick_radius - 26.0, vp.y - pad_y - _stick_radius - 12.0)

	_buttons.clear()
	# Pause button sits below the top-left HP label so it never overlaps the boss bar or DeckLabel.
	var pause_pos := Vector2(70.0 + insets["left"], (128.0 if mode == Mode.SPACE else 95.0) + pad_t)
	_buttons["pause"] = {
		"pos": pause_pos,
		"radius": 34.0,
		"action": "",
		"label_key": "",
		"static_label": "II",
		"color": Color(0.55, 0.85, 1.0, 0.78),
		"tap_only": true,
	}

	if mode == Mode.SPACE:
		_buttons["dash"] = {
			"pos": Vector2(_aim_center.x - 10.0, _aim_center.y - _stick_radius - 66.0),
			"radius": 40.0,
			"action": "",
			"label_key": "touch_dash",
			"color": Color(0.3, 0.92, 1.0, 0.88),
			"tap_only": true,
		}
	elif mode == Mode.BOARDING:
		var control_top := vp.y - BOARDING_CONTROL_HEIGHT
		var bottom_shift := minf(pad_b, 32.0)
		var right_x := vp.x - pad_r - 48.0
		var right_y := vp.y - BOARDING_CONTROL_HEIGHT * 0.5 - bottom_shift
		_stick_radius = 47.0
		_knob_radius = 20.0
		_move_home = Vector2(pad_l + 62.0, maxf(control_top + _stick_radius, right_y - 3.0))
		if _move_finger == -1:
			_move_center = _move_home
		_buttons["slash"] = {
			"pos": Vector2(right_x, right_y),
			"radius": 44.0,
			"action": "",
			"label_key": "touch_slash",
			"color": Color(0.3, 0.95, 1.0, 0.94),
			"tap_only": true,
		}
		_buttons["jump"] = {
			"pos": Vector2(right_x - 108.0, right_y),
			"radius": 42.0,
			"action": "jump",
			"label_key": "touch_jump",
			"color": Color(0.4, 1.0, 0.72, 0.90),
			"tap_only": false,
		}
		_buttons["dodge"] = {
			"pos": Vector2(right_x - 216.0, right_y),
			"radius": 42.0,
			"action": "",
			"label_key": "touch_dodge",
			"color": Color(1.0, 0.8, 0.3, 0.90),
			"tap_only": true,
		}

	if _draw_layer != null:
		_draw_layer.queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.is_echo():
		if event.keycode == KEY_F9:
			force_show_desktop = not force_show_desktop
			if not force_show_desktop:
				_release_all_inputs()
			_update_orientation()
			_update_visibility()
			touch_state_changed.emit(is_touch_active())
			get_viewport().set_input_as_handled()
			return
		# Auto-hide touch UI on real physical keyboard input (4.7+ DEVICE_ID_EMULATION check).
		if touch_detected and not _has_mobile_pointer and not force_show_desktop and event.device != InputEvent.DEVICE_ID_EMULATION:
			touch_detected = false
			_release_all_inputs()
			_update_orientation()
			_update_visibility()
			touch_state_changed.emit(is_touch_active())

	if touch_detected and not force_show_desktop:
		var is_real_gamepad := false
		if event is InputEventJoypadButton:
			is_real_gamepad = (event as InputEventJoypadButton).pressed
		elif event is InputEventJoypadMotion:
			is_real_gamepad = absf((event as InputEventJoypadMotion).axis_value) > 0.35
		if is_real_gamepad:
			touch_detected = false
			_release_all_inputs()
			_update_orientation()
			_update_visibility()
			touch_state_changed.emit(is_touch_active())

	if event is InputEventScreenTouch:
		if not touch_detected:
			touch_detected = true
			_update_orientation()
			_update_visibility()
			touch_state_changed.emit(is_touch_active())
	if is_orientation_blocked():
		get_viewport().set_input_as_handled()
		return

	var is_paused := get_tree().paused
	if is_paused:
		if _draw_layer != null and _draw_layer.visible:
			_release_all_inputs()
			_draw_layer.visible = false
		return

	var input_enabled := _draw_layer != null and _draw_layer.visible
	if not input_enabled:
		return

	if event is InputEventScreenTouch:
		if _handle_pointer(event.index, event.position, event.pressed, false):
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if _handle_pointer(event.index, event.position, true, true):
			get_viewport().set_input_as_handled()
	elif force_show_desktop:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if _handle_pointer(99, event.position, event.pressed, false):
				get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion and (_move_finger == 99 or _aim_finger == 99 or _button_fingers.has(99)):
			if _handle_pointer(99, event.position, true, true):
				get_viewport().set_input_as_handled()


## Routes touch/simulated pointer down, drag, and release events to buttons and floating joysticks.
func _handle_pointer(finger_id: int, pos: Vector2, pressed: bool, is_drag: bool) -> bool:
	var handled := false
	if not pressed:
		if finger_id == _move_finger:
			_move_finger = -1
			move_vector = Vector2.ZERO
			_move_center = _move_home
			_sync_button_actions()
			handled = true
		if finger_id == _aim_finger:
			_aim_finger = -1
			aim_vector = Vector2.ZERO
			handled = true
		if _button_fingers.has(finger_id):
			_button_fingers.erase(finger_id)
			_sync_button_actions()
			handled = true
		if handled:
			_draw_layer.queue_redraw()
		return handled

	if is_drag:
		if finger_id == _move_finger:
			_update_move_stick(pos)
			_draw_layer.queue_redraw()
			return true
		if finger_id == _aim_finger:
			_update_aim_stick(pos)
			_draw_layer.queue_redraw()
			return true
		return _button_fingers.has(finger_id)

	var hit_key := _hit_test_button(pos, 1.15)
	if hit_key != "":
		if hit_key == "pause":
			_release_all_inputs()
			_trigger_pause_action()
			return true
		_button_fingers[finger_id] = hit_key
		match hit_key:
			"slash":
				_boarding_attack_queued = true
			"dodge":
				_boarding_dodge_queued = true
			"dash":
				_space_dash_queued = true
			_:
				_sync_button_actions()
		_draw_layer.queue_redraw()
		return true

	# In Boarding mode, only start the movement stick inside the reserved bottom control strip.
	var vp := get_viewport().get_visible_rect().size
	var control_top := vp.y - BOARDING_CONTROL_HEIGHT if mode == Mode.BOARDING else 140.0
	if pos.x < vp.x * 0.5 and pos.y > control_top and _move_finger == -1:
		_move_finger = finger_id
		var min_y := control_top + _stick_radius if mode == Mode.BOARDING else control_top
		var max_y := maxf(min_y, vp.y - _stick_radius - 24.0)
		_move_center = Vector2(
			clampf(pos.x, _stick_radius + 16.0, maxf(_stick_radius + 16.0, vp.x * 0.45)),
			clampf(pos.y, min_y, max_y)
		)
		_update_move_stick(pos)
		_draw_layer.queue_redraw()
		return true

	if mode == Mode.SPACE and pos.x >= vp.x * 0.5 and _aim_finger == -1 and pos.distance_to(_aim_center) <= _stick_radius * 1.9:
		_aim_finger = finger_id
		_update_aim_stick(pos)
		_draw_layer.queue_redraw()
		return true

	return false


func _trigger_pause_action() -> void:
	var ev_down := InputEventAction.new()
	ev_down.action = &"ui_cancel"
	ev_down.pressed = true
	Input.parse_input_event(ev_down)
	call_deferred("_release_pause_action")


func _release_pause_action() -> void:
	var ev_up := InputEventAction.new()
	ev_up.action = &"ui_cancel"
	ev_up.pressed = false
	Input.parse_input_event(ev_up)


func _hit_test_button(pos: Vector2, margin_mult: float) -> String:
	var best_key := ""
	var best_dist := INF
	for key: String in _buttons.keys():
		var btn: Dictionary = _buttons[key]
		var btn_pos: Vector2 = btn["pos"]
		var d := pos.distance_to(btn_pos)
		if d <= float(btn["radius"]) * margin_mult and d < best_dist:
			best_dist = d
			best_key = key
	return best_key


func _update_move_stick(pos: Vector2) -> void:
	var delta := pos - _move_center
	var dist := delta.length()
	if dist > _stick_radius:
		delta = delta.normalized() * _stick_radius
	move_vector = delta / _stick_radius
	if mode == Mode.BOARDING:
		_sync_button_actions()


func _update_aim_stick(pos: Vector2) -> void:
	var delta := pos - _aim_center
	var dist := delta.length()
	if dist > _stick_radius:
		delta = delta.normalized() * _stick_radius
	aim_vector = delta / _stick_radius


## Synchronizes held virtual buttons and Boarding stick axes with Godot's InputMap actions.
func _sync_button_actions() -> void:
	var pressed_now: Dictionary[String, bool] = {}
	for key: String in _button_fingers.values():
		if _buttons.has(key) and not bool(_buttons[key]["tap_only"]) and str(_buttons[key]["action"]) != "":
			pressed_now[str(_buttons[key]["action"])] = true

	if mode == Mode.BOARDING:
		if move_vector.x < -0.22:
			pressed_now["move_left"] = true
		elif move_vector.x > 0.22:
			pressed_now["move_right"] = true
		if move_vector.y > 0.55:
			pressed_now["move_down"] = true

	for act: String in ["move_left", "move_right", "move_down", "jump"]:
		var want := pressed_now.has(act)
		var had: bool = _active_actions.get(act, false)
		if want and not had:
			Input.action_press(act)
		elif not want and had:
			Input.action_release(act)
		_active_actions[act] = want


## Resets all tracked fingers, queued tap latches, and pressed InputMap actions.
func _release_all_inputs() -> void:
	_move_finger = -1
	_aim_finger = -1
	move_vector = Vector2.ZERO
	_move_center = _move_home
	aim_vector = Vector2.ZERO
	_boarding_attack_queued = false
	_boarding_dodge_queued = false
	_space_dash_queued = false
	_button_fingers.clear()
	for act: String in _active_actions.keys():
		if _active_actions[act]:
			Input.action_release(act)
	_active_actions.clear()


func _on_draw_controls() -> void:
	var font := ThemeDB.fallback_font
	if mode == Mode.SPACE:
		_draw_joystick(_move_center, move_vector, Color(0.3, 0.85, 1.0), Locale.t("touch_move"), font, _move_finger != -1)
		_draw_joystick(_aim_center, aim_vector, Color(1.0, 0.45, 0.45), Locale.t("touch_aim_auto"), font, _aim_finger != -1)
	elif mode == Mode.BOARDING:
		var frame := _draw_layer.size
		var top := frame.y - BOARDING_CONTROL_HEIGHT
		_draw_layer.draw_rect(Rect2(0.0, top, frame.x, BOARDING_CONTROL_HEIGHT), CONTROL_PANEL_COLOR)
		_draw_layer.draw_line(Vector2(0.0, top), Vector2(frame.x, top), Color(0.24, 0.54, 0.66), 2.0)
		_draw_joystick(_move_center, move_vector, Color(0.3, 0.85, 1.0), Locale.t("touch_move"), font, _move_finger != -1)
		var hint := Locale.t("boarding_controls_touch")
		var left_bound := _move_home.x + _stick_radius + 14.0
		var right_bound := frame.x * 0.72
		if _buttons.has("dodge"):
			var dodge_btn: Dictionary = _buttons["dodge"]
			var dodge_pos: Vector2 = dodge_btn["pos"]
			right_bound = dodge_pos.x - float(dodge_btn["radius"]) - 14.0
		var avail_w := maxf(120.0, right_bound - left_bound)
		var hint_font_size := 20
		var hint_size := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hint_font_size)
		while hint_font_size > 12 and hint_size.x > avail_w:
			hint_font_size -= 1
			hint_size = font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hint_font_size)
		var hint_center := (left_bound + right_bound) * 0.5
		_draw_layer.draw_string(font, Vector2(hint_center - hint_size.x * 0.5, top + 28.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hint_font_size, Color(0.72, 0.88, 0.96))

	var active_keys := _button_fingers.values()
	for key: String in _buttons.keys():
		var btn: Dictionary = _buttons[key]
		var pos: Vector2 = btn["pos"]
		var r: float = btn["radius"]
		var col: Color = btn["color"]
		var is_down := key in active_keys
		var fill := Color(col.r, col.g, col.b, 0.40 if is_down else 0.16)
		var ring := Color(col.r, col.g, col.b, 0.96 if is_down else 0.68)
		_draw_layer.draw_circle(pos, r, fill)
		_draw_layer.draw_arc(pos, r, 0.0, TAU, 36, ring, 2.5, true)

		var label_key: String = btn.get("label_key", "")
		var label: String = Locale.t(label_key) if label_key != "" else str(btn.get("static_label", ""))
		var fsize := 20 if label.length() > 2 else 24
		var tsize := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
		_draw_layer.draw_string(font, pos + Vector2(-tsize.x * 0.5, fsize * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.95, 0.98, 1.0, 0.94))


func _draw_joystick(center: Vector2, vec: Vector2, col: Color, caption: String, font: Font, engaged: bool = true) -> void:
	var opacity := 1.0 if engaged else 0.58
	_draw_layer.draw_circle(center, _stick_radius, Color(col.r, col.g, col.b, 0.12 * opacity))
	_draw_layer.draw_arc(center, _stick_radius, 0.0, TAU, 40, Color(col.r, col.g, col.b, 0.62 * opacity), 2.5, true)
	var knob_pos := center + vec * (_stick_radius - _knob_radius * 0.35)
	_draw_layer.draw_circle(knob_pos, _knob_radius, Color(col.r, col.g, col.b, 0.44 * opacity))
	_draw_layer.draw_arc(knob_pos, _knob_radius, 0.0, TAU, 28, Color(0.85, 0.97, 1.0, 0.85 * opacity), 2.0, true)
	var tsize := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_CENTER, -1, 19)
	_draw_layer.draw_string(font, center + Vector2(-tsize.x * 0.5, _stick_radius + 20.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(0.8, 0.92, 1.0, 0.85))
