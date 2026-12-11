extends Node

@export var screamer_sound: AudioStream
@export var monitor_on_sound: AudioStream

@export_group("Bleach")
@export var bleach_screamer: AudioStream
@export var bleach_door_break: AudioStream
@export var bleach_door_open: AudioStream
@export var bleach_nearby: AudioStream
@export var bleach_left: AudioStream

@export_group("Ripper")
@export var ripper_screamer: AudioStream
@export var ripper_nearby: AudioStream
@export var ripper_left: AudioStream

@export_group("Hypno")
@export var hypno_screamer: AudioStream
@export var hypno_footsteps: AudioStream
@export var hypno_hypnosis: AudioStream

@export_group("Bloody")
@export var bloody_screamer: AudioStream
@export var bloody_valve_rip: AudioStream
@export var bloody_valve_hit: AudioStream

@export_group("Minigames")
@export var task_success_sound: AudioStream
@export var task_failure_sound: AudioStream

@onready var ambient_player: AudioStreamPlayer = $Ambient
@onready var rage_player: AudioStreamPlayer = $Rage
@onready var footsteps_player: AudioStreamPlayer = $Footsteps
@onready var hypnosis_player: AudioStreamPlayer = $Hypnosis
@onready var bleach_nearby_player: AudioStreamPlayer = $BleachNearby


func _ready() -> void:
	footsteps_player.stream = hypno_footsteps
	hypnosis_player.stream = hypno_hypnosis


func _process(_delta: float) -> void:
	var rage := ShiftSettings.shift_active and ShiftSettings.is_rage_mode_active
	_set_playing(ambient_player, ShiftSettings.shift_active and not rage)
	_set_playing(rage_player, rage)


func _set_playing(player: AudioStreamPlayer, wanted: bool) -> void:
	if wanted and not player.playing and player.stream != null:
		player.play()
	elif not wanted and player.playing:
		player.stop()


func _play_effect(stream: AudioStream) -> void:
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = &"Sounds"
	add_child(player)
	player.add_to_group("shift_sound_effects")
	player.finished.connect(player.queue_free)
	player.play()


func stop_shift_audio() -> void:
	for player in [ambient_player, rage_player, footsteps_player, hypnosis_player, bleach_nearby_player]:
		player.stop()
	for effect in get_children():
		if effect.is_in_group("shift_sound_effects"):
			effect.stop()
			effect.queue_free()


func play_attack(reason: String) -> void:
	var stream: AudioStream
	match reason:
		"BLEACH": stream = bleach_screamer
		"RIPPER": stream = ripper_screamer
		"HYPNO": stream = hypno_screamer
		"BLOODY": stream = bloody_screamer
		"ASPHYXATION": stream = screamer_sound
		_: return
	_play_effect(stream if stream != null else screamer_sound)


func play_bleach_door_break() -> void:
	_play_effect(bleach_door_break)


func play_door() -> void:
	_play_effect(bleach_door_open)


func play_bleach_nearby() -> void:
	if bleach_nearby != null:
		bleach_nearby_player.stream = bleach_nearby
		bleach_nearby_player.play()


func stop_bleach_nearby() -> void:
	bleach_nearby_player.stop()


func play_bleach_left() -> void:
	_play_effect(bleach_left)


func play_ripper_nearby() -> void:
	_play_effect(ripper_nearby)


func play_ripper_left() -> void:
	_play_effect(ripper_left)


func set_hypno_sounds(steps: bool, hypnosis: bool) -> void:
	_set_playing(footsteps_player, steps)
	_set_playing(hypnosis_player, hypnosis)


func play_bloody_valve_rip() -> void:
	_play_effect(bloody_valve_rip)


func play_bloody_valve_hit() -> void:
	_play_effect(bloody_valve_hit)


func play_monitor_toggle() -> void:
	_play_effect(monitor_on_sound)


func play_task_feedback(success: bool) -> void:
	_play_effect(task_success_sound if success else task_failure_sound)
