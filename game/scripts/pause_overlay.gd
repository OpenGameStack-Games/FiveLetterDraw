class_name PauseOverlay
extends Control

## 1930s opaque Pause Overlay for Five Letter Draw.
##
## Uses a 100% opaque `#121212` full-viewport backdrop to completely conceal
## WordStage and TileRack tiles while paused so the timer cannot be exploited.
## Displays the monochrome mascot, PAUSED header, active mode subtitle, Resume,
## and Main Menu buttons inside SafeAreaLayout. Supports Escape/Back resume and
## dependency injection via `set_managers()` for deterministic headless tests.

const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const MODE_DAILY: String = "daily"

signal resumed()
signal main_menu_requested()

var _time_manager: Node = null
var _save_manager: Node = null
var _game_manager: Node = null

var _backdrop: ColorRect = null
var _mode_subtitle_label: Label = null
var _resume_button: Button = null
var _main_menu_button: Button = null
var _nodes_ready: bool = false
var _subtitle_explicitly_set: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_initialized()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible:
		resume()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		resume()
		_mark_input_handled()


## Injects or clears manager dependencies for deterministic headless testing.
## Pass `null` for any parameter to fall back to dynamic `/root/` autoload lookup.
func set_managers(
	time_manager: Node,
	save_manager: Node,
	game_manager: Node = null
) -> void:
	_time_manager = time_manager
	_save_manager = save_manager
	_game_manager = game_manager


## Sets the active mode subtitle displayed below the PAUSED header.
func set_mode_subtitle(mode_text: String) -> void:
	_ensure_initialized()
	_subtitle_explicitly_set = true
	if _mode_subtitle_label != null:
		_mode_subtitle_label.text = mode_text


## Formats and applies the mode subtitle from run mode and optional UTC date.
func set_mode_from_session(mode: String, utc_date: String = "") -> void:
	var trimmed_date: String = utc_date.strip_edges()
	if mode == MODE_DAILY:
		if trimmed_date.is_empty():
			set_mode_subtitle("Daily Bag")
		else:
			set_mode_subtitle("Daily Bag [%s]" % trimmed_date)
	else:
		set_mode_subtitle("Free Play")


## Displays the opaque Pause Overlay and refreshes the subtitle if needed.
func open_modal(mode_subtitle: String = "") -> void:
	_ensure_initialized()
	if not mode_subtitle.strip_edges().is_empty():
		set_mode_subtitle(mode_subtitle.strip_edges())
	elif not _subtitle_explicitly_set:
		_refresh_subtitle_from_game_manager()
	visible = true
	print_debug("PauseOverlay: Opened.")


## Hides the overlay without resuming the timer or emitting `resumed`.
func close_modal() -> void:
	if not visible:
		return
	visible = false
	print_debug("PauseOverlay: Closed.")


## Resumes active gameplay by hiding the overlay, resuming TimeManager, and emitting `resumed`.
func resume() -> void:
	if not visible:
		return
	visible = false
	var time_manager: Node = _resolve_time_manager()
	if time_manager != null and time_manager.has_method("resume"):
		time_manager.call("resume")
	print_debug("PauseOverlay: Resumed active play.")
	resumed.emit()


func get_mode_subtitle() -> String:
	_ensure_initialized()
	if _mode_subtitle_label == null:
		return ""
	return _mode_subtitle_label.text


func _ensure_initialized() -> void:
	if _nodes_ready:
		return
	_cache_nodes()
	_connect_controls()
	_nodes_ready = true


func _cache_nodes() -> void:
	_backdrop = get_node_or_null("Backdrop") as ColorRect
	_mode_subtitle_label = get_node_or_null("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/ModeSubtitleLabel") as Label
	_resume_button = get_node_or_null("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/ResumeButton") as Button
	_main_menu_button = get_node_or_null("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/MainMenuButton") as Button

	if _backdrop == null:
		push_error("PauseOverlay: Missing Backdrop ColorRect node.")
	if _mode_subtitle_label == null:
		push_error("PauseOverlay: Missing ModeSubtitleLabel node.")
	if _resume_button == null:
		push_error("PauseOverlay: Missing ResumeButton node.")
	if _main_menu_button == null:
		push_error("PauseOverlay: Missing MainMenuButton node.")


func _connect_controls() -> void:
	if _resume_button != null and not _resume_button.pressed.is_connected(_on_resume_button_pressed):
		_resume_button.pressed.connect(_on_resume_button_pressed)
	if _main_menu_button != null and not _main_menu_button.pressed.is_connected(_on_main_menu_button_pressed):
		_main_menu_button.pressed.connect(_on_main_menu_button_pressed)


func _refresh_subtitle_from_game_manager() -> void:
	var game_manager: Node = _resolve_game_manager()
	if game_manager == null or not game_manager.has_method("get_active_session"):
		set_mode_subtitle("Free Play")
		return
	var raw_session: Variant = game_manager.call("get_active_session")
	if raw_session is GameSession:
		var session: GameSession = raw_session as GameSession
		set_mode_from_session(session.get_mode(), session.get_utc_date())
	else:
		set_mode_subtitle("Free Play")


func _on_resume_button_pressed() -> void:
	resume()


func _on_main_menu_button_pressed() -> void:
	var save_manager: Node = _resolve_save_manager()
	if save_manager != null and save_manager.has_method("flush_save"):
		save_manager.call("flush_save")

	var time_manager: Node = _resolve_time_manager()
	if time_manager != null and time_manager.has_method("pause"):
		var should_pause: bool = true
		if time_manager.has_method("is_manually_paused"):
			should_pause = not bool(time_manager.call("is_manually_paused"))
		if should_pause:
			time_manager.call("pause")

	print_debug("PauseOverlay: Returning to Main Menu with timer paused.")
	main_menu_requested.emit()
	if is_instance_valid(self):
		_transition_to_scene_if_exists(MAIN_MENU_SCENE_PATH)


func _transition_to_scene_if_exists(scene_path: String) -> void:
	if not ResourceLoader.exists(scene_path):
		print_debug("PauseOverlay: Scene '%s' is not yet present; skipping transition." % scene_path)
		return
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var err: Error = tree.change_scene_to_file(scene_path)
	if err != OK:
		push_error("PauseOverlay: Failed to transition to '%s' (error %d)." % [scene_path, err])


func _mark_input_handled() -> void:
	if is_inside_tree():
		var viewport: Viewport = get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


func _resolve_time_manager() -> Node:
	if _time_manager != null and is_instance_valid(_time_manager) and _time_manager.has_method("resume"):
		return _time_manager
	return _lookup_autoload("TimeManager", "resume")


func _resolve_save_manager() -> Node:
	if _save_manager != null and is_instance_valid(_save_manager) and _save_manager.has_method("flush_save"):
		return _save_manager
	return _lookup_autoload("SaveManager", "flush_save")


func _resolve_game_manager() -> Node:
	if _game_manager != null and is_instance_valid(_game_manager) and _game_manager.has_method("get_active_session"):
		return _game_manager
	return _lookup_autoload("GameManager", "get_active_session")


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
