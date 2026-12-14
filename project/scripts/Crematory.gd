extends Node3D
class_name Crematory

var is_opened: bool = true
var is_kicked: bool = false
var kick_speed: float = 30.0
var kick_direction: Vector3 = Vector3.ZERO
var interaction_locked: bool = false
var _open_transform: Transform3D

const OPEN_ANGLE = deg_to_rad(270)
const CLOSED_ANGLE = deg_to_rad(180)

func _ready():
	rotation.y = OPEN_ANGLE if is_opened else CLOSED_ANGLE
	_open_transform = global_transform

func _process(delta):
	if is_kicked:
		global_position += kick_direction * kick_speed * delta

func interact():
	if not is_kicked and not interaction_locked:
		toggle_crematory()

func toggle_crematory():
	if is_kicked:
		return

	AudioManager.play_door()

	is_opened = !is_opened
	if not is_opened:
		AudioManager.stop_bleach_nearby()
	var target_rotation = OPEN_ANGLE if is_opened else CLOSED_ANGLE
	var tween = create_tween()
	tween.tween_property(self, "rotation:y", target_rotation, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)

	if not is_opened:
		await get_tree().create_timer(3.0, false).timeout
		if not is_opened and not is_kicked:
			toggle_crematory()

func kick_at_player(player_pos: Vector3):
	AudioManager.play_bleach_door_break()

	is_opened = true
	is_kicked = true
	kick_direction = (player_pos - global_position).normalized()
	kick_direction.y = 0


func reset_after_attack() -> void:
	global_transform = _open_transform
	is_opened = true
	is_kicked = false
	interaction_locked = false
	kick_direction = Vector3.ZERO
