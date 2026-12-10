extends Control

var cursor_coordinate = Vector2.ZERO
var retract_value = Vector2.ZERO
var button_center_coordinate = Vector2.ZERO
var button_pressed = false
var wire_retracting = false
var wire_color = Color(1, 1, 1)
var connected_wires = []
var connected_buttons
var max_connected_buttons
var task_done = false

func coloring():
	var base_colors = [
		Color(1, 1, 1),
		Color(0, 0, 0),
		Color("072e77"),
		Color("195ad3")
	]
	
	base_colors.shuffle()
	
	for i in range($Start_wire.get_child_count()):
		$Start_wire.get_child(i).self_modulate = base_colors[i]
		$Start_wire.get_child(i).set_meta("color", base_colors[i])
	
	base_colors.shuffle()
	
	for i in range($End_wire.get_child_count()):
		$End_wire.get_child(i).self_modulate = base_colors[i]
		$End_wire.get_child(i).set_meta("color", base_colors[i])
	
func _ready() -> void:
	max_connected_buttons = $Start_wire.get_child_count()
	coloring()
	
func _process(delta: float) -> void:
	if button_pressed:
		cursor_coordinate = get_local_mouse_position()
		wire_retracting = false
		queue_redraw()
	elif !button_pressed and wire_retracting and cursor_coordinate.distance_to(button_center_coordinate) > 1.0:
		cursor_coordinate = cursor_coordinate.lerp(button_center_coordinate, 2.5 * delta)
		queue_redraw()

func _draw():
	for wire in connected_wires:
		draw_line(wire.start, wire.end, Color(0, 0, 0), 24)
		draw_line(wire.start, wire.end, wire.color, 20)
	
	if (button_pressed or wire_retracting):
		draw_line(button_center_coordinate, cursor_coordinate, Color(0, 0, 0), 24)
		draw_line(button_center_coordinate, cursor_coordinate, wire_color, 20)

func _button_center_getter(button: Button):
	var current_color = button.get_parent().get_meta("color")
	
	for wire in connected_wires:
		if wire.color == current_color:
			return
	
	button_center_coordinate = button.global_position + button.size / 2 - global_position
	button_pressed = true
	wire_color = current_color

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and button_pressed:
		button_pressed = false
		wire_retracting = true

func _on_wire_start_1_button_pressed() -> void:
	_button_center_getter($Start_wire/wire_start1/wire_start1_button)

func _on_wire_start_2_button_pressed() -> void:
	_button_center_getter($Start_wire/wire_start2/wire_start2_button)

func _on_wire_start_3_button_pressed() -> void:
	_button_center_getter($Start_wire/wire_start3/wire_start3_button)

func _on_wire_start_4_button_pressed() -> void:
	_button_center_getter($Start_wire/wire_start4/wire_start4_button)

func _on_right_button_pressed(button: Button):
	if button_pressed:
		var end_color = button.get_parent().get_meta("color")
		
		if end_color == wire_color:
			var end_pos = button.global_position + button.size / 2 - global_position
			
			connected_wires.append({
				"start": button_center_coordinate,
				"end": end_pos,
				"color": wire_color
			})
			
			button_pressed = false
			wire_retracting = false
		else:
			ShiftSettings.task_error("Colorful_wires")
			button_pressed = false
			wire_retracting = true
		
		queue_redraw()
	
	if connected_wires.size() == max_connected_buttons and not task_done:
		ShiftSettings.complete_task("Colorful_wires")
		task_done = true

func _on_wire_end_1_button_pressed() -> void:
	_on_right_button_pressed($End_wire/wire_end1/wire_end1_button)

func _on_wire_end_2_button_pressed() -> void:
	_on_right_button_pressed($End_wire/wire_end2/wire_end2_button)

func _on_wire_end_3_button_pressed() -> void:
	_on_right_button_pressed($End_wire/wire_end3/wire_end3_button)

func _on_wire_end_4_button_pressed() -> void:
	_on_right_button_pressed($End_wire/wire_end4/wire_end4_button)
