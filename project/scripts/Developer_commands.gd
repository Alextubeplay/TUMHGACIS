extends RefCounted

const Tasks = preload("res://scripts/Tasks_manager.gd")
const USAGE := {
	"devmode": "devmode <0|1>",
	"help": "help",
	"fullbright": "fullbright <0|1>",
	"noclip": "noclip <0|1>",
	"pause": "pause <0|1>",
	"godmode": "godmode <0|1>",
	"task": "task list | end | complete | fail | set <name>",
	"mobs": "mobs list | turn <name|*> <0|1>",
	"stats": "stats list | clear <field|*> | set <field> <value> | add <field> <value>",
	"gamefolder": "gamefolder open",
	"userdata": "userdata open",
	"db": "db folder open | edit <0|1> | restore",
}
const CHEATS_DISABLED := "Enable developer mode with devmode 1."
const DATABASE_BUSY := "Return to the main menu before changing the database."
const NO_SHIFT := "This command requires an active shift."
const MAX_SQL_ROWS := 50

var devmode := false
var database_editor: SQLite


func execute(line: String, tree: SceneTree, browser: FileDialog) -> String:
	var tokens := line.strip_edges().to_lower().replace("\t", " ").split(" ", false)
	if tokens.is_empty():
		return ""
	if database_editor != null and tokens[0] not in ["db", "devmode", "help"]:
		return _run_sql(line)
	match tokens[0]:
		"help":
			return _help() if tokens.size() == 1 else USAGE.help
		"devmode":
			if tokens.size() != 2 or tokens[1] not in ["0", "1"]:
				return USAGE.devmode
			devmode = tokens[1] == "1"
			if not devmode:
				close_database_editor()
			return "Developer mode enabled." if devmode else "Developer mode disabled."
		"task":
			return _task(tokens, tree)
		"fullbright", "noclip", "pause", "godmode":
			return _gameplay_toggle(tokens, tree)
		"mobs":
			return _mobs(tokens, tree)
		"stats":
			return _stats(tokens, tree)
		"gamefolder":
			var directory := OS.get_executable_path().get_base_dir()
			if OS.has_feature("editor"):
				directory = ProjectSettings.globalize_path("res://")
			return _open_folder(tokens, directory)
		"userdata":
			return _open_folder(tokens, OS.get_user_data_dir())
		"db":
			return _database(tokens, tree, browser)
		_:
			return "Unknown command. Type help to see the list."


func _help() -> String:
	var lines := PackedStringArray([
		USAGE.devmode,
		USAGE.help,
		USAGE.fullbright,
		USAGE.noclip,
		USAGE.pause,
		USAGE.godmode,
		USAGE.task,
		USAGE.mobs,
		USAGE.stats,
		"task list and stats list are available in the menu.",
		"Gameplay toggles, task actions and mobs commands require a shift. Changes require devmode 1.",
	])
	if database_editor != null:
		lines.append(USAGE.db)
		lines.append("Enter a SQLite statement or use db edit 0 to exit SQL mode.")
	return "\n".join(lines)


func _gameplay_toggle(tokens: PackedStringArray, tree: SceneTree) -> String:
	var command := tokens[0]
	if tokens.size() != 2 or tokens[1] not in ["0", "1"]:
		return USAGE[command]
	var player = tree.get_first_node_in_group("player")
	if not ShiftSettings.shift_active or player == null:
		return NO_SHIFT
	if not devmode:
		return CHEATS_DISABLED

	var enabled := tokens[1] == "1"
	match command:
		"fullbright": player.set_fullbright(enabled)
		"noclip": player.set_noclip(enabled)
		"pause": tree.current_scene.get_node("Pause").debug_paused = enabled
		"godmode": player.godmode = enabled
	return "%s %s." % [command, "enabled" if enabled else "disabled"]


func _task(tokens: PackedStringArray, tree: SceneTree) -> String:
	if tokens.size() == 2 and tokens[1] == "list":
		return ", ".join(Tasks.TASK_SCENES.keys())
	if tokens.size() < 2:
		return USAGE.task
	var action := tokens[1]
	if action not in ["end", "complete", "fail", "set"] or tokens.size() != (3 if action == "set" else 2):
		return USAGE.task
	if not ShiftSettings.shift_active:
		return NO_SHIFT
	if not devmode:
		return CHEATS_DISABLED

	var hud = tree.current_scene.get_node_or_null("Monitor/Monitor_hud")
	if hud == null:
		return NO_SHIFT
	var manager = hud.tasks_manager
	if action == "set":
		var task_name := _match_name(Tasks.TASK_SCENES.keys(), tokens[2])
		if task_name.is_empty():
			return "Unknown task. Use task list to check its name."
		if not ShiftSettings.can_start_task():
			return "The task quota is already complete."
		if manager.load_minigame(Tasks.TASK_SCENES[task_name]):
			return "Task set to %s." % task_name
		return "Could not load %s." % task_name
	if not manager.has_unfinished_task():
		return "No unfinished task. Open the monitor or use task set."

	var name: String = manager.current_game_path.get_file().get_basename()
	match action:
		"end":
			manager.clear_tasks()
			return "%s ended without scoring." % name
		"complete":
			manager.finish_debug_task(true)
			return "%s completed." % name
		"fail":
			manager.finish_debug_task(false)
			return "%s failed and restarted." % name
	return USAGE.task


func _mobs(tokens: PackedStringArray, tree: SceneTree) -> String:
	if tokens.size() < 2:
		return USAGE.mobs
	if not ShiftSettings.shift_active:
		return NO_SHIFT
	if tokens.size() == 2 and tokens[1] == "list":
		if ShiftSettings.selected_mobs.is_empty():
			return "No active mobs."
		return ", ".join(ShiftSettings.selected_mobs)
	if tokens.size() != 4 or tokens[1] != "turn" or tokens[3] not in ["0", "1"]:
		return USAGE.mobs
	if not devmode:
		return CHEATS_DISABLED

	var names: Array = ShiftSettings.MOB_FLAGS.keys()
	if tokens[2] != "*":
		var name := _match_name(names, tokens[2])
		if name.is_empty():
			return "Unknown mob. Choose Bleach, Hypno, Ripper, Bloody or *."
		names = [name]

	var enabled := tokens[3] == "1"
	for name in names:
		ShiftSettings.set_mob_active(name, enabled)
		if not enabled:
			match name:
				"Bleach": AudioManager.stop_bleach_nearby()
				"Hypno": AudioManager.set_hypno_sounds(false, false)
				"Bloody": tree.current_scene.get_node("Valve").cancel_attack()
	return "%s %s." % [", ".join(names), "enabled" if enabled else "disabled"]


func _stats(tokens: PackedStringArray, tree: SceneTree) -> String:
	if tokens.size() < 2:
		return USAGE.stats
	var action := tokens[1]
	if action == "list" and tokens.size() == 2:
		return _list_stats()
	if action not in ["clear", "set", "add"] or tokens.size() != (3 if action == "clear" else 4):
		return USAGE.stats
	if not devmode:
		return CHEATS_DISABLED
	if Database.db == null:
		return "The game database is unavailable."

	var field := tokens[2]
	if action == "clear" and field == "*":
		if not _outside_shift(tree):
			return DATABASE_BUSY
		var backup := Database.backup_database()
		if backup.is_empty():
			return "Could not back up the database. Statistics were kept."
		if Database.reset_statistics():
			return "Statistics and shift history cleared. Backup %s" % backup.get_file()
		return "Could not clear the statistics."

	if not Database.STAT_FIELDS.has(field):
		return "Editable fields\n" + ", ".join(Database.STAT_FIELDS)
	var value: Variant = 0
	if action != "clear":
		if field == "total_time_in_game":
			if not tokens[3].is_valid_float() or not is_finite(tokens[3].to_float()):
				return "Enter a finite number of seconds."
			value = tokens[3].to_float()
		else:
			if not tokens[3].is_valid_int():
				return "Enter a whole number."
			value = tokens[3].to_int()

	var result := Database.change_statistic(field, value, action == "add")
	if result.is_empty():
		return "The value must fit in the statistic and stay nonnegative."
	return "%s = %s" % [field, str(result[field])]


func _list_stats() -> String:
	var totals := Database.get_statistics()
	if totals.is_empty():
		return "The game database is unavailable."
	var lines := PackedStringArray()
	for field in Database.STAT_FIELDS:
		lines.append("%s = %s" % [field, str(totals[field])])
	lines.append("asphyxiation_losses = %s" % str(totals.asphyxiation_losses))
	lines.append("Tasks")
	for row in Database.get_statistics_tasks():
		lines.append("%s   completed %s   errors %s" % [row.name, row.completed, row.errors])
	lines.append("Mobs")
	for row in Database.get_statistics_mobs():
		lines.append("%s   losses %s   door losses %s   repelled %s" % [row.name, row.losses, row.door_losses, row.fight_off])
	return "\n".join(lines)


func _open_folder(tokens: PackedStringArray, path: String) -> String:
	if tokens.size() != 2 or tokens[1] != "open":
		return USAGE[tokens[0]]
	if OS.shell_open(path) != OK:
		return "Could not open %s" % path
	return "Opened %s" % path


func _database(tokens: PackedStringArray, tree: SceneTree, browser: FileDialog) -> String:
	if tokens.size() == 3 and tokens[1] == "folder" and tokens[2] == "open":
		browser.title = tr("DEV_CONSOLE_DB_FOLDER")
		browser.current_dir = OS.get_user_data_dir()
		browser.popup_centered_ratio(0.75)
		return "Opened the database folder."
	if tokens.size() == 3 and tokens[1] == "edit" and tokens[2] == "0":
		close_database_editor()
		return "SQL editing disabled."
	if not ((tokens.size() == 3 and tokens[1] == "edit" and tokens[2] == "1")
			or (tokens.size() == 2 and tokens[1] == "restore")):
		return USAGE.db
	if not devmode:
		return CHEATS_DISABLED
	if not _outside_shift(tree):
		return DATABASE_BUSY
	if tokens[1] == "edit":
		if database_editor == null:
			database_editor = Database.open_console_database()
		if database_editor == null:
			return "Could not open the game database."
		return "SQL editing enabled. Use db edit 0 to exit. Open transactions roll back on close."

	close_database_editor()
	var backup := Database.restore_initial_database()
	if backup.is_empty():
		return "Could not restore a clean database. Check the game log."
	ShiftSettings.load_saved_settings()
	return "Database restored. Backup %s" % backup.get_file()


func _run_sql(statement: String) -> String:
	if not database_editor.query(statement):
		return "SQLite error\n" + database_editor.error_message
	var rows: Array = database_editor.query_result
	if rows.is_empty():
		return "OK. No rows returned."
	var lines := PackedStringArray()
	for index in mini(rows.size(), MAX_SQL_ROWS):
		lines.append(JSON.stringify(rows[index], ""))
	if rows.size() > MAX_SQL_ROWS:
		lines.append("Showing %d of %d rows." % [MAX_SQL_ROWS, rows.size()])
	return "\n".join(lines)


func close_database_editor(reload_settings := true) -> void:
	if database_editor == null:
		return
	database_editor.close_db()
	database_editor = null
	if reload_settings:
		ShiftSettings.load_saved_settings()
		Database.statistics_changed.emit()


func _outside_shift(tree: SceneTree) -> bool:
	return not ShiftSettings.shift_active and tree.get_first_node_in_group("player") == null


func _match_name(names: Array, requested: String) -> String:
	for name in names:
		if name.to_lower() == requested:
			return name
	return ""


func completions(words: PackedStringArray) -> PackedStringArray:
	var options := PackedStringArray()
	if words.is_empty():
		options = PackedStringArray(["db", "devmode", "help"] if database_editor != null else USAGE.keys())
	else:
		match words[0].to_lower():
			"devmode", "fullbright", "noclip", "pause", "godmode":
				if words.size() == 1:
					options = PackedStringArray(["0", "1"])
			"task":
				if words.size() == 1:
					options = PackedStringArray(["list", "end", "complete", "fail", "set"])
				elif words.size() == 2 and words[1].to_lower() == "set":
					options = PackedStringArray(Tasks.TASK_SCENES.keys())
			"mobs":
				if words.size() == 1:
					options = PackedStringArray(["list", "turn"])
				elif words[1].to_lower() == "turn":
					if words.size() == 2:
						options = PackedStringArray(ShiftSettings.MOB_FLAGS.keys())
						options.append("*")
					elif words.size() == 3:
						options = PackedStringArray(["0", "1"])
			"stats":
				if words.size() == 1:
					options = PackedStringArray(["list", "clear", "set", "add"])
				elif words.size() == 2 and words[1].to_lower() in ["clear", "set", "add"]:
					options = PackedStringArray(Database.STAT_FIELDS)
					if words[1].to_lower() == "clear":
						options.append("*")
			"gamefolder", "userdata":
				if words.size() == 1:
					options = PackedStringArray(["open"])
			"db":
				if words.size() == 1:
					options = PackedStringArray(["folder", "edit", "restore"])
				elif words.size() == 2:
					match words[1].to_lower():
						"folder": options = PackedStringArray(["open"])
						"edit": options = PackedStringArray(["0", "1"])
	return options
