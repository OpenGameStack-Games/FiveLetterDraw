class_name MainMenu
extends Control

## 1930s portrait Main Menu screen controller for Five Letter Draw.
##
## Displays the static mascot centerpiece, title branding, dynamic Daily Bag
## and Free Play mode buttons (with resume detection and live UTC midnight
## countdown), a crisp 2px white separator, and secondary utility buttons.
## Supports explicit dependency injection via `set_managers()` alongside dynamic
## `/root/` autoload lookup so headless unit tests run without global singletons.

const GAMEPLAY_SCENE_PATH: String = "res://scenes/gameplay_screen.tscn"
const STATS_SCENE_PATH: String = "res://scenes/statistics_screen.tscn"
const HOW_TO_PLAY_SCENE_PATH: String = "res://scenes/how_to_play_modal.tscn"
const CREDITS_SCENE_PATH: String = "res://scenes/credits_modal.tscn"

const GameplayScreenScript: GDScript = preload("res://scripts/gameplay_screen.gd")

const MODE_DAILY: String = "daily"
const MODE_FREE_PLAY: String = "free_play"
const DEFAULT_COUNTDOWN_INTERVAL: float = 1.0

signal daily_requested(is_completed_review: bool)
signal free_play_requested()
signal statistics_requested()
signal how_to_play_requested()
signal credits_requested()

var _daily_manager: Node = null
var _save_manager: Node = null
var _game_manager: Node = null
var _time_manager: Node = null

var _daily_button: Button = null
var _free_play_button: Button = null
var _stats_button: Button = null
var _how_to_play_button: Button = null
var _credits_button: Button = null
var _countdown_timer: Timer = null
var _nodes_ready: bool = false


func _ready() -> void:
	_cache_nodes()
	_connect_controls()
	_nodes_ready = true

	if _countdown_timer != null:
		_countdown_timer.wait_time = DEFAULT_COUNTDOWN_INTERVAL
		_countdown_timer.one_shot = false
		if is_inside_tree():
			_countdown_timer.start()

	refresh_menu_state()


func _exit_tree() -> void:
	if _countdown_timer != null and is_instance_valid(_countdown_timer):
		_countdown_timer.stop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and _nodes_ready:
		refresh_menu_state()


## Injects or clears manager dependencies for deterministic headless testing.
## Pass `null` for any parameter to fall back to dynamic `/root/` autoload lookup.
func set_managers(
	daily_manager: Node,
	save_manager: Node,
	game_manager: Node,
	time_manager: Node
) -> void:
	_daily_manager = daily_manager
	_save_manager = save_manager
	_game_manager = game_manager
	_time_manager = time_manager


## Purges stale Daily Bag saves after UTC rollover and refreshes primary mode button labels.
func refresh_menu_state() -> void:
	if not _nodes_ready:
		_cache_nodes()

	var daily_manager: Node = _resolve_daily_manager()
	var save_manager: Node = _resolve_save_manager()

	if daily_manager != null and daily_manager.has_method("purge_stale_daily_save"):
		daily_manager.call("purge_stale_daily_save")

	if _daily_button != null:
		var is_completed: bool = false
		if daily_manager != null and daily_manager.has_method("is_daily_completed"):
			is_completed = bool(daily_manager.call("is_daily_completed"))

		if is_completed:
			var countdown: String = "00:00:00"
			if daily_manager != null and daily_manager.has_method("get_formatted_countdown_to_next_utc"):
				countdown = str(daily_manager.call("get_formatted_countdown_to_next_utc"))
			_daily_button.text = "Daily Bag - Completed\n[Next in: %s]" % countdown
		else:
			var utc_date: String = ""
			if daily_manager != null and daily_manager.has_method("get_current_utc_date_string"):
				utc_date = str(daily_manager.call("get_current_utc_date_string"))
			var has_daily_save: bool = false
			if save_manager != null and save_manager.has_method("has_save"):
				has_daily_save = bool(save_manager.call("has_save", MODE_DAILY))
			if has_daily_save:
				_daily_button.text = "Resume Daily Bag\n[%s]" % utc_date
			else:
				_daily_button.text = "Daily Bag\n[%s]" % utc_date

	if _free_play_button != null:
		var has_free_play_save: bool = false
		if save_manager != null and save_manager.has_method("has_save"):
			has_free_play_save = bool(save_manager.call("has_save", MODE_FREE_PLAY))
		if has_free_play_save:
			_free_play_button.text = "Resume Free Play"
		else:
			_free_play_button.text = "Free Play"


func _cache_nodes() -> void:
	_daily_button = get_node_or_null("SafeAreaLayout/ContentVBox/DailyButton") as Button
	_free_play_button = get_node_or_null("SafeAreaLayout/ContentVBox/FreePlayButton") as Button
	_stats_button = get_node_or_null("SafeAreaLayout/ContentVBox/StatsButton") as Button
	_how_to_play_button = get_node_or_null("SafeAreaLayout/ContentVBox/HowToPlayButton") as Button
	_credits_button = get_node_or_null("SafeAreaLayout/ContentVBox/CreditsButton") as Button
	_countdown_timer = get_node_or_null("CountdownTimer") as Timer

	if _daily_button == null:
		push_error("MainMenu: Missing DailyButton node.")
	if _free_play_button == null:
		push_error("MainMenu: Missing FreePlayButton node.")
	if _stats_button == null:
		push_error("MainMenu: Missing StatsButton node.")
	if _how_to_play_button == null:
		push_error("MainMenu: Missing HowToPlayButton node.")
	if _credits_button == null:
		push_error("MainMenu: Missing CreditsButton node.")
	if _countdown_timer == null:
		push_warning("MainMenu: Missing CountdownTimer node; live UTC countdown ticks will not run.")


func _connect_controls() -> void:
	if _daily_button != null and not _daily_button.pressed.is_connected(_on_daily_button_pressed):
		_daily_button.pressed.connect(_on_daily_button_pressed)
	if _free_play_button != null and not _free_play_button.pressed.is_connected(_on_free_play_button_pressed):
		_free_play_button.pressed.connect(_on_free_play_button_pressed)
	if _stats_button != null and not _stats_button.pressed.is_connected(_on_stats_button_pressed):
		_stats_button.pressed.connect(_on_stats_button_pressed)
	if _how_to_play_button != null and not _how_to_play_button.pressed.is_connected(_on_how_to_play_button_pressed):
		_how_to_play_button.pressed.connect(_on_how_to_play_button_pressed)
	if _credits_button != null and not _credits_button.pressed.is_connected(_on_credits_button_pressed):
		_credits_button.pressed.connect(_on_credits_button_pressed)
	if _countdown_timer != null and not _countdown_timer.timeout.is_connected(_on_countdown_timer_timeout):
		_countdown_timer.timeout.connect(_on_countdown_timer_timeout)


func _on_countdown_timer_timeout() -> void:
	refresh_menu_state()


func _on_daily_button_pressed() -> void:
	var daily_manager: Node = _resolve_daily_manager()
	var save_manager: Node = _resolve_save_manager()
	var game_manager: Node = _resolve_game_manager()
	var time_manager: Node = _resolve_time_manager()

	if daily_manager != null and daily_manager.has_method("purge_stale_daily_save"):
		daily_manager.call("purge_stale_daily_save")

	var is_completed: bool = false
	if daily_manager != null and daily_manager.has_method("is_daily_completed"):
		is_completed = bool(daily_manager.call("is_daily_completed"))

	if is_completed:
		if time_manager != null and time_manager.has_method("reset"):
			time_manager.call("reset")
		print_debug("MainMenu: Opening completed Daily Bag summary review.")
		daily_requested.emit(true)
		if is_inside_tree() and ResourceLoader.exists(GAMEPLAY_SCENE_PATH):
			var utc_date: String = ""
			if daily_manager != null and daily_manager.has_method("get_current_utc_date_string"):
				utc_date = str(daily_manager.call("get_current_utc_date_string")).strip_edges()
			var review_summary: Dictionary = {}
			if daily_manager != null and daily_manager.has_method("get_daily_record"):
				var raw_record: Variant = daily_manager.call("get_daily_record", utc_date)
				if raw_record is Dictionary:
					review_summary = (raw_record as Dictionary).duplicate(true)
			review_summary["mode"] = MODE_DAILY
			if not utc_date.is_empty():
				review_summary["utc_date"] = utc_date
			GameplayScreenScript.request_completed_daily_review(review_summary)
			_transition_to_scene_if_exists(GAMEPLAY_SCENE_PATH)
		return

	GameplayScreenScript.clear_pending_completed_daily_review()

	var has_daily_save: bool = false
	if save_manager != null and save_manager.has_method("has_save"):
		has_daily_save = bool(save_manager.call("has_save", MODE_DAILY))

	if has_daily_save:
		var raw_data: Variant = save_manager.call("load_session", MODE_DAILY)
		var save_data: Dictionary = raw_data as Dictionary if raw_data is Dictionary else {}
		var restored: bool = false
		if not save_data.is_empty() and game_manager != null and game_manager.has_method("restore_session"):
			restored = bool(game_manager.call("restore_session", save_data))

		if restored:
			var elapsed: int = maxi(0, int(save_data.get("elapsed_seconds", 0)))
			if time_manager != null and time_manager.has_method("start"):
				time_manager.call("start", elapsed)
			print_debug("MainMenu: Resumed Daily Bag session (elapsed=%ds)." % elapsed)
		else:
			push_warning("MainMenu: Daily Bag save failed validation; starting a fresh seeded daily run.")
			_start_fresh_daily_run(daily_manager, game_manager, time_manager)
	else:
		_start_fresh_daily_run(daily_manager, game_manager, time_manager)

	daily_requested.emit(false)
	_transition_to_scene_if_exists(GAMEPLAY_SCENE_PATH)


func _on_free_play_button_pressed() -> void:
	GameplayScreenScript.clear_pending_completed_daily_review()
	var save_manager: Node = _resolve_save_manager()
	var game_manager: Node = _resolve_game_manager()
	var time_manager: Node = _resolve_time_manager()

	var has_free_play_save: bool = false
	if save_manager != null and save_manager.has_method("has_save"):
		has_free_play_save = bool(save_manager.call("has_save", MODE_FREE_PLAY))

	if has_free_play_save:
		var raw_data: Variant = save_manager.call("load_session", MODE_FREE_PLAY)
		var save_data: Dictionary = raw_data as Dictionary if raw_data is Dictionary else {}
		var restored: bool = false
		if not save_data.is_empty() and game_manager != null and game_manager.has_method("restore_session"):
			restored = bool(game_manager.call("restore_session", save_data))

		if restored:
			var elapsed: int = maxi(0, int(save_data.get("elapsed_seconds", 0)))
			if time_manager != null and time_manager.has_method("start"):
				time_manager.call("start", elapsed)
			print_debug("MainMenu: Resumed Free Play session (elapsed=%ds)." % elapsed)
		else:
			push_warning("MainMenu: Free Play save failed validation; starting a fresh Free Play run.")
			_start_fresh_free_play_run(game_manager, time_manager)
	else:
		_start_fresh_free_play_run(game_manager, time_manager)

	free_play_requested.emit()
	_transition_to_scene_if_exists(GAMEPLAY_SCENE_PATH)


func _on_stats_button_pressed() -> void:
	print_debug("MainMenu: Statistics requested.")
	statistics_requested.emit()
	_open_overlay_if_exists(STATS_SCENE_PATH, "StatisticsScreen")


func _on_how_to_play_button_pressed() -> void:
	print_debug("MainMenu: How to Play requested.")
	how_to_play_requested.emit()
	_open_overlay_if_exists(HOW_TO_PLAY_SCENE_PATH, "HowToPlayModal")


func _on_credits_button_pressed() -> void:
	print_debug("MainMenu: Credits requested.")
	credits_requested.emit()
	_open_overlay_if_exists(CREDITS_SCENE_PATH, "CreditsModal")


func _start_fresh_daily_run(daily_manager: Node, game_manager: Node, time_manager: Node) -> void:
	if daily_manager == null:
		push_error("MainMenu: DailyManager unavailable; cannot start Daily Bag run.")
		return

	var utc_date: String = str(daily_manager.call("get_current_utc_date_string"))
	var seed_value: int = int(daily_manager.call("get_date_seed", utc_date))
	if game_manager != null and game_manager.has_method("start_daily_run"):
		game_manager.call("start_daily_run", seed_value, utc_date)
	else:
		push_error("MainMenu: GameManager unavailable; cannot start Daily Bag run.")
		return

	if time_manager != null and time_manager.has_method("start"):
		time_manager.call("start", 0)
	print_debug("MainMenu: Started fresh Daily Bag run (date='%s', seed=%d)." % [utc_date, seed_value])


func _start_fresh_free_play_run(game_manager: Node, time_manager: Node) -> void:
	var seed_value: int = _generate_positive_seed()
	if game_manager != null and game_manager.has_method("start_free_play_run"):
		game_manager.call("start_free_play_run", seed_value)
	else:
		push_error("MainMenu: GameManager unavailable; cannot start Free Play run.")
		return

	if time_manager != null and time_manager.has_method("start"):
		time_manager.call("start", 0)
	print_debug("MainMenu: Started fresh Free Play run (seed=%d)." % seed_value)


func _generate_positive_seed() -> int:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var seed_value: int = rng.randi()
	if seed_value <= 0:
		seed_value = maxi(1, int(Time.get_ticks_usec()) & 0x7FFFFFFF)
	return seed_value


func _transition_to_scene_if_exists(scene_path: String) -> void:
	if not ResourceLoader.exists(scene_path):
		print_debug("MainMenu: Scene '%s' is not yet present; skipping transition." % scene_path)
		return
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var err: Error = tree.change_scene_to_file(scene_path)
	if err != OK:
		push_error("MainMenu: Failed to transition to '%s' (error %d)." % [scene_path, err])


func _open_overlay_if_exists(scene_path: String, overlay_name: String) -> void:
	if not ResourceLoader.exists(scene_path):
		print_debug("MainMenu: Overlay scene '%s' is not yet present; skipping open." % scene_path)
		return
	_close_other_menu_modals(overlay_name)
	var existing: Node = get_node_or_null(overlay_name)
	if existing != null:
		move_child(existing, get_child_count() - 1)
		if existing.has_method("open_modal"):
			existing.call("open_modal")
		elif existing is CanvasItem:
			(existing as CanvasItem).visible = true
		return
	var packed: PackedScene = load(scene_path) as PackedScene
	if packed == null:
		push_error("MainMenu: Failed to load overlay scene '%s'." % scene_path)
		return
	var instance: Node = packed.instantiate()
	if instance == null:
		push_error("MainMenu: Failed to instantiate overlay scene '%s'." % scene_path)
		return
	instance.name = overlay_name
	add_child(instance)
	if instance.has_method("open_modal"):
		instance.call("open_modal")
	elif instance is CanvasItem:
		(instance as CanvasItem).visible = true


func _close_other_menu_modals(active_name: String) -> void:
	for modal_name: String in ["HowToPlayModal", "CreditsModal", "StatisticsScreen"]:
		if modal_name == active_name:
			continue
		var sibling: Node = get_node_or_null(modal_name)
		if sibling == null:
			continue
		if sibling.has_method("close_modal"):
			sibling.call("close_modal")
		elif sibling is CanvasItem:
			(sibling as CanvasItem).visible = false


func _resolve_daily_manager() -> Node:
	if _daily_manager != null and is_instance_valid(_daily_manager) and _daily_manager.has_method("is_daily_completed"):
		return _daily_manager
	return _lookup_autoload("DailyManager", "is_daily_completed")


func _resolve_save_manager() -> Node:
	if _save_manager != null and is_instance_valid(_save_manager) and _save_manager.has_method("has_save"):
		return _save_manager
	return _lookup_autoload("SaveManager", "has_save")


func _resolve_game_manager() -> Node:
	if _game_manager != null and is_instance_valid(_game_manager) and _game_manager.has_method("start_daily_run"):
		return _game_manager
	return _lookup_autoload("GameManager", "start_daily_run")


func _resolve_time_manager() -> Node:
	if _time_manager != null and is_instance_valid(_time_manager) and _time_manager.has_method("start"):
		return _time_manager
	return _lookup_autoload("TimeManager", "start")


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
