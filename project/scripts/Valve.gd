extends Node3D

@onready var shift_settings = ShiftSettings
@onready var valve_indicator = $"../HUD/ValveOpen"
@onready var death_blood = $"../HUD/Death_blood"
@onready var blood_particles: CPUParticles3D = get_node_or_null("Blood_particles")
@onready var blood_sound = get_node_or_null("Blood_sound")

var is_opened = false
var timer = 1.0
var chance = 0.0047
var step_timer_base = 30.0
var pushes = 1
var activations = 2

var initial_rage_active = false
var _blood_delay: SceneTreeTimer
var _blood_fade: Tween

func _ready() -> void:
	if shift_settings:
		shift_settings.is_rage_mode_active = false
		shift_settings.rage_triggered_by_valve = false
		shift_settings.rage_timer = 0.0
		initial_rage_active = shift_settings.is_rage_mode_active
		match shift_settings.difficulty:
			1: activations = 2
			2: activations = 4
			3: activations = 100
	var row: Dictionary = Database.get_mob_by_name("Bloody")
	if not row.is_empty():
		chance = float(row["chance"])
		step_timer_base = float(row["step_timer"])
	if blood_particles:
		blood_particles.emitting = false
	if blood_sound:
		blood_sound.stop()

func _process(delta):
	if !is_opened:
		if timer > 0:
			timer -= delta
		else:
			timer = 1.0
			var is_rage = shift_settings.is_rage_mode_active if shift_settings else false
			var should_open = false

			if is_rage:
				should_open = true
			elif (shift_settings.shift_endless or activations > 0) and randf() < chance:
				should_open = true

			if shift_settings.is_valve_active and should_open:
				is_opened = true
				AudioManager.play_bloody_valve_rip()

				match shift_settings.difficulty:
					1: pushes = randi_range(1, 2)
					2: pushes = randi_range(2, 4)
					3: pushes = randi_range(2, 6)
				if not is_rage and not shift_settings.shift_endless:
					activations -= 1
				timer = step_timer_base
				trigger_blood_spawning()

	if valve_indicator:
		if shift_settings and "hear_loss_mode" in shift_settings and shift_settings.hear_loss_mode and is_opened:
			valve_indicator.show()
		else:
			valve_indicator.hide()

func interact():
	if is_opened and $AnimationPlayer.current_animation == "":

		if pushes < 1:
			$AnimationPlayer.play("Rotate")
			is_opened = false
			shift_settings.repel_mob("Bloody")

			AudioManager.play_door()

			if blood_particles:
				blood_particles.emitting = false
			if blood_sound:
				blood_sound.stop()

			_fade_blood(0.0, 0.3)

			if shift_settings and not initial_rage_active and not shift_settings.rage_triggered_by_valve:
				var diff = shift_settings.difficulty
				var rage_chance = 0.0
				if diff == 2:
					rage_chance = 0.45
				elif diff == 3:
					rage_chance = 0.90

				if randf() < rage_chance:
					shift_settings.is_rage_mode_active = true
					shift_settings.rage_triggered_by_valve = true
					shift_settings.rage_timer = 40.0
		else:
			pushes -= 1
			$AnimationPlayer.play("Push")
			AudioManager.play_bloody_valve_hit()

func trigger_blood_spawning() -> void:
	var delay := get_tree().create_timer(1.0, false)
	_blood_delay = delay
	await delay.timeout
	if delay == _blood_delay and is_opened:
		if blood_particles:
			blood_particles.emitting = true
		if blood_sound:
			blood_sound.play()
		_fade_blood(0.15, 0.5)


func _fade_blood(alpha: float, duration: float) -> void:
	if death_blood:
		if _blood_fade:
			_blood_fade.kill()
		_blood_fade = create_tween()
		_blood_fade.tween_property(death_blood, "color:a", alpha, duration)


func cancel_attack() -> void:
	if not is_opened:
		return
	is_opened = false
	_blood_delay = null
	if blood_particles:
		blood_particles.emitting = false
	if blood_sound:
		blood_sound.stop()
	if _blood_fade:
		_blood_fade.kill()
	if death_blood:
		death_blood.color.a = 0.0
	if valve_indicator:
		valve_indicator.hide()
