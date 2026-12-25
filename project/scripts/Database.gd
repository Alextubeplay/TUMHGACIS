extends Node

signal statistics_changed

# Keep the existing filename so upgrades retain settings and shift history.
const USER_PATH := "user://game-v6.db"
const SCHEMA_VERSION := 8
const DEADZONE_COLUMN := "joystick_deadzone INTEGER NOT NULL DEFAULT 25 CHECK (joystick_deadzone BETWEEN 0 AND 60)"
const RELEASE_NOTES := preload("res://localization/Release_notes.tres")
const STAT_FIELDS := [
	"games_played", "wins", "losses", "total_time_in_game", "total_tasks_completed",
]
const SETTINGS_COLUMNS := (
	"version_id, language_id, window_mode_id, resolution_id, difficulty_id, vsync, "
	+ "master_volume, music_volume, sounds_volume, mouse_sensitivity, hear_loss_mode, endless_mode"
	+ ", brightness, mobile_controls, mirror_controls, joystick_deadzone"
)
const RESOLUTION_CATALOG := """
	INSERT INTO resolutions (width, height) VALUES
		(640, 480), (800, 600), (960, 540), (1024, 576), (1024, 600), (1024, 768),
		(1152, 648), (1152, 864), (1280, 720), (1280, 800), (1280, 960), (1280, 1024),
		(1334, 750), (1360, 768), (1366, 768), (1440, 900), (1536, 864), (1600, 900),
		(1600, 1200), (1640, 720), (1680, 1050), (1920, 1080), (1920, 1200), (1920, 1440),
		(2000, 1200), (2048, 1536), (2160, 1080), (2160, 1440), (2220, 1080), (2240, 1400),
		(2280, 1080), (2304, 1440), (2340, 1080), (2360, 1640), (2388, 1668), (2400, 1080),
		(2420, 1668), (2436, 1125), (2520, 1080), (2532, 1170), (2556, 1179), (2560, 1080),
		(2560, 1440), (2560, 1600), (2560, 2048), (2640, 1080), (2688, 1242), (2712, 1220),
		(2732, 2048), (2752, 2064), (2778, 1284), (2796, 1290), (2800, 1752), (2868, 1320),
		(2880, 1800), (2960, 1440), (2960, 1848), (3072, 1920), (3088, 1440), (3120, 1440),
		(3200, 1440), (3200, 1800), (3440, 1440), (3840, 1600), (3840, 2160), (4096, 2160),
		(5120, 1440), (5120, 2160), (5120, 2880), (6016, 3384), (7680, 2160), (7680, 4320)
	ON CONFLICT (width, height) DO NOTHING
"""

var db: SQLite


func _ready() -> void:
	db = _open_database(USER_PATH)
	if db == null:
		return

	var version := int(_first("PRAGMA user_version").get("user_version", -1))
	if version == SCHEMA_VERSION or (version == 0 and _create_schema()) or (version in [6, 7] and _upgrade_schema(version)):
		_execute(RESOLUTION_CATALOG)
		_sync_release_versions()
		return

	push_error("Не удалось инициализировать БД версии %d" % version)
	db.close_db()
	db = null


func _exit_tree() -> void:
	if db != null:
		db.close_db()


func _upgrade_schema(version: int) -> bool:
	# Back up the original file once, even when applying both upgrades.
	if backup_database(version).is_empty():
		push_error("Не удалось сохранить резервную копию БД версии %d" % version)
		return false
	if not _execute("BEGIN IMMEDIATE"):
		return false
	if version == 6:
		if not _execute("ALTER TABLE settings ADD COLUMN brightness INTEGER NOT NULL DEFAULT 50") \
				or not _execute("ALTER TABLE settings ADD COLUMN mobile_controls BOOLEAN NOT NULL DEFAULT 0") \
				or not _execute("ALTER TABLE settings ADD COLUMN mirror_controls BOOLEAN NOT NULL DEFAULT 0") \
				or not _execute("UPDATE settings SET mobile_controls = ? WHERE id = 1", [int(ShiftSettings.is_mobile_device)]):
			_execute("ROLLBACK")
			return false
	# Version 7 used a fixed 12% dead zone. Preserve it in previous shift snapshots.
	if _execute("ALTER TABLE settings ADD COLUMN " + DEADZONE_COLUMN) \
			and (version != 7 or _execute("UPDATE settings SET joystick_deadzone = 12 WHERE id <> 1")) \
			and _execute("PRAGMA user_version = %d" % SCHEMA_VERSION) and _execute("COMMIT"):
		return true
	_execute("ROLLBACK")
	return false


func _create_schema() -> bool:
	if not _execute("BEGIN IMMEDIATE"):
		return false
	for statement in SCHEMA.split(";", false):
		if not statement.strip_edges().is_empty() and not _execute(statement):
			_execute("ROLLBACK")
			return false
	var game_version := _current_game_version()
	var comment: String = RELEASE_NOTES.entries.get(game_version, "Shift statistics")
	var insert_settings := "INSERT INTO settings (id, " + SETTINGS_COLUMNS + ") " \
			+ "VALUES (1, 1, 1, 1, 1, 1, 1, 50, 30, 30, 50, 0, 0, 50, ?, 0, ?)"
	if _execute("INSERT INTO versions VALUES (1, ?, ?, ?)", [game_version, SCHEMA_VERSION, comment]) \
			and _execute(insert_settings, [int(ShiftSettings.is_mobile_device), ShiftSettings.DEFAULT_JOYSTICK_DEADZONE]) \
			and _execute("PRAGMA user_version = %d" % SCHEMA_VERSION) and _execute("COMMIT"):
		return true
	_execute("ROLLBACK")
	return false


func _current_game_version() -> String:
	var configured := str(ProjectSettings.get_setting("application/config/version", ""))
	if not configured.is_empty():
		return configured
	var releases: Array[String] = RELEASE_NOTES.newest_first()
	return "dev" if releases.is_empty() else releases[0]


func _sync_release_versions() -> bool:
	if not _execute("BEGIN IMMEDIATE"):
		return false
	var game_version := _current_game_version()
	var releases := RELEASE_NOTES.entries.duplicate()
	if not releases.has(game_version):
		releases[game_version] = "Shift statistics"
	for version in releases:
		if not _save_version(version, releases[version]):
			_execute("ROLLBACK")
			return false

	var current := _first("""
		SELECT id FROM versions WHERE game_version = ? AND schema_version = ? ORDER BY id LIMIT 1
	""", [game_version, SCHEMA_VERSION])
	if not current.is_empty() and _execute("""
		UPDATE settings SET version_id = ? WHERE id = 1 AND version_id <> ?
	""", [current.id, current.id]) and _execute("COMMIT"):
		return true
	_execute("ROLLBACK")
	return false


func _save_version(version: String, comment: String) -> bool:
	var row := _first("""
		SELECT id, comment FROM versions WHERE game_version = ? AND schema_version = ? ORDER BY id LIMIT 1
	""", [version, SCHEMA_VERSION])
	if row.is_empty():
		return _execute("""
			INSERT INTO versions (game_version, schema_version, comment) VALUES (?, ?, ?)
		""", [version, SCHEMA_VERSION, comment])
	return row.comment == comment or _execute("UPDATE versions SET comment = ? WHERE id = ?", [comment, row.id])


func _execute(sql: String, bindings: Array = []) -> bool:
	if db == null:
		return false
	if not db.query_with_bindings(sql, bindings):
		push_error("SQLite: %s (%s)" % [db.error_message, sql])
		return false
	return true


func _rows(sql: String, bindings: Array = []) -> Array:
	return db.query_result if _execute(sql, bindings) else []


func _first(sql: String, bindings: Array = []) -> Dictionary:
	var rows := _rows(sql, bindings)
	return {} if rows.is_empty() else rows[0]


func get_difficulty(difficulty_id: int) -> Dictionary:
	return _first("SELECT * FROM difficulties WHERE id = ?", [difficulty_id])


func get_window_modes() -> Array:
	return _rows("SELECT * FROM window_modes ORDER BY id")


func get_languages() -> Array:
	return _rows("SELECT * FROM languages ORDER BY id")


func get_resolutions() -> Array:
	return _rows("SELECT * FROM resolutions ORDER BY width, height")


func get_mob_by_name(mob_name: String) -> Dictionary:
	return _first("SELECT * FROM mobs WHERE name = ?", [mob_name])


func pick_mobs_for_shift(difficulty_id: int) -> Array:
	return _rows("""
		SELECT * FROM mobs ORDER BY RANDOM()
		LIMIT COALESCE((SELECT mob_count FROM difficulties WHERE id = ?), 0)
	""", [difficulty_id])


func get_tasks() -> Array:
	return _rows("SELECT * FROM tasks ORDER BY id")


func get_death_reason(code: String) -> Dictionary:
	return _first("""
		SELECT dr.id, dr.code, dr.mob_id, m.name AS mob_name
		FROM death_reasons dr LEFT JOIN mobs m ON m.id = dr.mob_id
		WHERE dr.code = ?
	""", [code.to_upper()])


func get_settings() -> Dictionary:
	return _first("SELECT * FROM settings WHERE id = 1")


func save_settings(data: Dictionary) -> void:
	_execute("""
		UPDATE settings SET language_id = ?, window_mode_id = ?, resolution_id = ?,
			difficulty_id = ?, vsync = ?, master_volume = ?, music_volume = ?,
			sounds_volume = ?, mouse_sensitivity = ?, hear_loss_mode = ?, endless_mode = ?,
			brightness = ?, mobile_controls = ?, mirror_controls = ?, joystick_deadzone = ?
		WHERE id = 1
	""", [
		data.language_id, data.window_mode_id, data.resolution_id, data.difficulty_id,
		data.vsync, data.master_volume, data.music_volume, data.sounds_volume,
		data.mouse_sensitivity, data.hear_loss_mode, data.endless_mode,
		data.brightness, data.mobile_controls, data.mirror_controls, data.joystick_deadzone,
	])


func save_shift(settings: Dictionary, duration: float, reason_code: String,
		tasks: Dictionary, mobs: Dictionary) -> bool:
	if settings.is_empty():
		return false
	var reason := get_death_reason(reason_code) if not reason_code.is_empty() else {}
	if not reason_code.is_empty() and reason.is_empty():
		push_error("Неизвестная причина поражения: " + reason_code)
		return false
	if not _execute("BEGIN IMMEDIATE"):
		return false
	if _write_shift(settings, duration, reason, tasks, mobs) and _execute("COMMIT"):
		return true
	_execute("ROLLBACK")
	return false


func _write_shift(settings: Dictionary, duration: float, reason: Dictionary,
		tasks: Dictionary, mobs: Dictionary) -> bool:
	var settings_values: Array = []
	for column in SETTINGS_COLUMNS.split(", "):
		settings_values.append(settings[column])
	var placeholders := "?, ".repeat(settings_values.size() - 1) + "?"
	var snapshot := _first(
		"INSERT INTO settings (" + SETTINGS_COLUMNS + ") VALUES (" + placeholders + ") RETURNING id",
		settings_values
	)
	if snapshot.is_empty():
		return false

	var won := reason.is_empty()
	var shift := _first("""
		INSERT INTO shifts (settings_id, statistics_id, duration, outcome, death_reason_id)
		VALUES (?, 1, ?, ?, ?) RETURNING id
	""", [snapshot.id, duration, "win" if won else "loss", reason.get("id")])
	if shift.is_empty():
		return false

	var completed := 0
	for task_id in tasks:
		var task: Dictionary = tasks[task_id]
		if not _execute("""
			INSERT INTO shift_tasks (shift_id, task_id, completed, errors) VALUES (?, ?, ?, ?)
		""", [shift.id, task_id, task.completed, task.errors]):
			return false
		completed += int(task.completed)

	for mob_id in mobs:
		if not _execute("""
			INSERT INTO shift_mobs (shift_id, mob_id, fight_off) VALUES (?, ?, ?)
		""", [shift.id, mob_id, mobs[mob_id]]):
			return false

	return _execute("""
		UPDATE statistics SET games_played = games_played + 1, wins = wins + ?,
			losses = losses + ?, total_time_in_game = total_time_in_game + ?,
			total_tasks_completed = total_tasks_completed + ? WHERE id = 1
	""", [int(won), int(not won), duration, completed])


func get_statistics() -> Dictionary:
	return _first("""
		SELECT s.*, (
			SELECT COUNT(*) FROM shifts sh JOIN death_reasons dr ON dr.id = sh.death_reason_id
			WHERE sh.statistics_id = s.id AND dr.code = 'ASPHYXATION'
		) AS asphyxiation_losses FROM statistics s WHERE s.id = 1
	""")


func change_statistic(field: String, value: Variant, add: bool) -> Dictionary:
	if not STAT_FIELDS.has(field):
		return {}
	var expression := field + " + ?" if add else "?"
	var bounds := " AND typeof(" + expression + ") = 'integer'"
	if field == "total_time_in_game":
		bounds = " AND " + expression + " <= 1.7976931348623157e308"
	var result := _first(
		"UPDATE statistics SET %s = %s WHERE id = 1 AND (%s) >= 0%s RETURNING %s"
			% [field, expression, expression, bounds, field],
		[value, value, value]
	)
	if not result.is_empty():
		statistics_changed.emit()
	return result


func reset_statistics() -> bool:
	if not _execute("BEGIN IMMEDIATE"):
		return false
	for statement in [
		"DELETE FROM shift_tasks",
		"DELETE FROM shift_mobs",
		"DELETE FROM shifts",
		"DELETE FROM settings WHERE id <> 1",
		"UPDATE statistics SET games_played = 0, wins = 0, losses = 0, total_time_in_game = 0, total_tasks_completed = 0 WHERE id = 1",
		"COMMIT",
	]:
		if not _execute(statement):
			_execute("ROLLBACK")
			return false
	statistics_changed.emit()
	return true


func _open_database(path: String) -> SQLite:
	var connection := SQLite.new()
	connection.path = path
	connection.foreign_keys = true
	if connection.open_db():
		return connection
	push_error("Не открылась БД: " + connection.error_message)
	return null


func open_console_database() -> SQLite:
	return _open_database(USER_PATH)


func backup_database(version := SCHEMA_VERSION) -> String:
	var timestamp := Time.get_datetime_string_from_system().replace(":", "-")
	var path := "user://game-v%d-backup-%s-%d.db" % [version, timestamp, Time.get_ticks_usec()]
	if db != null and not FileAccess.file_exists(path) and db.backup_to(path):
		return path
	return ""


func restore_initial_database() -> String:
	if db == null:
		db = _open_database(USER_PATH)
	var backup := backup_database()
	if backup.is_empty():
		return ""

	var live := db
	var staging_path := backup.get_basename() + "-restore.db"
	db = _open_database(staging_path)
	var ready := db != null and _create_schema() and _execute(RESOLUTION_CATALOG) and _sync_release_versions()
	if db != null:
		db.close_db()
	db = live

	var restored := ready and db.restore_from(staging_path)
	if FileAccess.file_exists(staging_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(staging_path))
	if restored:
		statistics_changed.emit()
	return backup if restored else ""


func get_statistics_tasks() -> Array:
	return _rows("""
		WITH totals AS (
			SELECT t.id, t.name, COALESCE(SUM(st.completed), 0) AS completed,
				COALESCE(SUM(st.errors), 0) AS errors
			FROM tasks t LEFT JOIN shift_tasks st ON t.id = st.task_id GROUP BY t.id
		)
		SELECT name, completed, errors FROM totals
		ORDER BY CAST(completed AS REAL) / MAX(errors, 1) DESC, completed DESC, id
	""")


func get_statistics_mobs() -> Array:
	return _rows("""
		WITH defenses AS (
			SELECT mob_id, SUM(fight_off) AS total FROM shift_mobs GROUP BY mob_id
		), defeats AS (
			SELECT dr.mob_id, SUM(dr.code <> 'DOOR') AS losses, SUM(dr.code = 'DOOR') AS door_losses
			FROM shifts sh JOIN death_reasons dr ON dr.id = sh.death_reason_id GROUP BY dr.mob_id
		), totals AS (
			SELECT m.id, m.name, COALESCE(df.losses, 0) AS losses,
				COALESCE(df.door_losses, 0) AS door_losses, COALESCE(d.total, 0) AS fight_off
			FROM mobs m LEFT JOIN defenses d ON m.id = d.mob_id
			LEFT JOIN defeats df ON m.id = df.mob_id
		)
		SELECT name, losses, door_losses, fight_off FROM totals
		ORDER BY CAST(losses + door_losses AS REAL) / MAX(fight_off, 1) DESC,
			losses + door_losses DESC, id
	""")


const SCHEMA := """
CREATE TABLE versions (
	id INTEGER PRIMARY KEY,
	game_version TEXT NOT NULL,
	schema_version INTEGER NOT NULL,
	comment TEXT
);
CREATE TABLE languages (id INTEGER PRIMARY KEY, name TEXT NOT NULL, locale TEXT NOT NULL UNIQUE);
CREATE TABLE window_modes (id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE);
CREATE TABLE resolutions (
	id INTEGER PRIMARY KEY, width INTEGER NOT NULL, height INTEGER NOT NULL, UNIQUE (width, height)
);
CREATE TABLE difficulties (
	id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE,
	task_count INTEGER NOT NULL, shift_timer_sec REAL NOT NULL, mob_count INTEGER NOT NULL
);
CREATE TABLE settings (
	id INTEGER PRIMARY KEY,
	version_id INTEGER NOT NULL REFERENCES versions(id),
	language_id INTEGER NOT NULL REFERENCES languages(id),
	window_mode_id INTEGER NOT NULL REFERENCES window_modes(id),
	resolution_id INTEGER NOT NULL REFERENCES resolutions(id),
	difficulty_id INTEGER NOT NULL REFERENCES difficulties(id),
	vsync BOOLEAN NOT NULL, master_volume REAL NOT NULL, music_volume REAL NOT NULL,
	sounds_volume REAL NOT NULL, mouse_sensitivity REAL NOT NULL,
	hear_loss_mode BOOLEAN NOT NULL, endless_mode BOOLEAN NOT NULL,
	brightness INTEGER NOT NULL DEFAULT 50, mobile_controls BOOLEAN NOT NULL DEFAULT 0,
	mirror_controls BOOLEAN NOT NULL DEFAULT 0,
	""" + DEADZONE_COLUMN + """
);
CREATE TABLE statistics (
	id INTEGER PRIMARY KEY, games_played INTEGER NOT NULL DEFAULT 0, wins INTEGER NOT NULL DEFAULT 0,
	losses INTEGER NOT NULL DEFAULT 0, total_time_in_game REAL NOT NULL DEFAULT 0,
	total_tasks_completed INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE mobs (
	id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE,
	chance REAL NOT NULL, step_timer REAL NOT NULL, kill_timer REAL NOT NULL
);
CREATE TABLE death_reasons (
	id INTEGER PRIMARY KEY, code TEXT NOT NULL UNIQUE, mob_id INTEGER REFERENCES mobs(id)
);
CREATE TABLE shifts (
	id INTEGER PRIMARY KEY, settings_id INTEGER NOT NULL REFERENCES settings(id),
	statistics_id INTEGER NOT NULL REFERENCES statistics(id), duration REAL NOT NULL CHECK (duration >= 0),
	outcome TEXT NOT NULL CHECK (outcome IN ('win', 'loss')),
	death_reason_id INTEGER REFERENCES death_reasons(id),
	CHECK ((outcome = 'loss') = (death_reason_id IS NOT NULL))
);
CREATE TABLE tasks (id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE);
CREATE TABLE shift_tasks (
	id INTEGER PRIMARY KEY, shift_id INTEGER NOT NULL REFERENCES shifts(id),
	task_id INTEGER NOT NULL REFERENCES tasks(id), completed INTEGER NOT NULL CHECK (completed >= 0),
	errors INTEGER NOT NULL CHECK (errors >= 0), UNIQUE (shift_id, task_id)
);
CREATE TABLE shift_mobs (
	id INTEGER PRIMARY KEY, shift_id INTEGER NOT NULL REFERENCES shifts(id),
	mob_id INTEGER NOT NULL REFERENCES mobs(id), fight_off INTEGER NOT NULL CHECK (fight_off >= 0),
	UNIQUE (shift_id, mob_id)
);

INSERT INTO languages VALUES (1, 'English', 'en'), (2, 'Русский', 'ru');
INSERT INTO window_modes VALUES (1, 'Windowed'), (2, 'Fullscreen');
INSERT INTO resolutions VALUES (1, 1152, 648), (2, 1280, 720), (3, 1920, 1080);
INSERT INTO difficulties VALUES (1, 'Easy', 3, 120.0, 2), (2, 'Normal', 5, 180.0, 3), (3, 'Hard', 7, 240.0, 4);
INSERT INTO statistics (id) VALUES (1);
INSERT INTO mobs VALUES
	(1, 'Bleach', 0.80, 30.0, 20.0), (2, 'Hypno', 0.30, 25.0, 10.0),
	(3, 'Ripper', 0.30, 30.0, 20.0), (4, 'Bloody', 0.0047, 30.0, 10.0);
INSERT INTO death_reasons VALUES
	(1, 'BLEACH', 1), (2, 'HYPNO', 2), (3, 'RIPPER', 3), (4, 'BLOODY', 4),
	(5, 'DOOR', 1), (6, 'ASPHYXATION', NULL);
INSERT INTO tasks VALUES (1, 'Clicker'), (2, 'Colorful_wires'), (3, 'Colorless_wires'), (4, 'Maze');
"""
