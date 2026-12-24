extends "res://scripts/Wire_task.gd"


func _ready() -> void:
	var colors := [Color.WHITE, Color.BLACK, Color("072e77"), Color("195ad3")]
	for side in [$Start_wire, $End_wire]:
		colors.shuffle()
		for index in side.get_child_count():
			side.get_child(index).self_modulate = colors[index]
	super()


func _can_connect(socket: Control) -> bool:
	return _plug.self_modulate == socket.self_modulate
