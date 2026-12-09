extends CanvasLayer
## Çift modlu dokunmatik kontrol katmanı (Autoload: TouchControls).
## - Uzay Modu: Sol serbest (floating) hareket joystick'i + Otomatik Nişan/Ateş (+ opsiyonel sağ manuel nişan) + DASH
## - Gemi Baskını Modu: Sol serbest (floating) hareket joystick'i + Sağ (KILIÇ / ZIPLA / DODGE) butonları
## - PC'de (dokunmatik ekranlı laptoplar dahil) klavye/fare ile gizlidir; mobilde veya ilk ekran dokunuşunda açılır.
## - PC'de test etmek için F9 ile açıp kapatabilirsin.

enum Mode { HIDDEN, SPACE, BOARDING }

signal touch_state_changed(active: bool)

var mode: Mode = Mode.HIDDEN
var touch_detected: bool = false
var force_show_desktop: bool = false

# Space joystick çıktıları (player.gd okur)
var move_vector: Vector2 = Vector2.ZERO
var aim_vector: Vector2 = Vector2.ZERO

# Kare hızından (60/90/120/144Hz) bağımsız tek-basım kuyrukları
var _boarding_attack_queued: bool = false
var _boarding_dodge_queued: bool = false
var _space_dash_queued: bool = false

# Çoklu dokunma (multi-touch) parmak takibi
var _move_finger: int = -1
var _aim_finger: int = -1
var _button_fingers: Dictionary = {} # finger_id -> button_key
var _active_actions: Dictionary = {} # action_name -> bool

# Dinamik yerleşim
var _move_home: Vector2 = Vector2(150, 500)
var _move_center: Vector2 = Vector2(150, 500)
var _aim_center: Vector2 = Vector2(1002, 500)
var _stick_radius: float = 64.0
var _knob_radius: float = 26.0
var _buttons: Dictionary = {}

var _draw_layer: Control = null


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Windows dokunmatik laptoplarda fareyi kilitlememek için yalnızca mobil OS'te baştan aç;
	# mobil web tarayıcılarında ilk InputEventScreenTouch ile anında açılır.
	touch_detected = OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")

	_draw_layer = Control.new()
	_draw_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw_layer.draw.connect(_on_draw_controls)
	add_child(_draw_layer)

	get_viewport().size_changed.connect(_rebuild_layout)
	Locale.language_changed.connect(_on_language_changed)
	_rebuild_layout()
	_update_visibility()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_all_inputs()


func _on_language_changed(_lang: String) -> void:
	if _draw_layer:
		_draw_layer.queue_redraw()


func is_touch_active() -> bool:
	return touch_detected or force_show_desktop


func consume_boarding_attack() -> bool:
	if _boarding_attack_queued:
		_boarding_attack_queued = false
		return true
	return false


func consume_boarding_dodge() -> bool:
	if _boarding_dodge_queued:
		_boarding_dodge_queued = false
		return true
	return false


func consume_space_dash() -> bool:
	if _space_dash_queued:
		_space_dash_queued = false
		return true
	return false


func set_mode(new_mode: Mode) -> void:
	if mode == new_mode:
		return
	_release_all_inputs()
	mode = new_mode
	_rebuild_layout()
	_update_visibility()


func _update_visibility() -> void:
	visible = is_touch_active() and mode != Mode.HIDDEN and not get_tree().paused
	if _draw_layer:
		_draw_layer.queue_redraw()


func _process(_delta: float) -> void:
	var should_show := is_touch_active() and mode != Mode.HIDDEN and not get_tree().paused
	if visible != should_show:
		if not should_show:
			_release_all_inputs()
		visible = should_show
		_draw_layer.queue_redraw()


func _rebuild_layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 0 or vp.y <= 0:
		vp = Vector2(1152, 648)

	var pad_x := maxf(36.0, vp.x * 0.04)
	var pad_y := maxf(30.0, vp.y * 0.05)
	_stick_radius = clampf(minf(vp.x, vp.y) * 0.105, 54.0, 74.0)
	_knob_radius = _stick_radius * 0.42

	_move_home = Vector2(pad_x + _stick_radius + 26.0, vp.y - pad_y - _stick_radius - 12.0)
	if _move_finger == -1:
		_move_center = _move_home
	_aim_center = Vector2(vp.x - pad_x - _stick_radius - 26.0, vp.y - pad_y - _stick_radius - 12.0)

	_buttons.clear()
	# Pause butonu: Boss HP barı veya DeckLabel ile çakışmaması için sol üst HP'nin altında
	var pause_pos := Vector2(46.0, 114.0) if mode == Mode.SPACE else Vector2(46.0, 74.0)
	_buttons["pause"] = {
		"pos": pause_pos,
		"radius": 22.0,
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
		var right_x := vp.x - pad_x - 60.0
		var right_y := vp.y - pad_y - 56.0
		_buttons["slash"] = {
			"pos": Vector2(right_x, right_y),
			"radius": 44.0,
			"action": "",
			"label_key": "touch_slash",
			"color": Color(0.3, 0.95, 1.0, 0.94),
			"tap_only": true,
		}
		_buttons["jump"] = {
			"pos": Vector2(right_x - 8.0, right_y - 116.0),
			"radius": 38.0,
			"action": "jump",
			"label_key": "touch_jump",
			"color": Color(0.4, 1.0, 0.72, 0.90),
			"tap_only": false,
		}
		_buttons["dodge"] = {
			"pos": Vector2(right_x - 118.0, right_y - 10.0),
			"radius": 36.0,
			"action": "",
			"label_key": "touch_dodge",
			"color": Color(1.0, 0.8, 0.3, 0.90),
			"tap_only": true,
		}

	if _draw_layer:
		_draw_layer.queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.is_echo():
		if event.keycode == KEY_F9:
			force_show_desktop = not force_show_desktop
			if not force_show_desktop:
				_release_all_inputs()
			_update_visibility()
			touch_state_changed.emit(is_touch_active())
			get_viewport().set_input_as_handled()
			return
		# Gerçek klavye tuşu basıldığında dokunmatik modu (F9 zorlaması yoksa) kapat
		if touch_detected and not force_show_desktop and event.device >= 0:
			touch_detected = false
			_release_all_inputs()
			_update_visibility()
			touch_state_changed.emit(is_touch_active())

	if event is InputEventScreenTouch:
		if not touch_detected:
			touch_detected = true
			_update_visibility()
			touch_state_changed.emit(is_touch_active())
		if visible and not get_tree().paused:
			if _handle_pointer(event.index, event.position, event.pressed, false):
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and visible and not get_tree().paused:
		if _handle_pointer(event.index, event.position, true, true):
			get_viewport().set_input_as_handled()
	elif force_show_desktop and visible and not get_tree().paused:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if _handle_pointer(99, event.position, event.pressed, false):
				get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion and (_move_finger == 99 or _aim_finger == 99 or _button_fingers.has(99)):
			if _handle_pointer(99, event.position, true, true):
				get_viewport().set_input_as_handled()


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

	# Her iki modda da sol yarıda dokunduğun yerde serbest (floating) hareket joystick'i açılır
	var vp := get_viewport().get_visible_rect().size
	if pos.x < vp.x * 0.5 and pos.y > 140.0 and _move_finger == -1:
		_move_finger = finger_id
		_move_center = Vector2(
			clampf(pos.x, _stick_radius + 16.0, vp.x * 0.45),
			clampf(pos.y, 140.0, vp.y - _stick_radius - 16.0)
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
	ev_down.action = "ui_cancel"
	ev_down.pressed = true
	Input.parse_input_event(ev_down)
	call_deferred("_release_pause_action")


func _release_pause_action() -> void:
	var ev_up := InputEventAction.new()
	ev_up.action = "ui_cancel"
	ev_up.pressed = false
	Input.parse_input_event(ev_up)


func _hit_test_button(pos: Vector2, margin_mult: float) -> String:
	var best_key := ""
	var best_dist := INF
	for key: String in _buttons.keys():
		var btn: Dictionary = _buttons[key]
		var d := pos.distance_to(btn["pos"])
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


func _sync_button_actions() -> void:
	var pressed_now: Dictionary = {}
	for key: String in _button_fingers.values():
		if _buttons.has(key) and not _buttons[key]["tap_only"] and _buttons[key]["action"] != "":
			pressed_now[_buttons[key]["action"]] = true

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
	if not visible:
		return

	var font := ThemeDB.fallback_font
	if mode == Mode.SPACE:
		_draw_joystick(_move_center, move_vector, Color(0.3, 0.85, 1.0, 0.48), Locale.t("touch_move"), font)
		_draw_joystick(_aim_center, aim_vector, Color(1.0, 0.45, 0.45, 0.40), Locale.t("touch_aim_auto"), font)
	elif mode == Mode.BOARDING:
		_draw_joystick(_move_center, move_vector, Color(0.3, 0.85, 1.0, 0.48), Locale.t("touch_move"), font)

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
		var fsize := 13 if label.length() > 2 else 18
		var tsize := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
		_draw_layer.draw_string(font, pos + Vector2(-tsize.x * 0.5, fsize * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.95, 0.98, 1.0, 0.94))


func _draw_joystick(center: Vector2, vec: Vector2, col: Color, caption: String, font: Font) -> void:
	_draw_layer.draw_circle(center, _stick_radius, Color(col.r, col.g, col.b, 0.12))
	_draw_layer.draw_arc(center, _stick_radius, 0.0, TAU, 40, Color(col.r, col.g, col.b, 0.62), 2.5, true)
	var knob_pos := center + vec * (_stick_radius - _knob_radius * 0.35)
	_draw_layer.draw_circle(knob_pos, _knob_radius, Color(col.r, col.g, col.b, 0.44))
	_draw_layer.draw_arc(knob_pos, _knob_radius, 0.0, TAU, 28, Color(0.85, 0.97, 1.0, 0.85), 2.0, true)
	var tsize := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
	_draw_layer.draw_string(font, center + Vector2(-tsize.x * 0.5, _stick_radius + 18.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.8, 0.92, 1.0, 0.68))
