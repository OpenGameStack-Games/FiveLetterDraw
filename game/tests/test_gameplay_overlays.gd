extends "res://tests/test_base.gd"

## Unit and integration tests for PauseOverlay, GameOverModal, GameplayScreen run
## completion orchestration, completed Daily Bag summary review routing from MainMenu,
## Web/HTML5 font glyph coverage, and 720x1280 portrait layout bounds.

const PAUSE_SCENE_PATH: String = "res://scenes/pause_overlay.tscn"
const PAUSE_SCRIPT_PATH: String = "res://scripts/pause_overlay.gd"
const GAME_OVER_SCENE_PATH: String = "res://scenes/game_over_modal.tscn"
const GAME_OVER_SCRIPT_PATH: String = "res://scripts/game_over_modal.gd"
const GAMEPLAY_SCENE_PATH: String = "res://scenes/gameplay_screen.tscn"
const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const THEME_PATH: String = "res://resources/theme_1930s.tres"
const DEJAVU_FONT_PATH: String = "res://assets/fonts/DejaVuSans.ttf"
const SYMBOLS_FONT_PATH: String = "res://assets/fonts/NotoSansSymbols-Regular.ttf"
const ICON_PATH: String = "res://assets/icons/icon.png"

const TEST_TEMP_DIR: String = "user://test_gameplay_overlays"

const GameSessionScript: GDScript = preload("res://scripts/game_session.gd")
const DailyManagerScript: GDScript = preload("res://autoloads/daily_manager.gd")
const StatsManagerScript: GDScript = preload("res://autoloads/stats_manager.gd")
const SaveManagerScript: GDScript = preload("res://autoloads/save_manager.gd")
const ShareManagerScript: GDScript = preload("res://autoloads/share_manager.gd")
const TimeManagerScript: GDScript = preload("res://autoloads/time_manager.gd")
const GameManagerScript: GDScript = preload("res://autoloads/game_manager.gd")
const GameplayScreenScript: GDScript = preload("res://scripts/gameplay_screen.gd")


class MockWordBank extends Node:
	var valid_words: Dictionary = {}

	func is_valid_word(word: String) -> bool:
		return valid_words.has(word.strip_edges().to_upper())


class MockTimeManager extends Node:
	signal time_updated(seconds: int, formatted_str: String)

	var elapsed_seconds: int = 0
	var active: bool = false
	var paused: bool = false
	var start_calls: Array[int] = []
	var pause_calls: int = 0
	var resume_calls: int = 0
	var reset_calls: int = 0

	func start(initial_seconds: int = 0) -> void:
		elapsed_seconds = maxi(0, initial_seconds)
		active = true
		paused = false
		start_calls.append(elapsed_seconds)
		time_updated.emit(elapsed_seconds, get_formatted_time())

	func pause() -> void:
		paused = true
		pause_calls += 1

	func resume() -> void:
		paused = false
		resume_calls += 1

	func reset() -> void:
		elapsed_seconds = 0
		active = false
		paused = false
		reset_calls += 1
		time_updated.emit(0, "00:00")

	func is_active() -> bool:
		return active

	func is_manually_paused() -> bool:
		return paused

	func get_elapsed_seconds() -> int:
		return elapsed_seconds

	func get_formatted_time() -> String:
		return TimeManagerAutoLoad.format_time(elapsed_seconds)


class MockSaveManager extends Node:
	var flush_calls: int = 0
	var clear_calls: Array[String] = []
	var daily_save_data: Dictionary = {}

	func flush_save() -> void:
		flush_calls += 1

	func clear_save(mode: String) -> void:
		clear_calls.append(mode)
		if mode == "daily":
			daily_save_data = {}

	func has_save(mode: String) -> bool:
		return mode == "daily" and not daily_save_data.is_empty()

	func load_session(mode: String) -> Dictionary:
		if mode == "daily":
			return daily_save_data.duplicate(true)
		return {}


class MockGameManager extends Node:
	var active_session: GameSession = null
	var start_daily_calls: Array[Dictionary] = []
	var start_free_play_calls: Array[int] = []
	var word_bank_ref: Node = null

	func get_active_session() -> GameSession:
		return active_session

	func has_active_session() -> bool:
		return active_session != null

	func start_daily_run(seed_value: int, utc_date: String) -> GameSession:
		start_daily_calls.append({"seed": seed_value, "utc_date": utc_date})
		var session: GameSession = GameSessionScript.new(word_bank_ref) as GameSession
		session.start_new_run(GameSessionScript.MODE_DAILY, seed_value, utc_date)
		active_session = session
		return session

	func start_free_play_run(seed_value: int) -> GameSession:
		start_free_play_calls.append(seed_value)
		var session: GameSession = GameSessionScript.new(word_bank_ref) as GameSession
		session.start_new_run(GameSessionScript.MODE_FREE_PLAY, seed_value, "")
		active_session = session
		return session


class MockDailyManager extends Node:
	var utc_date: String = "2026-12-23"
	var countdown: String = "05:12:34"
	var completed: bool = false
	var record: Dictionary = {}
	var mark_calls: Array[Dictionary] = []

	func purge_stale_daily_save(_current_utc_date: String = "") -> bool:
		return false

	func is_daily_completed(_date_str: String = "") -> bool:
		return completed

	func get_current_utc_date_string() -> String:
		return utc_date

	func get_formatted_countdown_to_next_utc() -> String:
		return countdown

	func get_daily_record(_date_str: String = "") -> Dictionary:
		return record.duplicate(true)

	func mark_daily_completed(date_str: String, summary: Dictionary) -> bool:
		mark_calls.append({"date": date_str, "summary": summary.duplicate(true)})
		completed = true
		record = summary.duplicate(true)
		return true


class MockShareManager extends Node:
	var share_calls: Array[Dictionary] = []
	var next_result: Dictionary = {
		"text": "Five Letter Draw 2026-12-23",
		"clipboard_copied": true,
		"native_triggered": false,
	}

	func share_daily_results(summary: Dictionary, _share_url: String = "") -> Dictionary:
		share_calls.append(summary.duplicate(true))
		return next_result.duplicate(true)


func before_each() -> void:
	GameplayScreenScript.clear_pending_completed_daily_review()
	_remove_temp_dir(TEST_TEMP_DIR)


func after_each() -> void:
	GameplayScreenScript.clear_pending_completed_daily_review()
	_remove_temp_dir(TEST_TEMP_DIR)


func cleanup() -> void:
	GameplayScreenScript.clear_pending_completed_daily_review()
	_remove_temp_dir(TEST_TEMP_DIR)


func test_pause_overlay_structure_opaque_concealment_and_controls() -> void:
	assert_file_exists(PAUSE_SCENE_PATH, "pause_overlay.tscn must exist.")
	assert_file_exists(PAUSE_SCRIPT_PATH, "pause_overlay.gd must exist.")

	var pause_overlay: PauseOverlay = _instantiate_pause_overlay()
	assert_not_null(pause_overlay, "pause_overlay.tscn must instantiate as PauseOverlay.")
	if pause_overlay == null:
		return

	var tm: MockTimeManager = MockTimeManager.new()
	var sm: MockSaveManager = MockSaveManager.new()
	var gm: MockGameManager = MockGameManager.new()
	pause_overlay.set_managers(tm, sm, gm)
	test_root_window.add_child(pause_overlay)
	pause_overlay._ready()

	assert_false(pause_overlay.visible, "PauseOverlay must start hidden.")
	assert_eq(pause_overlay.mouse_filter, Control.MOUSE_FILTER_STOP, "PauseOverlay must block pointer events.")

	var backdrop: ColorRect = pause_overlay.get_node_or_null("Backdrop") as ColorRect
	assert_not_null(backdrop, "PauseOverlay Backdrop ColorRect must exist.")
	if backdrop != null:
		assert_true(backdrop.color.is_equal_approx(ThemeConstants.COLOR_BG_DARK), "Backdrop must match #121212.")
		assert_approx(backdrop.color.a, 1.0, 0.0001, "Backdrop alpha must be 100% opaque (1.0) to conceal tiles.")
		assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_STOP, "Backdrop must stop mouse input.")

	var safe_area: SafeAreaLayout = pause_overlay.get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	var mascot: TextureRect = pause_overlay.get_node_or_null("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/MascotRect") as TextureRect
	var title_label: Label = pause_overlay.get_node_or_null("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/TitleLabel") as Label
	var subtitle_label: Label = pause_overlay.get_node_or_null("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/ModeSubtitleLabel") as Label
	var resume_btn: Button = pause_overlay.get_node_or_null("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/ResumeButton") as Button
	var menu_btn: Button = pause_overlay.get_node_or_null("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/MainMenuButton") as Button
	assert_not_null(safe_area, "PauseOverlay must wrap contents in SafeAreaLayout.")
	assert_not_null(mascot, "PauseOverlay MascotRect must exist.")
	if mascot != null and mascot.texture != null:
		assert_eq(mascot.texture.resource_path, ICON_PATH, "PauseOverlay mascot must use icon.png.")
	if title_label != null:
		assert_eq(title_label.text, "PAUSED", "PauseOverlay header must display 'PAUSED'.")
	if resume_btn != null:
		assert_eq(resume_btn.text, "▶ Resume", "ResumeButton must display '▶ Resume'.")
	if menu_btn != null:
		assert_eq(menu_btn.text, "Main Menu", "MainMenuButton must display 'Main Menu'.")

	# Track signals via Array wrapper (GDScript lambdas capture primitives by value).
	var resumed_count: Array[int] = [0]
	var menu_count: Array[int] = [0]
	pause_overlay.resumed.connect(func() -> void: resumed_count[0] += 1)
	pause_overlay.main_menu_requested.connect(func() -> void: menu_count[0] += 1)

	# Daily mode subtitle + ResumeButton flow.
	tm.start(55)
	tm.pause()
	pause_overlay.set_mode_from_session("daily", "2026-12-23")
	pause_overlay.open_modal()
	assert_true(pause_overlay.visible, "open_modal() must reveal PauseOverlay.")
	assert_eq(subtitle_label.text, "Daily Bag [2026-12-23]", "Daily subtitle must format cleanly.")
	resume_btn.pressed.emit()
	assert_false(pause_overlay.visible, "ResumeButton must hide PauseOverlay.")
	assert_false(tm.paused, "ResumeButton must call TimeManager.resume().")
	assert_eq(tm.resume_calls, 1, "ResumeButton must call resume() once.")
	assert_eq(resumed_count[0], 1, "ResumeButton must emit resumed signal.")

	# Escape (ui_cancel) dismissal resumes active play.
	tm.pause()
	pause_overlay.set_mode_from_session("free_play", "")
	pause_overlay.open_modal()
	assert_eq(subtitle_label.text, "Free Play", "Free Play subtitle must display 'Free Play'.")
	var cancel_event: InputEventAction = InputEventAction.new()
	cancel_event.action = "ui_cancel"
	cancel_event.pressed = true
	pause_overlay._unhandled_input(cancel_event)
	assert_false(pause_overlay.visible, "ui_cancel (Escape) must hide PauseOverlay.")
	assert_false(tm.paused, "ui_cancel must call TimeManager.resume().")
	assert_eq(resumed_count[0], 2, "ui_cancel must emit resumed signal.")

	# Android hardware Back dismissal resumes active play.
	tm.pause()
	pause_overlay.open_modal()
	pause_overlay.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(pause_overlay.visible, "Android Back must hide PauseOverlay.")
	assert_eq(resumed_count[0], 3, "Android Back must emit resumed signal.")

	# MainMenuButton flushes save, keeps timer paused, and emits main_menu_requested.
	tm.pause()
	var paused_before_menu: int = tm.resume_calls
	pause_overlay.open_modal()
	menu_btn.pressed.emit()
	assert_eq(sm.flush_calls, 1, "MainMenuButton must call SaveManager.flush_save().")
	assert_true(tm.paused, "MainMenuButton must keep TimeManager paused.")
	assert_eq(tm.resume_calls, paused_before_menu, "MainMenuButton must not resume TimeManager.")
	assert_eq(menu_count[0], 1, "MainMenuButton must emit main_menu_requested.")

	_free_nodes([pause_overlay, tm, sm, gm])


func test_pause_overlay_dynamic_sibling_lookup() -> void:
	var tm: MockTimeManager = MockTimeManager.new()
	tm.name = "TimeManager"
	var sm: MockSaveManager = MockSaveManager.new()
	sm.name = "SaveManager"
	var gm: MockGameManager = MockGameManager.new()
	gm.name = "GameManager"
	test_root_window.add_child(tm)
	test_root_window.add_child(sm)
	test_root_window.add_child(gm)

	var pause_overlay: PauseOverlay = _instantiate_pause_overlay()
	test_root_window.add_child(pause_overlay)
	pause_overlay._ready()

	tm.start(10)
	tm.pause()
	pause_overlay.open_modal()
	(pause_overlay.get_node("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/MainMenuButton") as Button).pressed.emit()
	assert_eq(sm.flush_calls, 1, "PauseOverlay must find SaveManager sibling dynamically.")
	assert_true(tm.paused, "PauseOverlay must keep TimeManager sibling paused.")

	(pause_overlay.get_node("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/ResumeButton") as Button).pressed.emit()
	assert_false(tm.paused, "PauseOverlay must find TimeManager sibling dynamically on Resume.")

	_free_nodes([pause_overlay, tm, sm, gm])


func test_game_over_modal_free_play_and_daily_states() -> void:
	assert_file_exists(GAME_OVER_SCENE_PATH, "game_over_modal.tscn must exist.")
	assert_file_exists(GAME_OVER_SCRIPT_PATH, "game_over_modal.gd must exist.")

	var modal: GameOverModal = _instantiate_game_over_modal()
	assert_not_null(modal, "game_over_modal.tscn must instantiate as GameOverModal.")
	if modal == null:
		return

	var wb: MockWordBank = MockWordBank.new()
	var gm: MockGameManager = MockGameManager.new()
	gm.word_bank_ref = wb
	var tm: MockTimeManager = MockTimeManager.new()
	var dm: MockDailyManager = MockDailyManager.new()
	var sh: MockShareManager = MockShareManager.new()
	modal.set_managers(gm, tm, dm, sh)
	test_root_window.add_child(modal)
	modal._ready()

	var base: String = "SafeAreaLayout/CenterContainer/CardPanel/CardVBox"
	var title_lbl: Label = modal.get_node(base + "/HeaderVBox/TitleLabel") as Label
	var bonus_lbl: Label = modal.get_node(base + "/HeaderVBox/BonusCalloutLabel") as Label
	var subtitle_lbl: Label = modal.get_node(base + "/HeaderVBox/ModeSubtitleLabel") as Label
	var score_lbl: Label = modal.get_node(base + "/MetricsGrid/ScoreCard/ScoreVBox/FinalScoreValue") as Label
	var words_lbl: Label = modal.get_node(base + "/MetricsGrid/WordsCard/WordsVBox/WordsBuiltValue") as Label
	var best_lbl: Label = modal.get_node(base + "/MetricsGrid/BestWordCard/BestWordVBox/BestWordValue") as Label
	var time_lbl: Label = modal.get_node(base + "/MetricsGrid/TimeCard/TimeVBox/ActiveTimeValue") as Label
	var countdown_lbl: Label = modal.get_node(base + "/CountdownLabel") as Label
	var share_status_lbl: Label = modal.get_node(base + "/ShareStatusLabel") as Label
	var share_btn: Button = modal.get_node(base + "/ShareButton") as Button
	var play_again_btn: Button = modal.get_node(base + "/PlayAgainButton") as Button
	var stats_btn: Button = modal.get_node(base + "/SecondaryButtonsRow/StatsButton") as Button
	var menu_btn: Button = modal.get_node(base + "/SecondaryButtonsRow/MainMenuButton") as Button
	var timer: Timer = modal.get_node("CountdownTimer") as Timer

	var backdrop: ColorRect = modal.get_node("Backdrop") as ColorRect
	assert_true(backdrop.color.is_equal_approx(ThemeConstants.COLOR_BG_DARK), "GameOverModal backdrop must be #121212.")
	assert_eq(modal.mouse_filter, Control.MOUSE_FILTER_STOP, "GameOverModal must block pointer events.")

	# 1. Free Play normal run with 0 words built and nested empty best_word dict.
	modal.setup({
		"mode": "free_play",
		"score": 0,
		"words_built": 0,
		"best_word": {},
		"elapsed_seconds": 45,
		"full_bag_cleared": false,
	})
	modal.open_modal()
	assert_true(modal.visible, "open_modal() must show GameOverModal.")
	assert_eq(title_lbl.text, "RUN COMPLETE", "Non-clear run must display 'RUN COMPLETE'.")
	assert_false(bonus_lbl.visible, "Bonus callout must stay hidden when full_bag_cleared == false.")
	assert_eq(subtitle_lbl.text, "FREE PLAY", "Free Play subtitle mismatch.")
	assert_eq(score_lbl.text, "0", "Final Score must show whole integer.")
	assert_eq(words_lbl.text, "0/20", "Words Built must show '0/20'.")
	assert_eq(best_lbl.text, "---", "0 words built must display '---' for Best Word.")
	assert_eq(time_lbl.text, "00:45", "Elapsed time < 3600s must format as MM:SS.")
	assert_true(play_again_btn.visible, "Free Play must show PlayAgainButton.")
	assert_false(share_btn.visible, "Free Play must hide ShareButton.")
	assert_false(countdown_lbl.visible, "Free Play must hide CountdownLabel.")
	assert_false(share_status_lbl.visible, "Free Play must hide ShareStatusLabel.")
	assert_true(stats_btn.visible, "Free Play must show StatsButton.")
	assert_true(menu_btn.visible, "Free Play must show MainMenuButton.")

	# Verify Play Again starts a fresh Free Play run, resets/starts timer at 0, and closes modal.
	var play_again_count: Array[int] = [0]
	modal.play_again_requested.connect(func() -> void: play_again_count[0] += 1)
	play_again_btn.pressed.emit()
	assert_false(modal.visible, "PlayAgainButton must close GameOverModal.")
	assert_eq(gm.start_free_play_calls.size(), 1, "PlayAgainButton must start a fresh Free Play run.")
	assert_gt(float(gm.start_free_play_calls[0]), 0.0, "PlayAgainButton seed must be positive.")
	assert_eq(tm.start_calls, [0], "PlayAgainButton must start TimeManager at 0.")
	assert_eq(play_again_count[0], 1, "PlayAgainButton must emit play_again_requested.")

	# 2. Daily Bag Full Bag Clear with flat DailyManager fields and elapsed >= 3600s.
	dm.countdown = "03:04:05"
	modal.setup({
		"mode": "daily",
		"utc_date": "2026-12-23",
		"score": 412.0,
		"words_built": 20.0,
		"best_word": "quart",
		"best_word_score": 38.0,
		"elapsed_seconds": 3665.0,
		"full_bag_cleared": true,
	})
	modal.open_modal()
	assert_eq(title_lbl.text, "FULL BAG CLEAR!", "Full Bag Clear must show 'FULL BAG CLEAR!'.")
	assert_true(
		title_lbl.get_theme_color("font_color").is_equal_approx(ThemeConstants.COLOR_VALID_WORD),
		"Full Bag Clear title must use COLOR_VALID_WORD."
	)
	assert_true(bonus_lbl.visible, "Full Bag Clear must show +100 bonus callout.")
	assert_contains(bonus_lbl.text, "+100", "Bonus callout must mention +100.")
	assert_eq(subtitle_lbl.text, "DAILY BAG • 2026-12-23", "Daily subtitle must show UTC date.")
	assert_eq(score_lbl.text, "412", "JSON float score must render as whole integer.")
	assert_eq(words_lbl.text, "20/20", "Words Built must render as '20/20'.")
	assert_eq(best_lbl.text, "QUART (+38)", "Flat best_word fields must normalize to 'QUART (+38)'.")
	assert_eq(time_lbl.text, "01:01:05", "Elapsed time >= 3600s must format as HH:MM:SS.")
	assert_true(share_btn.visible, "Daily mode must show ShareButton.")
	assert_true(countdown_lbl.visible, "Daily mode must show CountdownLabel.")
	assert_eq(countdown_lbl.text, "Next Daily Bag in 03:04:05", "CountdownLabel mismatch.")
	assert_false(play_again_btn.visible, "Daily mode must hide PlayAgainButton.")

	# Live countdown updates on timer tick.
	dm.countdown = "03:04:04"
	timer.timeout.emit()
	assert_eq(countdown_lbl.text, "Next Daily Bag in 03:04:04", "Countdown timer tick must update label.")

	# Share Results invokes ShareManager and displays confirmation feedback.
	share_btn.pressed.emit()
	assert_eq(sh.share_calls.size(), 1, "ShareButton must invoke ShareManager.share_daily_results().")
	assert_eq(share_status_lbl.text, "Copied to clipboard!", "Clipboard copy must show 'Copied to clipboard!'.")
	assert_approx(share_status_lbl.modulate.a, 1.0, 0.001, "Share confirmation must be visible.")

	# Verify unavailable share reports cleanly without falsely claiming clipboard copy.
	sh.next_result = {"text": "test", "clipboard_copied": false, "native_triggered": false}
	share_btn.pressed.emit()
	assert_eq(share_status_lbl.text, "Share unavailable", "Failed share must show 'Share unavailable'.")

	# Verify nested GameSession best_word dict formatting works identically.
	modal.setup({
		"mode": "daily",
		"utc_date": "2026-12-23",
		"score": 95,
		"words_built": 5,
		"best_word": {"word": "apple", "score": 20, "bonus_slot": 0},
		"elapsed_seconds": 120,
		"full_bag_cleared": false,
	})
	assert_eq(best_lbl.text, "APPLE (+20)", "Nested best_word dict must normalize to 'APPLE (+20)'.")
	assert_eq(share_status_lbl.text, "", "Re-setting summary must clear prior share status text.")
	assert_approx(share_status_lbl.modulate.a, 0.0, 0.001, "Re-setting summary must hide prior share status.")

	# Verify Statistics and Main Menu signals.
	var stats_count: Array[int] = [0]
	var menu_count: Array[int] = [0]
	modal.statistics_requested.connect(func() -> void: stats_count[0] += 1)
	modal.main_menu_requested.connect(func() -> void: menu_count[0] += 1)
	stats_btn.pressed.emit()
	menu_btn.pressed.emit()
	assert_eq(stats_count[0], 1, "StatsButton must emit statistics_requested.")
	assert_eq(menu_count[0], 1, "MainMenuButton must emit main_menu_requested.")

	_free_nodes([modal, wb, gm, tm, dm, sh])


func test_gameplay_screen_run_completion_orchestration_daily_and_free_play() -> void:
	# Part 1: Live Daily Bag completion records stats, marks Daily completed, clears save, and opens GameOverModal.
	var wb: MockWordBank = MockWordBank.new()
	wb.valid_words["APPLE"] = true
	var real_gm: GameManagerAutoLoad = GameManagerScript.new() as GameManagerAutoLoad
	real_gm.set_word_bank(wb)
	var real_tm: TimeManagerAutoLoad = TimeManagerScript.new() as TimeManagerAutoLoad
	var real_save: SaveManagerAutoLoad = SaveManagerScript.new() as SaveManagerAutoLoad
	real_save.set_save_dir(TEST_TEMP_DIR.path_join("saves"))
	real_save.set_game_manager(real_gm)
	real_save.set_time_manager(real_tm)
	var real_daily: DailyManagerAutoLoad = DailyManagerScript.new() as DailyManagerAutoLoad
	real_daily.set_ledger_path(TEST_TEMP_DIR.path_join("daily_records.json"))
	real_daily.set_save_manager(real_save)
	var real_stats: StatsManagerAutoLoad = StatsManagerScript.new() as StatsManagerAutoLoad
	real_stats.set_stats_path(TEST_TEMP_DIR.path_join("stats.json"))
	var real_share: ShareManagerAutoLoad = ShareManagerScript.new() as ShareManagerAutoLoad
	var copied_texts: Array[String] = []
	real_share.set_platform_override(ShareManagerScript.PLATFORM_DESKTOP)
	real_share.set_daily_manager(real_daily)
	real_share.set_clipboard_handler(func(text: String) -> bool:
		copied_texts.append(text)
		return true
	)

	var daily_session: GameSession = _make_custom_session(
		wb,
		GameSessionScript.MODE_DAILY,
		"2026-12-23",
		["A", "P", "P", "L", "E", "", "", "", "", "", "", ""],
		[],
		4,
		3,
		0,
		[],
		0
	)
	real_gm._attach_session(daily_session)
	real_tm.start(123)
	assert_true(real_save.save_session("daily", daily_session.to_dict()), "Daily fixture save must persist.")

	var screen: GameplayScreen = _instantiate_gameplay_screen(
		real_gm, real_tm, real_save, wb, real_daily, real_stats, real_share
	)
	var pause_overlay: PauseOverlay = screen.get_node("PauseOverlay") as PauseOverlay
	var game_over_modal: GameOverModal = screen.get_node("GameOverModal") as GameOverModal

	# PauseButton opens PauseOverlay with Daily mode subtitle and pauses TimeManager.
	(screen.get_node("SafeAreaLayout/ContentVBox/HeaderRow/PauseButton") as Button).pressed.emit()
	assert_true(pause_overlay.visible, "PauseButton must open PauseOverlay.")
	assert_true(real_tm.is_manually_paused(), "PauseButton must pause TimeManager.")
	assert_eq(pause_overlay.get_mode_subtitle(), "Daily Bag [2026-12-23]", "PauseOverlay subtitle must match Daily Bag.")
	(pause_overlay.get_node("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/ResumeButton") as Button).pressed.emit()
	assert_false(pause_overlay.visible, "ResumeButton must hide PauseOverlay.")
	assert_false(real_tm.is_manually_paused(), "ResumeButton must resume TimeManager.")

	# Finish Daily run via FinishConfirmModal.
	(screen.get_node("SafeAreaLayout/ContentVBox/TacticalActionsRow/FinishButton") as Button).pressed.emit()
	(screen.get_node("FinishConfirmModal/SafeAreaLayout/CenterContainer/CardPanel/CardVBox/ButtonRow/ConfirmFinishButton") as Button).pressed.emit()

	assert_true(real_tm.is_manually_paused(), "Run completion must pause TimeManager.")
	assert_true(game_over_modal.visible, "Run completion must open GameOverModal.")
	assert_eq(game_over_modal.get_mode(), "daily", "GameOverModal must open in daily mode.")
	assert_eq(int(game_over_modal.get_summary().get("elapsed_seconds", -1)), 123, "Final summary must include TimeManager elapsed_seconds.")
	assert_true(real_daily.is_daily_completed("2026-12-23"), "DailyManager must lock completed UTC date.")
	assert_eq(int(real_daily.get_daily_record("2026-12-23")["elapsed_seconds"]), 123, "Daily ledger must store final elapsed time.")
	assert_false(real_save.has_save("daily"), "Completed daily save slot must be cleared so tomorrow rolls over cleanly.")
	assert_eq(int(real_stats.get_mode_stats("daily")["games_played"]), 1, "StatsManager must record Daily run once.")

	# Pressing ShareButton invokes ShareManager and displays confirmation.
	(game_over_modal.get_node("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/ShareButton") as Button).pressed.emit()
	assert_eq(copied_texts.size(), 1, "Daily GameOverModal ShareButton must copy spoiler-free share text.")
	assert_eq(game_over_modal.get_share_status_text(), "Copied to clipboard!", "Share status must confirm clipboard copy.")

	# Part 2: Live Free Play completion records stats, clears free_play save, and Play Again restarts cleanly.
	var fp_session: GameSession = _make_custom_session(
		wb,
		GameSessionScript.MODE_FREE_PLAY,
		"",
		["A", "P", "P", "L", "E", "S", "T", "R", "O", "N", "I", "C"],
		["D", "G", "B", "M"],
		0,
		3,
		0
	)
	real_gm._attach_session(fp_session)
	real_tm.start(77)
	assert_true(real_save.save_session("free_play", fp_session.to_dict()), "Free Play fixture save must persist.")
	screen.bind_session(fp_session)

	(screen.get_node("SafeAreaLayout/ContentVBox/TacticalActionsRow/FinishButton") as Button).pressed.emit()
	(screen.get_node("FinishConfirmModal/SafeAreaLayout/CenterContainer/CardPanel/CardVBox/ButtonRow/ConfirmFinishButton") as Button).pressed.emit()

	assert_true(game_over_modal.visible, "Free Play completion must open GameOverModal.")
	assert_eq(game_over_modal.get_mode(), "free_play", "GameOverModal must open in free_play mode.")
	assert_false(real_save.has_save("free_play"), "Free Play completion must clear save_freeplay.json.")
	assert_eq(int(real_stats.get_mode_stats("free_play")["games_played"]), 1, "StatsManager must record Free Play run.")
	assert_eq(int(real_stats.get_mode_stats("daily")["games_played"]), 1, "Daily stats bucket must stay segregated.")

	# Back button after run completion must not resurrect the cleared Free Play save.
	(screen.get_node("SafeAreaLayout/ContentVBox/HeaderRow/BackButton") as Button).pressed.emit()
	assert_false(real_save.has_save("free_play"), "BackButton after completion must not re-save free_play.")

	# Play Again starts a fresh Free Play run and rebinds GameplayScreen cleanly.
	(game_over_modal.get_node("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/PlayAgainButton") as Button).pressed.emit()
	assert_false(game_over_modal.visible, "PlayAgainButton must close GameOverModal.")
	assert_ne(screen.get_session(), fp_session, "GameplayScreen must rebind to the new GameSession.")
	assert_true(screen.get_session().is_in_progress(), "New Free Play session must be in progress.")
	assert_eq(real_tm.get_elapsed_seconds(), 0, "Play Again must restart TimeManager at 0.")

	_free_nodes([screen, real_gm, real_tm, real_save, real_daily, real_stats, real_share, wb])


func test_completed_daily_summary_review_routing_no_duplicate_stats() -> void:
	var wb: MockWordBank = MockWordBank.new()
	var real_gm: GameManagerAutoLoad = GameManagerScript.new() as GameManagerAutoLoad
	real_gm.set_word_bank(wb)
	var real_tm: TimeManagerAutoLoad = TimeManagerScript.new() as TimeManagerAutoLoad
	var real_save: SaveManagerAutoLoad = SaveManagerScript.new() as SaveManagerAutoLoad
	real_save.set_save_dir(TEST_TEMP_DIR.path_join("saves"))
	var real_daily: DailyManagerAutoLoad = DailyManagerScript.new() as DailyManagerAutoLoad
	real_daily.set_ledger_path(TEST_TEMP_DIR.path_join("daily_records.json"))
	real_daily.set_save_manager(real_save)
	var real_stats: StatsManagerAutoLoad = StatsManagerScript.new() as StatsManagerAutoLoad
	real_stats.set_stats_path(TEST_TEMP_DIR.path_join("stats.json"))
	var real_share: ShareManagerAutoLoad = ShareManagerScript.new() as ShareManagerAutoLoad
	var copied_texts: Array[String] = []
	real_share.set_platform_override(ShareManagerScript.PLATFORM_DESKTOP)
	real_share.set_daily_manager(real_daily)
	real_share.set_clipboard_handler(func(text: String) -> bool:
		copied_texts.append(text)
		return true
	)

	var today_utc: String = real_daily.get_current_utc_date_string()
	var completed_summary: Dictionary = {
		"mode": "daily",
		"utc_date": today_utc,
		"score": 284,
		"words_built": 20,
		"best_word": {"word": "QUART", "score": 32, "bonus_slot": 0},
		"elapsed_seconds": 315,
		"full_bag_cleared": true,
	}
	assert_true(real_stats.record_run("daily", completed_summary), "Initial Daily stats entry should persist.")
	assert_true(real_daily.mark_daily_completed(today_utc, completed_summary), "Initial Daily completion ledger entry should persist.")

	# MainMenu completed Daily click preserves daily_requested(true) and TimeManager.reset().
	var menu_packed: PackedScene = load(MAIN_MENU_SCENE_PATH) as PackedScene
	var menu: MainMenu = menu_packed.instantiate() as MainMenu
	menu.set_managers(real_daily, real_save, real_gm, real_tm)
	var review_signals: Array[bool] = []
	menu.daily_requested.connect(func(is_review: bool) -> void: review_signals.append(is_review))
	real_tm.start(90)
	test_root_window.add_child(menu)
	menu._ready()
	(menu.get_node("SafeAreaLayout/ContentVBox/DailyButton") as Button).pressed.emit()
	assert_eq(review_signals, [true], "Completed Daily click must emit daily_requested(true).")
	assert_false(real_tm.is_active(), "Completed Daily click must call TimeManager.reset().")
	menu.free()

	# Simulate the queued completed-Daily review transition into GameplayScreen.
	GameplayScreenScript.request_completed_daily_review()
	var screen: GameplayScreen = _instantiate_gameplay_screen(
		real_gm, real_tm, real_save, wb, real_daily, real_stats, real_share
	)
	var game_over_modal: GameOverModal = screen.get_node("GameOverModal") as GameOverModal

	assert_true(screen.is_completed_daily_review(), "GameplayScreen must enter completed Daily review mode.")
	assert_false(GameplayScreenScript.has_pending_completed_daily_review(), "Pending review flag must be consumed on _ready().")
	assert_null(real_gm.get_active_session(), "Review mode must not start a fallback Free Play session.")
	assert_false(real_tm.is_counting(), "TimeManager must remain frozen during completed Daily review.")
	assert_true(game_over_modal.visible, "GameOverModal must open immediately in completed Daily review mode.")
	assert_eq(game_over_modal.get_mode(), "daily", "Review GameOverModal must use daily mode.")
	assert_eq(int(game_over_modal.get_summary().get("score", 0)), 284, "Review must load completed Daily record from DailyManager.")
	assert_eq(int(real_stats.get_mode_stats("daily")["games_played"]), 1, "Review mode must never record duplicate stats.")

	# Gameplay action buttons must be disabled during review.
	for btn_path: String in [
		"SafeAreaLayout/ContentVBox/HeaderRow/PauseButton",
		"SafeAreaLayout/ContentVBox/PrimaryActionsRow/BackspaceButton",
		"SafeAreaLayout/ContentVBox/PrimaryActionsRow/ClearButton",
		"SafeAreaLayout/ContentVBox/PrimaryActionsRow/SubmitButton",
		"SafeAreaLayout/ContentVBox/TacticalActionsRow/ShuffleButton",
		"SafeAreaLayout/ContentVBox/TacticalActionsRow/SwapButton",
		"SafeAreaLayout/ContentVBox/TacticalActionsRow/DiscardButton",
		"SafeAreaLayout/ContentVBox/TacticalActionsRow/FinishButton",
	]:
		var btn: Button = screen.get_node_or_null(btn_path) as Button
		assert_not_null(btn, "Control must exist: %s" % btn_path)
		if btn != null:
			assert_true(btn.disabled, "Button '%s' must be disabled in completed Daily review mode." % btn.name)

	# Share Results must stay active and spoiler-free.
	(game_over_modal.get_node("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/ShareButton") as Button).pressed.emit()
	assert_eq(copied_texts.size(), 1, "Share Results must work in completed Daily review mode.")
	assert_false(copied_texts[0].contains("QUART"), "Share text must remain spoiler-free.")
	assert_contains(copied_texts[0], "★ FULL BAG CLEAR!", "Share text must retain Full Bag Clear badge.")

	_free_nodes([screen, real_gm, real_tm, real_save, real_daily, real_stats, real_share, wb])


func test_font_fallbacks_symbols_and_720x1280_layout_bounds() -> void:
	var theme: Theme = load(THEME_PATH) as Theme
	assert_not_null(theme, "theme_1930s.tres must load.")
	if theme != null and theme.default_font != null:
		for ch: String in ["▶", "★", "•"]:
			assert_true(theme.default_font.has_char(ord(ch)), "theme_1930s.tres default_font must contain '%s' (U+%04X)." % [ch, ord(ch)])

	var pause_overlay: PauseOverlay = _instantiate_pause_overlay()
	var game_over_modal: GameOverModal = _instantiate_game_over_modal()
	test_root_window.add_child(pause_overlay)
	test_root_window.add_child(game_over_modal)
	pause_overlay._ready()
	game_over_modal._ready()

	# Check FontVariation invariants and Unicode glyph support on both overlays.
	var font_checks: Array[Dictionary] = [
		{"node": pause_overlay.get_node("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/TitleLabel"), "glyphs": "PAUSED"},
		{"node": pause_overlay.get_node("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/ResumeButton"), "glyphs": "▶ Resume"},
		{"node": game_over_modal.get_node("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/HeaderVBox/TitleLabel"), "glyphs": "FULL BAG CLEAR!"},
		{"node": game_over_modal.get_node("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/HeaderVBox/BonusCalloutLabel"), "glyphs": "★ +100 Bonus"},
		{"node": game_over_modal.get_node("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/HeaderVBox/ModeSubtitleLabel"), "glyphs": "DAILY BAG • 2026-12-23"},
	]
	for check: Dictionary in font_checks:
		var ctrl: Control = check["node"] as Control
		var glyphs: String = check["glyphs"] as String
		var ctrl_font: Font = ctrl.get_theme_font("font")
		assert_not_null(ctrl_font, "Control '%s' must resolve a valid font." % ctrl.name)
		assert_false(ctrl_font is SystemFont, "Control '%s' must not use SystemFont." % ctrl.name)
		if ctrl_font is FontVariation:
			var fv: FontVariation = ctrl_font as FontVariation
			assert_not_null(fv.base_font, "FontVariation on '%s' must bind base_font." % ctrl.name)
			var fb_paths: Array[String] = []
			for fb: Font in fv.fallbacks:
				if fb != null:
					fb_paths.append(fb.resource_path)
			assert_true(SYMBOLS_FONT_PATH in fb_paths, "'%s' must include NotoSansSymbols-Regular.ttf fallback." % ctrl.name)
			assert_true(DEJAVU_FONT_PATH in fb_paths, "'%s' must include DejaVuSans.ttf fallback." % ctrl.name)
		for i: int in range(glyphs.length()):
			var ch: String = glyphs[i]
			assert_true(ctrl_font.has_char(ord(ch)), "'%s' font must support glyph '%s' (U+%04X)." % [ctrl.name, ch, ord(ch)])

	# Verify PauseOverlay fits comfortably inside 720x1280 safe area.
	var pause_safe: SafeAreaLayout = pause_overlay.get_node("SafeAreaLayout") as SafeAreaLayout
	var pause_card: PanelContainer = pause_overlay.get_node("SafeAreaLayout/CenterContainer/CardPanel") as PanelContainer
	pause_safe._ready()
	pause_safe.apply_insets({"left": 0, "top": 0, "right": 0, "bottom": 0})
	var pause_min: Vector2 = pause_card.get_combined_minimum_size()
	assert_lte(pause_min.x, 720.0 - float(pause_safe.base_margin_left + pause_safe.base_margin_right), "PauseOverlay CardPanel width must fit 720px viewport.")
	assert_lte(pause_min.y, 1280.0 - float(pause_safe.base_margin_top + pause_safe.base_margin_bottom), "PauseOverlay CardPanel height must fit 1280px viewport.")

	# Verify GameOverModal fits comfortably inside 720x1280 safe area in Daily Full Bag Clear mode.
	var over_safe: SafeAreaLayout = game_over_modal.get_node("SafeAreaLayout") as SafeAreaLayout
	var over_card: PanelContainer = game_over_modal.get_node("SafeAreaLayout/CenterContainer/CardPanel") as PanelContainer
	over_safe._ready()
	over_safe.apply_insets({"left": 0, "top": 0, "right": 0, "bottom": 0})
	game_over_modal.setup({
		"mode": "daily",
		"utc_date": "2026-12-23",
		"score": 412,
		"words_built": 20,
		"best_word": {"word": "QUART", "score": 38, "bonus_slot": 0},
		"elapsed_seconds": 3665,
		"full_bag_cleared": true,
	})
	game_over_modal.open_modal()
	var over_min: Vector2 = over_card.get_combined_minimum_size()
	assert_lte(over_min.x, 720.0 - float(over_safe.base_margin_left + over_safe.base_margin_right), "GameOverModal CardPanel width must fit 720px viewport.")
	assert_lte(over_min.y, 1280.0 - float(over_safe.base_margin_top + over_safe.base_margin_bottom), "GameOverModal CardPanel height must fit 1280px viewport.")

	_free_nodes([pause_overlay, game_over_modal])


func _instantiate_pause_overlay() -> PauseOverlay:
	var packed: PackedScene = load(PAUSE_SCENE_PATH) as PackedScene
	if packed == null:
		return null
	return packed.instantiate() as PauseOverlay


func _instantiate_game_over_modal() -> GameOverModal:
	var packed: PackedScene = load(GAME_OVER_SCENE_PATH) as PackedScene
	if packed == null:
		return null
	return packed.instantiate() as GameOverModal


func _instantiate_gameplay_screen(
	gm: Node,
	tm: Node,
	sm: Node,
	wb: Node,
	dm: Node,
	stats: Node,
	share: Node
) -> GameplayScreen:
	var packed: PackedScene = load(GAMEPLAY_SCENE_PATH) as PackedScene
	if packed == null:
		return null
	var screen: GameplayScreen = packed.instantiate() as GameplayScreen
	if screen == null:
		return null

	screen.set_managers(gm, tm, sm, wb, dm, stats, share)
	test_root_window.add_child(screen)

	var safe_area: SafeAreaLayout = screen.get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	if safe_area != null:
		safe_area._ready()
	var pause_overlay: PauseOverlay = screen.get_node_or_null("PauseOverlay") as PauseOverlay
	if pause_overlay != null:
		pause_overlay._ready()
	var game_over_modal: GameOverModal = screen.get_node_or_null("GameOverModal") as GameOverModal
	if game_over_modal != null:
		game_over_modal._ready()

	var word_stage: WordStage = screen.get_node_or_null("SafeAreaLayout/ContentVBox/WordStage") as WordStage
	if word_stage != null:
		for i: int in range(WordStage.WORD_LENGTH):
			var slot_tile: LetterTile = word_stage.get_node_or_null("SlotsRow/Slot%d" % i) as LetterTile
			if slot_tile != null:
				slot_tile._ready()
		word_stage._ready()

	var tile_rack: TileRack = screen.get_node_or_null("SafeAreaLayout/ContentVBox/TileRack") as TileRack
	if tile_rack != null:
		for i: int in range(TileRack.RACK_SIZE):
			var rack_tile: LetterTile = tile_rack.get_node_or_null("Tile%d" % i) as LetterTile
			if rack_tile != null:
				rack_tile._ready()
		tile_rack._ready()

	screen._ready()
	return screen


func _make_custom_session(
	wb: Node,
	mode: String,
	utc_date: String,
	rack_tiles: Array,
	bag_tiles: Array,
	active_2x_slot: int,
	swaps_remaining: int,
	discards_used: int,
	word_history: Array = [],
	score: int = 0
) -> GameSession:
	var session: GameSession = GameSessionScript.new(wb) as GameSession
	var staged: Array[Dictionary] = []
	for _i: int in range(GameSessionScript.WORD_LENGTH):
		staged.append({"letter": "", "origin_rack_index": -1})

	var payload: Dictionary = {
		"schema_version": GameSessionScript.SCHEMA_VERSION,
		"mode": mode,
		"utc_date": utc_date,
		"rng_seed": "12345",
		"rng_state": "12345",
		"bag_tiles": bag_tiles,
		"rack_tiles": rack_tiles,
		"staged_tiles": staged,
		"score": score,
		"word_history": word_history,
		"active_2x_slot": active_2x_slot,
		"swaps_remaining": swaps_remaining,
		"discards_used": discards_used,
		"elapsed_seconds": 0,
		"status": GameSessionScript.STATUS_IN_PROGRESS,
		"full_bag_cleared": false,
	}
	assert_true(session.from_dict(payload), "Custom test session payload must deserialize cleanly.")
	return session


func _remove_temp_dir(dir_path: String) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var full_path: String = dir_path.path_join(entry)
			if dir.current_is_dir():
				_remove_temp_dir(full_path)
			else:
				DirAccess.remove_absolute(full_path)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(dir_path)


func _free_nodes(nodes: Array) -> void:
	for node: Variant in nodes:
		if node is Node and is_instance_valid(node):
			(node as Node).free()
