class_name SaveManagerAutoLoad
extends Node

## Atomic mid-run session persistence AutoLoad for Daily Bag and Free Play.
##
## Registered as the `SaveManager` singleton in `project.godot`. Uses the distinct
## `class_name SaveManagerAutoLoad` so headless unit tests can instantiate it
## directly without colliding with the autoload singleton identifier.
## Saves independent JSON files via write-flush-close-rename so process crashes
## never corrupt stored session state. Resolves `/root/GameManager` and
## `/root/TimeManager` dynamically unless explicitly injected for tests.

const GameSessionScript: GDScript = preload("res://scripts/game_session.gd")

const DEFAULT_SAVE_DIR: String = "user://saves"
const DAILY_SAVE_FILE: String = "save_daily.json"
const FREE_PLAY_SAVE_FILE: String = "save_freeplay.json"
const TEMP_SUFFIX: String = ".tmp"

var _save_dir: String = DEFAULT_SAVE_DIR
var _game_manager: Node = null
var _connected_game_manager: Node = null
var _time_manager: Node = null


func _ready() -> void:
	var gm: Node = _resolve_game_manager()
	if gm != null:
		_connect_game_manager(gm)


func _exit_tree() -> void:
	_disconnect_game_manager()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST:
			flush_save()


## Overrides the directory where mode save files are written and read.
func set_save_dir(dir_path: String) -> void:
	var normalized: String = dir_path.strip_edges()
	if normalized.is_empty():
		push_warning("SaveManager: Ignoring empty save directory path.")
		return
	while normalized.length() > 1 and normalized.ends_with("/") and not normalized.ends_with("://"):
		normalized = normalized.left(normalized.length() - 1)
	_save_dir = normalized


func get_save_dir() -> String:
	return _save_dir


## Returns the save file path for `"daily"` or `"free_play"`, or `""` if invalid.
func get_save_path(mode: String) -> String:
	var file_name: String = _get_mode_filename(mode)
	if file_name.is_empty():
		push_warning("SaveManager: Invalid save mode '%s'." % mode)
		return ""
	return _save_dir.path_join(file_name)


## Injects or clears the GameManager node used by `flush_save()` and auto-save wiring.
func set_game_manager(game_manager: Node) -> void:
	_disconnect_game_manager()
	if game_manager == null:
		_game_manager = null
		return
	if not game_manager.has_method("serialize_active_session"):
		push_warning("SaveManager: Injected game_manager does not expose serialize_active_session().")
		_game_manager = null
		return
	_game_manager = game_manager
	_connect_game_manager(game_manager)


## Injects or clears the TimeManager node used to refresh `elapsed_seconds` on flush.
func set_time_manager(time_manager: Node) -> void:
	if time_manager == null:
		_time_manager = null
		return
	if not time_manager.has_method("get_elapsed_seconds"):
		push_warning("SaveManager: Injected time_manager does not expose get_elapsed_seconds().")
		_time_manager = null
		return
	_time_manager = time_manager


## Returns true if a save file exists on disk for the given mode.
func has_save(mode: String) -> bool:
	var target_path: String = get_save_path(mode)
	if target_path.is_empty():
		return false
	return FileAccess.file_exists(target_path)


## Atomically writes a validated session dictionary to disk for `mode`.
## Writes to `<target>.tmp`, flushes and closes the handle, verifies non-empty
## content, and replaces `<target>` safely across Windows and POSIX platforms.
func save_session(mode: String, data: Dictionary) -> bool:
	var target_path: String = get_save_path(mode)
	if target_path.is_empty():
		return false

	if not _validate_session_payload(mode, data, "save_session"):
		return false

	var mkdir_err: Error = DirAccess.make_dir_recursive_absolute(_save_dir)
	if mkdir_err != OK:
		push_error("SaveManager: Failed to create save directory '%s' (error %d)." % [_save_dir, mkdir_err])
		return false

	var json_text: String = JSON.stringify(data)
	if json_text.is_empty():
		push_error("SaveManager: JSON.stringify() produced empty output for mode '%s'." % mode)
		return false

	var tmp_path: String = target_path + TEMP_SUFFIX
	var write_file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if write_file == null:
		push_error("SaveManager: Failed to open temp save '%s' (error %d)." % [tmp_path, FileAccess.get_open_error()])
		return false

	write_file.store_string(json_text)
	var write_err: Error = write_file.get_error()
	write_file.flush()
	write_file.close()
	if write_err != OK:
		push_error("SaveManager: Failed writing temp save '%s' (error %d)." % [tmp_path, write_err])
		_remove_file_if_exists(tmp_path)
		return false

	if not _verify_temp_file(tmp_path):
		_remove_file_if_exists(tmp_path)
		return false

	if not _replace_target_atomically(tmp_path, target_path):
		return false

	print_debug("SaveManager: Saved %s session atomically to '%s'." % [mode, target_path])
	return true


## Loads and validates a saved session dictionary for `mode`.
## Logs `push_warning(...)` and returns `{}` when the file is missing, unreadable,
## corrupted, or fails schema validation.
func load_session(mode: String) -> Dictionary:
	var target_path: String = get_save_path(mode)
	if target_path.is_empty():
		return {}

	if not FileAccess.file_exists(target_path):
		push_warning("SaveManager: No save file found for mode '%s' at '%s'." % [mode, target_path])
		return {}

	var file: FileAccess = FileAccess.open(target_path, FileAccess.READ)
	if file == null:
		push_warning("SaveManager: Failed to open save file '%s' (error %d)." % [target_path, FileAccess.get_open_error()])
		return {}

	var raw_text: String = file.get_as_text()
	file.close()

	if raw_text.strip_edges().is_empty():
		push_warning("SaveManager: Save file '%s' is empty." % target_path)
		return {}

	var json: JSON = JSON.new()
	var parse_err: Error = json.parse(raw_text)
	if parse_err != OK:
		push_warning("SaveManager: Corrupted JSON in '%s' at line %d: %s." % [target_path, json.get_error_line(), json.get_error_message()])
		return {}

	if not (json.data is Dictionary):
		push_warning("SaveManager: Save file '%s' root JSON value is not a Dictionary." % target_path)
		return {}

	var data: Dictionary = json.data as Dictionary
	if not _validate_session_payload(mode, data, "load_session"):
		return {}

	return data


## Deletes the saved session file (and any leftover `.tmp` file) for `mode`.
func clear_save(mode: String) -> void:
	var target_path: String = get_save_path(mode)
	if target_path.is_empty():
		return

	_remove_file_if_exists(target_path)
	_remove_file_if_exists(target_path + TEMP_SUFFIX)


## Serializes and saves the currently active GameManager session if one exists.
## Syncs `elapsed_seconds` from TimeManager when available and active.
func flush_save() -> void:
	var game_manager: Node = _resolve_game_manager()
	if game_manager == null:
		return

	if _connected_game_manager != game_manager:
		_connect_game_manager(game_manager)

	var raw_data: Variant = game_manager.call("serialize_active_session")
	if not (raw_data is Dictionary):
		return

	var data: Dictionary = raw_data as Dictionary
	if data.is_empty():
		return

	var time_manager: Node = _resolve_time_manager()
	if time_manager != null and time_manager.has_method("get_elapsed_seconds"):
		var timer_elapsed: int = maxi(0, int(time_manager.call("get_elapsed_seconds")))
		if time_manager.has_method("is_active"):
			if bool(time_manager.call("is_active")):
				data["elapsed_seconds"] = timer_elapsed
		else:
			data["elapsed_seconds"] = maxi(int(data.get("elapsed_seconds", 0)), timer_elapsed)

	var mode_variant: Variant = data.get("mode", "")
	if typeof(mode_variant) != TYPE_STRING:
		push_warning("SaveManager: flush_save() received session data with non-String mode.")
		return

	var mode: String = mode_variant as String
	save_session(mode, data)


func _get_mode_filename(mode: String) -> String:
	if mode == GameSessionScript.MODE_DAILY:
		return DAILY_SAVE_FILE
	if mode == GameSessionScript.MODE_FREE_PLAY:
		return FREE_PLAY_SAVE_FILE
	return ""


func _validate_session_payload(mode: String, data: Dictionary, caller: String) -> bool:
	if data.is_empty():
		push_warning("SaveManager: %s() rejected empty session data for mode '%s'." % [caller, mode])
		return false

	for required_key: String in GameSessionScript.REQUIRED_SERIALIZATION_KEYS:
		if not data.has(required_key):
			push_warning("SaveManager: %s() missing required key '%s' for mode '%s'." % [caller, required_key, mode])
			return false

	if typeof(data["mode"]) != TYPE_STRING or (data["mode"] as String) != mode:
		push_warning("SaveManager: %s() mode mismatch (expected '%s', got '%s')." % [caller, mode, str(data["mode"])])
		return false

	return true


func _verify_temp_file(tmp_path: String) -> bool:
	if not FileAccess.file_exists(tmp_path):
		push_error("SaveManager: Temp save '%s' does not exist after write." % tmp_path)
		return false

	var verify_file: FileAccess = FileAccess.open(tmp_path, FileAccess.READ)
	if verify_file == null:
		push_error("SaveManager: Could not reopen temp save '%s' for verification (error %d)." % [tmp_path, FileAccess.get_open_error()])
		return false

	var byte_length: int = verify_file.get_length()
	verify_file.close()
	if byte_length <= 0:
		push_error("SaveManager: Temp save '%s' is empty; aborting overwrite." % tmp_path)
		return false

	return true


func _replace_target_atomically(tmp_path: String, target_path: String) -> bool:
	# Windows rename fails when the destination exists, so unlink only after the
	# closed temp file is verified non-empty. POSIX rename replaces atomically.
	if OS.get_name() == "Windows" and FileAccess.file_exists(target_path):
		var remove_err: Error = DirAccess.remove_absolute(target_path)
		if remove_err != OK:
			push_error("SaveManager: Failed to remove existing save '%s' (error %d)." % [target_path, remove_err])
			_remove_file_if_exists(tmp_path)
			return false

	var rename_err: Error = DirAccess.rename_absolute(tmp_path, target_path)
	if rename_err != OK:
		push_error("SaveManager: Failed to rename temp save '%s' to '%s' (error %d)." % [tmp_path, target_path, rename_err])
		return false

	return true


func _remove_file_if_exists(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var err: Error = DirAccess.remove_absolute(path)
	if err != OK:
		push_warning("SaveManager: Failed to remove file '%s' (error %d)." % [path, err])


func _resolve_game_manager() -> Node:
	if _game_manager != null and is_instance_valid(_game_manager) and _game_manager.has_method("serialize_active_session"):
		return _game_manager
	return _lookup_autoload("GameManager", "serialize_active_session")


func _resolve_time_manager() -> Node:
	if _time_manager != null and is_instance_valid(_time_manager) and _time_manager.has_method("get_elapsed_seconds"):
		return _time_manager
	return _lookup_autoload("TimeManager", "get_elapsed_seconds")


func _lookup_autoload(node_name: String, required_method: String) -> Node:
	if is_inside_tree():
		var direct: Node = get_node_or_null("/root/" + node_name)
		if direct != null and direct.has_method(required_method):
			return direct

	var main_loop: MainLoop = Engine.get_main_loop()
	if main_loop is SceneTree:
		var tree: SceneTree = main_loop as SceneTree
		var candidate: Node = tree.root.get_node_or_null(node_name)
		if candidate != null and candidate.has_method(required_method):
			return candidate

	# During SceneTree._init() headless tests, Engine.get_main_loop() is null and
	# is_inside_tree() is false even after root.add_child(). Checking an unparented
	# root Window sibling keeps dynamic lookup accurate without leaking into sub-windows.
	var parent_node: Node = get_parent()
	if parent_node is Window and parent_node.get_parent() == null:
		var sibling: Node = parent_node.get_node_or_null(node_name)
		if sibling != null and sibling.has_method(required_method):
			return sibling

	return null


func _connect_game_manager(game_manager: Node) -> void:
	if _connected_game_manager == game_manager:
		return
	_disconnect_game_manager()
	if game_manager == null or not is_instance_valid(game_manager):
		return
	if game_manager.has_signal("state_changed") and not game_manager.is_connected("state_changed", _on_game_manager_state_changed):
		game_manager.connect("state_changed", _on_game_manager_state_changed)
		_connected_game_manager = game_manager


func _disconnect_game_manager() -> void:
	if _connected_game_manager != null and is_instance_valid(_connected_game_manager):
		if _connected_game_manager.has_signal("state_changed") and _connected_game_manager.is_connected("state_changed", _on_game_manager_state_changed):
			_connected_game_manager.disconnect("state_changed", _on_game_manager_state_changed)
	_connected_game_manager = null


func _on_game_manager_state_changed() -> void:
	flush_save()
