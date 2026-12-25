extends Node

signal touch_controls_changed

const DEFAULT_WINDOW_MODE = DisplayServer.WINDOW_MODE_WINDOWED
const DEFAULT_BRIGHTNESS := 50
const DEFAULT_RESOLUTION_ID = 1
const DEFAULT_VSYNC_ENABLED = true
const DEFAULT_MASTER_VOLUME = 50.0
const DEFAULT_MUSIC_VOLUME = 30.0
const DEFAULT_SOUNDS_VOLUME = 30.0
const DEFAULT_MOUSE_SENSITIVITY = 50.0
const DEFAULT_JOYSTICK_DEADZONE := 25
const MAX_JOYSTICK_DEADZONE := 60
const DEFAULT_HEAR_LOSS_MODE = false
const DEFAULT_ENDLESS_MODE = false
const DEFAULT_LANGUAGE_INDEX = 0
const MOB_FLAGS := {
	"Bleach": "is_bleach_active",
	"Hypno": "is_hypno_active",
	"Ripper": "is_ripper_active",
	"Bloody": "is_valve_active",
}

var difficulty = 1
var shift_timer = 120.0
var amount_of_tasks = 3
var completed_tasks := 0
var shift_elapsed := 0.0
var shift_endless := false
var shift_active := false

var _shift_settings: Dictionary = {}
var _shift_tasks: Dictionary = {}
var _shift_mobs: Dictionary = {}
var _task_ids: Dictionary = {}
var _mob_ids: Dictionary = {}

var is_shift_timer_active = true
var is_tasks_active = true
var is_breathing_active = true
var is_ripper_active = true
var is_valve_active = true
var is_hypno_active = true
var is_bleach_active = true
var is_rage_mode_active = false

var rage_triggered_by_valve = false
var rage_timer = 0.0

var selected_mobs: Array = []

func _process(delta):
	if not shift_active:
		return
	shift_elapsed += delta
	if rage_triggered_by_valve and rage_timer > 0:
		rage_timer -= delta
		if rage_timer <= 0:
			is_rage_mode_active = false
			rage_triggered_by_valve = false

	var block_timer = rage_triggered_by_valve and rage_timer > 20.0
	if not shift_endless and is_shift_timer_active and shift_timer > 0 and not block_timer:
		shift_timer -= delta
		if shift_timer <= 0:
			shift_timer = 0

var last_death_reason: String = ""

func set_difficulty(level: int) -> void:
	difficulty = level
	_apply_difficulty_stats()
	_save_config()

func _apply_difficulty_stats() -> void:
	if Database.db == null:
		return
	var diff = Database.get_difficulty(difficulty)
	if diff.is_empty():
		push_error("Нет сложности с id=%d" % difficulty)
		return
	amount_of_tasks = int(diff["task_count"])
	shift_timer = float(diff["shift_timer_sec"])

func prepare_shift() -> void:
	completed_tasks = 0
	shift_elapsed = 0.0
	shift_endless = endless_mode
	shift_active = true
	last_death_reason = ""
	is_rage_mode_active = false
	rage_triggered_by_valve = false
	rage_timer = 0.0
	_shift_tasks.clear()
	_shift_mobs.clear()
	_task_ids.clear()
	_mob_ids.clear()
	_shift_settings = Database.get_settings()
	for row in Database.get_tasks():
		_task_ids[row.name] = row.id

	is_bleach_active = false
	is_hypno_active = false
	is_ripper_active = false
	is_valve_active = false
	selected_mobs.clear()

	if Database.db == null:
		push_error("База ещё не открыта")
		return

	_apply_difficulty_stats()

	var picked: Array = Database.pick_mobs_for_shift(difficulty)
	for row in picked:
		var n := str(row["name"])
		if not MOB_FLAGS.has(n):
			continue
		_mob_ids[n] = row.id
		_shift_mobs[row.id] = 0
		set_mob_active(n, true)


func set_mob_active(mob_name: String, enabled: bool) -> void:
	set(MOB_FLAGS[mob_name], enabled)
	if enabled:
		if not selected_mobs.has(mob_name):
			selected_mobs.append(mob_name)
		if not _mob_ids.has(mob_name):
			var row := Database.get_mob_by_name(mob_name)
			if not row.is_empty():
				_mob_ids[mob_name] = row.id
				_shift_mobs[row.id] = 0
	else:
		selected_mobs.erase(mob_name)

func finish_shift(reason_code: String = "") -> void:
	if not shift_active:
		return
	shift_active = false
	if not _shift_settings.is_empty():
		Database.save_shift(_shift_settings, shift_elapsed, reason_code, _shift_tasks, _shift_mobs)


func abandon_shift() -> void:
	shift_active = false


func can_start_task() -> bool:
	return shift_active and (shift_endless or completed_tasks < amount_of_tasks)


func task_started(task_name: String) -> void:
	var id = _task_ids.get(task_name)
	if shift_active and id != null and not _shift_tasks.has(id):
		_shift_tasks[id] = {"completed": 0, "errors": 0}


func complete_task(task_name: String) -> void:
	if not can_start_task():
		return
	completed_tasks += 1
	AudioManager.play_task_feedback(true)
	task_started(task_name)
	var id = _task_ids.get(task_name)
	if _shift_tasks.has(id):
		_shift_tasks[id].completed += 1


func task_error(task_name: String) -> void:
	task_started(task_name)
	var id = _task_ids.get(task_name)
	if shift_active and _shift_tasks.has(id):
		_shift_tasks[id].errors += 1


func fail_task_attempt(task_name: String) -> void:
	if shift_active:
		task_error(task_name)
		AudioManager.play_task_feedback(false)


func repel_mob(mob_name: String) -> void:
	var id = _mob_ids.get(mob_name)
	if shift_active and _shift_mobs.has(id):
		_shift_mobs[id] += 1


func elapsed_time_text() -> String:
	var seconds := int(shift_elapsed)
	@warning_ignore("integer_division")
	return "%02d:%02d" % [seconds / 60, seconds % 60]


func task_progress_text() -> String:
	if shift_endless:
		return str(completed_tasks)
	return "%d/%d" % [completed_tasks, amount_of_tasks]

var window_modes: Array = [
	DisplayServer.WINDOW_MODE_WINDOWED, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,
]
var window_mode_ids: Array = [1, 2]
var window_mode: int:
	set(value):
		if value not in window_modes:
			return
		window_mode = value
		DisplayServer.window_set_mode(value)
		_apply_resolution()
		_save_config()

var vsync_enabled: bool:
	set(value):
		vsync_enabled = value
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if value else DisplayServer.VSYNC_DISABLED)
		_save_config()

var resolutions: Array = [Vector2i(1152, 648), Vector2i(1280, 720), Vector2i(1920, 1080)]
var resolution_ids: Array = [1, 2, 3]
var languages: Array = [
	{"id": 1, "name": "English", "locale": "en"},
	{"id": 2, "name": "Русский", "locale": "ru"},
]
var resolution_index: int:
	set(value):
		if value < 0 or value >= resolutions.size():
			return
		resolution_index = value
		_apply_resolution()
		_save_config()

var brightness := DEFAULT_BRIGHTNESS:
	set(value):
		brightness = clampi(value, 0, 100)
		apply_brightness()
		_save_config()

var is_mobile_device := OS.get_name() in ["Android", "iOS"]
var mobile_controls := is_mobile_device:
	set(value):
		mobile_controls = value
		touch_controls_changed.emit()
		_save_config()

var mirror_controls := false:
	set(value):
		mirror_controls = value
		touch_controls_changed.emit()
		_save_config()

var joystick_deadzone := DEFAULT_JOYSTICK_DEADZONE:
	set(value):
		joystick_deadzone = clampi(value, 0, MAX_JOYSTICK_DEADZONE)
		_save_config()

var mouse_sensitivity: float:
	set(value):
		mouse_sensitivity = value
		_save_config()

var hear_loss_mode: bool:
	set(value):
		hear_loss_mode = value
		_save_config()

var endless_mode: bool:
	set(value):
		if shift_active:
			return
		endless_mode = value
		_save_config()

var language_index: int:
	set(value):
		if value < 0 or value >= languages.size():
			return
		language_index = value
		TranslationServer.set_locale(languages[value].locale)
		_save_config()

var master_volume: float:
	set(value):
		master_volume = value
		_apply_volume("Master", value)
		_save_config()

var music_volume: float:
	set(value):
		music_volume = value
		_apply_volume("Music", value)
		_save_config()

var sounds_volume: float:
	set(value):
		sounds_volume = value
		_apply_volume("Sounds", value)
		_save_config()

var _is_loading_config = false

func _ready():
	get_tree().scene_changed.connect(apply_brightness)
	load_saved_settings.call_deferred()

func apply_brightness() -> void:
	var environment := get_viewport().find_world_3d().environment
	if environment:
		# Two exposure stops either way. Leave the UI and the midpoint unchanged.
		environment.tonemap_exposure = pow(2.0, (brightness - DEFAULT_BRIGHTNESS) / 25.0)

func load_saved_settings() -> void:
	_is_loading_config = true

	var s: Dictionary = {}
	if Database.db != null:
		_load_catalogs()
		s = Database.get_settings()

	brightness = int(s.get("brightness", DEFAULT_BRIGHTNESS))
	mobile_controls = bool(s.get("mobile_controls", is_mobile_device))
	mirror_controls = bool(s.get("mirror_controls", false))
	joystick_deadzone = int(s.get("joystick_deadzone", DEFAULT_JOYSTICK_DEADZONE))

	if s.is_empty():
		window_mode = DEFAULT_WINDOW_MODE
		vsync_enabled = DEFAULT_VSYNC_ENABLED
		resolution_index = _default_resolution_index()
		mouse_sensitivity = DEFAULT_MOUSE_SENSITIVITY
		hear_loss_mode = DEFAULT_HEAR_LOSS_MODE
		endless_mode = DEFAULT_ENDLESS_MODE
		language_index = DEFAULT_LANGUAGE_INDEX
		master_volume = DEFAULT_MASTER_VOLUME
		music_volume = DEFAULT_MUSIC_VOLUME
		sounds_volume = DEFAULT_SOUNDS_VOLUME
		difficulty = 1
	else:
		window_mode = window_modes[maxi(0, window_mode_ids.find(s.window_mode_id))]
		vsync_enabled = bool(int(s.get("vsync", 1)))
		var saved_resolution_index := resolution_ids.find(s.resolution_id)
		resolution_index = saved_resolution_index if saved_resolution_index >= 0 else _default_resolution_index()
		mouse_sensitivity = float(s.get("mouse_sensitivity", DEFAULT_MOUSE_SENSITIVITY))
		hear_loss_mode = bool(int(s.get("hear_loss_mode", 0)))
		endless_mode = bool(int(s.get("endless_mode", 0)))
		language_index = maxi(0, languages.find_custom(func(row): return row.id == s.language_id))
		master_volume = float(s.get("master_volume", DEFAULT_MASTER_VOLUME))
		music_volume = float(s.get("music_volume", DEFAULT_MUSIC_VOLUME))
		sounds_volume = float(s.get("sounds_volume", DEFAULT_SOUNDS_VOLUME))
		difficulty = int(s.get("difficulty_id", 1))

	if Database.db != null:
		_apply_difficulty_stats()

	_is_loading_config = false

func _load_catalogs() -> void:
	var modes := Database.get_window_modes()
	if not modes.is_empty():
		window_mode_ids = modes.map(func(row): return row.id)
		window_modes = modes.map(func(row):
			return DisplayServer.WINDOW_MODE_WINDOWED if row.name == "Windowed" else DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		)
	var sizes := Database.get_resolutions()
	if not sizes.is_empty():
		resolution_ids = sizes.map(func(row): return row.id)
		resolutions = sizes.map(func(row): return Vector2i(row.width, row.height))
	var locales := Database.get_languages()
	if not locales.is_empty():
		languages = locales


func _apply_resolution() -> void:
	if window_mode == DisplayServer.WINDOW_MODE_WINDOWED and resolution_index < resolutions.size():
		DisplayServer.window_set_size(resolutions[resolution_index])


func _default_resolution_index() -> int:
	return maxi(0, resolution_ids.find(DEFAULT_RESOLUTION_ID))


func _apply_volume(bus_name: String, value: float) -> void:
	var bus_index = AudioServer.get_bus_index(bus_name)
	if bus_index != -1:
		AudioServer.set_bus_volume_db(bus_index, linear_to_db(value / 50.0))
		AudioServer.set_bus_mute(bus_index, value <= 0.0)

func reset_graphics() -> void:
	brightness = DEFAULT_BRIGHTNESS
	window_mode = DEFAULT_WINDOW_MODE
	resolution_index = _default_resolution_index()
	vsync_enabled = DEFAULT_VSYNC_ENABLED

func reset_audio() -> void:
	master_volume = DEFAULT_MASTER_VOLUME
	music_volume = DEFAULT_MUSIC_VOLUME
	sounds_volume = DEFAULT_SOUNDS_VOLUME

func reset_gameplay() -> void:
	mobile_controls = is_mobile_device
	mirror_controls = false
	joystick_deadzone = DEFAULT_JOYSTICK_DEADZONE
	mouse_sensitivity = DEFAULT_MOUSE_SENSITIVITY
	hear_loss_mode = DEFAULT_HEAR_LOSS_MODE
	endless_mode = DEFAULT_ENDLESS_MODE
	language_index = DEFAULT_LANGUAGE_INDEX

func _save_config() -> void:
	if _is_loading_config:
		return
	if Database.db == null:
		return
	Database.save_settings({
		"difficulty_id": difficulty,
		"window_mode_id": window_mode_ids[window_modes.find(window_mode)],
		"resolution_id": resolution_ids[resolution_index],
		"brightness": brightness,
		"mobile_controls": int(mobile_controls),
		"mirror_controls": int(mirror_controls),
		"joystick_deadzone": joystick_deadzone,
		"vsync": 1 if vsync_enabled else 0,
		"master_volume": master_volume,
		"music_volume": music_volume,
		"sounds_volume": sounds_volume,
		"mouse_sensitivity": mouse_sensitivity,
		"hear_loss_mode": 1 if hear_loss_mode else 0,
		"endless_mode": 1 if endless_mode else 0,
		"language_id": languages[language_index].id,
	})
