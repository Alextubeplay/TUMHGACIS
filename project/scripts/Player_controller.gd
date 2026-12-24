extends Node3D

signal control_state_changed

@export var MOUSE_SENSITIVITY: float = 0.002
@export var CAMERA_OFFSET: Vector3 = Vector3(0, 1.5, 0) 
const NOCLIP_SPEED := 12.0

var alive := true:
	set(value):
		alive = value
		control_state_changed.emit()
var is_monitoring := false:
	set(value):
		is_monitoring = value
		control_state_changed.emit()
var camera_x_rotation: float = 0.0
var godmode := false
var noclip := false
var _spawn_transform: Transform3D
var _attack_origin: Transform3D
var _normal_environment: Environment
var _monitor_tween: Tween

var current_hovered_object: Node3D = null
const OUTLINE_MATERIAL = preload("res://models/materials/outline_material.tres")

@onready var shift_settings = get_node("/root/ShiftSettings")
@onready var oxygen_manager = $Oxygen_manager
@onready var death_blood = $"../HUD/Death_blood" 
@onready var rage_vignette = $"../HUD/Rage_vignette"

@onready var camera_raycast: RayCast3D = $SubViewportContainer/SubViewport/Camera3D/RayCast3D
@onready var camera_3d: Camera3D = $SubViewportContainer/SubViewport/Camera3D
@onready var monitor = get_node("../Monitor")
@onready var world_environment: WorldEnvironment = get_node_or_null("../WorldEnvironment")

func _ready():
	_spawn_transform = global_transform
	shift_settings.touch_controls_changed.connect(restore_mouse_mode)
	restore_mouse_mode()
	shift_settings.prepare_shift()
	if oxygen_manager:
		oxygen_manager.oxygen_depleted.connect(func(): _die("ASPHYXATION"))


func _exit_tree() -> void:
	AudioManager.stop_shift_audio()

func restore_mouse_mode() -> void:
	var use_cursor = shift_settings.mobile_controls or not alive or is_monitoring or get_tree().paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if use_cursor else Input.MOUSE_MODE_CAPTURED

func _process(delta):
	if not alive: return
	
	if rage_vignette:
		var target_alpha = 1.0 if (shift_settings and shift_settings.is_rage_mode_active) else 0.0
		rage_vignette.modulate.a = lerp(rage_vignette.modulate.a, target_alpha, delta * 5.0)
	
	if not is_monitoring:
		if noclip:
			_move_noclip(delta)
		camera_3d.global_position = global_position + CAMERA_OFFSET
		camera_3d.global_rotation = Vector3(camera_x_rotation, rotation.y, 0)
		_handle_interaction_highlight()
	else:
		_clear_current_highlight()
	
	if not shift_settings.shift_endless and shift_settings.completed_tasks >= shift_settings.amount_of_tasks and shift_settings.shift_timer <= 0:
		if not (shift_settings.rage_triggered_by_valve and shift_settings.is_rage_mode_active):
			_win()


func set_fullbright(enabled: bool) -> void:
	if world_environment == null or world_environment.environment == null:
		return
	if enabled and _normal_environment == null:
		_normal_environment = world_environment.environment
		var bright := _normal_environment.duplicate() as Environment
		bright.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		bright.ambient_light_color = Color.WHITE
		bright.ambient_light_energy = 1.0
		bright.ambient_light_sky_contribution = 0.0
		bright.fog_enabled = false
		bright.volumetric_fog_enabled = false
		world_environment.environment = bright
	elif not enabled and _normal_environment != null:
		world_environment.environment = _normal_environment
		_normal_environment = null
	shift_settings.apply_brightness()


func set_noclip(enabled: bool) -> void:
	if noclip == enabled:
		return
	noclip = enabled
	if not noclip:
		camera_x_rotation = 0.0
		if alive:
			global_transform = _spawn_transform
		else:
			_attack_origin = _spawn_transform


func _move_noclip(delta: float) -> void:
	var horizontal := Input.get_vector("Left", "Right", "Up", "Down")
	var vertical := float(Input.is_physical_key_pressed(KEY_SPACE)) - float(Input.is_physical_key_pressed(KEY_CTRL))
	var direction := global_basis * Vector3(horizontal.x, 0, horizontal.y) + Vector3.UP * vertical
	global_position += direction.limit_length() * NOCLIP_SPEED * delta


func _input(event):
	if not alive: return
	
	if is_monitoring:
		if event.is_action_pressed("Escape"):
			exit_monitor()
			get_viewport().set_input_as_handled()
		return

	# Touch emulates a left click for the menus. Only the action button should
	# interact with the world while the on-screen controls are active.
	if shift_settings.mobile_controls and event is InputEventMouse:
		return
	if event.is_action_pressed("Interact"):
		_check_interaction()
	elif event is InputEventMouseMotion:
		look_around(event.screen_relative * MOUSE_SENSITIVITY)

func look_around(motion: Vector2) -> void:
	motion *= shift_settings.mouse_sensitivity / ShiftSettings.DEFAULT_MOUSE_SENSITIVITY
	rotate_y(-motion.x)
	camera_x_rotation = clampf(camera_x_rotation - motion.y, deg_to_rad(-70), deg_to_rad(70))

func _check_interaction():
	if not alive or is_monitoring or get_tree().paused:
		return
	if camera_raycast.is_colliding():
		var collider = camera_raycast.get_collider()
		var target = collider if not collider is StaticBody3D else collider.get_parent()
		
		if target == monitor:
			_enter_monitor()
			return
			
		if target.has_method("interact"):
			target.interact()

func _handle_interaction_highlight():
	if camera_raycast.is_colliding():
		var collider = camera_raycast.get_collider()
		var target = collider if not collider is StaticBody3D else collider.get_parent()
		
		if target and (target == monitor or target.has_method("interact")):
			if current_hovered_object != target:
				_clear_current_highlight()
				current_hovered_object = target
				_apply_highlight(current_hovered_object)
		else:
			_clear_current_highlight()
	else:
		_clear_current_highlight()

func _clear_current_highlight():
	if current_hovered_object:
		_remove_highlight(current_hovered_object)
		current_hovered_object = null

func _apply_highlight(object: Node3D):
	if not object: return
	var meshes: Array[MeshInstance3D] = []
	_find_mesh_instances_recursive(object, meshes)
	for mesh in meshes:
		mesh.material_overlay = OUTLINE_MATERIAL

func _remove_highlight(object: Node3D):
	if not object: return
	var meshes: Array[MeshInstance3D] = []
	_find_mesh_instances_recursive(object, meshes)
	for mesh in meshes:
		mesh.material_overlay = null

func _find_mesh_instances_recursive(node: Node, result: Array[MeshInstance3D]):
	if node is MeshInstance3D:
		result.append(node)
	for child in node.get_children():
		_find_mesh_instances_recursive(child, result)

func _enter_monitor():
	is_monitoring = true
	monitor.set_active(true)
	
	AudioManager.play_monitor_toggle()

	if not shift_settings.mobile_controls:
		var screen_size = get_viewport().get_visible_rect().size
		get_viewport().warp_mouse(screen_size / 2)
	
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	
	var cam_transform = monitor.get_camera_transform()
	
	_stop_monitor_tween()
	_monitor_tween = create_tween()
	_monitor_tween.tween_property(camera_3d, "global_transform", cam_transform, 0.2).set_trans(Tween.TRANS_SINE)

func exit_monitor():
	if not monitor.monitor_hud.visible:
		return
	AudioManager.play_monitor_toggle()
	monitor.set_active(false)
	
	camera_x_rotation = 0.0
	
	var target_position = global_position + CAMERA_OFFSET
	var target_rotation = Vector3(0, rotation.y, 0)
	
	_stop_monitor_tween()
	_monitor_tween = create_tween().set_parallel(true)
	_monitor_tween.tween_property(camera_3d, "global_position", target_position, 0.2).set_trans(Tween.TRANS_SINE)
	_monitor_tween.tween_property(camera_3d, "global_rotation", target_rotation, 0.2).set_trans(Tween.TRANS_SINE)
	_monitor_tween.finished.connect(func():
		is_monitoring = false
		restore_mouse_mode()
		_monitor_tween = null
	)


func _stop_monitor_tween() -> void:
	if _monitor_tween:
		_monitor_tween.kill()
		_monitor_tween = null

func _die(reason, killer = null):
	if not alive: return
	var survives := godmode
	_attack_origin = global_transform
	var original_blood_alpha: float = death_blood.color.a if death_blood else 0.0
	alive = false
	
	_clear_current_highlight()
	
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var death_reason: String = reason.to_upper()
	if death_reason in ["BLEACH", "DOOR"]:
		AudioManager.stop_bleach_nearby()
	if not survives:
		shift_settings.last_death_reason = death_reason
		shift_settings.finish_shift(death_reason)
	
	if is_monitoring:
		_stop_monitor_tween()
		monitor.set_active(false)
		is_monitoring = false

	if reason == "ASPHYXATION":
		AudioManager.play_attack(reason)
		var death_tween = create_tween().set_parallel(true)
		death_tween.tween_property(self, "rotation:z", deg_to_rad(60), 2.0).set_trans(Tween.TRANS_SINE)
		death_tween.tween_property(self, "position:y", position.y - 0.5, 2.0).set_trans(Tween.TRANS_QUAD)
		if oxygen_manager and oxygen_manager.death_fog:
			death_tween.tween_property(oxygen_manager.death_fog, "color:a", 1.0, 2.0)
		await death_tween.finished
		
	elif killer != null:
		camera_3d.global_position = global_position + CAMERA_OFFSET
		var look_target = killer.global_position
		var flat_target := Vector3(look_target.x, global_position.y, look_target.z)
		if not global_position.is_equal_approx(flat_target):
			var target_rotation := camera_3d.global_transform.looking_at(look_target, Vector3.UP).basis.get_euler()
			var target_rotation_y := global_transform.looking_at(flat_target, Vector3.UP).basis.get_euler().y
			var rot_tween := create_tween().set_parallel(true)
			rot_tween.tween_property(camera_3d, "global_rotation", target_rotation, 0.4).set_trans(Tween.TRANS_SINE)
			rot_tween.tween_property(self, "global_rotation:y", target_rotation_y, 0.4).set_trans(Tween.TRANS_SINE)
			await rot_tween.finished
		
		AudioManager.play_attack(reason)

		if killer.has_method("start_kill_sequence_movement"):
			await killer.start_kill_sequence_movement()
			if death_blood:
				var blood_tween = create_tween()
				blood_tween.tween_property(death_blood, "color:a", 0.5, 0.2)
			await _play_mob_kill_animation(killer.anim_player, death_reason)
		else:
			if death_blood:
				var blood_tween = create_tween()
				blood_tween.tween_property(death_blood, "color:a", 1.0, 0.2)
				await blood_tween.finished
			if survives and death_reason == "HYPNO":
				await _play_mob_kill_animation(killer.anim_player, death_reason)
	
	if survives:
		_recover_from_attack(death_reason, killer, original_blood_alpha)
	else:
		get_tree().change_scene_to_file("res://scenes/Death_screen.tscn")


func _play_mob_kill_animation(anim_player: AnimationPlayer, reason: String) -> void:
	var duration := 1.5
	var animation_name := reason.to_lower().capitalize() + "_kill"
	if anim_player and anim_player.has_animation(animation_name):
		anim_player.stop()
		anim_player.play(animation_name)
		duration = anim_player.get_animation(animation_name).length / maxf(absf(anim_player.speed_scale), 0.01)
	await get_tree().create_timer(duration, false).timeout


func _recover_from_attack(reason: String, killer: Node, blood_alpha: float) -> void:
	global_transform = _attack_origin
	if death_blood:
		death_blood.color.a = blood_alpha
	if is_instance_valid(killer) and killer.has_method("reset_after_attack"):
		killer.reset_after_attack()
	if reason == "DOOR":
		get_node("../Bleach").reset_after_attack()
	elif reason == "ASPHYXATION":
		oxygen_manager.refill_oxygen()
	alive = true
	restore_mouse_mode()

func _win():
	alive = false
	shift_settings.finish_shift()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/Win_screen.tscn")
