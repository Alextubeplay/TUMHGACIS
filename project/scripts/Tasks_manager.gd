extends Control

const TASK_SCENES := {
	"Clicker": "res://scenes/Clicker.tscn",
	"Colorful_wires": "res://scenes/Colorful_wires.tscn",
	"Colorless_wires": "res://scenes/Colorless_wires.tscn",
	"Maze": "res://scenes/Maze.tscn",
}

var minigames: Array = []

@onready var tasks_container = $"../Tasks"
@onready var tasks_counter_label = $Tasks_counter
@onready var time_left_label = $Time_left

var current_game_instance = null
var current_game_path = ""
var last_completed_count = 0
var _monitor_open := false

func _ready():
	if Database.db == null:
		minigames = TASK_SCENES.values()
	else:
		for task in Database.get_tasks():
			if TASK_SCENES.has(task.name):
				minigames.append(TASK_SCENES[task.name])
	last_completed_count = ShiftSettings.completed_tasks

func _process(_delta):
	if _monitor_open:
		_advance_task()
	update_hud_display()

func update_hud_display():
	var highlight_color = Color("185ad3")
	tasks_counter_label.visible = ShiftSettings.is_tasks_active
	tasks_counter_label.text = "Tasks:\n" + ShiftSettings.task_progress_text()
	
	if not ShiftSettings.can_start_task():
		tasks_counter_label.modulate = highlight_color
	else:
		tasks_counter_label.modulate = Color.WHITE

	time_left_label.visible = ShiftSettings.is_shift_timer_active
	if time_left_label.visible:
		if ShiftSettings.shift_endless:
			time_left_label.text = "%s\n%s" % [tr("ENDLESS_MODE"), ShiftSettings.elapsed_time_text()]
		else:
			time_left_label.text = "Time Left:\n" + str(int(ShiftSettings.shift_timer))
		time_left_label.modulate = highlight_color if ShiftSettings.shift_endless or ShiftSettings.shift_timer <= 0 else Color.WHITE


func set_monitor_state(is_open: bool, tasks_tab_active: bool) -> void:
	_monitor_open = is_open
	var enabled := is_open and tasks_tab_active
	tasks_container.process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED


func clear_tasks():
	if is_instance_valid(current_game_instance):
		tasks_container.remove_child(current_game_instance)
		current_game_instance.queue_free()
	current_game_instance = null

func load_minigame(path: String) -> bool:
	var scene := load(path) as PackedScene
	if scene == null:
		return false
	clear_tasks()
	current_game_path = path
	last_completed_count = ShiftSettings.completed_tasks
	ShiftSettings.task_started(path.get_file().get_basename())
	current_game_instance = scene.instantiate()
	tasks_container.add_child(current_game_instance)
	if current_game_instance is Control:
		current_game_instance.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return true


func has_unfinished_task() -> bool:
	return is_instance_valid(current_game_instance) and ShiftSettings.completed_tasks == last_completed_count


func finish_debug_task(success: bool) -> void:
	var task_name := current_game_path.get_file().get_basename()
	if success:
		ShiftSettings.complete_task(task_name)
		clear_tasks()
	else:
		ShiftSettings.fail_task_attempt(task_name)
		load_minigame(current_game_path)

func _advance_task() -> void:
	if ShiftSettings.rage_triggered_by_valve and ShiftSettings.rage_timer > 20.0:
		return

	if minigames.is_empty() or not ShiftSettings.can_start_task():
		return
	
	if has_unfinished_task():
		return
	
	var candidates := minigames.duplicate()
	if candidates.size() > 1:
		candidates.erase(current_game_path)
	load_minigame(candidates.pick_random())
