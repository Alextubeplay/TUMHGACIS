extends CanvasLayer

@onready var tabs: TabContainer = $MarginContainer/TabContainer
@onready var tasks_tab: Control = $MarginContainer/TabContainer/TASKS
@onready var tasks_manager = $MarginContainer/TabContainer/TASKS/Window/HBoxContainer/Hud
@onready var cameras_manager = $MarginContainer/TabContainer/CAMERAS
@onready var hover_exit_zone = find_child("HoverExitZone", true, false)
var player: Node3D = null

func _ready():
	player = get_tree().get_first_node_in_group("player")
	tabs.tab_changed.connect(_update_task_processing)
	visibility_changed.connect(_on_monitor_visibility_changed)
	_update_task_processing()

	if hover_exit_zone:
		hover_exit_zone.mouse_filter = Control.MOUSE_FILTER_STOP
		if not hover_exit_zone.mouse_entered.is_connected(_on_hover_exit_zone_mouse_entered):
			hover_exit_zone.mouse_entered.connect(_on_hover_exit_zone_mouse_entered)

func _on_hover_exit_zone_mouse_entered():
	# Если монитор открыт и игрок в нем находится — инициируем выход
	if not ShiftSettings.mobile_controls and visible and player and player.is_monitoring:
		player.exit_monitor()


func _on_monitor_visibility_changed() -> void:
	_update_task_processing()
	if not visible and cameras_manager.exit_button and cameras_manager.exit_button.visible:
		cameras_manager._on_exit_pressed()


func _update_task_processing(_tab_index: int = -1) -> void:
	tasks_manager.set_monitor_state(visible, tabs.get_current_tab_control() == tasks_tab)
