extends Node3D

@export var START_POS: Vector3
@export var MOVE_SPEED: float = 12.5
@export var KILL_DISTANCE: float = 3.0
@export var FLOOR_Y: float = 0.0

var chance = 0.8
var bleach_position = "far"
var timer = 30.0
var is_processing_closure = false
var is_cooldown = false
var step_timer_base = 30.0
var kill_timer_base = 20.0
var _warn_at_nearest := true

@onready var shift_settings = get_node("/root/ShiftSettings")
@onready var crematory = $"../Crematory"
@onready var player = $"../Player"
@onready var bleach_indicator = $"../HUD/BleachNear"
@onready var anim_player = $Bleach2/AnimationPlayer
@onready var _spawn_basis := global_basis

func _ready() -> void:
	global_position = START_POS
	hide()
	var row: Dictionary = Database.get_mob_by_name("Bleach")
	if not row.is_empty():
		chance = float(row["chance"])
		step_timer_base = float(row["step_timer"])
		kill_timer_base = float(row["kill_timer"])
		timer = step_timer_base

func _process(delta: float) -> void:
	if not player.alive: return
	if not shift_settings.is_bleach_active:
		bleach_indicator.hide()
		return
	if not crematory.is_opened:
		if not is_processing_closure:
			is_processing_closure = true
			_check_door_consequence()
		return
	else:
		is_processing_closure = false

	var is_rage = shift_settings.is_rage_mode_active if shift_settings else false
	if is_rage and not is_cooldown and bleach_position != "nearest" and timer > 1.0:
		timer = 1.0

	if timer > 0:
		timer -= delta
	if timer <= 0:
		is_cooldown = false

	_logic()

	if bleach_indicator:
		if shift_settings and "hear_loss_mode" in shift_settings and shift_settings.hear_loss_mode and bleach_position == "nearest":
			bleach_indicator.show()
			bleach_indicator.modulate.a = 1.0
		else:
			bleach_indicator.hide()

func _check_door_consequence():
	if bleach_position == "near" or bleach_position == "nearest":
		shift_settings.repel_mob("Bleach")
		AudioManager.play_bleach_left()
		bleach_position = "far"
		_warn_at_nearest = not _warn_at_nearest
		var is_rage = shift_settings.is_rage_mode_active if shift_settings else false
		timer = 10.0 / 1.5 if is_rage else 10.0
		is_cooldown = true
		hide()
	elif bleach_position == "far" or bleach_position == "middle":
		if player.alive:
			_mob_kicks_door()
	if bleach_indicator: bleach_indicator.hide()

func _mob_kicks_door():
	if not crematory.is_opened:
		crematory.interaction_locked = true
		await get_tree().create_timer(0.5, false).timeout
		if not crematory.is_opened and shift_settings.is_bleach_active and player.alive:
			crematory.kick_at_player(player.global_position)
			await get_tree().create_timer(0.45, false).timeout
			if shift_settings.is_bleach_active and player.alive:
				player._die("DOOR", crematory)
			else:
				crematory.reset_after_attack()
				reset_after_attack()
		crematory.interaction_locked = false

func _logic():
	var is_rage = shift_settings.is_rage_mode_active if shift_settings else false
	var step_timer = 1.0 if is_rage else step_timer_base

	match bleach_position:
		"far":
			if timer <= 0 and (is_rage or (randf() < chance)):
				bleach_position = "middle"
				timer = step_timer
		"middle":
			if timer <= 0 and (is_rage or (randf() < chance * 0.5)):
				bleach_position = "near"
				if not _warn_at_nearest:
					AudioManager.play_bleach_nearby()
				timer = step_timer
		"near":
			if timer <= 0 and (is_rage or (randf() < chance * 0.25)):
				bleach_position = "nearest"
				if _warn_at_nearest:
					AudioManager.play_bleach_nearby()
				timer = kill_timer_base
		"nearest":
			if bleach_indicator: bleach_indicator.show()
			if timer <= kill_timer_base * 0.5 and player.alive:
				player._die("BLEACH", self)
				timer = step_timer_base

func start_kill_sequence_movement():
	show()
	if anim_player.has_animation("Bleach_jump"):
		anim_player.play("Bleach_jump")
		await anim_player.animation_finished

	global_position.y = FLOOR_Y

	if anim_player.has_animation("Bleach_moving"):
		var anim = anim_player.get_animation("Bleach_moving")
		anim.loop_mode = Animation.LOOP_LINEAR
		anim_player.play("Bleach_moving")

		while true:
			await get_tree().process_frame
			if not can_process():
				continue
			var target_pos = player.global_position
			target_pos.y = FLOOR_Y
			var dist = global_position.distance_to(target_pos)
			if dist <= KILL_DISTANCE:
				return
			var direction = (target_pos - global_position).normalized()
			global_position += direction * MOVE_SPEED * get_process_delta_time()
			look_at(target_pos, Vector3.UP)
			rotate_object_local(Vector3.UP, deg_to_rad(90))


func reset_after_attack() -> void:
	anim_player.stop()
	global_transform = Transform3D(_spawn_basis, START_POS)
	bleach_position = "far"
	timer = step_timer_base
	is_processing_closure = false
	is_cooldown = true
	_warn_at_nearest = not _warn_at_nearest
	bleach_indicator.hide()
	hide()
