extends Control

# All positions use the stretched viewport's logical pixels.
const PAD_RADIUS := 84.0
const ACTION_RADIUS := 56.0
const MENU_RADIUS := 32.0
const TURN_SPEED := 3.2
const NO_POINTER := -2
const MOUSE := -1
const INK := Color(0.035, 0.065, 0.12, 0.68)
const LINE := Color(0.83, 0.9, 1.0, 0.9)
const ACTIVE := Color(0.12, 0.36, 0.8, 0.84)

@onready var player = $"../../Player"
@onready var pause_menu = $"../../Pause"

var pad_center: Vector2
var action_center: Vector2
var menu_center: Vector2
var _look_pointer := NO_POINTER
var _action_pointer := NO_POINTER
var _menu_pointer := NO_POINTER
var _stick := Vector2.ZERO


func _ready() -> void:
	ShiftSettings.touch_controls_changed.connect(_refresh)
	player.control_state_changed.connect(_refresh)
	resized.connect(_refresh)
	_refresh()


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	match what:
		NOTIFICATION_PAUSED, NOTIFICATION_UNPAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_refresh()


func _refresh() -> void:
	_look_pointer = NO_POINTER
	_action_pointer = NO_POINTER
	_menu_pointer = NO_POINTER
	_stick = Vector2.ZERO
	visible = ShiftSettings.mobile_controls and player.alive and not get_tree().paused
	set_process_input(visible)
	set_process(visible)
	if not visible:
		return

	var area := Rect2(Vector2.ZERO, size)
	if ShiftSettings.is_mobile_device:
		var safe := Rect2(DisplayServer.get_display_safe_area())
		if safe.has_area():
			var viewport_safe := get_viewport().get_screen_transform().affine_inverse() * safe
			if area.intersects(viewport_safe):
				area = area.intersection(viewport_safe)
	var left := area.position.x + 118.0
	var right := area.end.x - 118.0
	var bottom := area.end.y - 138.0 # Above the oxygen gauge.
	pad_center = Vector2(right if ShiftSettings.mirror_controls else left, bottom)
	action_center = Vector2(left if ShiftSettings.mirror_controls else right, bottom)
	menu_center = Vector2(area.end.x - 52.0, area.position.y + 48.0)
	queue_redraw()


func _process(delta: float) -> void:
	var distance := _stick.length()
	var deadzone := ShiftSettings.joystick_deadzone / 100.0
	if distance <= deadzone:
		return
	# Ease into the turn outside the dead zone, preserving full speed at the rim.
	var strength := inverse_lerp(deadzone, 1.0, distance)
	player.look_around(_stick.normalized() * strength * strength * TURN_SPEED * delta)


func _input(event: InputEvent) -> void:
	var handled := false
	if event is InputEventScreenTouch:
		handled = _pointer(event.index, event.position, event.pressed, event.canceled)
	elif event is InputEventScreenDrag:
		handled = _drag(event.index, event.position)
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		# Allow a real mouse to operate the controls on a desktop too.
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			handled = _pointer(MOUSE, event.position, event.pressed, event.canceled)
		elif event is InputEventMouseMotion:
			handled = _drag(MOUSE, event.position)
	if handled:
		get_viewport().set_input_as_handled()
		queue_redraw()


func _pointer(id: int, point: Vector2, pressed: bool, canceled: bool) -> bool:
	if pressed and not canceled:
		if point.distance_to(menu_center) <= MENU_RADIUS + 8.0 and _menu_pointer == NO_POINTER:
			_menu_pointer = id
		elif player.is_monitoring:
			return false
		elif point.distance_to(pad_center) <= PAD_RADIUS and _look_pointer == NO_POINTER:
			_look_pointer = id
			_drag(id, point)
		elif point.distance_to(action_center) <= ACTION_RADIUS and _action_pointer == NO_POINTER:
			_action_pointer = id
		else:
			return false
	elif id == _look_pointer:
		_look_pointer = NO_POINTER
		_stick = Vector2.ZERO
	elif id == _action_pointer:
		_action_pointer = NO_POINTER
		if not canceled and point.distance_to(action_center) <= ACTION_RADIUS:
			player._check_interaction()
	elif id == _menu_pointer:
		_menu_pointer = NO_POINTER
		if not canceled and point.distance_to(menu_center) <= MENU_RADIUS + 8.0:
			if player.is_monitoring:
				player.exit_monitor()
			else:
				pause_menu.pause_game()
	else:
		return false
	return true


func _drag(id: int, point: Vector2) -> bool:
	if id != _look_pointer:
		return false
	_stick = ((point - pad_center) / PAD_RADIUS).limit_length()
	return true


func _disc(center: Vector2, radius: float, pressed: bool) -> void:
	draw_circle(center, radius, ACTIVE if pressed else INK, true, -1, true)
	draw_circle(center, radius, LINE, false, 2, true)


func _draw() -> void:
	_disc(menu_center, MENU_RADIUS, _menu_pointer != NO_POINTER)
	if player.is_monitoring:
		draw_set_transform(menu_center)
		draw_polyline(PackedVector2Array([Vector2(2, -12), Vector2(-10, 0), Vector2(2, 12)]), LINE, 4, true)
		draw_line(Vector2(-10, 0), Vector2(14, 0), LINE, 4, true)
		return
	for x in [-7, 7]:
		draw_line(menu_center + Vector2(x, -12), menu_center + Vector2(x, 12), LINE, 6, true)

	_disc(pad_center, PAD_RADIUS, false)
	for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var tip: Vector2 = pad_center + direction * 72.0
		var base: Vector2 = tip - direction * 9.0
		var side: Vector2 = direction.orthogonal() * 10.0
		draw_polyline(PackedVector2Array([base + side, tip, base - side]), LINE, 3, true)
	_disc(pad_center + _stick * 47.0, 29, _look_pointer != NO_POINTER)

	_disc(action_center, ACTION_RADIUS, _action_pointer != NO_POINTER)
	draw_set_transform(action_center)
	# Hand with a raised index finger.
	draw_arc(Vector2(-7, -17), 14, PI * 0.83, PI * 2.17, 32, LINE, 3, true)
	draw_polyline(PackedVector2Array([
		Vector2(-11, 25), Vector2(-24, 5), Vector2(-23, 1), Vector2(-19, 0),
		Vector2(-11, 7), Vector2(-11, -17), Vector2(-9, -21), Vector2(-5, -21),
		Vector2(-3, -17), Vector2(-3, -5), Vector2(4, -5), Vector2(6, -2),
		Vector2(12, -2), Vector2(15, 1), Vector2(20, 2), Vector2(22, 7),
		Vector2(21, 16), Vector2(16, 25), Vector2(-11, 25)
	]), LINE, 3, true)
