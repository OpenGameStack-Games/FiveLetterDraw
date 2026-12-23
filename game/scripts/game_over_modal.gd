class_name GameOverModal
extends Control

## 1930s Game Over / Run Summary modal overlay for Five Letter Draw.
##
## Displays the monochrome mascot vignette, Full Bag Clear or Run Complete banner,
## structured 2x2 metrics grid (Final Score, Words Built, Best Single Word, Active
## Time), and mode-specific actions (Share Results + live UTC countdown in Daily
## Bag; Play Again in Free Play; Statistics and Main Menu in both modes). Supports
## both nested GameSession summary dictionaries and flat DailyManager records as
## well as dependency injection via `set_managers()` for headless unit tests.

const TimeManagerScript: GDScript = preload("res://autoloads/time_manager.gd")
const GameSessionScript: GDScript = preload("res://scripts/game_session.gd")

const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const STATS_SCENE_PATH: String = "res://scenes/statistics_screen.tscn"

const MODE_DAILY: String = "daily"
const MODE_FREE_PLAY: String = "free_play"
const DEFAULT_COUNTDOWN_INTERVAL: float = 1.0

const TITLE_RUN_COMPLETE: String = "RUN COMPLETE"
const TITLE_FULL_BAG_CLEAR: String = "FULL BAG CLEAR!"
const BONUS_CALLOUT_TEXT: String = "★ +100 Bonus"
const NO_BEST_WORD_TEXT: String = "---"
const SHARE_COPIED_TEXT: String = "Copied to clipboard!"
const SHARE_NATIVE_TEXT: String = "Results shared!"
const SHARE_UNAVAILABLE_TEXT: String = "Share unavailable"

signal play_again_requested()
signal statistics_requested()
signal main_menu_requested()
signal share_completed(result: Dictionary)
signal closed()

var _game_manager: Node = null
var _time_manager: Node = null
var _daily_manager: Node = null
var _share_manager: Node = null
var _stats_manager: Node = null

var _summary: Dictionary = {}
var _mode: String = MODE_FREE_PLAY
var _nodes_ready: bool = false

var _title_label: Label = null
var _bonus_callout_label: Label = null
var _mode_subtitle_label: Label = null
var _final_score_value: Label = null
var _words_built_value: Label = null
var _best_word_value: Label = null
var _active_time_value: Label = null
var _countdown_label: Label = null
var _share_status_label: Label = null
var _share_button: Button = null
var _play_again_button: Button = null
var _stats_button: Button = null
var _main_menu_button: Button = null
var _countdown_timer: Timer = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_initialized()
	if not _summary.is_empty():
		_apply_summary_to_ui()
	_update_countdown_timer_state()


func _exit_tree() -> void:
	if _countdown_timer != null and is_instance_valid(_countdown_timer):
		_countdown_timer.stop()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	# Consume cancel events while Game Over is visible so the dead board underneath
	# cannot react, unless a child overlay (such as StatisticsScreen) handled it first.
	if event.is_action_pressed("ui_cancel"):
		_mark_input_handled()


## Injects or clears manager dependencies for deterministic headless testing.
## Pass `null` for any parameter to fall back to dynamic `/root/` autoload lookup.
func set_managers(
	game_manager: Node,
	time_manager: Node,
	daily_manager: Node,
	share_manager: Node,
	stats_manager: Node = null
) -> void:
	_game_manager = game_manager
	_time_manager = time_manager
	_daily_manager = daily_manager
	_share_manager = share_manager
	_stats_manager = stats_manager
	var stats_screen: Node = get_node_or_null("StatisticsScreen")
	if stats_screen != null and stats_screen.has_method("set_managers"):
		stats_screen.call("set_managers", _stats_manager)


## Populates the modal from a GameSession summary or DailyManager record dictionary.
func setup(summary: Dictionary) -> void:
	_ensure_initialized()
	_summary = summary.duplicate(true)
	var raw_mode: String = str(_summary.get("mode", MODE_FREE_PLAY)).strip_edges().to_lower()
	_mode = MODE_DAILY if raw_mode == MODE_DAILY else MODE_FREE_PLAY
	_summary["mode"] = _mode
	_apply_summary_to_ui()
	_update_countdown_timer_state()


## Alias matching GameplayScreen's optional summary setter hook.
func set_summary(summary: Dictionary) -> void:
	setup(summary)


## Displays the modal overlay and starts the Daily countdown timer if applicable.
func open_modal() -> void:
	_ensure_initialized()
	visible = true
	if _mode == MODE_DAILY:
		refresh_countdown()
	_update_countdown_timer_state()
	print_debug("GameOverModal: Opened (mode='%s')." % _mode)


## Hides the modal overlay and stops the UTC countdown timer.
func close_modal() -> void:
	if _countdown_timer != null and is_instance_valid(_countdown_timer):
		_countdown_timer.stop()
	if not visible:
		return
	visible = false
	print_debug("GameOverModal: Closed.")
	closed.emit()


## Updates the Daily Bag UTC midnight countdown label from DailyManager.
func refresh_countdown() -> void:
	_ensure_initialized()
	if _countdown_label == null:
		return
	var countdown: String = "00:00:00"
	var daily_manager: Node = _resolve_daily_manager()
	if daily_manager != null and daily_manager.has_method("get_formatted_countdown_to_next_utc"):
		countdown = str(daily_manager.call("get_formatted_countdown_to_next_utc"))
	_countdown_label.text = "Next Daily Bag in %s" % countdown


func get_summary() -> Dictionary:
	return _summary.duplicate(true)


func get_mode() -> String:
	return _mode


func get_share_status_text() -> String:
	_ensure_initialized()
	if _share_status_label == null:
		return ""
	return _share_status_label.text


func get_countdown_text() -> String:
	_ensure_initialized()
	if _countdown_label == null:
		return ""
	return _countdown_label.text


func _ensure_initialized() -> void:
	if _nodes_ready:
		return
	_cache_nodes()
	_connect_controls()
	if _countdown_timer != null:
		_countdown_timer.wait_time = DEFAULT_COUNTDOWN_INTERVAL
		_countdown_timer.one_shot = false
	_nodes_ready = true


func _cache_nodes() -> void:
	var base: String = "SafeAreaLayout/CenterContainer/CardPanel/CardVBox"
	_title_label = get_node_or_null(base + "/HeaderVBox/TitleLabel") as Label
	_bonus_callout_label = get_node_or_null(base + "/HeaderVBox/BonusCalloutLabel") as Label
	_mode_subtitle_label = get_node_or_null(base + "/HeaderVBox/ModeSubtitleLabel") as Label

	_final_score_value = get_node_or_null(base + "/MetricsGrid/ScoreCard/ScoreVBox/FinalScoreValue") as Label
	_words_built_value = get_node_or_null(base + "/MetricsGrid/WordsCard/WordsVBox/WordsBuiltValue") as Label
	_best_word_value = get_node_or_null(base + "/MetricsGrid/BestWordCard/BestWordVBox/BestWordValue") as Label
	_active_time_value = get_node_or_null(base + "/MetricsGrid/TimeCard/TimeVBox/ActiveTimeValue") as Label

	_countdown_label = get_node_or_null(base + "/CountdownLabel") as Label
	_share_status_label = get_node_or_null(base + "/ShareStatusLabel") as Label
	_share_button = get_node_or_null(base + "/ShareButton") as Button
	_play_again_button = get_node_or_null(base + "/PlayAgainButton") as Button
	_stats_button = get_node_or_null(base + "/SecondaryButtonsRow/StatsButton") as Button
	_main_menu_button = get_node_or_null(base + "/SecondaryButtonsRow/MainMenuButton") as Button
	_countdown_timer = get_node_or_null("CountdownTimer") as Timer

	if _title_label == null:
		push_error("GameOverModal: Missing TitleLabel node.")
	if _final_score_value == null or _words_built_value == null or _best_word_value == null or _active_time_value == null:
		push_error("GameOverModal: Missing one or more summary metric labels.")
	if _share_button == null or _play_again_button == null:
		push_error("GameOverModal: Missing ShareButton or PlayAgainButton node.")
	if _stats_button == null or _main_menu_button == null:
		push_error("GameOverModal: Missing StatsButton or MainMenuButton node.")
	if _countdown_timer == null:
		push_warning("GameOverModal: Missing CountdownTimer node; live UTC countdown ticks will not run.")


func _connect_controls() -> void:
	if _share_button != null and not _share_button.pressed.is_connected(_on_share_button_pressed):
		_share_button.pressed.connect(_on_share_button_pressed)
	if _play_again_button != null and not _play_again_button.pressed.is_connected(_on_play_again_button_pressed):
		_play_again_button.pressed.connect(_on_play_again_button_pressed)
	if _stats_button != null and not _stats_button.pressed.is_connected(_on_stats_button_pressed):
		_stats_button.pressed.connect(_on_stats_button_pressed)
	if _main_menu_button != null and not _main_menu_button.pressed.is_connected(_on_main_menu_button_pressed):
		_main_menu_button.pressed.connect(_on_main_menu_button_pressed)
	if _countdown_timer != null and not _countdown_timer.timeout.is_connected(_on_countdown_timer_timeout):
		_countdown_timer.timeout.connect(_on_countdown_timer_timeout)


func _apply_summary_to_ui() -> void:
	var full_bag_cleared: bool = bool(_summary.get("full_bag_cleared", false))
	var score: int = maxi(0, _coerce_int(_summary.get("score", 0), 0))
	var words_built: int = _extract_words_built(_summary)
	var elapsed_seconds: int = maxi(0, _coerce_int(_summary.get("elapsed_seconds", 0), 0))
	var best_info: Dictionary = _extract_best_word(_summary)
	var best_word: String = best_info["word"] as String
	var best_word_score: int = int(best_info["score"])

	if _title_label != null:
		if full_bag_cleared:
			_title_label.text = TITLE_FULL_BAG_CLEAR
			_title_label.add_theme_color_override("font_color", ThemeConstants.COLOR_VALID_WORD)
		else:
			_title_label.text = TITLE_RUN_COMPLETE
			_title_label.add_theme_color_override("font_color", ThemeConstants.COLOR_FOREGROUND)

	if _bonus_callout_label != null:
		_bonus_callout_label.text = BONUS_CALLOUT_TEXT
		_bonus_callout_label.visible = full_bag_cleared

	if _mode_subtitle_label != null:
		if _mode == MODE_DAILY:
			var utc_date: String = str(_summary.get("utc_date", "")).strip_edges()
			if utc_date.is_empty():
				_mode_subtitle_label.text = "DAILY BAG"
			else:
				_mode_subtitle_label.text = "DAILY BAG • %s" % utc_date
		else:
			_mode_subtitle_label.text = "FREE PLAY"

	if _final_score_value != null:
		_final_score_value.text = "%d" % score
	if _words_built_value != null:
		_words_built_value.text = "%d/%d" % [words_built, GameSessionScript.FULL_BAG_CLEAR_WORDS]
	if _best_word_value != null:
		if words_built > 0 and not best_word.is_empty():
			_best_word_value.text = "%s (+%d)" % [best_word, best_word_score]
		else:
			_best_word_value.text = NO_BEST_WORD_TEXT
	if _active_time_value != null:
		_active_time_value.text = TimeManagerScript.format_time(elapsed_seconds)

	var is_daily: bool = _mode == MODE_DAILY
	if _share_button != null:
		_share_button.visible = is_daily
	if _share_status_label != null:
		_share_status_label.text = ""
		_share_status_label.modulate.a = 0.0
		_share_status_label.visible = is_daily
	if _countdown_label != null:
		_countdown_label.visible = is_daily
		if is_daily:
			refresh_countdown()
	if _play_again_button != null:
		_play_again_button.visible = not is_daily


func _update_countdown_timer_state() -> void:
	if _countdown_timer == null or not is_instance_valid(_countdown_timer):
		return
	if visible and _mode == MODE_DAILY and is_inside_tree():
		if _countdown_timer.is_stopped():
			_countdown_timer.start()
	else:
		_countdown_timer.stop()


func _on_countdown_timer_timeout() -> void:
	if visible and _mode == MODE_DAILY:
		refresh_countdown()


func _on_share_button_pressed() -> void:
	var share_manager: Node = _resolve_share_manager()
	if share_manager == null:
		push_warning("GameOverModal: ShareManager unavailable; cannot share Daily Bag results.")
		_set_share_status(SHARE_UNAVAILABLE_TEXT, ThemeConstants.COLOR_INVALID_ERROR)
		return

	var raw_result: Variant = share_manager.call("share_daily_results", _summary)
	var result: Dictionary = raw_result as Dictionary if raw_result is Dictionary else {}
	var clipboard_copied: bool = bool(result.get("clipboard_copied", false))
	var native_triggered: bool = bool(result.get("native_triggered", false))

	if clipboard_copied:
		_set_share_status(SHARE_COPIED_TEXT, ThemeConstants.COLOR_VALID_WORD)
	elif native_triggered:
		_set_share_status(SHARE_NATIVE_TEXT, ThemeConstants.COLOR_VALID_WORD)
	else:
		_set_share_status(SHARE_UNAVAILABLE_TEXT, ThemeConstants.COLOR_INVALID_ERROR)

	share_completed.emit(result.duplicate(true))


func _set_share_status(message: String, color: Color) -> void:
	if _share_status_label == null:
		return
	_share_status_label.text = message
	_share_status_label.add_theme_color_override("font_color", color)
	_share_status_label.visible = true
	_share_status_label.modulate.a = 1.0


func _on_play_again_button_pressed() -> void:
	var game_manager: Node = _resolve_game_manager()
	var time_manager: Node = _resolve_time_manager()
	var seed_value: int = _generate_positive_seed()

	if game_manager != null and game_manager.has_method("start_free_play_run"):
		game_manager.call("start_free_play_run", seed_value)
	else:
		push_error("GameOverModal: GameManager unavailable; cannot start a new Free Play run.")

	if time_manager != null and time_manager.has_method("start"):
		time_manager.call("start", 0)

	close_modal()
	print_debug("GameOverModal: Play Again requested (seed=%d)." % seed_value)
	play_again_requested.emit()


func _on_stats_button_pressed() -> void:
	statistics_requested.emit()
	_open_overlay_if_exists(STATS_SCENE_PATH, "StatisticsScreen")


func _on_main_menu_button_pressed() -> void:
	if _countdown_timer != null and is_instance_valid(_countdown_timer):
		_countdown_timer.stop()
	print_debug("GameOverModal: Returning to Main Menu from run summary.")
	main_menu_requested.emit()
	if is_instance_valid(self):
		_transition_to_scene_if_exists(MAIN_MENU_SCENE_PATH)


func _open_overlay_if_exists(scene_path: String, overlay_name: String) -> void:
	if not ResourceLoader.exists(scene_path):
		print_debug("GameOverModal: Overlay scene '%s' is not yet present; skipping open." % scene_path)
		return
	var target: Node = get_node_or_null(overlay_name)
	if target != null:
		move_child(target, get_child_count() - 1)
	else:
		var packed: PackedScene = load(scene_path) as PackedScene
		if packed == null:
			push_error("GameOverModal: Failed to load overlay scene '%s'." % scene_path)
			return
		target = packed.instantiate()
		if target == null:
			push_error("GameOverModal: Failed to instantiate overlay scene '%s'." % scene_path)
			return
		target.name = overlay_name
		add_child(target)

	if overlay_name == "StatisticsScreen" and target.has_method("set_managers"):
		target.call("set_managers", _stats_manager)

	if target.has_method("open_modal"):
		if overlay_name == "StatisticsScreen":
			target.call("open_modal", _mode)
		else:
			target.call("open_modal")
	elif target is CanvasItem:
		(target as CanvasItem).visible = true


func _transition_to_scene_if_exists(scene_path: String) -> void:
	if not ResourceLoader.exists(scene_path):
		print_debug("GameOverModal: Scene '%s' is not yet present; skipping transition." % scene_path)
		return
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var err: Error = tree.change_scene_to_file(scene_path)
	if err != OK:
		push_error("GameOverModal: Failed to transition to '%s' (error %d)." % [scene_path, err])


func _mark_input_handled() -> void:
	if is_inside_tree():
		var viewport: Viewport = get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


func _generate_positive_seed() -> int:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var seed_value: int = rng.randi()
	if seed_value <= 0:
		seed_value = maxi(1, int(Time.get_ticks_usec()) & 0x7FFFFFFF)
	return seed_value


func _resolve_game_manager() -> Node:
	if _game_manager != null and is_instance_valid(_game_manager) and _game_manager.has_method("start_free_play_run"):
		return _game_manager
	return _lookup_autoload("GameManager", "start_free_play_run")


func _resolve_time_manager() -> Node:
	if _time_manager != null and is_instance_valid(_time_manager) and _time_manager.has_method("start"):
		return _time_manager
	return _lookup_autoload("TimeManager", "start")


func _resolve_daily_manager() -> Node:
	if _daily_manager != null and is_instance_valid(_daily_manager) and _daily_manager.has_method("get_formatted_countdown_to_next_utc"):
		return _daily_manager
	return _lookup_autoload("DailyManager", "get_formatted_countdown_to_next_utc")


func _resolve_share_manager() -> Node:
	if _share_manager != null and is_instance_valid(_share_manager) and _share_manager.has_method("share_daily_results"):
		return _share_manager
	return _lookup_autoload("ShareManager", "share_daily_results")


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


static func _extract_words_built(summary: Dictionary) -> int:
	if summary.has("words_built"):
		return maxi(0, _coerce_int(summary.get("words_built", 0), 0))
	var history_variant: Variant = summary.get("word_history", null)
	if history_variant is Array:
		return (history_variant as Array).size()
	return 0


static func _extract_best_word(summary: Dictionary) -> Dictionary:
	var best_word: String = ""
	var best_word_score: int = 0

	var raw_best: Variant = summary.get("best_word", "")
	if raw_best is Dictionary:
		var best_dict: Dictionary = raw_best as Dictionary
		best_word = str(best_dict.get("word", "")).strip_edges().to_upper()
		best_word_score = maxi(0, _coerce_int(best_dict.get("score", 0), 0))
	elif typeof(raw_best) == TYPE_STRING:
		best_word = (raw_best as String).strip_edges().to_upper()
		best_word_score = maxi(0, _coerce_int(summary.get("best_word_score", 0), 0))

	if best_word.is_empty():
		best_word_score = 0

	return {
		"word": best_word,
		"score": best_word_score,
	}


static func _coerce_int(value: Variant, default_value: int = 0) -> int:
	var value_type: int = typeof(value)
	if value_type == TYPE_INT:
		return value as int
	if value_type == TYPE_FLOAT:
		var float_value: float = value as float
		if is_finite(float_value):
			return int(float_value)
		return default_value
	if value_type == TYPE_STRING:
		var text: String = (value as String).strip_edges()
		if text.is_valid_int():
			return text.to_int()
	return default_value
