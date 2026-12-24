@abstract
extends Control

const TouchDrag = preload("res://scripts/Touch_drag.gd")
const RETURN_SPEED := 2400.0

var connected_wires: Dictionary[Control, Control] = {}
var task_done := false
var _drag := TouchDrag.new()
var _plug: Control
var _tip: Vector2
var _returning := false

@onready var _task_name := scene_file_path.get_file().get_basename()


func _ready() -> void:
	for plug in $Start_wire.get_children():
		plug.get_child(0).pressed.connect(_click_plug.bind(plug))
	for socket in $End_wire.get_children():
		socket.get_child(0).pressed.connect(_click_socket.bind(socket))
	ShiftSettings.touch_controls_changed.connect(_cancel_drag)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_DISABLED, NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_cancel_drag()


func _cancel_drag() -> void:
	_drag.cancel()
	_plug = null
	_returning = false
	queue_redraw()


func _click_plug(plug: Control) -> void:
	if not ShiftSettings.mobile_controls:
		_pick_up(plug)


func _click_socket(socket: Control) -> void:
	if not ShiftSettings.mobile_controls and _plug and not _returning:
		_drop(socket)


func _input(event: InputEvent) -> void:
	if ShiftSettings.mobile_controls and not task_done:
		if _drag.handle(event, _grab_at, _move_tip, _release_at):
			get_viewport().set_input_as_handled()


func _grab_at(point: Vector2) -> bool:
	for plug in $Start_wire.get_children():
		if plug.get_global_rect().has_point(point):
			return _pick_up(plug)
	return false


func _pick_up(plug: Control) -> bool:
	if connected_wires.has(plug):
		return false
	_plug = plug
	_returning = false
	_move_tip(plug.get_global_rect().get_center())
	return true


func _move_tip(point: Vector2) -> void:
	_tip = point
	queue_redraw()


func _release_at(point: Vector2, canceled: bool) -> void:
	if not canceled:
		_move_tip(point)
		for socket in $End_wire.get_children():
			if socket.get_global_rect().has_point(point):
				_drop(socket)
				return
	_returning = true


func _drop(socket: Control) -> void:
	if not _can_connect(socket):
		ShiftSettings.task_error(_task_name)
		_returning = true
		return
	connected_wires[_plug] = socket
	_plug = null
	queue_redraw()
	if connected_wires.size() == $Start_wire.get_child_count() and not task_done:
		task_done = true
		ShiftSettings.complete_task(_task_name)


@abstract func _can_connect(socket: Control) -> bool


func _process(delta: float) -> void:
	if not _plug:
		return
	if _returning:
		var origin := _plug.get_global_rect().get_center()
		_move_tip(_tip.move_toward(origin, RETURN_SPEED * delta))
		if _tip.is_equal_approx(origin):
			_cancel_drag()
	elif not ShiftSettings.mobile_controls:
		_move_tip(get_global_mouse_position())


func _draw() -> void:
	for plug in connected_wires:
		_draw_wire(plug, connected_wires[plug].get_global_rect().get_center())
	if _plug:
		_draw_wire(_plug, _tip)


func _draw_wire(plug: Control, tip: Vector2) -> void:
	var start := plug.get_global_rect().get_center() - global_position
	var end := tip - global_position
	draw_line(start, end, Color.BLACK, 24)
	draw_line(start, end, plug.self_modulate, 20)
