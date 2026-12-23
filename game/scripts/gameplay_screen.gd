class_name GameplayScreen
extends Control

## 1930s portrait Gameplay Screen controller for Five Letter Draw.
##
## Binds the top header, score/bag HUD bar, persistent zero-jitter ToastOverlay,
## 5-slot WordStage, 3x4 TileRack, tactical Swap/Discard/Shuffle/Finish controls,
## keyboard shortcuts, and inline FinishConfirmModal to the active GameSession.
## Supports test dependency injection via `set_managers()` alongside dynamic
## `/root/` autoload lookup so headless tests run without global singletons.

const GameSessionScript: GDScript = preload("res://scripts/game_session.gd")

const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const STATS_SCENE_PATH: String = "res://scenes/statistics_screen.tscn"
const PAUSE_SCENE_PATH: String = "res://scenes/pause_overlay.tscn"
const GAME_OVER_SCENE_PATH: String = "res://scenes/game_over_modal.tscn"

const MODE_NORMAL: String = "normal"
const MODE_SWAP: String = "swap"
const MODE_DISCARD: String = "discard"

const TOAST_FADE_IN_DURATION: float = 0.12
const TOAST_HOLD_DURATION: float = 1.65
const TOAST_FADE_OUT_DURATION: float = 0.35
const TOAST_BG_TINT: float = 0.20
const TACTICAL_BG_TINT: float = 0.18

const DEFAULT_LAST_WORD_TEXT: String = "STAGE A 5-LETTER WORD"
const REJECT_TEXT_NEED_5: String = "Need 5 letters"
const REJECT_TEXT_INVALID: String = "Not in word list"
const REJECT_TEXT_NO_WORD_BANK: String = "Dictionary unavailable"
const TOAST_FULL_BAG_CLEAR: String = "Full Bag Clear! +100"
const TOAST_SWAPPED: String = "Swapped tile"
const TOAST_DISCARDED: String = "Tile discarded"

const ASCII_UPPER_A: int = 65
const ASCII_UPPER_Z: int = 90

signal back_requested()
signal statistics_requested()
signal pause_requested()
signal run_finished(summary: Dictionary)

var _game_manager: Node = null
var _time_manager: Node = null
var _save_manager: Node = null
var _word_bank: Node = null
var _daily_manager: Node = null
var _stats_manager: Node = null
var _share_manager: Node = null

static var _pending_completed_daily_review: bool = false
static var _pending_review_summary: Dictionary = {}

var _session: GameSession = null
var _connected_session: GameSession = null
var _connected_time_manager: Node = null
var _run_completion_handled_for: GameSession = null
var _tactical_mode: String = MODE_NORMAL
var _manual_pause_active: bool = false
var _completed_daily_review: bool = false
var _review_summary: Dictionary = {}
var _nodes_ready: bool = false
var _toast_tween: Tween = null
var _toast_accent: Color = ThemeConstants.COLOR_FOREGROUND

var _back_button: Button = null
var _mode_title_label: Label = null
var _timer_label: Label = null
var _stats_button: Button = null
var _pause_button: Button = null

var _score_label: Label = null
var _bag_label: Label = null
var _words_label: Label = null
var _last_word_label: Label = null

var _toast_overlay: PanelContainer = null
var _toast_label: Label = null

var _word_stage: WordStage = null
var _tile_rack: TileRack = null

var _backspace_button: Button = null
var _clear_button: Button = null
var _submit_button: Button = null
var _shuffle_button: Button = null
var _swap_button: Button = null
var _discard_button: Button = null
var _finish_button: Button = null

var _finish_confirm_modal: Control = null
var _keep_playing_button: Button = null
var _confirm_finish_button: Button = null
var _pause_overlay: PauseOverlay = null
var _game_over_modal: GameOverModal = null
var _original_button_styles: Dictionary = {}


## Queues completed Daily Bag summary review mode before transitioning from MainMenu.
static func request_completed_daily_review(summary: Dictionary = {}) -> void:
	_pending_completed_daily_review = true
	_pending_review_summary = summary.duplicate(true)


## Clears any queued completed Daily Bag summary review transition state.
static func clear_pending_completed_daily_review() -> void:
	_pending_completed_daily_review = false
	_pending_review_summary = {}


static func has_pending_completed_daily_review() -> bool:
	return _pending_completed_daily_review


func _ready() -> void:
	_cache_nodes()
	_connect_controls()
	_nodes_ready = true
	_sync_overlay_managers()

	if _pending_completed_daily_review:
		var queued_summary: Dictionary = _pending_review_summary.duplicate(true)
		clear_pending_completed_daily_review()
		enter_completed_daily_review(queued_summary)
		return

	_ensure_active_session()
	_connect_time_manager()
	_refresh_timer_label()
	_refresh_from_session()


func _exit_tree() -> void:
	_stop_toast_tween()
	_disconnect_session()
	_disconnect_time_manager()


func _unhandled_input(event: InputEvent) -> void:
	if _completed_daily_review or _session == null:
		return

	if event.is_action_pressed("ui_cancel"):
		if _is_finish_confirm_open():
			_close_finish_confirm_modal()
			_mark_input_handled()
			return
		if _is_blocking_overlay_open():
			return
		if _tactical_mode != MODE_NORMAL:
			_set_tactical_mode(MODE_NORMAL, true)
			_mark_input_handled()
			return

	if not _session.is_in_progress() or _is_any_blocking_modal_open():
		return

	if not (event is InputEventKey):
		return

	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	var key_code: Key = key_event.keycode if key_event.keycode != KEY_NONE else key_event.physical_keycode
	if key_code == KEY_ESCAPE:
		if _tactical_mode != MODE_NORMAL:
			_set_tactical_mode(MODE_NORMAL, true)
			_mark_input_handled()
		return

	if key_event.ctrl_pressed or key_event.alt_pressed or key_event.meta_pressed:
		return

	if key_code == KEY_BACKSPACE:
		_cancel_tactical_mode_if_active()
		_session.backspace_stage()
		_mark_input_handled()
		return

	if key_code == KEY_ENTER or key_code == KEY_KP_ENTER:
		_cancel_tactical_mode_if_active()
		_submit_current_word()
		_mark_input_handled()
		return

	var code_point: int = int(key_code)
	if code_point >= ASCII_UPPER_A and code_point <= ASCII_UPPER_Z:
		var target_letter: String = char(code_point)
		_cancel_tactical_mode_if_active()
		_stage_first_matching_rack_tile(target_letter)
		_mark_input_handled()


## Injects or clears manager dependencies for deterministic headless testing.
## Pass `null` for any parameter to fall back to dynamic `/root/` autoload lookup.
func set_managers(
	game_manager: Node,
	time_manager: Node,
	save_manager: Node,
	word_bank: Node = null,
	daily_manager: Node = null,
	stats_manager: Node = null,
	share_manager: Node = null
) -> void:
	_disconnect_time_manager()
	_game_manager = game_manager
	_time_manager = time_manager
	_save_manager = save_manager
	_word_bank = word_bank
	_daily_manager = daily_manager
	_stats_manager = stats_manager
	_share_manager = share_manager
	_sync_overlay_managers()

	if _nodes_ready:
		if _completed_daily_review:
			return
		_ensure_active_session()
		_connect_time_manager()
		_refresh_timer_label()
		_refresh_from_session()


## Binds directly to an explicit GameSession instance (useful for tests or standalone hosts).
func bind_session(session: GameSession) -> void:
	_disconnect_session()
	_session = session
	_run_completion_handled_for = null
	_completed_daily_review = false
	_review_summary = {}
	_tactical_mode = MODE_NORMAL
	if _session != null:
		_connect_session(_session)
	if _nodes_ready:
		_refresh_from_session()


func is_completed_daily_review() -> bool:
	return _completed_daily_review


## Enters read-only completed Daily Bag summary review mode without advancing the
## timer, starting a fallback session, or recording duplicate statistics.
func enter_completed_daily_review(summary: Dictionary = {}) -> void:
	if not _nodes_ready:
		_cache_nodes()
		_connect_controls()
		_nodes_ready = true

	_completed_daily_review = true
	_tactical_mode = MODE_NORMAL
	_manual_pause_active = false
	_close_finish_confirm_modal()
	if _pause_overlay != null:
		_pause_overlay.close_modal()
	_sync_overlay_managers()

	var time_manager: Node = _resolve_time_manager()
	if time_manager != null and time_manager.has_method("pause"):
		var should_pause: bool = true
		if time_manager.has_method("is_active"):
			should_pause = bool(time_manager.call("is_active"))
		if should_pause:
			time_manager.call("pause")

	var resolved_summary: Dictionary = _resolve_completed_daily_summary(summary)
	_review_summary = resolved_summary.duplicate(true)
	_apply_completed_daily_review_ui(resolved_summary)
	_open_game_over_overlay_if_exists(resolved_summary)


func get_session() -> GameSession:
	return _session


func get_tactical_mode() -> String:
	return _tactical_mode


func is_manual_pause_active() -> bool:
	return _manual_pause_active


func is_finish_confirm_open() -> bool:
	return _is_finish_confirm_open()


## Resumes active play when an external PauseOverlay closes or requests resume.
func resume_from_pause() -> void:
	_manual_pause_active = false
	var pause_overlay: Node = get_node_or_null("PauseOverlay")
	if pause_overlay != null:
		if pause_overlay.has_method("close_modal"):
			pause_overlay.call("close_modal")
		elif pause_overlay is CanvasItem:
			(pause_overlay as CanvasItem).visible = false
	var time_manager: Node = _resolve_time_manager()
	if _session != null and _session.is_in_progress() and not _completed_daily_review and not _is_any_blocking_modal_open():
		if time_manager != null and time_manager.has_method("resume"):
			time_manager.call("resume")
	_refresh_pause_button_visuals()


## Flushes the active save, pauses the timer, and navigates back to Main Menu.
func return_to_main_menu() -> void:
	_on_back_button_pressed()


## Returns the active toast text currently populated in ToastOverlay.
func get_toast_text() -> String:
	if _toast_label == null:
		return ""
	return _toast_label.text


func get_toast_accent_color() -> Color:
	return _toast_accent


func _cache_nodes() -> void:
	_back_button = get_node_or_null("SafeAreaLayout/ContentVBox/HeaderRow/BackButton") as Button
	_mode_title_label = get_node_or_null("SafeAreaLayout/ContentVBox/HeaderRow/HeaderCenter/ModeTitleLabel") as Label
	_timer_label = get_node_or_null("SafeAreaLayout/ContentVBox/HeaderRow/HeaderCenter/TimerLabel") as Label
	_stats_button = get_node_or_null("SafeAreaLayout/ContentVBox/HeaderRow/StatsButton") as Button
	_pause_button = get_node_or_null("SafeAreaLayout/ContentVBox/HeaderRow/PauseButton") as Button

	_score_label = get_node_or_null("SafeAreaLayout/ContentVBox/HudPanel/HudVBox/HudMetricsRow/ScoreLabel") as Label
	_bag_label = get_node_or_null("SafeAreaLayout/ContentVBox/HudPanel/HudVBox/HudMetricsRow/BagLabel") as Label
	_words_label = get_node_or_null("SafeAreaLayout/ContentVBox/HudPanel/HudVBox/HudMetricsRow/WordsLabel") as Label
	_last_word_label = get_node_or_null("SafeAreaLayout/ContentVBox/HudPanel/HudVBox/LastWordLabel") as Label

	_toast_overlay = get_node_or_null("SafeAreaLayout/ContentVBox/ToastOverlay") as PanelContainer
	_toast_label = get_node_or_null("SafeAreaLayout/ContentVBox/ToastOverlay/ToastLabel") as Label

	_word_stage = get_node_or_null("SafeAreaLayout/ContentVBox/WordStage") as WordStage
	_tile_rack = get_node_or_null("SafeAreaLayout/ContentVBox/TileRack") as TileRack

	_backspace_button = get_node_or_null("SafeAreaLayout/ContentVBox/PrimaryActionsRow/BackspaceButton") as Button
	_clear_button = get_node_or_null("SafeAreaLayout/ContentVBox/PrimaryActionsRow/ClearButton") as Button
	_submit_button = get_node_or_null("SafeAreaLayout/ContentVBox/PrimaryActionsRow/SubmitButton") as Button

	_shuffle_button = get_node_or_null("SafeAreaLayout/ContentVBox/TacticalActionsRow/ShuffleButton") as Button
	_swap_button = get_node_or_null("SafeAreaLayout/ContentVBox/TacticalActionsRow/SwapButton") as Button
	_discard_button = get_node_or_null("SafeAreaLayout/ContentVBox/TacticalActionsRow/DiscardButton") as Button
	_finish_button = get_node_or_null("SafeAreaLayout/ContentVBox/TacticalActionsRow/FinishButton") as Button

	_finish_confirm_modal = get_node_or_null("FinishConfirmModal") as Control
	_keep_playing_button = get_node_or_null("FinishConfirmModal/SafeAreaLayout/CenterContainer/CardPanel/CardVBox/ButtonRow/KeepPlayingButton") as Button
	_confirm_finish_button = get_node_or_null("FinishConfirmModal/SafeAreaLayout/CenterContainer/CardPanel/CardVBox/ButtonRow/ConfirmFinishButton") as Button
	_pause_overlay = get_node_or_null("PauseOverlay") as PauseOverlay
	_game_over_modal = get_node_or_null("GameOverModal") as GameOverModal

	if _toast_overlay != null:
		_toast_overlay.visible = true
		_toast_overlay.modulate.a = 0.0
	if _finish_confirm_modal != null:
		_finish_confirm_modal.visible = false
	if _pause_overlay != null:
		_pause_overlay.visible = false
	if _game_over_modal != null:
		_game_over_modal.visible = false

	_cache_button_styles(_swap_button)
	_cache_button_styles(_discard_button)
	_cache_button_styles(_pause_button)

	if _word_stage == null:
		push_error("GameplayScreen: Missing WordStage node.")
	if _tile_rack == null:
		push_error("GameplayScreen: Missing TileRack node.")
	if _finish_confirm_modal == null:
		push_error("GameplayScreen: Missing FinishConfirmModal node.")


func _connect_controls() -> void:
	if _back_button != null and not _back_button.pressed.is_connected(_on_back_button_pressed):
		_back_button.pressed.connect(_on_back_button_pressed)
	if _stats_button != null and not _stats_button.pressed.is_connected(_on_stats_button_pressed):
		_stats_button.pressed.connect(_on_stats_button_pressed)
	if _pause_button != null and not _pause_button.pressed.is_connected(_on_pause_button_pressed):
		_pause_button.pressed.connect(_on_pause_button_pressed)

	if _word_stage != null and not _word_stage.stage_slot_pressed.is_connected(_on_stage_slot_pressed):
		_word_stage.stage_slot_pressed.connect(_on_stage_slot_pressed)
	if _tile_rack != null and not _tile_rack.rack_tile_pressed.is_connected(_on_rack_tile_pressed):
		_tile_rack.rack_tile_pressed.connect(_on_rack_tile_pressed)

	if _backspace_button != null and not _backspace_button.pressed.is_connected(_on_backspace_button_pressed):
		_backspace_button.pressed.connect(_on_backspace_button_pressed)
	if _clear_button != null and not _clear_button.pressed.is_connected(_on_clear_button_pressed):
		_clear_button.pressed.connect(_on_clear_button_pressed)
	if _submit_button != null and not _submit_button.pressed.is_connected(_on_submit_button_pressed):
		_submit_button.pressed.connect(_on_submit_button_pressed)

	if _shuffle_button != null and not _shuffle_button.pressed.is_connected(_on_shuffle_button_pressed):
		_shuffle_button.pressed.connect(_on_shuffle_button_pressed)
	if _swap_button != null and not _swap_button.pressed.is_connected(_on_swap_button_pressed):
		_swap_button.pressed.connect(_on_swap_button_pressed)
	if _discard_button != null and not _discard_button.pressed.is_connected(_on_discard_button_pressed):
		_discard_button.pressed.connect(_on_discard_button_pressed)
	if _finish_button != null and not _finish_button.pressed.is_connected(_on_finish_button_pressed):
		_finish_button.pressed.connect(_on_finish_button_pressed)

	if _keep_playing_button != null and not _keep_playing_button.pressed.is_connected(_on_keep_playing_pressed):
		_keep_playing_button.pressed.connect(_on_keep_playing_pressed)
	if _confirm_finish_button != null and not _confirm_finish_button.pressed.is_connected(_on_confirm_finish_pressed):
		_confirm_finish_button.pressed.connect(_on_confirm_finish_pressed)

	if _pause_overlay != null:
		if not _pause_overlay.resumed.is_connected(_on_pause_overlay_resumed):
			_pause_overlay.resumed.connect(_on_pause_overlay_resumed)
		if not _pause_overlay.main_menu_requested.is_connected(_on_overlay_main_menu_requested):
			_pause_overlay.main_menu_requested.connect(_on_overlay_main_menu_requested)

	if _game_over_modal != null:
		if not _game_over_modal.play_again_requested.is_connected(_on_game_over_play_again_requested):
			_game_over_modal.play_again_requested.connect(_on_game_over_play_again_requested)
		if not _game_over_modal.main_menu_requested.is_connected(_on_overlay_main_menu_requested):
			_game_over_modal.main_menu_requested.connect(_on_overlay_main_menu_requested)


func _ensure_active_session() -> void:
	var game_manager: Node = _resolve_game_manager()
	var time_manager: Node = _resolve_time_manager()

	var resolved_session: GameSession = null
	if game_manager != null and game_manager.has_method("get_active_session"):
		var raw_session: Variant = game_manager.call("get_active_session")
		if raw_session is GameSession:
			resolved_session = raw_session as GameSession

	# Standalone/direct launch fallback: start a fresh Free Play run if no session exists.
	if resolved_session == null:
		var seed_value: int = _generate_positive_seed()
		if game_manager != null and game_manager.has_method("start_free_play_run"):
			var created_variant: Variant = game_manager.call("start_free_play_run", seed_value)
			if created_variant is GameSession:
				resolved_session = created_variant as GameSession
		if resolved_session == null:
			var fallback_session: GameSession = GameSessionScript.new(_resolve_word_bank()) as GameSession
			fallback_session.start_new_run(GameSessionScript.MODE_FREE_PLAY, seed_value, "")
			resolved_session = fallback_session

		if time_manager != null and time_manager.has_method("start"):
			time_manager.call("start", 0)
		print_debug("GameplayScreen: No active session found; started direct Free Play fallback (seed=%d)." % seed_value)
	elif time_manager != null and time_manager.has_method("is_active") and time_manager.has_method("start"):
		if not bool(time_manager.call("is_active")) and resolved_session.is_in_progress():
			time_manager.call("start", resolved_session.get_elapsed_seconds())

	if _session != resolved_session:
		_disconnect_session()
		_session = resolved_session
		if _session != null:
			_connect_session(_session)


func _connect_session(session: GameSession) -> void:
	_disconnect_session()
	if not session.state_changed.is_connected(_on_session_state_changed):
		session.state_changed.connect(_on_session_state_changed)
	if not session.word_submitted.is_connected(_on_session_word_submitted):
		session.word_submitted.connect(_on_session_word_submitted)
	if not session.submission_rejected.is_connected(_on_session_submission_rejected):
		session.submission_rejected.connect(_on_session_submission_rejected)
	if not session.run_completed.is_connected(_on_session_run_completed):
		session.run_completed.connect(_on_session_run_completed)
	_connected_session = session


func _disconnect_session() -> void:
	if _connected_session != null:
		if _connected_session.state_changed.is_connected(_on_session_state_changed):
			_connected_session.state_changed.disconnect(_on_session_state_changed)
		if _connected_session.word_submitted.is_connected(_on_session_word_submitted):
			_connected_session.word_submitted.disconnect(_on_session_word_submitted)
		if _connected_session.submission_rejected.is_connected(_on_session_submission_rejected):
			_connected_session.submission_rejected.disconnect(_on_session_submission_rejected)
		if _connected_session.run_completed.is_connected(_on_session_run_completed):
			_connected_session.run_completed.disconnect(_on_session_run_completed)
	_connected_session = null


func _connect_time_manager() -> void:
	_disconnect_time_manager()
	var time_manager: Node = _resolve_time_manager()
	if time_manager == null:
		return
	if time_manager.has_signal("time_updated") and not time_manager.is_connected("time_updated", _on_time_updated):
		time_manager.connect("time_updated", _on_time_updated)
		_connected_time_manager = time_manager


func _disconnect_time_manager() -> void:
	if _connected_time_manager != null and is_instance_valid(_connected_time_manager):
		if _connected_time_manager.has_signal("time_updated") and _connected_time_manager.is_connected("time_updated", _on_time_updated):
			_connected_time_manager.disconnect("time_updated", _on_time_updated)
	_connected_time_manager = null


func _refresh_from_session() -> void:
	if _session == null:
		return

	if _tactical_mode == MODE_SWAP and not _session.can_swap():
		_tactical_mode = MODE_NORMAL
	elif _tactical_mode == MODE_DISCARD and not _session.can_discard():
		_tactical_mode = MODE_NORMAL

	_refresh_header_title()
	_refresh_hud_metrics()
	_refresh_board_widgets()
	_refresh_action_buttons()


func _refresh_header_title() -> void:
	if _mode_title_label == null or _session == null:
		return
	if _session.get_mode() == GameSessionScript.MODE_DAILY:
		var utc_date: String = _session.get_utc_date().strip_edges()
		if utc_date.is_empty():
			_mode_title_label.text = "DAILY BAG"
		else:
			_mode_title_label.text = "DAILY BAG • %s" % utc_date
	else:
		_mode_title_label.text = "FREE PLAY"


func _refresh_timer_label() -> void:
	if _timer_label == null:
		return
	var time_manager: Node = _resolve_time_manager()
	if time_manager != null and time_manager.has_method("get_formatted_time"):
		_timer_label.text = str(time_manager.call("get_formatted_time"))
	elif _session != null:
		_timer_label.text = TimeManagerAutoLoad.format_time(_session.get_elapsed_seconds())
	else:
		_timer_label.text = "00:00"


func _refresh_hud_metrics() -> void:
	if _session == null:
		return

	if _score_label != null:
		_score_label.text = "SCORE: %d" % _session.get_score()
	if _bag_label != null:
		_bag_label.text = "BAG: %02d" % _session.get_bag_remaining()
	if _words_label != null:
		_words_label.text = "WORDS: %d/%d" % [_session.get_words_built(), GameSessionScript.FULL_BAG_CLEAR_WORDS]
	if _last_word_label != null:
		var history: Array[Dictionary] = _session.get_word_history()
		if history.is_empty():
			_last_word_label.text = DEFAULT_LAST_WORD_TEXT
		else:
			var latest: Dictionary = history[history.size() - 1]
			var latest_word: String = str(latest.get("word", ""))
			var latest_score: int = int(latest.get("score", 0))
			_last_word_label.text = "LAST: %s (+%d)" % [latest_word, latest_score]


func _refresh_board_widgets() -> void:
	if _session == null:
		return

	if _word_stage != null:
		_word_stage.set_stage_state(_session.get_staged_tiles(), _session.get_active_2x_slot())
		if _tactical_mode == MODE_SWAP or _tactical_mode == MODE_DISCARD:
			var target_state: LetterTile.VisualState = (
				LetterTile.VisualState.SWAP_TARGET
				if _tactical_mode == MODE_SWAP
				else LetterTile.VisualState.DISCARD_TARGET
			)
			for i: int in range(GameSessionScript.WORD_LENGTH):
				var stage_tile: LetterTile = _word_stage.get_slot_tile(i)
				if stage_tile != null and not stage_tile.is_empty():
					stage_tile.set_visual_state(target_state)

	if _tile_rack != null:
		_tile_rack.set_rack_tiles(_session.get_rack_tiles())
		_tile_rack.set_tactical_mode(_tactical_mode)


func _refresh_action_buttons() -> void:
	if _session == null:
		return

	var in_progress: bool = _session.is_in_progress()
	var can_swap: bool = _session.can_swap()
	var can_discard: bool = _session.can_discard()

	if _backspace_button != null:
		_backspace_button.disabled = not in_progress
	if _clear_button != null:
		_clear_button.disabled = not in_progress
	if _submit_button != null:
		_submit_button.disabled = not in_progress

	if _shuffle_button != null:
		_shuffle_button.disabled = not in_progress
	if _swap_button != null:
		_swap_button.text = "Swap (%d)" % _session.get_swaps_remaining()
		_swap_button.disabled = not can_swap
		_apply_tactical_button_highlight(
			_swap_button,
			_tactical_mode == MODE_SWAP,
			ThemeConstants.COLOR_SWAP_HIGHLIGHT
		)
	if _discard_button != null:
		_discard_button.disabled = not can_discard
		_apply_tactical_button_highlight(
			_discard_button,
			_tactical_mode == MODE_DISCARD,
			ThemeConstants.COLOR_INVALID_ERROR
		)
	if _finish_button != null:
		_finish_button.disabled = not in_progress

	_refresh_pause_button_visuals()


func _refresh_pause_button_visuals() -> void:
	if _pause_button == null:
		return
	var highlighted: bool = _manual_pause_active
	if highlighted:
		_apply_tactical_button_highlight(_pause_button, true, ThemeConstants.COLOR_FOREGROUND)
	else:
		_clear_button_style_overrides(_pause_button)


func _apply_tactical_button_highlight(button: Button, active: bool, accent: Color) -> void:
	if not active:
		_clear_button_style_overrides(button)
		return

	var normal_bg: Color = ThemeConstants.COLOR_SURFACE_NORMAL.lerp(accent, TACTICAL_BG_TINT)
	var hover_bg: Color = normal_bg.lightened(0.08)
	var pressed_bg: Color = normal_bg.darkened(0.22)
	button.add_theme_stylebox_override("normal", _make_button_stylebox(normal_bg, accent, 3))
	button.add_theme_stylebox_override("hover", _make_button_stylebox(hover_bg, accent, 3))
	button.add_theme_stylebox_override("focus", _make_button_stylebox(hover_bg, accent, 3))
	button.add_theme_stylebox_override("pressed", _make_button_stylebox(pressed_bg, accent, 3))


func _cache_button_styles(button: Button) -> void:
	if button == null:
		return
	var saved: Dictionary = {}
	for style_name: String in ["normal", "hover", "focus", "pressed"]:
		if button.has_theme_stylebox_override(style_name):
			saved[style_name] = button.get_theme_stylebox(style_name)
	_original_button_styles[button.get_instance_id()] = saved


func _clear_button_style_overrides(button: Button) -> void:
	var saved: Dictionary = _original_button_styles.get(button.get_instance_id(), {}) as Dictionary
	for style_name: String in ["normal", "hover", "focus", "pressed"]:
		if saved.has(style_name):
			button.add_theme_stylebox_override(style_name, saved[style_name] as StyleBox)
		elif button.has_theme_stylebox_override(style_name):
			button.remove_theme_stylebox_override(style_name)


func _make_button_stylebox(bg_color: Color, border_color: Color, border_width: int) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = border_color
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	style.corner_radius_top_left = ThemeConstants.CORNER_RADIUS_BUTTON
	style.corner_radius_top_right = ThemeConstants.CORNER_RADIUS_BUTTON
	style.corner_radius_bottom_right = ThemeConstants.CORNER_RADIUS_BUTTON
	style.corner_radius_bottom_left = ThemeConstants.CORNER_RADIUS_BUTTON
	style.content_margin_left = 8.0
	style.content_margin_top = 6.0
	style.content_margin_right = 8.0
	style.content_margin_bottom = 6.0
	return style


func _set_tactical_mode(mode: String, hide_toast_on_cancel: bool = false) -> void:
	_tactical_mode = mode
	if mode == MODE_SWAP and _session != null:
		var swaps_left: int = _session.get_swaps_remaining()
		var noun: String = "left"
		_show_toast("Tap a tile to Swap (%d %s)" % [swaps_left, noun], ThemeConstants.COLOR_SWAP_HIGHLIGHT, true)
	elif mode == MODE_DISCARD:
		_show_toast("Tap a tile to Discard (forfeits Full Bag Clear)", ThemeConstants.COLOR_INVALID_ERROR, true)
	elif hide_toast_on_cancel:
		_hide_toast()

	_refresh_board_widgets()
	_refresh_action_buttons()


func _cancel_tactical_mode_if_active() -> void:
	if _tactical_mode != MODE_NORMAL:
		_set_tactical_mode(MODE_NORMAL, true)


func _show_toast(message: String, accent_color: Color, persistent: bool = false) -> void:
	if _toast_overlay == null or _toast_label == null:
		return

	_stop_toast_tween()
	_toast_accent = accent_color
	_toast_label.text = message
	_toast_overlay.visible = true

	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = ThemeConstants.COLOR_PANEL_BG.lerp(accent_color, TOAST_BG_TINT)
	style.border_color = accent_color
	style.border_width_left = ThemeConstants.BORDER_WIDTH_BUTTON
	style.border_width_top = ThemeConstants.BORDER_WIDTH_BUTTON
	style.border_width_right = ThemeConstants.BORDER_WIDTH_BUTTON
	style.border_width_bottom = ThemeConstants.BORDER_WIDTH_BUTTON
	style.corner_radius_top_left = ThemeConstants.CORNER_RADIUS_BUTTON
	style.corner_radius_top_right = ThemeConstants.CORNER_RADIUS_BUTTON
	style.corner_radius_bottom_right = ThemeConstants.CORNER_RADIUS_BUTTON
	style.corner_radius_bottom_left = ThemeConstants.CORNER_RADIUS_BUTTON
	style.content_margin_left = 14.0
	style.content_margin_top = 6.0
	style.content_margin_right = 14.0
	style.content_margin_bottom = 6.0
	_toast_overlay.add_theme_stylebox_override("panel", style)
	_toast_label.add_theme_color_override("font_color", ThemeConstants.COLOR_FOREGROUND)

	if not is_inside_tree():
		_toast_overlay.modulate.a = 1.0
		return

	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast_overlay, "modulate:a", 1.0, TOAST_FADE_IN_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if not persistent:
		_toast_tween.tween_interval(TOAST_HOLD_DURATION)
		_toast_tween.tween_property(_toast_overlay, "modulate:a", 0.0, TOAST_FADE_OUT_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_toast_tween.finished.connect(_on_toast_tween_finished)


func _hide_toast() -> void:
	if _toast_overlay == null:
		return
	_stop_toast_tween()
	_toast_overlay.visible = true
	if not is_inside_tree():
		_toast_overlay.modulate.a = 0.0
		return
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast_overlay, "modulate:a", 0.0, TOAST_FADE_IN_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_toast_tween.finished.connect(_on_toast_tween_finished)


func _stop_toast_tween() -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = null


func _on_toast_tween_finished() -> void:
	_toast_tween = null


func _open_finish_confirm_modal() -> void:
	if _finish_confirm_modal == null:
		return
	_cancel_tactical_mode_if_active()
	move_child(_finish_confirm_modal, get_child_count() - 1)
	_finish_confirm_modal.visible = true


func _close_finish_confirm_modal() -> void:
	if _finish_confirm_modal == null:
		return
	_finish_confirm_modal.visible = false


func _is_finish_confirm_open() -> bool:
	return _finish_confirm_modal != null and _finish_confirm_modal.visible


func _is_blocking_overlay_open() -> bool:
	if _manual_pause_active:
		return true
	for overlay_name: String in ["StatisticsScreen", "PauseOverlay", "GameOverModal"]:
		var node: CanvasItem = get_node_or_null(overlay_name) as CanvasItem
		if node != null and node.visible:
			return true
	return false


func _is_any_blocking_modal_open() -> bool:
	return _is_finish_confirm_open() or _is_blocking_overlay_open()


func _submit_current_word() -> void:
	if _session == null or not _session.is_in_progress():
		return
	_sync_session_elapsed_from_timer()
	_session.submit_word()


func _sync_session_elapsed_from_timer() -> void:
	if _session == null:
		return
	var time_manager: Node = _resolve_time_manager()
	if time_manager == null or not time_manager.has_method("get_elapsed_seconds"):
		return
	var should_sync: bool = true
	if time_manager.has_method("is_active"):
		should_sync = bool(time_manager.call("is_active"))
	if should_sync:
		var elapsed: int = maxi(0, int(time_manager.call("get_elapsed_seconds")))
		_session.set_elapsed_seconds(elapsed)


func _stage_first_matching_rack_tile(target_letter: String) -> bool:
	if _session == null:
		return false
	var rack_tiles: Array[String] = _session.get_rack_tiles()
	for i: int in range(rack_tiles.size()):
		if rack_tiles[i] == target_letter:
			return _session.stage_rack_tile(i)
	return false


func _on_back_button_pressed() -> void:
	_cancel_tactical_mode_if_active()
	if _session != null and _session.is_in_progress() and not _completed_daily_review:
		_sync_session_elapsed_from_timer()
		var save_manager: Node = _resolve_save_manager()
		if save_manager != null and save_manager.has_method("flush_save"):
			save_manager.call("flush_save")

	var time_manager: Node = _resolve_time_manager()
	if time_manager != null and time_manager.has_method("pause"):
		time_manager.call("pause")

	back_requested.emit()
	_transition_to_scene_if_exists(MAIN_MENU_SCENE_PATH)


func _on_stats_button_pressed() -> void:
	_cancel_tactical_mode_if_active()
	var time_manager: Node = _resolve_time_manager()
	if time_manager != null and time_manager.has_method("pause"):
		time_manager.call("pause")

	var active_mode: String = GameSessionScript.MODE_FREE_PLAY
	if _completed_daily_review:
		active_mode = GameSessionScript.MODE_DAILY
	elif _session != null:
		active_mode = _session.get_mode()

	statistics_requested.emit()
	_open_overlay_if_exists(STATS_SCENE_PATH, "StatisticsScreen", true, active_mode)


func _on_pause_button_pressed() -> void:
	if _completed_daily_review or _session == null or not _session.is_in_progress():
		return
	if _is_finish_confirm_open():
		return
	if _game_over_modal != null and _game_over_modal.visible:
		return

	_cancel_tactical_mode_if_active()
	var time_manager: Node = _resolve_time_manager()

	if _pause_overlay != null:
		if _pause_overlay.visible:
			_pause_overlay.resume()
			_manual_pause_active = false
			_refresh_pause_button_visuals()
			return
		_sync_session_elapsed_from_timer()
		_manual_pause_active = true
		pause_requested.emit()
		if time_manager != null and time_manager.has_method("pause"):
			time_manager.call("pause")
		_sync_overlay_managers()
		_pause_overlay.set_mode_from_session(_session.get_mode(), _session.get_utc_date())
		move_child(_pause_overlay, get_child_count() - 1)
		_pause_overlay.open_modal()
		_refresh_pause_button_visuals()
		return

	pause_requested.emit()
	if ResourceLoader.exists(PAUSE_SCENE_PATH):
		_manual_pause_active = true
		if time_manager != null and time_manager.has_method("pause"):
			time_manager.call("pause")
		_open_overlay_if_exists(PAUSE_SCENE_PATH, "PauseOverlay", true)
		var loaded_pause: PauseOverlay = get_node_or_null("PauseOverlay") as PauseOverlay
		if loaded_pause != null:
			loaded_pause.set_managers(_time_manager, _save_manager, _game_manager)
			loaded_pause.set_mode_from_session(_session.get_mode(), _session.get_utc_date())
		_refresh_pause_button_visuals()
		return

	# Clean toggle fallback when PauseOverlay scene is absent.
	if _manual_pause_active:
		_manual_pause_active = false
		if _session != null and _session.is_in_progress() and not _is_any_blocking_modal_open():
			if time_manager != null and time_manager.has_method("resume"):
				time_manager.call("resume")
	else:
		_manual_pause_active = true
		if time_manager != null and time_manager.has_method("pause"):
			time_manager.call("pause")
	_refresh_pause_button_visuals()


func _on_rack_tile_pressed(rack_index: int) -> void:
	if _completed_daily_review or _session == null or not _session.is_in_progress() or _is_any_blocking_modal_open():
		return

	match _tactical_mode:
		MODE_SWAP:
			if not _session.get_rack_tile(rack_index).is_empty() and _session.can_swap():
				_tactical_mode = MODE_NORMAL
				if _session.swap_rack_tile(rack_index):
					_show_toast(TOAST_SWAPPED, ThemeConstants.COLOR_SWAP_HIGHLIGHT)
				else:
					_tactical_mode = MODE_SWAP
					_refresh_board_widgets()
					_refresh_action_buttons()
		MODE_DISCARD:
			if not _session.get_rack_tile(rack_index).is_empty() and _session.can_discard():
				_tactical_mode = MODE_NORMAL
				if _session.discard_rack_tile(rack_index):
					if _session.is_in_progress():
						_show_toast(TOAST_DISCARDED, ThemeConstants.COLOR_INVALID_ERROR)
				else:
					_tactical_mode = MODE_DISCARD
					_refresh_board_widgets()
					_refresh_action_buttons()
		_:
			_session.stage_rack_tile(rack_index)


func _on_stage_slot_pressed(stage_index: int) -> void:
	if _completed_daily_review or _session == null or not _session.is_in_progress() or _is_any_blocking_modal_open():
		return

	match _tactical_mode:
		MODE_SWAP:
			var swap_slot: Dictionary = _session.get_staged_tile(stage_index)
			if not (swap_slot.get("letter", "") as String).is_empty() and _session.can_swap():
				_tactical_mode = MODE_NORMAL
				if _session.swap_stage_tile(stage_index):
					_show_toast(TOAST_SWAPPED, ThemeConstants.COLOR_SWAP_HIGHLIGHT)
				else:
					_tactical_mode = MODE_SWAP
					_refresh_board_widgets()
					_refresh_action_buttons()
		MODE_DISCARD:
			var discard_slot: Dictionary = _session.get_staged_tile(stage_index)
			if not (discard_slot.get("letter", "") as String).is_empty() and _session.can_discard():
				_tactical_mode = MODE_NORMAL
				if _session.discard_stage_tile(stage_index):
					if _session.is_in_progress():
						_show_toast(TOAST_DISCARDED, ThemeConstants.COLOR_INVALID_ERROR)
				else:
					_tactical_mode = MODE_DISCARD
					_refresh_board_widgets()
					_refresh_action_buttons()
		_:
			_session.unstage_slot(stage_index)


func _on_backspace_button_pressed() -> void:
	if _session == null or not _session.is_in_progress() or _is_any_blocking_modal_open():
		return
	_cancel_tactical_mode_if_active()
	_session.backspace_stage()


func _on_clear_button_pressed() -> void:
	if _session == null or not _session.is_in_progress() or _is_any_blocking_modal_open():
		return
	_cancel_tactical_mode_if_active()
	_session.clear_stage()


func _on_submit_button_pressed() -> void:
	if _session == null or not _session.is_in_progress() or _is_any_blocking_modal_open():
		return
	_cancel_tactical_mode_if_active()
	_submit_current_word()


func _on_shuffle_button_pressed() -> void:
	if _session == null or not _session.is_in_progress() or _is_any_blocking_modal_open():
		return
	_cancel_tactical_mode_if_active()
	_session.shuffle_rack()


func _on_swap_button_pressed() -> void:
	if _session == null or not _session.is_in_progress() or _is_any_blocking_modal_open():
		return
	if _tactical_mode == MODE_SWAP:
		_set_tactical_mode(MODE_NORMAL, true)
		return
	if not _session.can_swap():
		return
	_set_tactical_mode(MODE_SWAP)


func _on_discard_button_pressed() -> void:
	if _session == null or not _session.is_in_progress() or _is_any_blocking_modal_open():
		return
	if _tactical_mode == MODE_DISCARD:
		_set_tactical_mode(MODE_NORMAL, true)
		return
	if not _session.can_discard():
		return
	_set_tactical_mode(MODE_DISCARD)


func _on_finish_button_pressed() -> void:
	if _session == null or _session.get_status() != GameSessionScript.STATUS_IN_PROGRESS or _is_any_blocking_modal_open():
		return
	_open_finish_confirm_modal()


func _on_keep_playing_pressed() -> void:
	_close_finish_confirm_modal()


func _on_confirm_finish_pressed() -> void:
	_close_finish_confirm_modal()
	if _session == null or not _session.is_in_progress():
		return
	_sync_session_elapsed_from_timer()
	_session.finish_run()


func _on_time_updated(_seconds: int, formatted_str: String) -> void:
	if _timer_label != null:
		_timer_label.text = formatted_str


func _on_session_state_changed() -> void:
	_refresh_from_session()


func _on_session_word_submitted(entry: Dictionary) -> void:
	if _word_stage != null:
		_word_stage.play_valid_pop()

	var is_full_clear: bool = _session != null and _session.is_full_bag_cleared()
	if is_full_clear:
		_show_toast(TOAST_FULL_BAG_CLEAR, ThemeConstants.COLOR_VALID_WORD)
	else:
		var score_val: int = int(entry.get("score", 0))
		_show_toast("+%d PTS!" % score_val, ThemeConstants.COLOR_VALID_WORD)


func _on_session_submission_rejected(reason: String) -> void:
	if _word_stage != null:
		_word_stage.play_invalid_shake()

	match reason:
		GameSessionScript.REJECT_REASON_NEED_5_LETTERS:
			_show_toast(REJECT_TEXT_NEED_5, ThemeConstants.COLOR_INVALID_ERROR)
		GameSessionScript.REJECT_REASON_INVALID_WORD:
			_show_toast(REJECT_TEXT_INVALID, ThemeConstants.COLOR_INVALID_ERROR)
		GameSessionScript.REJECT_REASON_NO_WORD_BANK:
			_show_toast(REJECT_TEXT_NO_WORD_BANK, ThemeConstants.COLOR_INVALID_ERROR)


func _on_session_run_completed(summary: Dictionary) -> void:
	if _completed_daily_review:
		return
	if _session != null and _run_completion_handled_for == _session:
		return
	_run_completion_handled_for = _session

	_tactical_mode = MODE_NORMAL
	_manual_pause_active = false
	_close_finish_confirm_modal()

	var time_manager: Node = _resolve_time_manager()
	if time_manager != null and time_manager.has_method("pause"):
		time_manager.call("pause")
	_sync_session_elapsed_from_timer()

	var summary_copy: Dictionary = summary.duplicate(true)
	if _session != null:
		summary_copy["elapsed_seconds"] = _session.get_elapsed_seconds()
		if str(summary_copy.get("mode", "")).strip_edges().is_empty():
			summary_copy["mode"] = _session.get_mode()
		if str(summary_copy.get("utc_date", "")).strip_edges().is_empty():
			summary_copy["utc_date"] = _session.get_utc_date()

	var mode: String = str(summary_copy.get("mode", GameSessionScript.MODE_FREE_PLAY)).strip_edges().to_lower()
	if mode != GameSessionScript.MODE_DAILY:
		mode = GameSessionScript.MODE_FREE_PLAY
	summary_copy["mode"] = mode

	var daily_manager: Node = _resolve_daily_manager()
	var utc_date: String = str(summary_copy.get("utc_date", "")).strip_edges()
	if mode == GameSessionScript.MODE_DAILY and utc_date.is_empty():
		if daily_manager != null and daily_manager.has_method("get_current_utc_date_string"):
			utc_date = str(daily_manager.call("get_current_utc_date_string")).strip_edges()
		if not utc_date.is_empty():
			summary_copy["utc_date"] = utc_date

	var stats_manager: Node = _resolve_stats_manager()
	if stats_manager != null and stats_manager.has_method("record_run"):
		stats_manager.call("record_run", mode, summary_copy)

	var save_manager: Node = _resolve_save_manager()
	if mode == GameSessionScript.MODE_DAILY:
		if daily_manager != null and daily_manager.has_method("mark_daily_completed") and not utc_date.is_empty():
			daily_manager.call("mark_daily_completed", utc_date, summary_copy)
		if save_manager != null and save_manager.has_method("clear_save"):
			# Completed Daily summaries are persisted in DailyManager's ledger; clearing
			# save_daily.json ensures tomorrow's UTC rollover starts cleanly as fresh.
			save_manager.call("clear_save", GameSessionScript.MODE_DAILY)
	else:
		if save_manager != null and save_manager.has_method("clear_save"):
			save_manager.call("clear_save", GameSessionScript.MODE_FREE_PLAY)

	if bool(summary_copy.get("full_bag_cleared", false)):
		_show_toast(TOAST_FULL_BAG_CLEAR, ThemeConstants.COLOR_VALID_WORD)

	_refresh_from_session()
	run_finished.emit(summary_copy)
	_open_game_over_overlay_if_exists(summary_copy)


func _on_pause_overlay_resumed() -> void:
	_manual_pause_active = false
	_refresh_pause_button_visuals()


func _on_overlay_main_menu_requested() -> void:
	_cancel_tactical_mode_if_active()
	_manual_pause_active = false
	_refresh_pause_button_visuals()
	back_requested.emit()


func _on_game_over_play_again_requested() -> void:
	_completed_daily_review = false
	_review_summary = {}
	_run_completion_handled_for = null
	_manual_pause_active = false
	_tactical_mode = MODE_NORMAL
	_hide_toast()

	var game_manager: Node = _resolve_game_manager()
	var next_session: GameSession = null
	if game_manager != null and game_manager.has_method("get_active_session"):
		var raw_session: Variant = game_manager.call("get_active_session")
		if raw_session is GameSession:
			next_session = raw_session as GameSession
	if next_session != null:
		_disconnect_session()
		_session = next_session
		_connect_session(_session)
	_connect_time_manager()
	_refresh_timer_label()
	_refresh_from_session()


func _sync_overlay_managers() -> void:
	if _pause_overlay != null:
		_pause_overlay.set_managers(_time_manager, _save_manager, _game_manager)
	if _game_over_modal != null:
		_game_over_modal.set_managers(_game_manager, _time_manager, _daily_manager, _share_manager, _stats_manager)
	var stats_screen: Node = get_node_or_null("StatisticsScreen")
	if stats_screen != null and stats_screen.has_method("set_managers"):
		stats_screen.call("set_managers", _stats_manager)


func _resolve_completed_daily_summary(provided_summary: Dictionary) -> Dictionary:
	var daily_manager: Node = _resolve_daily_manager()
	var utc_date: String = str(provided_summary.get("utc_date", "")).strip_edges()
	if utc_date.is_empty() and daily_manager != null and daily_manager.has_method("get_current_utc_date_string"):
		utc_date = str(daily_manager.call("get_current_utc_date_string")).strip_edges()

	var resolved: Dictionary = {}
	if provided_summary.has("score") and provided_summary.has("words_built"):
		resolved = provided_summary.duplicate(true)
	elif daily_manager != null and daily_manager.has_method("get_daily_record"):
		var raw_record: Variant = daily_manager.call("get_daily_record", utc_date)
		if raw_record is Dictionary and not (raw_record as Dictionary).is_empty():
			resolved = (raw_record as Dictionary).duplicate(true)

	if resolved.is_empty():
		var save_manager: Node = _resolve_save_manager()
		if save_manager != null and save_manager.has_method("has_save") and save_manager.has_method("load_session"):
			if bool(save_manager.call("has_save", GameSessionScript.MODE_DAILY)):
				var raw_save: Variant = save_manager.call("load_session", GameSessionScript.MODE_DAILY)
				if raw_save is Dictionary:
					var save_data: Dictionary = raw_save as Dictionary
					if (
						str(save_data.get("status", "")) == GameSessionScript.STATUS_COMPLETED
						and (utc_date.is_empty() or str(save_data.get("utc_date", "")).strip_edges() == utc_date)
					):
						resolved = _summary_from_completed_save(save_data)

	resolved["mode"] = GameSessionScript.MODE_DAILY
	if not utc_date.is_empty():
		resolved["utc_date"] = utc_date
	return resolved


func _summary_from_completed_save(save_data: Dictionary) -> Dictionary:
	var history_variant: Variant = save_data.get("word_history", [])
	var history: Array = history_variant as Array if history_variant is Array else []
	var best_word: Dictionary = {}
	var best_score: int = -1
	for item: Variant in history:
		if item is Dictionary:
			var entry: Dictionary = item as Dictionary
			var entry_score: int = int(entry.get("score", 0))
			if entry_score > best_score:
				best_score = entry_score
				best_word = {
					"word": str(entry.get("word", "")),
					"score": entry_score,
					"bonus_slot": int(entry.get("bonus_slot", 0)),
				}

	return {
		"mode": GameSessionScript.MODE_DAILY,
		"utc_date": str(save_data.get("utc_date", "")).strip_edges(),
		"score": int(save_data.get("score", 0)),
		"words_built": history.size(),
		"best_word": best_word,
		"elapsed_seconds": maxi(0, int(save_data.get("elapsed_seconds", 0))),
		"full_bag_cleared": bool(save_data.get("full_bag_cleared", false)),
	}


func _apply_completed_daily_review_ui(summary: Dictionary) -> void:
	var utc_date: String = str(summary.get("utc_date", "")).strip_edges()
	var score_val: int = maxi(0, int(summary.get("score", 0)))
	var words_val: int = maxi(0, int(summary.get("words_built", 0)))
	var elapsed_val: int = maxi(0, int(summary.get("elapsed_seconds", 0)))

	if _mode_title_label != null:
		if utc_date.is_empty():
			_mode_title_label.text = "DAILY BAG"
		else:
			_mode_title_label.text = "DAILY BAG • %s" % utc_date
	if _timer_label != null:
		_timer_label.text = TimeManagerAutoLoad.format_time(elapsed_val)
	if _score_label != null:
		_score_label.text = "SCORE: %d" % score_val
	if _words_label != null:
		_words_label.text = "WORDS: %d/%d" % [words_val, GameSessionScript.FULL_BAG_CLEAR_WORDS]
	if _bag_label != null:
		_bag_label.text = "BAG: 00" if bool(summary.get("full_bag_cleared", false)) else "BAG: --"
	if _last_word_label != null:
		_last_word_label.text = "DAILY BAG COMPLETED"

	for button: Button in [
		_backspace_button,
		_clear_button,
		_submit_button,
		_shuffle_button,
		_swap_button,
		_discard_button,
		_finish_button,
		_pause_button,
	]:
		if button != null:
			button.disabled = true

	if _tile_rack != null:
		var empty_rack: Array[String] = []
		for _i: int in range(TileRack.RACK_SIZE):
			empty_rack.append("")
		_tile_rack.set_rack_tiles(empty_rack)
		_tile_rack.set_tactical_mode(TileRack.MODE_NORMAL)

	if _word_stage != null:
		var empty_stage: Array[Dictionary] = []
		for _i: int in range(GameSessionScript.WORD_LENGTH):
			empty_stage.append({"letter": "", "origin_rack_index": -1})
		_word_stage.set_stage_state(empty_stage, 0)


func _open_overlay_if_exists(
	scene_path: String,
	overlay_name: String,
	resume_on_close: bool,
	initial_mode: String = ""
) -> void:
	if not ResourceLoader.exists(scene_path):
		print_debug("GameplayScreen: Overlay scene '%s' is not yet present; skipping open." % scene_path)
		return

	var instance: Node = _get_or_instantiate_overlay(scene_path, overlay_name)
	if instance == null:
		return

	if overlay_name == "StatisticsScreen" and instance.has_method("set_managers"):
		instance.call("set_managers", _stats_manager)

	move_child(instance, get_child_count() - 1)
	if resume_on_close:
		_wire_overlay_resume_signals(instance, overlay_name)

	if instance.has_method("open_modal"):
		if overlay_name == "StatisticsScreen" and not initial_mode.is_empty():
			instance.call("open_modal", initial_mode)
		else:
			instance.call("open_modal")
	elif instance is CanvasItem:
		(instance as CanvasItem).visible = true


func _open_game_over_overlay_if_exists(summary: Dictionary) -> void:
	var instance: Node = _game_over_modal
	if instance == null:
		if not ResourceLoader.exists(GAME_OVER_SCENE_PATH):
			print_debug("GameplayScreen: GameOverModal scene '%s' is not yet present; skipping open." % GAME_OVER_SCENE_PATH)
			return
		instance = _get_or_instantiate_overlay(GAME_OVER_SCENE_PATH, "GameOverModal")
		if instance == null:
			return
		_game_over_modal = instance as GameOverModal
		if _game_over_modal != null:
			if not _game_over_modal.play_again_requested.is_connected(_on_game_over_play_again_requested):
				_game_over_modal.play_again_requested.connect(_on_game_over_play_again_requested)
			if not _game_over_modal.main_menu_requested.is_connected(_on_overlay_main_menu_requested):
				_game_over_modal.main_menu_requested.connect(_on_overlay_main_menu_requested)

	_sync_overlay_managers()
	move_child(instance, get_child_count() - 1)
	if instance.has_method("setup"):
		instance.call("setup", summary)
	elif instance.has_method("set_summary"):
		instance.call("set_summary", summary)

	if instance.has_method("open_modal"):
		instance.call("open_modal")
	elif instance is CanvasItem:
		(instance as CanvasItem).visible = true


func _get_or_instantiate_overlay(scene_path: String, overlay_name: String) -> Node:
	var existing: Node = get_node_or_null(overlay_name)
	if existing != null:
		return existing

	var packed: PackedScene = load(scene_path) as PackedScene
	if packed == null:
		push_error("GameplayScreen: Failed to load overlay scene '%s'." % scene_path)
		return null

	var instance: Node = packed.instantiate()
	if instance == null:
		push_error("GameplayScreen: Failed to instantiate overlay scene '%s'." % scene_path)
		return null

	instance.name = overlay_name
	add_child(instance)
	return instance


func _wire_overlay_resume_signals(instance: Node, overlay_name: String) -> void:
	for signal_name: String in ["closed", "resumed", "resume_requested"]:
		if instance.has_signal(signal_name):
			var callback: Callable = Callable(self, "_on_overlay_closed").bind(overlay_name)
			if not instance.is_connected(signal_name, callback):
				instance.connect(signal_name, callback)
	if instance.has_signal("main_menu_requested"):
		var menu_cb: Callable = Callable(self, "_on_back_button_pressed")
		if not instance.is_connected("main_menu_requested", menu_cb):
			instance.connect("main_menu_requested", menu_cb)


func _on_overlay_closed(overlay_name: String) -> void:
	if overlay_name == "PauseOverlay":
		_manual_pause_active = false
		_refresh_pause_button_visuals()
	if _completed_daily_review or _session == null or not _session.is_in_progress() or _is_any_blocking_modal_open():
		return
	var time_manager: Node = _resolve_time_manager()
	if time_manager != null and time_manager.has_method("resume"):
		time_manager.call("resume")


func _transition_to_scene_if_exists(scene_path: String) -> void:
	if not ResourceLoader.exists(scene_path):
		print_debug("GameplayScreen: Scene '%s' is not yet present; skipping transition." % scene_path)
		return
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var err: Error = tree.change_scene_to_file(scene_path)
	if err != OK:
		push_error("GameplayScreen: Failed to transition to '%s' (error %d)." % [scene_path, err])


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
	if _game_manager != null and is_instance_valid(_game_manager) and _game_manager.has_method("get_active_session"):
		return _game_manager
	return _lookup_autoload("GameManager", "get_active_session")


func _resolve_time_manager() -> Node:
	if _time_manager != null and is_instance_valid(_time_manager) and _time_manager.has_method("get_formatted_time"):
		return _time_manager
	return _lookup_autoload("TimeManager", "get_formatted_time")


func _resolve_save_manager() -> Node:
	if _save_manager != null and is_instance_valid(_save_manager) and _save_manager.has_method("flush_save"):
		return _save_manager
	return _lookup_autoload("SaveManager", "flush_save")


func _resolve_word_bank() -> Node:
	if _word_bank != null and is_instance_valid(_word_bank) and _word_bank.has_method("is_valid_word"):
		return _word_bank
	return _lookup_autoload("WordBank", "is_valid_word")


func _resolve_daily_manager() -> Node:
	if _daily_manager != null and is_instance_valid(_daily_manager) and _daily_manager.has_method("is_daily_completed"):
		return _daily_manager
	if _daily_manager != null and is_instance_valid(_daily_manager) and _daily_manager.has_method("mark_daily_completed"):
		return _daily_manager
	return _lookup_autoload("DailyManager", "mark_daily_completed")


func _resolve_stats_manager() -> Node:
	if _stats_manager != null and is_instance_valid(_stats_manager) and _stats_manager.has_method("record_run"):
		return _stats_manager
	return _lookup_autoload("StatsManager", "record_run")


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
