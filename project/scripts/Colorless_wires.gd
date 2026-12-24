extends "res://scripts/Wire_task.gd"


func _can_connect(socket: Control) -> bool:
	return not connected_wires.values().has(socket)
