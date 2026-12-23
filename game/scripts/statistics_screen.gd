class_name StatisticsScreen
extends Control

## Full-screen opaque 1930s Statistics screen controller for Five Letter Draw.
##
## Conceals underlying MainMenu, GameplayScreen, or GameOverModal views under a
## 100% opaque `#121212` backdrop and displays segregated Daily Bag and Free Play
## lifetime metrics inside a monochrome TabContainer bound to StatsManager.
## Supports explicit dependency injection via `set_managers()` alongside an
## ancestor-aware dynamic `/root/StatsManager` lookup so nested overlays work
## cleanly during headless SceneTree._init() unit tests.

const MODE_DAILY: String = "daily"
const MODE_FREE_PLAY: String = "free_play"

const TAB_DAILY_INDEX: int = 0
const TAB_FREE_PLAY_INDEX: int = 1
const TAB_DAILY_TITLE: String = "Daily Bag"
const TAB_FREE_PLAY_TITLE: String = "Free Play"

const NO_BEST_WORD_TEXT: String = "---"

signal closed()

var _stats_manager: Node = null
var _connected_stats_manager: Node = null
var _active_mode: String = MODE_DAILY
var _nodes_ready: bool = false

var _close_button: Button = null
var _bottom_close_button: Button = null
var _mode_tabs: TabContainer = null
var _mode_labels: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_initialized()
	_connect_stats_manager()
	refresh_stats()


func _exit_tree() -> void:
	_disconnect_stats_manager()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible:
		close_modal()
		_mark_input_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close_modal()
		_mark_input_handled()


## Injects or clears the StatsManager dependency for deterministic headless tests.
## Pass `null` to fall back to ancestor-aware dynamic `/root/StatsManager` lookup.
func set_managers(stats_manager: Node) -> void:
	_disconnect_stats_manager()
	_stats_manager = stats_manager
	if _nodes_ready:
		_connect_stats_manager()
		refresh_stats()


## Switches the active TabContainer tab to `"daily"` or `"free_play"` and refreshes metrics.
func select_mode(mode: String) -> void:
	_ensure_initialized()
	var normalized_mode: String = _normalize_mode(mode)
	_active_mode = normalized_mode
	var target_tab: int = TAB_FREE_PLAY_INDEX if normalized_mode == MODE_FREE_PLAY else TAB_DAILY_INDEX
	_apply_active_tab(target_tab)
	refresh_stats()


## Reveals the Statistics screen, optionally switching to `initial_mode` first.
func open_modal(initial_mode: String = "") -> void:
	_ensure_initialized()
	var trimmed_mode: String = initial_mode.strip_edges().to_lower()
	if not trimmed_mode.is_empty():
		_active_mode = _normalize_mode(trimmed_mode)
		var target_tab: int = TAB_FREE_PLAY_INDEX if _active_mode == MODE_FREE_PLAY else TAB_DAILY_INDEX
		_apply_active_tab(target_tab)
	_connect_stats_manager()
	refresh_stats()
	visible = true
	print_debug("StatisticsScreen: Opened (mode='%s')." % _active_mode)


## Hides the Statistics screen and emits `closed` when transitioning from visible.
func close_modal() -> void:
	if not visible:
		return
	visible = false
	print_debug("StatisticsScreen: Closed.")
	closed.emit()


## Returns the currently active mode tab key (`"daily"` or `"free_play"`).
func get_active_mode() -> String:
	return _active_mode


## Reloads both Daily Bag and Free Play metric cards from the resolved StatsManager.
func refresh_stats() -> void:
	_ensure_initialized()
	var stats_manager: Node = _resolve_stats_manager()
	_apply_mode_stats(MODE_DAILY, _fetch_mode_stats(stats_manager, MODE_DAILY))
	_apply_mode_stats(MODE_FREE_PLAY, _fetch_mode_stats(stats_manager, MODE_FREE_PLAY))


func _ensure_initialized() -> void:
	if _nodes_ready:
		return
	_cache_nodes()
	_configure_tabs()
	_connect_controls()
	_nodes_ready = true


func _cache_nodes() -> void:
	var base: String = "SafeAreaLayout/ContentVBox"
	_close_button = get_node_or_null(base + "/HeaderRow/CloseButton") as Button
	_bottom_close_button = get_node_or_null(base + "/BottomCloseButton") as Button
	_mode_tabs = get_node_or_null(base + "/ModeTabs") as TabContainer

	_mode_labels = {
		MODE_DAILY: _cache_mode_metric_labels(base + "/ModeTabs/DailyBagTab/TabVBox/MetricsGrid"),
		MODE_FREE_PLAY: _cache_mode_metric_labels(base + "/ModeTabs/FreePlayTab/TabVBox/MetricsGrid"),
	}

	if _close_button == null:
		push_error("StatisticsScreen: Missing HeaderRow/CloseButton node.")
	if _mode_tabs == null:
		push_error("StatisticsScreen: Missing ModeTabs TabContainer node.")


func _cache_mode_metric_labels(grid_path: String) -> Dictionary:
	var labels: Dictionary = {
		"games_played": get_node_or_null(grid_path + "/GamesPlayedCard/GamesPlayedVBox/GamesPlayedValue") as Label,
		"best_score": get_node_or_null(grid_path + "/BestScoreCard/BestScoreVBox/BestScoreValue") as Label,
		"average_score": get_node_or_null(grid_path + "/AverageScoreCard/AverageScoreVBox/AverageScoreValue") as Label,
		"best_word": get_node_or_null(grid_path + "/BestWordCard/BestWordVBox/BestWordValue") as Label,
		"total_words_built": get_node_or_null(grid_path + "/TotalWordsCard/TotalWordsVBox/TotalWordsValue") as Label,
		"full_bag_clears": get_node_or_null(grid_path + "/FullBagClearsCard/FullBagClearsVBox/FullBagClearsValue") as Label,
	}
	for key: String in labels.keys():
		if labels[key] == null:
			push_error("StatisticsScreen: Missing metric label '%s' under '%s'." % [key, grid_path])
	return labels


func _configure_tabs() -> void:
	if _mode_tabs == null:
		return
	if _mode_tabs.get_tab_count() >= 2:
		_mode_tabs.set_tab_title(TAB_DAILY_INDEX, TAB_DAILY_TITLE)
		_mode_tabs.set_tab_title(TAB_FREE_PLAY_INDEX, TAB_FREE_PLAY_TITLE)
	var target_tab: int = TAB_FREE_PLAY_INDEX if _active_mode == MODE_FREE_PLAY else TAB_DAILY_INDEX
	_apply_active_tab(target_tab)


func _apply_active_tab(target_tab: int) -> void:
	if _mode_tabs == null:
		return
	if _mode_tabs.current_tab != target_tab:
		_mode_tabs.current_tab = target_tab
	# In headless SceneTree._init() tests where is_inside_tree() is false,
	# Godot defers TabContainer.current_tab updates until NOTIFICATION_ENTER_TREE.
	if not _mode_tabs.is_inside_tree():
		for i: int in range(_mode_tabs.get_tab_count()):
			var tab_control: CanvasItem = _mode_tabs.get_tab_control(i)
			if tab_control != null:
				tab_control.visible = (i == target_tab)


func _connect_controls() -> void:
	if _close_button != null and not _close_button.pressed.is_connected(_on_close_button_pressed):
		_close_button.pressed.connect(_on_close_button_pressed)
	if _bottom_close_button != null and not _bottom_close_button.pressed.is_connected(_on_close_button_pressed):
		_bottom_close_button.pressed.connect(_on_close_button_pressed)
	if _mode_tabs != null and not _mode_tabs.tab_changed.is_connected(_on_tab_changed):
		_mode_tabs.tab_changed.connect(_on_tab_changed)


func _connect_stats_manager() -> void:
	var stats_manager: Node = _resolve_stats_manager()
	if stats_manager == _connected_stats_manager:
		return
	_disconnect_stats_manager()
	if stats_manager == null:
		return
	if stats_manager.has_signal("stats_updated") and not stats_manager.is_connected("stats_updated", _on_stats_updated):
		stats_manager.connect("stats_updated", _on_stats_updated)
		_connected_stats_manager = stats_manager


func _disconnect_stats_manager() -> void:
	if _connected_stats_manager != null and is_instance_valid(_connected_stats_manager):
		if _connected_stats_manager.has_signal("stats_updated") and _connected_stats_manager.is_connected("stats_updated", _on_stats_updated):
			_connected_stats_manager.disconnect("stats_updated", _on_stats_updated)
	_connected_stats_manager = null


func _on_close_button_pressed() -> void:
	close_modal()


func _on_tab_changed(tab_index: int) -> void:
	_active_mode = MODE_FREE_PLAY if tab_index == TAB_FREE_PLAY_INDEX else MODE_DAILY
	refresh_stats()


func _on_stats_updated(mode: String, mode_stats: Dictionary) -> void:
	var normalized_mode: String = mode.strip_edges().to_lower()
	if normalized_mode == MODE_DAILY or normalized_mode == MODE_FREE_PLAY:
		if not mode_stats.is_empty():
			_apply_mode_stats(normalized_mode, mode_stats)
			return
	refresh_stats()


func _fetch_mode_stats(stats_manager: Node, mode: String) -> Dictionary:
	if stats_manager == null or not stats_manager.has_method("get_mode_stats"):
		return {}
	var raw_stats: Variant = stats_manager.call("get_mode_stats", mode)
	if raw_stats is Dictionary:
		return raw_stats as Dictionary
	return {}


func _apply_mode_stats(mode: String, stats: Dictionary) -> void:
	var label_map: Dictionary = _mode_labels.get(mode, {}) as Dictionary
	if label_map.is_empty():
		return

	var games_played: int = maxi(0, _coerce_int(stats.get("games_played", 0), 0))
	var best_score: int = maxi(0, _coerce_int(stats.get("best_score", 0), 0))
	var average_score: int = 0
	if games_played > 0:
		average_score = maxi(0, _coerce_int(stats.get("average_score", 0), 0))
	var total_words_built: int = maxi(0, _coerce_int(stats.get("total_words_built", 0), 0))
	var full_bag_clears: int = maxi(0, _coerce_int(stats.get("full_bag_clears", 0), 0))

	var best_word: String = str(stats.get("best_word", "")).strip_edges().to_upper()
	var best_word_score: int = maxi(0, _coerce_int(stats.get("best_word_score", 0), 0))
	var best_word_text: String = NO_BEST_WORD_TEXT
	if not best_word.is_empty() and best_word_score > 0:
		best_word_text = "%s (+%d)" % [best_word, best_word_score]

	_set_label_text(label_map.get("games_played") as Label, "%d" % games_played)
	_set_label_text(label_map.get("best_score") as Label, "%d" % best_score)
	_set_label_text(label_map.get("average_score") as Label, "%d" % average_score)
	_set_label_text(label_map.get("best_word") as Label, best_word_text)
	_set_label_text(label_map.get("total_words_built") as Label, "%d" % total_words_built)
	_set_label_text(label_map.get("full_bag_clears") as Label, "%d" % full_bag_clears)


func _set_label_text(label: Label, value_text: String) -> void:
	if label != null:
		label.text = value_text


func _mark_input_handled() -> void:
	if is_inside_tree():
		var viewport: Viewport = get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


func _resolve_stats_manager() -> Node:
	if _stats_manager != null and is_instance_valid(_stats_manager) and _stats_manager.has_method("get_mode_stats"):
		return _stats_manager
	return _lookup_autoload("StatsManager", "get_mode_stats")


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
	# is_inside_tree() is false. Walk ancestors up to the unparented root Window
	# so nested overlays (GameplayScreen -> GameOverModal -> StatisticsScreen) resolve siblings.
	var ancestor: Node = get_parent()
	while ancestor != null:
		if ancestor is Window and ancestor.get_parent() == null:
			var sibling: Node = ancestor.get_node_or_null(node_name)
			if sibling != null and sibling.has_method(required_method):
				return sibling
			break
		ancestor = ancestor.get_parent()

	return null


static func _normalize_mode(mode: String) -> String:
	var cleaned: String = mode.strip_edges().to_lower()
	return MODE_FREE_PLAY if cleaned == MODE_FREE_PLAY else MODE_DAILY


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
