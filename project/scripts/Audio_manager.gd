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


func _play_effect(stream: AudioStream, pitch: float = 1.0, emitter: Node3D = null,
		volume: float = 0.0) -> void:
	if stream == null:
		return
	if emitter != null:
		var spatial := AudioStreamPlayer3D.new()
		spatial.stream = stream
		spatial.bus = &"Sounds"
		spatial.pitch_scale = pitch
		spatial.volume_db = volume
		spatial.unit_size = 8.0
		emitter.add_child(spatial)
		spatial.finished.connect(spatial.queue_free)
		spatial.play()
	else:
		var player := AudioStreamPlayer.new()
		player.stream = stream
		player.bus = &"Sounds"
		player.pitch_scale = pitch
		player.volume_db = volume
		add_child(player)
		player.add_to_group("shift_sound_effects")
		player.finished.connect(player.queue_free)
		player.play()


func stop_shift_audio() -> void:
	for player in [ambient_player, rage_player, footsteps_player, hypnosis_player]:
		player.stop()
	for effect in get_children():
		if effect.is_in_group("shift_sound_effects"):
			effect.stop()
			effect.queue_free()


func play_attack(reason: String) -> void:
	match reason:
		"BLEACH": _play_mob_screamer(bleach_screamer, 0.9)
		"RIPPER": _play_mob_screamer(ripper_screamer, 1.1)
		"HYPNO": _play_mob_screamer(hypno_screamer, 0.78)
		"BLOODY": _play_mob_screamer(bloody_screamer, 1.0)
		"ASPHYXATION": _play_effect(screamer_sound, 0.7, null, -16.0)


func _play_mob_screamer(stream: AudioStream, fallback_pitch: float) -> void:
	if stream != null:
		_play_effect(stream)
	else:
		_play_effect(screamer_sound, fallback_pitch)


func play_bleach_door_break(door: Node3D) -> void:
	_play_effect(bleach_door_break, 1.0, door)


func play_door(door: Node3D, opening: bool, pitch: float = 1.0) -> void:
	_play_effect(bleach_door_open, pitch * (1.0 if opening else 0.9), door)


func play_bleach_nearby() -> void:
	_play_effect(bleach_nearby)


func play_bleach_left() -> void:
	_play_effect(bleach_left)


func play_ripper_nearby() -> void:
	_play_effect(ripper_nearby)


func play_ripper_left() -> void:
	_play_effect(ripper_left)


func set_hypno_sounds(steps: bool, hypnosis: bool) -> void:
	_set_playing(footsteps_player, steps)
	_set_playing(hypnosis_player, hypnosis)


func play_bloody_valve_rip(valve: Node3D) -> void:
	_play_effect(bloody_valve_rip, 1.0, valve)


func play_bloody_valve_hit(valve: Node3D) -> void:
	_play_effect(bloody_valve_hit, 1.0, valve)


func play_bloody_valve_tighten(valve: Node3D) -> void:
	play_door(valve, false, 1.25)


func play_monitor_on() -> void:
	_play_effect(monitor_on_sound)


func play_monitor_off() -> void:
	_play_effect(monitor_on_sound, 0.8)


func play_task_feedback(success: bool) -> void:
	_play_effect(task_success_sound if success else task_failure_sound, 1.55 if success else 0.85, null, -18.0)
