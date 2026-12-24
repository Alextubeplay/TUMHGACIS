extends Area2D

const TouchDrag = preload("res://scripts/Touch_drag.gd")
var _drag := TouchDrag.new()
var _grab_offset := Vector2.ZERO

var is_grabbed: bool = false
var start_pos: Vector2
var task_done: bool = false
var player_radius: float = 10.0

@onready var maze = $"../Maze"
@onready var finish = $"../Finish_collider"
@onready var collision_shape = $CollisionShape2D

func _ready() -> void:
	ShiftSettings.touch_controls_changed.connect(_stop_drag)
	await get_tree().process_frame
	
	if collision_shape and collision_shape.shape is CircleShape2D:
		player_radius = collision_shape.shape.radius
	elif collision_shape and collision_shape.shape is RectangleShape2D:
		player_radius = collision_shape.shape.size.x / 2.0
		
	setup_game_positions()
	input_pickable = true

func setup_game_positions():
	var start_cell = maze.get_random_cell_pos()
	start_pos = maze.global_position + (start_cell * maze.cell_size) + Vector2(maze.cell_size/2, maze.cell_size/2)
	global_position = start_pos
	
	var finish_cell = maze.get_random_cell_pos()
	while finish_cell.distance_to(start_cell) < (maze.width / 2):
		finish_cell = maze.get_random_cell_pos()
	
	if finish:
		finish.global_position = maze.global_position + (finish_cell * maze.cell_size) + Vector2(maze.cell_size/2, maze.cell_size/2)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_DISABLED, NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_stop_drag()


func _stop_drag() -> void:
	is_grabbed = false
	_drag.cancel()


func _input(event: InputEvent) -> void:
	if task_done:
		return
	if ShiftSettings.mobile_controls:
		if _drag.handle(event, _grab_at, _drag_to, _release):
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if get_global_mouse_position().distance_to(global_position) < player_radius + 10:
			is_grabbed = not is_grabbed


func _grab_at(point: Vector2) -> bool:
	if point.distance_to(global_position) > player_radius + 10:
		return false
	_grab_offset = global_position - point
	is_grabbed = true
	return true


func _drag_to(point: Vector2) -> void:
	# Check the entire swipe so a fast finger cannot skip over a wall.
	var target := point + _grab_offset
	var steps := maxi(1, ceili(global_position.distance_to(target) / (player_radius * 0.5)))
	for i in range(1, steps + 1):
		if not maze.is_point_safe(global_position.lerp(target, float(i) / steps), player_radius):
			respawn()
			return
	global_position = target


func _release(_point: Vector2, _canceled: bool) -> void:
	is_grabbed = false


func _process(_delta: float) -> void:
	if is_grabbed and not ShiftSettings.mobile_controls and not task_done:
		var target_pos = get_global_mouse_position()
		if maze.is_point_safe(target_pos, player_radius):
			global_position = target_pos
		else:
			respawn()


func respawn():
	ShiftSettings.fail_task_attempt("Maze")
	_stop_drag()
	global_position = start_pos

func _on_area_entered(area: Area2D) -> void:
	if area == finish and not task_done:
		handle_victory()

func handle_victory():
	_stop_drag()
	task_done = true
	ShiftSettings.complete_task("Maze")
