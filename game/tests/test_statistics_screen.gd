extends "res://tests/test_base.gd"

## Unit and integration tests for StatisticsScreen, TabContainer mode switching,
## live StatsManager updates, opaque #121212 concealment, Web/HTML5 FontVariation
## fallbacks (including U+2715 close glyph), ancestor-aware autoload lookup, and
## MainMenu / GameplayScreen / GameOverModal integration.

const STATS_SCENE_PATH: String = "res://scenes/statistics_screen.tscn"
const STATS_SCRIPT_PATH: String = "res://scripts/statistics_screen.gd"
const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const GAMEPLAY_SCENE_PATH: String = "res://scenes/gameplay_screen.tscn"
const GAME_OVER_SCENE_PATH: String = "res://scenes/game_over_modal.tscn"
const DEJAVU_FONT_PATH: String = "res://assets/fonts/DejaVuSans.ttf"
const SYMBOLS_FONT_PATH: String = "res://assets/fonts/NotoSansSymbols-Regular.ttf"

const TEST_STATS_DAILY_FP_PATH: String = "user://test_statistics_screen_modes.json"
const TEST_STATS_LIVE_PATH: String = "user://test_statistics_screen_live.json"
const TEST_STATS_INTEGRATION_PATH: String = "user://test_statistics_screen_integration.json"
const TEST_STATS_ANCESTOR_PATH: String = "user://test_statistics_screen_ancestor.json"

const StatsManagerScript: GDScript = preload("res://autoloads/stats_manager.gd")
const GameSessionScript: GDScript = preload("res://scripts/game_session.gd")


class MockWordBank extends Node:
	func is_valid_word(_word: String) -> bool:
		return false


class MockTimeManager extends Node:
	signal time_updated(seconds: int, formatted_str: String)

	var elapsed_seconds: int = 0
	var active: bool = false
	var paused: bool = false
	var pause_calls: int = 0
	var resume_calls: int = 0

	func start(initial_seconds: int = 0) -> void:
		elapsed_seconds = maxi(0, initial_seconds)
		active = true
		paused = false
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
	func flush_save() -> void:
		pass

	func clear_save(_mode: String) -> void:
		pass

	func has_save(_mode: String) -> bool:
		return false

	func load_session(_mode: String) -> Dictionary:
		return {}


class MockGameManager extends Node:
	var active_session: GameSession = null
	var word_bank_ref: Node = null

	func get_active_session() -> GameSession:
		return active_session

	func start_daily_run(seed_value: int, utc_date: String) -> GameSession:
		var session: GameSession = GameSessionScript.new(word_bank_ref) as GameSession
		session.start_new_run(GameSessionScript.MODE_DAILY, seed_value, utc_date)
		active_session = session
		return session

	func start_free_play_run(seed_value: int) -> GameSession:
		var session: GameSession = GameSessionScript.new(word_bank_ref) as GameSession
		session.start_new_run(GameSessionScript.MODE_FREE_PLAY, seed_value, "")
		active_session = session
		return session


class MockDailyManager extends Node:
	func purge_stale_daily_save(_current_utc_date: String = "") -> bool:
		return false

	func is_daily_completed(_date_str: String = "") -> bool:
		return false

	func get_current_utc_date_string() -> String:
		return "2026-12-23"

	func get_formatted_countdown_to_next_utc() -> String:
		return "04:05:06"

	func get_daily_record(_date_str: String = "") -> Dictionary:
		return {}

	func mark_daily_completed(_date_str: String, _summary: Dictionary) -> bool:
		return true


class MockShareManager extends Node:
	func share_daily_results(_summary: Dictionary, _share_url: String = "") -> Dictionary:
		return {"text": "test", "clipboard_copied": true, "native_triggered": false}


func before_each() -> void:
	_cleanup_test_files()


func after_each() -> void:
	_cleanup_test_files()


func cleanup() -> void:
	_cleanup_test_files()


func test_structure_opaque_backdrop_and_zero_state() -> void:
	assert_file_exists(STATS_SCENE_PATH, "statistics_screen.tscn must exist.")
	assert_file_exists(STATS_SCRIPT_PATH, "statistics_screen.gd must exist.")

	var screen: StatisticsScreen = _instantiate_stats_screen()
	assert_not_null(screen, "statistics_screen.tscn must instantiate as StatisticsScreen.")
	if screen == null:
		return

	test_root_window.add_child(screen)
	screen._ready()

	assert_false(screen.visible, "StatisticsScreen must start hidden.")
	assert_eq(screen.mouse_filter, Control.MOUSE_FILTER_STOP, "StatisticsScreen must block pointer events.")

	var backdrop: ColorRect = screen.get_node_or_null("Backdrop") as ColorRect
	assert_not_null(backdrop, "Backdrop ColorRect must exist.")
	if backdrop != null:
		assert_true(backdrop.color.is_equal_approx(ThemeConstants.COLOR_BG_DARK), "Backdrop must use #121212.")
		assert_approx(backdrop.color.a, 1.0, 0.0001, "Backdrop alpha must be 100% opaque (1.0).")
		assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_STOP, "Backdrop must block pointer input.")

	var safe_area: SafeAreaLayout = screen.get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	assert_not_null(safe_area, "SafeAreaLayout must wrap StatisticsScreen content.")
	if safe_area != null:
		assert_eq(safe_area.base_margin_left, 24, "SafeArea left margin must be 24px.")
		assert_eq(safe_area.base_margin_right, 24, "SafeArea right margin must be 24px.")
		assert_eq(safe_area.base_margin_top, 36, "SafeArea top margin must be 36px.")
		assert_eq(safe_area.base_margin_bottom, 36, "SafeArea bottom margin must be 36px.")

	var title_label: Label = screen.get_node_or_null("SafeAreaLayout/ContentVBox/HeaderRow/TitleLabel") as Label
	var close_btn: Button = screen.get_node_or_null("SafeAreaLayout/ContentVBox/HeaderRow/CloseButton") as Button
	var bottom_close_btn: Button = screen.get_node_or_null("SafeAreaLayout/ContentVBox/BottomCloseButton") as Button
	var tabs: TabContainer = screen.get_node_or_null("SafeAreaLayout/ContentVBox/ModeTabs") as TabContainer
	assert_not_null(title_label, "TitleLabel must exist.")
	assert_not_null(close_btn, "Header CloseButton must exist.")
	assert_not_null(bottom_close_btn, "BottomCloseButton must exist.")
	assert_not_null(tabs, "ModeTabs TabContainer must exist.")

	if title_label != null:
		assert_eq(title_label.text, "STATISTICS", "Header title must read 'STATISTICS'.")
	if close_btn != null:
		assert_eq(close_btn.text, "✕", "Header close button must render '✕'.")
		assert_gte(close_btn.custom_minimum_size.x, 64.0, "CloseButton width must be >= 64px.")
		assert_gte(close_btn.custom_minimum_size.y, 64.0, "CloseButton height must be >= 64px.")
	if tabs != null:
		assert_eq(tabs.get_tab_count(), 2, "TabContainer must have 2 tabs.")
		assert_eq(tabs.get_tab_title(0), "Daily Bag", "Tab 0 must be titled 'Daily Bag'.")
		assert_eq(tabs.get_tab_title(1), "Free Play", "Tab 1 must be titled 'Free Play'.")

	# Verify empty zero-state formatting for both modes without any StatsManager present.
	for mode_tab: String in ["DailyBagTab", "FreePlayTab"]:
		var map: Dictionary = _get_mode_labels(screen, mode_tab)
		assert_eq((map["games_played"] as Label).text, "0", "%s Games Played must default to '0'." % mode_tab)
		assert_eq((map["best_score"] as Label).text, "0", "%s Best Score must default to '0'." % mode_tab)
		assert_eq((map["average_score"] as Label).text, "0", "%s Average Score must default to '0'." % mode_tab)
		assert_eq((map["best_word"] as Label).text, "---", "%s Best Single Word must default to '---'." % mode_tab)
		assert_eq((map["total_words_built"] as Label).text, "0", "%s Total Words Built must default to '0'." % mode_tab)
		assert_eq((map["full_bag_clears"] as Label).text, "0", "%s Full Bag Clears must default to '0'." % mode_tab)

	# Verify layout fits comfortably inside 720x1280 safe area.
	if safe_area != null:
		safe_area._ready()
		safe_area.apply_insets({"left": 0, "top": 0, "right": 0, "bottom": 0})
		var content_vbox: VBoxContainer = screen.get_node("SafeAreaLayout/ContentVBox") as VBoxContainer
		var content_min: Vector2 = content_vbox.get_combined_minimum_size()
		assert_lte(
			content_min.x,
			720.0 - float(safe_area.base_margin_left + safe_area.base_margin_right),
			"ContentVBox width must fit inside 720px safe area."
		)
		assert_lte(
			content_min.y,
			1280.0 - float(safe_area.base_margin_top + safe_area.base_margin_bottom),
			"ContentVBox height must fit inside 1280px safe area."
		)

	_free_nodes([screen])


func test_populated_metrics_tab_switching_and_select_mode() -> void:
	var stats_mgr: StatsManagerAutoLoad = StatsManagerScript.new() as StatsManagerAutoLoad
	stats_mgr.set_stats_path(TEST_STATS_DAILY_FP_PATH)
	assert_true(stats_mgr.record_run("daily", {
		"utc_date": "2026-12-22",
		"score": 210,
		"words_built": 15,
		"best_word": {"word": "quartz", "score": 35, "bonus_slot": 0},
		"full_bag_cleared": false,
	}), "Daily record 1 must persist.")
	assert_true(stats_mgr.record_run("daily", {
		"utc_date": "2026-12-23",
		"score": 311,
		"words_built": 20,
		"best_word": {"word": "apple", "score": 18, "bonus_slot": 1},
		"full_bag_cleared": true,
	}), "Daily record 2 must persist.")
	assert_true(stats_mgr.record_run("free_play", {
		"score": 144,
		"words_built": 11,
		"best_word": "joker",
		"best_word_score": 29,
		"full_bag_cleared": false,
	}), "Free Play record must persist.")

	var screen: StatisticsScreen = _instantiate_stats_screen()
	screen.set_managers(stats_mgr)
	test_root_window.add_child(screen)
	screen._ready()
	screen.open_modal("free_play")

	var tabs: TabContainer = screen.get_node("SafeAreaLayout/ContentVBox/ModeTabs") as TabContainer
	var daily_tab: Control = tabs.get_tab_control(0)
	var fp_tab: Control = tabs.get_tab_control(1)
	assert_eq(screen.get_active_mode(), "free_play", "open_modal('free_play') must select Free Play.")
	assert_false(daily_tab.visible, "DailyBagTab must be hidden when Free Play is active.")
	assert_true(fp_tab.visible, "FreePlayTab must be visible when Free Play is active.")
	if tabs.is_inside_tree():
		assert_eq(tabs.current_tab, 1, "TabContainer current_tab must switch to 1 for Free Play.")

	var daily_map: Dictionary = _get_mode_labels(screen, "DailyBagTab")
	assert_eq((daily_map["games_played"] as Label).text, "2", "Daily games_played mismatch.")
	assert_eq((daily_map["best_score"] as Label).text, "311", "Daily best_score mismatch.")
	assert_eq((daily_map["average_score"] as Label).text, "261", "Daily rounded average_score mismatch.")
	assert_eq((daily_map["best_word"] as Label).text, "QUARTZ (+35)", "Daily best_word mismatch.")
	assert_eq((daily_map["total_words_built"] as Label).text, "35", "Daily total_words_built mismatch.")
	assert_eq((daily_map["full_bag_clears"] as Label).text, "1", "Daily full_bag_clears mismatch.")

	var fp_map: Dictionary = _get_mode_labels(screen, "FreePlayTab")
	assert_eq((fp_map["games_played"] as Label).text, "1", "Free Play games_played mismatch.")
	assert_eq((fp_map["best_score"] as Label).text, "144", "Free Play best_score mismatch.")
	assert_eq((fp_map["average_score"] as Label).text, "144", "Free Play average_score mismatch.")
	assert_eq((fp_map["best_word"] as Label).text, "JOKER (+29)", "Free Play best_word mismatch.")
	assert_eq((fp_map["total_words_built"] as Label).text, "11", "Free Play total_words_built mismatch.")
	assert_eq((fp_map["full_bag_clears"] as Label).text, "0", "Free Play full_bag_clears mismatch.")

	# Switching via select_mode() and tab_changed keeps active mode synchronized.
	screen.select_mode("daily")
	assert_eq(screen.get_active_mode(), "daily", "select_mode('daily') must update active mode.")
	assert_true(daily_tab.visible, "DailyBagTab must be visible when Daily Bag is active.")
	assert_false(fp_tab.visible, "FreePlayTab must be hidden when Daily Bag is active.")
	if tabs.is_inside_tree():
		assert_eq(tabs.current_tab, 0, "select_mode('daily') must update TabContainer index to 0.")

	tabs.current_tab = 1
	tabs.tab_changed.emit(1)
	assert_eq(screen.get_active_mode(), "free_play", "tab_changed(1) must set active mode to free_play.")

	# Re-opening with empty initial_mode preserves the currently selected tab.
	screen.close_modal()
	screen.open_modal()
	assert_eq(screen.get_active_mode(), "free_play", "open_modal('') must retain active mode.")

	# Unknown mode falls back cleanly to daily.
	screen.select_mode("unknown_mode")
	assert_eq(screen.get_active_mode(), "daily", "Unknown mode must normalize to daily.")

	_free_nodes([screen, stats_mgr])


func test_live_stats_updated_refresh_and_signal_cleanup() -> void:
	var stats_a: StatsManagerAutoLoad = StatsManagerScript.new() as StatsManagerAutoLoad
	stats_a.set_stats_path(TEST_STATS_LIVE_PATH)
	var stats_b: StatsManagerAutoLoad = StatsManagerScript.new() as StatsManagerAutoLoad
	stats_b.set_stats_path(TEST_STATS_DAILY_FP_PATH)

	var screen: StatisticsScreen = _instantiate_stats_screen()
	screen.set_managers(stats_a)
	test_root_window.add_child(screen)
	screen._ready()
	screen.open_modal("free_play")

	var fp_map: Dictionary = _get_mode_labels(screen, "FreePlayTab")
	assert_eq((fp_map["games_played"] as Label).text, "0", "Initial Free Play count must be 0.")

	assert_true(stats_a.record_run("free_play", {
		"score": 180,
		"words_built": 12,
		"best_word": {"word": "zesty", "score": 31},
		"full_bag_cleared": false,
	}), "Live record_run must succeed.")
	assert_eq((fp_map["games_played"] as Label).text, "1", "stats_updated must refresh games_played live.")
	assert_eq((fp_map["best_score"] as Label).text, "180", "stats_updated must refresh best_score live.")
	assert_eq((fp_map["best_word"] as Label).text, "ZESTY (+31)", "stats_updated must refresh best_word live.")

	# Float values inside a stats_updated signal payload must render as whole integers.
	stats_a.stats_updated.emit("daily", {
		"games_played": 3.0,
		"best_score": 295.0,
		"average_score": 210.0,
		"best_word": "crate",
		"best_word_score": 0.0,
		"total_words_built": 44.0,
		"full_bag_clears": 1.0,
	})
	var daily_map: Dictionary = _get_mode_labels(screen, "DailyBagTab")
	assert_eq((daily_map["games_played"] as Label).text, "3", "Float games_played must coerce to whole int.")
	assert_eq((daily_map["best_score"] as Label).text, "295", "Float best_score must coerce to whole int.")
	assert_eq((daily_map["best_word"] as Label).text, "---", "Zero best_word_score must display '---'.")

	# Swapping managers disconnects stats_a so further updates on stats_a do not overwrite UI.
	screen.set_managers(stats_b)
	stats_a.stats_updated.emit("free_play", {
		"games_played": 99,
		"best_score": 999,
		"average_score": 999,
		"best_word": "ERROR",
		"best_word_score": 99,
		"total_words_built": 999,
		"full_bag_clears": 99,
	})
	assert_eq((fp_map["games_played"] as Label).text, "0", "Old StatsManager must be disconnected after set_managers().")

	_free_nodes([screen, stats_a, stats_b])


func test_dismissal_controls_escape_and_android_back() -> void:
	var screen: StatisticsScreen = _instantiate_stats_screen()
	test_root_window.add_child(screen)
	screen._ready()

	var closed_count: Array[int] = [0]
	screen.closed.connect(func() -> void: closed_count[0] += 1)

	var close_btn: Button = screen.get_node("SafeAreaLayout/ContentVBox/HeaderRow/CloseButton") as Button
	var bottom_close_btn: Button = screen.get_node("SafeAreaLayout/ContentVBox/BottomCloseButton") as Button

	screen.open_modal()
	assert_true(screen.visible, "open_modal() must reveal StatisticsScreen.")
	close_btn.pressed.emit()
	assert_false(screen.visible, "Header CloseButton must hide StatisticsScreen.")
	assert_eq(closed_count[0], 1, "Header CloseButton must emit closed once.")

	# Closing while already hidden must not emit closed again.
	screen.close_modal()
	assert_eq(closed_count[0], 1, "Redundant close_modal() must not re-emit closed.")

	screen.open_modal()
	bottom_close_btn.pressed.emit()
	assert_false(screen.visible, "BottomCloseButton must hide StatisticsScreen.")
	assert_eq(closed_count[0], 2, "BottomCloseButton must emit closed.")

	screen.open_modal()
	var cancel_event: InputEventAction = InputEventAction.new()
	cancel_event.action = "ui_cancel"
	cancel_event.pressed = true
	screen._unhandled_input(cancel_event)
	assert_false(screen.visible, "ui_cancel (Escape) must hide StatisticsScreen.")
	assert_eq(closed_count[0], 3, "ui_cancel must emit closed.")

	screen.open_modal()
	screen.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(screen.visible, "Android hardware Back must hide StatisticsScreen.")
	assert_eq(closed_count[0], 4, "Android Back must emit closed.")

	_free_nodes([screen])


func test_font_variations_fallbacks_and_symbol_has_char() -> void:
	var screen: StatisticsScreen = _instantiate_stats_screen()
	test_root_window.add_child(screen)
	screen._ready()

	var checks: Array[Dictionary] = [
		{
			"node": screen.get_node("SafeAreaLayout/ContentVBox/HeaderRow/TitleLabel"),
			"glyphs": "STATISTICS",
		},
		{
			"node": screen.get_node("SafeAreaLayout/ContentVBox/HeaderRow/CloseButton"),
			"glyphs": "✕",
		},
		{
			"node": screen.get_node("SafeAreaLayout/ContentVBox/ModeTabs"),
			"glyphs": "Daily Bag Free Play",
		},
		{
			"node": screen.get_node("SafeAreaLayout/ContentVBox/ModeTabs/DailyBagTab/TabVBox/MetricsGrid/BestWordCard/BestWordVBox/BestWordValue"),
			"glyphs": "QUARTZ (+35) ---",
		},
		{
			"node": screen.get_node("SafeAreaLayout/ContentVBox/BottomCloseButton"),
			"glyphs": "Close",
		},
	]

	for check: Dictionary in checks:
		var ctrl: Control = check["node"] as Control
		var glyphs: String = check["glyphs"] as String
		var ctrl_font: Font = ctrl.get_theme_font("font")
		assert_not_null(ctrl_font, "Control '%s' must resolve a valid font." % ctrl.name)
		assert_false(ctrl_font is SystemFont, "Control '%s' must not use SystemFont." % ctrl.name)
		if ctrl_font is FontVariation:
			var fv: FontVariation = ctrl_font as FontVariation
			assert_not_null(fv.base_font, "FontVariation on '%s' must explicitly bind base_font." % ctrl.name)
			var fb_paths: Array[String] = []
			for fb: Font in fv.fallbacks:
				if fb != null:
					fb_paths.append(fb.resource_path)
			assert_true(SYMBOLS_FONT_PATH in fb_paths, "'%s' must include NotoSansSymbols-Regular.ttf fallback." % ctrl.name)
			assert_true(DEJAVU_FONT_PATH in fb_paths, "'%s' must include DejaVuSans.ttf fallback." % ctrl.name)
		for i: int in range(glyphs.length()):
			var ch: String = glyphs[i]
			assert_true(
				ctrl_font.has_char(ord(ch)),
				"Control '%s' font must support glyph '%s' (U+%04X)." % [ctrl.name, ch, ord(ch)]
			)

	_free_nodes([screen])


func test_main_menu_gameplay_screen_and_game_over_modal_integration() -> void:
	var stats_mgr: StatsManagerAutoLoad = StatsManagerScript.new() as StatsManagerAutoLoad
	stats_mgr.set_stats_path(TEST_STATS_INTEGRATION_PATH)
	assert_true(stats_mgr.record_run("daily", {
		"utc_date": "2026-12-23",
		"score": 250,
		"words_built": 16,
		"best_word": {"word": "glyph", "score": 27},
		"full_bag_cleared": false,
	}), "Integration Daily stat must persist.")
	assert_true(stats_mgr.record_run("free_play", {
		"score": 310,
		"words_built": 20,
		"best_word": {"word": "vivid", "score": 30},
		"full_bag_cleared": true,
	}), "Integration Free Play stat must persist.")

	# 1. MainMenu modal mutual exclusion and non-duplicate reuse.
	var menu_packed: PackedScene = load(MAIN_MENU_SCENE_PATH) as PackedScene
	var menu: MainMenu = menu_packed.instantiate() as MainMenu
	var dm: MockDailyManager = MockDailyManager.new()
	var sm: MockSaveManager = MockSaveManager.new()
	var gm: MockGameManager = MockGameManager.new()
	var tm: MockTimeManager = MockTimeManager.new()
	var wb: MockWordBank = MockWordBank.new()
	gm.word_bank_ref = wb
	menu.set_managers(dm, sm, gm, tm)
	test_root_window.add_child(menu)
	menu._ready()

	(menu.get_node("SafeAreaLayout/ContentVBox/HowToPlayButton") as Button).pressed.emit()
	var htp: Control = menu.get_node("HowToPlayModal") as Control
	assert_true(htp.visible, "HowToPlayModal should open.")
	(menu.get_node("SafeAreaLayout/ContentVBox/StatsButton") as Button).pressed.emit()
	var menu_stats: StatisticsScreen = menu.get_node_or_null("StatisticsScreen") as StatisticsScreen
	assert_not_null(menu_stats, "MainMenu must instantiate StatisticsScreen.")
	assert_true(menu_stats.visible, "MainMenu StatisticsScreen must become visible.")
	assert_false(htp.visible, "Opening StatisticsScreen must close HowToPlayModal.")

	(menu.get_node("SafeAreaLayout/ContentVBox/CreditsButton") as Button).pressed.emit()
	assert_false(menu_stats.visible, "Opening CreditsModal must close StatisticsScreen.")
	(menu.get_node("SafeAreaLayout/ContentVBox/StatsButton") as Button).pressed.emit()
	assert_true(menu_stats.visible, "Reopening StatisticsScreen must show existing instance.")
	var menu_stats_count: int = 0
	for child: Node in menu.get_children():
		if child.name == "StatisticsScreen":
			menu_stats_count += 1
	assert_eq(menu_stats_count, 1, "MainMenu must not create duplicate StatisticsScreen overlays.")
	menu.free()

	# 2. GameplayScreen forwards _stats_manager, opens active mode, and pauses/resumes timer cleanly.
	var sh: MockShareManager = MockShareManager.new()
	var daily_session: GameSession = gm.start_daily_run(12345, "2026-12-23")
	var gameplay_packed: PackedScene = load(GAMEPLAY_SCENE_PATH) as PackedScene
	var gameplay: GameplayScreen = gameplay_packed.instantiate() as GameplayScreen
	gameplay.set_managers(gm, tm, sm, wb, dm, stats_mgr, sh)
	test_root_window.add_child(gameplay)
	_ready_gameplay_children(gameplay)
	gameplay.bind_session(daily_session)
	tm.start(42)

	var gp_stats_btn: Button = gameplay.get_node("SafeAreaLayout/ContentVBox/HeaderRow/StatsButton") as Button
	gp_stats_btn.pressed.emit()
	var gp_stats: StatisticsScreen = gameplay.get_node_or_null("StatisticsScreen") as StatisticsScreen
	assert_not_null(gp_stats, "GameplayScreen must instantiate StatisticsScreen.")
	assert_true(gp_stats.visible, "GameplayScreen StatisticsScreen must open.")
	assert_eq(gp_stats.get_active_mode(), "daily", "GameplayScreen must open StatisticsScreen on active mode.")
	assert_true(tm.is_manually_paused(), "Opening StatisticsScreen must pause TimeManager.")
	var gp_daily_map: Dictionary = _get_mode_labels(gp_stats, "DailyBagTab")
	assert_eq((gp_daily_map["best_word"] as Label).text, "GLYPH (+27)", "GameplayScreen must forward _stats_manager.")

	gp_stats.close_modal()
	assert_false(tm.is_manually_paused(), "Closing StatisticsScreen over active GameplayScreen must resume TimeManager.")

	# Verify no duplicate StatisticsScreen on second open, and PauseOverlay keeps timer paused.
	var pause_overlay: PauseOverlay = gameplay.get_node("PauseOverlay") as PauseOverlay
	pause_overlay.open_modal()
	gp_stats_btn.pressed.emit()
	assert_true(tm.is_manually_paused(), "Timer must stay paused while PauseOverlay + StatisticsScreen are open.")
	gp_stats.close_modal()
	assert_true(tm.is_manually_paused(), "Closing StatisticsScreen must keep TimeManager paused when PauseOverlay is still open.")
	pause_overlay.close_modal()
	var gp_stats_count: int = 0
	for child: Node in gameplay.get_children():
		if child.name == "StatisticsScreen":
			gp_stats_count += 1
	assert_eq(gp_stats_count, 1, "GameplayScreen must not create duplicate StatisticsScreen instances.")

	# 3. GameOverModal forwards 5th stats_manager arg and opens StatisticsScreen on active mode.
	var game_over_modal: GameOverModal = gameplay.get_node("GameOverModal") as GameOverModal
	game_over_modal.setup({
		"mode": "free_play",
		"score": 310,
		"words_built": 20,
		"best_word": {"word": "VIVID", "score": 30},
		"elapsed_seconds": 190,
		"full_bag_cleared": true,
	})
	tm.pause()
	var resume_before: int = tm.resume_calls
	game_over_modal.open_modal()
	(game_over_modal.get_node("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/SecondaryButtonsRow/StatsButton") as Button).pressed.emit()
	var over_stats: StatisticsScreen = game_over_modal.get_node_or_null("StatisticsScreen") as StatisticsScreen
	assert_not_null(over_stats, "GameOverModal must instantiate StatisticsScreen.")
	assert_true(over_stats.visible, "GameOverModal StatisticsScreen must open.")
	assert_eq(over_stats.get_active_mode(), "free_play", "GameOverModal must open StatisticsScreen on active _mode.")
	var over_fp_map: Dictionary = _get_mode_labels(over_stats, "FreePlayTab")
	assert_eq((over_fp_map["best_word"] as Label).text, "VIVID (+30)", "GameOverModal must forward _stats_manager.")
	over_stats.close_modal()
	assert_true(tm.is_manually_paused(), "Closing StatisticsScreen over GameOverModal must keep timer paused.")
	assert_eq(tm.resume_calls, resume_before, "GameOverModal Statistics close must not call TimeManager.resume().")

	_free_nodes([gameplay, stats_mgr, dm, sm, gm, tm, wb, sh])


func test_ancestor_aware_stats_manager_lookup_in_nested_game_over_modal() -> void:
	# Simulate root -> GameplayScreen -> GameOverModal -> StatisticsScreen with no set_managers(stats).
	var stats_autoload: StatsManagerAutoLoad = StatsManagerScript.new() as StatsManagerAutoLoad
	stats_autoload.name = "StatsManager"
	stats_autoload.set_stats_path(TEST_STATS_ANCESTOR_PATH)
	assert_true(stats_autoload.record_run("daily", {
		"utc_date": "2026-12-23",
		"score": 199,
		"words_built": 14,
		"best_word": {"word": "noble", "score": 24},
		"full_bag_cleared": false,
	}), "Ancestor lookup fixture stat must persist.")
	test_root_window.add_child(stats_autoload)

	var fake_gameplay: Control = Control.new()
	fake_gameplay.name = "GameplayScreen"
	test_root_window.add_child(fake_gameplay)

	var modal_packed: PackedScene = load(GAME_OVER_SCENE_PATH) as PackedScene
	var modal: GameOverModal = modal_packed.instantiate() as GameOverModal
	# Intentionally use the legacy 4-argument set_managers() signature to confirm backward compatibility.
	modal.set_managers(null, null, null, null)
	fake_gameplay.add_child(modal)
	modal._ready()
	modal.setup({
		"mode": "daily",
		"utc_date": "2026-12-23",
		"score": 199,
		"words_built": 14,
		"best_word": {"word": "NOBLE", "score": 24},
		"elapsed_seconds": 120,
		"full_bag_cleared": false,
	})
	modal.open_modal()

	(modal.get_node("SafeAreaLayout/CenterContainer/CardPanel/CardVBox/SecondaryButtonsRow/StatsButton") as Button).pressed.emit()
	var nested_stats: StatisticsScreen = modal.get_node_or_null("StatisticsScreen") as StatisticsScreen
	assert_not_null(nested_stats, "Nested GameOverModal must open StatisticsScreen.")
	assert_eq(nested_stats.get_active_mode(), "daily", "Nested StatisticsScreen must open on daily mode.")
	var daily_map: Dictionary = _get_mode_labels(nested_stats, "DailyBagTab")
	assert_eq((daily_map["games_played"] as Label).text, "1", "Ancestor-aware lookup must resolve root StatsManager.")
	assert_eq((daily_map["best_word"] as Label).text, "NOBLE (+24)", "Ancestor-aware lookup must display populated best word.")

	_free_nodes([fake_gameplay, stats_autoload])


func _instantiate_stats_screen() -> StatisticsScreen:
	var packed: PackedScene = load(STATS_SCENE_PATH) as PackedScene
	if packed == null:
		return null
	return packed.instantiate() as StatisticsScreen


func _get_mode_labels(screen: StatisticsScreen, tab_node_name: String) -> Dictionary:
	var grid_path: String = "SafeAreaLayout/ContentVBox/ModeTabs/%s/TabVBox/MetricsGrid" % tab_node_name
	return {
		"games_played": screen.get_node(grid_path + "/GamesPlayedCard/GamesPlayedVBox/GamesPlayedValue") as Label,
		"best_score": screen.get_node(grid_path + "/BestScoreCard/BestScoreVBox/BestScoreValue") as Label,
		"average_score": screen.get_node(grid_path + "/AverageScoreCard/AverageScoreVBox/AverageScoreValue") as Label,
		"best_word": screen.get_node(grid_path + "/BestWordCard/BestWordVBox/BestWordValue") as Label,
		"total_words_built": screen.get_node(grid_path + "/TotalWordsCard/TotalWordsVBox/TotalWordsValue") as Label,
		"full_bag_clears": screen.get_node(grid_path + "/FullBagClearsCard/FullBagClearsVBox/FullBagClearsValue") as Label,
	}


func _ready_gameplay_children(screen: GameplayScreen) -> void:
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


func _cleanup_test_files() -> void:
	for path: String in [
		TEST_STATS_DAILY_FP_PATH,
		TEST_STATS_DAILY_FP_PATH + ".tmp",
		TEST_STATS_LIVE_PATH,
		TEST_STATS_LIVE_PATH + ".tmp",
		TEST_STATS_INTEGRATION_PATH,
		TEST_STATS_INTEGRATION_PATH + ".tmp",
		TEST_STATS_ANCESTOR_PATH,
		TEST_STATS_ANCESTOR_PATH + ".tmp",
	]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _free_nodes(nodes: Array[Node]) -> void:
	for node: Node in nodes:
		if node != null and is_instance_valid(node):
			node.free()
