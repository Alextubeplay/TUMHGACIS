extends VBoxContainer

@onready var screen_mode_button = get_node_or_null("PanelContainer/VBoxContainer/TabContainer/Graphics/ScrollContainer/VBoxContainer/Screen_mode/OptionButton")
@onready var resolution_button = get_node_or_null("PanelContainer/VBoxContainer/TabContainer/Graphics/ScrollContainer/VBoxContainer/Resolution/OptionButton")
@onready var vsync_button = get_node_or_null("PanelContainer/VBoxContainer/TabContainer/Graphics/ScrollContainer/VBoxContainer/V-sync/CheckButton")
@onready var graphics_reset_button = get_node_or_null("PanelContainer/VBoxContainer/TabContainer/Graphics/ScrollContainer/VBoxContainer/Rest/Button")
@onready var master_slider = get_node_or_null("PanelContainer/VBoxContainer/TabContainer/Sound/ScrollContainer/VBoxContainer/Master/HSlider")
@onready var music_slider = get_node_or_null("PanelContainer/VBoxContainer/TabContainer/Sound/ScrollContainer/VBoxContainer/Music/HSlider")
@onready var sounds_slider = get_node_or_null("PanelContainer/VBoxContainer/TabContainer/Sound/ScrollContainer/VBoxContainer/Sounds/HSlider")
@onready var sound_reset_button = get_node_or_null("PanelContainer/VBoxContainer/TabContainer/Sound/ScrollContainer/VBoxContainer/Rest/Button")
@onready var mouse_sens_slider = get_node_or_null("PanelContainer/VBoxContainer/TabContainer/Game/ScrollContainer/VBoxContainer/Mouse_sensetivity/HSlider")
@onready var hear_loss_button = get_node_or_null("PanelContainer/VBoxContainer/TabContainer/Game/ScrollContainer/VBoxContainer/Hear_loss_mode/CheckButton")
@onready var endless_button = get_node_or_null("PanelContainer/VBoxContainer/TabContainer/Game/ScrollContainer/VBoxContainer/Endless_mode/CheckButton")
@onready var language_button = get_node_or_null("PanelContainer/VBoxContainer/TabContainer/Game/ScrollContainer/VBoxContainer/Language/OptionButton")
@onready var game_reset_button = get_node_or_null("PanelContainer/VBoxContainer/TabContainer/Game/ScrollContainer/VBoxContainer/Rest/Button")
@onready var back_button = get_node_or_null("Back")

@onready var tabs: TabContainer = $PanelContainer/VBoxContainer/TabContainer
@onready var brightness_slider: HSlider = tabs.get_node("Graphics/ScrollContainer/VBoxContainer/Brightness/HSlider")
@onready var mobile_button: CheckButton = tabs.get_node("Game/ScrollContainer/VBoxContainer/Mobile_controls/CheckButton")
@onready var mirror_button: CheckButton = tabs.get_node("Game/ScrollContainer/VBoxContainer/Mobile_controls/Mirror")
@onready var deadzone_row: HBoxContainer = tabs.get_node("Game/ScrollContainer/VBoxContainer/Joystick_deadzone")
@onready var deadzone_slider: HSlider = deadzone_row.get_node("HSlider")
@onready var deadzone_value: Label = deadzone_row.get_node("Value")
@onready var statistics_tab: MarginContainer = tabs.get_node("Statistics")
@onready var statistics: VBoxContainer = statistics_tab.get_node("ScrollContainer/VBoxContainer")

var _statistics_labels: Dictionary = {}

func _ready() -> void:
	setup_signals()
	for child in statistics.get_children():
		if child is Label and not child.text.ends_with("_TAB"):
			_statistics_labels[child.name] = child.text
	tabs.tab_changed.connect(_refresh_visible_statistics)
	Database.statistics_changed.connect(_refresh_visible_statistics)
	visibility_changed.connect(_on_visibility_changed)
	update_ui()
	_refresh_visible_statistics()

func setup_signals() -> void:
	brightness_slider.value_changed.connect(func(value): ShiftSettings.brightness = int(value))
	mobile_button.toggled.connect(_on_mobile_controls_toggled)
	mirror_button.toggled.connect(func(enabled): ShiftSettings.mirror_controls = enabled)
	deadzone_slider.max_value = ShiftSettings.MAX_JOYSTICK_DEADZONE
	deadzone_slider.value_changed.connect(_on_deadzone_changed)
	if screen_mode_button:
		screen_mode_button.item_selected.connect(_on_screen_mode_selected)
	if resolution_button:
		resolution_button.item_selected.connect(_on_resolution_selected)
	if vsync_button:
		vsync_button.toggled.connect(_on_vsync_toggled)
	if graphics_reset_button:
		graphics_reset_button.pressed.connect(_on_graphics_reset_pressed)
	if master_slider:
		master_slider.value_changed.connect(_on_master_slider_changed)
	if music_slider:
		music_slider.value_changed.connect(_on_music_slider_changed)
	if sounds_slider:
		sounds_slider.value_changed.connect(_on_sounds_slider_changed)
	if sound_reset_button:
		sound_reset_button.pressed.connect(_on_sound_reset_pressed)
	if mouse_sens_slider:
		mouse_sens_slider.value_changed.connect(_on_mouse_sens_changed)
	if hear_loss_button:
		hear_loss_button.toggled.connect(_on_hear_loss_toggled)
	if endless_button:
		endless_button.toggled.connect(_on_endless_toggled)
	if language_button:
		language_button.item_selected.connect(_on_language_selected)
	if game_reset_button:
		game_reset_button.pressed.connect(_on_game_reset_pressed)
	if back_button:
		back_button.pressed.connect(_on_back_pressed)

func update_ui() -> void:
	if not ShiftSettings:
		return
		
	var titles := ["TAB_GRAPHICS", "TAB_SOUND", "TAB_GAME", "TAB_STATISTICS"]
	for index in titles.size():
		tabs.set_tab_title(index, tr(titles[index]))

	screen_mode_button.clear()
	for mode in ShiftSettings.window_modes:
		var label := "SCREEN_WINDOWED" if mode == DisplayServer.WINDOW_MODE_WINDOWED else "SCREEN_FULLSCREEN"
		screen_mode_button.add_item(tr(label))
	screen_mode_button.select(ShiftSettings.window_modes.find(ShiftSettings.window_mode))

	resolution_button.clear()
	for resolution in ShiftSettings.resolutions:
		resolution_button.add_item("%d × %d" % [resolution.x, resolution.y])
	resolution_button.select(ShiftSettings.resolution_index)

	brightness_slider.set_value_no_signal(ShiftSettings.brightness)
	mobile_button.set_pressed_no_signal(ShiftSettings.mobile_controls)
	mirror_button.set_pressed_no_signal(ShiftSettings.mirror_controls)
	_refresh_phone_options()

	if vsync_button and "vsync_enabled" in ShiftSettings:
		vsync_button.set_block_signals(true)
		vsync_button.button_pressed = ShiftSettings.vsync_enabled
		vsync_button.set_block_signals(false)
	if master_slider and "master_volume" in ShiftSettings:
		master_slider.set_block_signals(true)
		master_slider.value = ShiftSettings.master_volume
		master_slider.set_block_signals(false)
	if music_slider and "music_volume" in ShiftSettings:
		music_slider.set_block_signals(true)
		music_slider.value = ShiftSettings.music_volume
		music_slider.set_block_signals(false)
	if sounds_slider and "sounds_volume" in ShiftSettings:
		sounds_slider.set_block_signals(true)
		sounds_slider.value = ShiftSettings.sounds_volume
		sounds_slider.set_block_signals(false)
	if mouse_sens_slider and "mouse_sensitivity" in ShiftSettings:
		mouse_sens_slider.set_block_signals(true)
		mouse_sens_slider.value = ShiftSettings.mouse_sensitivity
		mouse_sens_slider.set_block_signals(false)
	if hear_loss_button and "hear_loss_mode" in ShiftSettings:
		hear_loss_button.set_block_signals(true)
		hear_loss_button.button_pressed = ShiftSettings.hear_loss_mode
		hear_loss_button.set_block_signals(false)
	if endless_button and "endless_mode" in ShiftSettings:
		endless_button.disabled = ShiftSettings.shift_active
		endless_button.set_pressed_no_signal(ShiftSettings.endless_mode)
	language_button.clear()
	for language in ShiftSettings.languages:
		language_button.add_item(language.name)
	language_button.select(ShiftSettings.language_index)


func _on_screen_mode_selected(index: int) -> void:
	ShiftSettings.window_mode = ShiftSettings.window_modes[index]


func _on_resolution_selected(index: int) -> void:
	if "resolution_index" in ShiftSettings:
		ShiftSettings.resolution_index = index

func _on_vsync_toggled(toggled_on: bool) -> void:
	if "vsync_enabled" in ShiftSettings:
		ShiftSettings.vsync_enabled = toggled_on

func _on_graphics_reset_pressed() -> void:
	ShiftSettings.reset_graphics()
	update_ui()

func _on_sound_reset_pressed() -> void:
	ShiftSettings.reset_audio()
	update_ui()

func _on_game_reset_pressed() -> void:
	ShiftSettings.reset_gameplay()
	update_ui()

func _on_master_slider_changed(value: float) -> void:
	if "master_volume" in ShiftSettings:
		ShiftSettings.master_volume = value

func _on_music_slider_changed(value: float) -> void:
	if "music_volume" in ShiftSettings:
		ShiftSettings.music_volume = value

func _on_sounds_slider_changed(value: float) -> void:
	if "sounds_volume" in ShiftSettings:
		ShiftSettings.sounds_volume = value

func _on_mouse_sens_changed(value: float) -> void:
	if "mouse_sensitivity" in ShiftSettings:
		ShiftSettings.mouse_sensitivity = value

func _on_mobile_controls_toggled(enabled: bool) -> void:
	ShiftSettings.mobile_controls = enabled
	_refresh_phone_options()

func _on_deadzone_changed(value: float) -> void:
	ShiftSettings.joystick_deadzone = int(value)
	_refresh_phone_options()

func _refresh_phone_options() -> void:
	mirror_button.visible = ShiftSettings.mobile_controls
	deadzone_row.visible = ShiftSettings.mobile_controls
	deadzone_slider.set_value_no_signal(ShiftSettings.joystick_deadzone)
	deadzone_value.text = "%d%%" % ShiftSettings.joystick_deadzone

func _on_hear_loss_toggled(toggled_on: bool) -> void:
	if "hear_loss_mode" in ShiftSettings:
		ShiftSettings.hear_loss_mode = toggled_on

func _on_endless_toggled(toggled_on: bool) -> void:
	if "endless_mode" in ShiftSettings:
		ShiftSettings.endless_mode = toggled_on

func _on_language_selected(index: int) -> void:
	ShiftSettings.language_index = index
	update_ui()
	_refresh_visible_statistics()


func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		update_ui()
		_refresh_visible_statistics()


func _refresh_visible_statistics(_tab: int = -1) -> void:
	if not is_visible_in_tree() or tabs.get_current_tab_control() != statistics_tab:
		return

	var totals := Database.get_statistics()
	var time := int(totals.get("total_time_in_game", 0))
	@warning_ignore("integer_division")
	var values := {
		"games_played": totals.get("games_played", 0),
		"wins": totals.get("wins", 0),
		"loses": totals.get("losses", 0),
		"total_time": "%02d:%02d:%02d" % [time / 3600, time / 60 % 60, time % 60],
		"total_completed": totals.get("total_tasks_completed", 0),
		"asphyxation_loses": totals.get("asphyxiation_losses", 0),
		"favourite_task": "—",
		"most_hated_monster": "—",
	}
	var tasks := Database.get_statistics_tasks()
	for entry in tasks:
		var key: String = entry.name.to_lower()
		values[key + "_completed"] = entry.completed
		values[key + "_mistakes"] = entry.errors
	if not tasks.is_empty() and tasks[0].completed > 0:
		values.favourite_task = tasks[0].name.replace("_", " ")

	var mobs := Database.get_statistics_mobs()
	for entry in mobs:
		var key: String = entry.name.to_lower()
		values[key + "_loses"] = entry.losses
		values[key + "_fight_off"] = entry.fight_off
		if entry.name == "Bleach":
			values.door_loses = entry.door_losses
	if not mobs.is_empty() and mobs[0].losses + mobs[0].door_losses > 0:
		values.most_hated_monster = mobs[0].name

	for key in _statistics_labels:
		var label: Label = statistics.get_node(NodePath(key))
		label.text = "%s %s" % [tr(_statistics_labels[key]).strip_edges(), values.get(String(key), 0)]


func _on_back_pressed() -> void:
	var main_menu = get_tree().current_scene
	if main_menu and main_menu.has_method("_on_settings_back_pressed"):
		main_menu._on_settings_back_pressed()
