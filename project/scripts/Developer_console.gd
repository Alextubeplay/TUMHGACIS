extends CanvasLayer

const Commands = preload("res://scripts/Developer_commands.gd")
const TEXT_COLOR := Color("#91baff")
const HINT_COLOR := Color("#527ccb")
const MAX_HISTORY := 150
const MAX_LOG_PARAGRAPHS := 500

@onready var command_line: LineEdit = $Overlay/Window/Content/Command
@onready var transcript: RichTextLabel = $Overlay/Window/Content/History
@onready var hint: Label = $Overlay/Window/Content/Hint
@onready var file_browser: FileDialog = $FileBrowser

var _commands := Commands.new()
var _history: Array[String] = []
var _history_index := 0
var _history_draft := ""
var _completion_armed := false
var _previous_pause := false
var _previous_mouse_mode := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	command_line.text_submitted.connect(_submit)
	command_line.text_changed.connect(_on_text_changed)
	$Overlay/Window/Content/Header/Close.pressed.connect(close_console)
	file_browser.file_selected.connect(func(_path): command_line.grab_focus.call_deferred())
	file_browser.canceled.connect(command_line.grab_focus.call_deferred)


func _exit_tree() -> void:
	_commands.close_database_editor(false)


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.is_echo():
		return
	if _is_toggle(event):
		get_viewport().set_input_as_handled()
		if visible:
			close_console()
		else:
			open_console()
	elif visible and not file_browser.visible:
		match event.keycode:
			KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				close_console()
			KEY_TAB:
				get_viewport().set_input_as_handled()
				command_line.grab_focus()
				_complete_argument()
			KEY_UP, KEY_DOWN:
				if command_line.has_focus():
					get_viewport().set_input_as_handled()
					_recall_command(-1 if event.keycode == KEY_UP else 1)


func _is_toggle(event: InputEventKey) -> bool:
	return event.shift_pressed and (
		event.physical_keycode == KEY_QUOTELEFT
		or event.keycode in [KEY_QUOTELEFT, KEY_ASCIITILDE]
		or event.unicode == KEY_ASCIITILDE
	)


func open_console() -> void:
	if visible:
		return
	var pause_menu = _get_pause_menu()
	_previous_pause = get_tree().paused and (pause_menu == null or not pause_menu.debug_paused or pause_menu.visible)
	_previous_mouse_mode = Input.mouse_mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show()
	command_line.grab_focus()
	_update_hint()


func close_console() -> void:
	if not visible:
		return
	file_browser.hide()
	_commands.close_database_editor()
	_completion_armed = false
	hide()
	var pause_menu = _get_pause_menu()
	get_tree().paused = _previous_pause or (pause_menu != null and pause_menu.debug_paused)
	Input.mouse_mode = _previous_mouse_mode


func _get_pause_menu() -> Node:
	var scene := get_tree().current_scene
	return scene.get_node_or_null("Pause") if scene != null else null


func _submit(line: String) -> void:
	var command := line.strip_edges()
	if command.is_empty():
		return
	if _history.is_empty() or _history.back() != command:
		_history.append(command)
		if _history.size() > MAX_HISTORY:
			_history.pop_front()
	_history_index = _history.size()
	_history_draft = ""
	_append("> " + command, TEXT_COLOR)
	_append(_commands.execute(command, get_tree(), file_browser), TEXT_COLOR)
	command_line.clear()
	_completion_armed = false
	_update_hint()
	transcript.scroll_to_line(transcript.get_line_count() - 1)


func _append(message: String, color: Color) -> void:
	if message.is_empty():
		return
	transcript.push_color(color)
	transcript.add_text(message)
	transcript.pop()
	transcript.newline()
	while transcript.get_paragraph_count() > MAX_LOG_PARAGRAPHS:
		transcript.remove_paragraph(0)


func _recall_command(direction: int) -> void:
	if _history.is_empty():
		return
	if _history_index == _history.size() and direction < 0:
		_history_draft = command_line.text
	_history_index = clampi(_history_index + direction, 0, _history.size())
	command_line.text = _history_draft if _history_index == _history.size() else _history[_history_index]
	command_line.caret_column = command_line.text.length()
	_completion_armed = false
	_update_hint()


func _on_text_changed(_text: String) -> void:
	_completion_armed = false
	_history_index = _history.size()
	_update_hint()


func _completion_context() -> Dictionary:
	var text := command_line.text
	var caret := command_line.caret_column
	var before := text.left(caret)
	var start := before.rfind(" ") + 1
	var end := text.find(" ", caret)
	if end < 0:
		end = text.length()
	var words := text.left(start).split(" ", false)
	var prefix := before.substr(start)
	var choices := PackedStringArray()
	for option in _commands.completions(words):
		if option.to_lower().begins_with(prefix.to_lower()):
			choices.append(option)
	return {"start": start, "end": end, "prefix": prefix, "choices": choices}


func _complete_argument() -> void:
	var context := _completion_context()
	var choices: PackedStringArray = context.choices
	if _completion_armed:
		if not choices.is_empty():
			_append(", ".join(choices), HINT_COLOR)
			transcript.scroll_to_line(transcript.get_line_count() - 1)
		_completion_armed = false
		return

	if not choices.is_empty():
		var completion := choices[0]
		for choice in choices:
			while not choice.to_lower().begins_with(completion.to_lower()):
				completion = completion.left(completion.length() - 1)
		if choices.size() == 1 or completion.length() > context.prefix.length():
			var suffix := command_line.text.substr(context.end)
			if choices.size() == 1:
				completion += " "
				if suffix.begins_with(" "):
					suffix = suffix.substr(1)
			command_line.text = command_line.text.left(context.start) + completion + suffix
			command_line.caret_column = context.start + completion.length()
	_completion_armed = true
	_update_hint()


func _update_hint() -> void:
	var choices: PackedStringArray = _completion_context().choices
	if _commands.database_editor != null:
		hint.text = "SQL  ·  db edit 0"
	elif not command_line.text.is_empty() and not choices.is_empty():
		hint.text = "Tab  " + ", ".join(choices)
	else:
		hint.text = tr("DEV_CONSOLE_HINT")
