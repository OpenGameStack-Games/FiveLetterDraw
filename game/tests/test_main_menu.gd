extends "res://tests/test_base.gd"

## Unit tests covering MainMenu scene hierarchy, 1930s monochrome styling,
## dynamic Daily Bag / Free Play button states, stale UTC rollover refresh,
## manager call contracts, typed navigation signals, and 720x1280 layout bounds.

const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const MAIN_SCENE_PATH: String = "res://scenes/main.tscn"
const MAIN_MENU_SCRIPT_PATH: String = "res://scripts/main_menu.gd"
const THEME_PATH: String = "res://resources/theme_1930s.tres"
const ICON_PATH: String = "res://assets/icons/icon.png"
const TEST_TEMP_DIR: String = "user://tests_main_menu"


class MockDailyManager extends Node:
	var utc_date: String = "2026-12-23"
	var date_seed: int = 123456789
	var completed: bool = false
	var countdown: String = "04:15:32"
	var purge_calls: int = 0
	var purge_clears_save: bool = false
	var save_manager_ref: MockSaveManager = null

	func purge_stale_daily_save(_current_utc_date: String = "") -> bool:
		purge_calls += 1
		if purge_clears_save and save_manager_ref != null and save_manager_ref.daily_save_exists:
			save_manager_ref.daily_save_exists = false
			save_manager_ref.daily_save_data = {}
			return true
		return false

	func is_daily_completed(_date_str: String = "") -> bool:
		return completed

	func get_formatted_countdown_to_next_utc() -> String:
		return countdown

	func get_current_utc_date_string() -> String:
		return utc_date

	func get_date_seed(_date_str: String = "") -> int:
		return date_seed


class MockSaveManager extends Node:
	var daily_save_exists: bool = false
	var free_play_save_exists: bool = false
	var daily_save_data: Dictionary = {}
	var free_play_save_data: Dictionary = {}
	var load_calls: Array[String] = []

	func has_save(mode: String) -> bool:
		if mode == "daily":
			return daily_save_exists
		if mode == "free_play":
			return free_play_save_exists
		return false

	func load_session(mode: String) -> Dictionary:
		load_calls.append(mode)
		if mode == "daily":
			return daily_save_data.duplicate(true)
		if mode == "free_play":
			return free_play_save_data.duplicate(true)
		return {}

	func clear_save(mode: String) -> void:
		if mode == "daily":
			daily_save_exists = false
			daily_save_data = {}
		elif mode == "free_play":
			free_play_save_exists = false
			free_play_save_data = {}


class MockGameManager extends Node:
	var start_daily_calls: Array[Dictionary] = []
	var start_free_play_calls: Array[int] = []
	var restore_calls: Array[Dictionary] = []
	var restore_return_value: bool = true

	func start_daily_run(seed_value: int, utc_date: String) -> Node:
		start_daily_calls.append({"seed": seed_value, "utc_date": utc_date})
		return null

	func start_free_play_run(seed_value: int) -> Node:
		start_free_play_calls.append(seed_value)
		return null

	func restore_session(data: Dictionary) -> bool:
		restore_calls.append(data.duplicate(true))
		return restore_return_value


class MockTimeManager extends Node:
	var start_calls: Array[int] = []
	var reset_calls: int = 0

	func start(initial_seconds: int = 0) -> void:
		start_calls.append(initial_seconds)

	func reset() -> void:
		reset_calls += 1


func cleanup() -> void:
	_remove_temp_dir(TEST_TEMP_DIR)


func test_main_menu_scene_hierarchy_and_styling() -> void:
	assert_file_exists(MAIN_MENU_SCENE_PATH, "main_menu.tscn must exist.")
	assert_file_exists(MAIN_SCENE_PATH, "main.tscn must exist.")
	assert_file_exists(MAIN_MENU_SCRIPT_PATH, "main_menu.gd must exist.")

	var menu: MainMenu = _instantiate_menu()
	assert_not_null(menu, "main_menu.tscn must instantiate as MainMenu.")
	if menu == null:
		return

	var daily_mock: MockDailyManager = MockDailyManager.new()
	var save_mock: MockSaveManager = MockSaveManager.new()
	var game_mock: MockGameManager = MockGameManager.new()
	var time_mock: MockTimeManager = MockTimeManager.new()
	menu.set_managers(daily_mock, save_mock, game_mock, time_mock)

	test_root_window.add_child(menu)
	menu._ready()

	assert_not_null(menu.theme, "MainMenu root must assign a theme.")
	assert_eq(menu.theme.resource_path, THEME_PATH, "MainMenu theme must be theme_1930s.tres.")
	assert_approx(menu.anchor_right, 1.0, 0.001, "MainMenu anchor_right must be 1.0.")
	assert_approx(menu.anchor_bottom, 1.0, 0.001, "MainMenu anchor_bottom must be 1.0.")

	var bg: ColorRect = menu.get_node_or_null("Background") as ColorRect
	assert_not_null(bg, "Background ColorRect must exist.")
	if bg != null:
		assert_true(bg.color.is_equal_approx(ThemeConstants.COLOR_BG_DARK), "Background must be #121212.")
		assert_approx(bg.anchor_right, 1.0, 0.001, "Background must fill horizontally.")
		assert_approx(bg.anchor_bottom, 1.0, 0.001, "Background must fill vertically.")

	var safe_area: SafeAreaLayout = menu.get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	assert_not_null(safe_area, "SafeAreaLayout must exist.")
	if safe_area != null:
		assert_eq(safe_area.base_margin_left, 32, "SafeAreaLayout base left margin must be 32px.")
		assert_eq(safe_area.base_margin_right, 32, "SafeAreaLayout base right margin must be 32px.")
		assert_eq(safe_area.base_margin_top, 48, "SafeAreaLayout base top margin must be 48px.")
		assert_eq(safe_area.base_margin_bottom, 48, "SafeAreaLayout base bottom margin must be 48px.")
		if DisplayServer.get_name() == "headless":
			assert_eq(safe_area.get_theme_constant("margin_left"), 32, "Headless left margin must equal base 32px.")
			assert_eq(safe_area.get_theme_constant("margin_top"), 48, "Headless top margin must equal base 48px.")

	var content_vbox: VBoxContainer = menu.get_node_or_null("SafeAreaLayout/ContentVBox") as VBoxContainer
	assert_not_null(content_vbox, "ContentVBox must exist under SafeAreaLayout.")
	if content_vbox != null:
		var mascot: TextureRect = content_vbox.get_node_or_null("MascotRect") as TextureRect
		var title_box: VBoxContainer = content_vbox.get_node_or_null("TitleBox") as VBoxContainer
		var title_label: Label = content_vbox.get_node_or_null("TitleBox/TitleLabel") as Label
		var subtitle_label: Label = content_vbox.get_node_or_null("TitleBox/SubtitleLabel") as Label
		var daily_btn: Button = content_vbox.get_node_or_null("DailyButton") as Button
		var free_play_btn: Button = content_vbox.get_node_or_null("FreePlayButton") as Button
		var separator: HSeparator = content_vbox.get_node_or_null("MenuSeparator") as HSeparator
		var stats_btn: Button = content_vbox.get_node_or_null("StatsButton") as Button
		var how_to_play_btn: Button = content_vbox.get_node_or_null("HowToPlayButton") as Button
		var credits_btn: Button = content_vbox.get_node_or_null("CreditsButton") as Button

		assert_not_null(mascot, "MascotRect must exist.")
		assert_not_null(title_box, "TitleBox must exist.")
		assert_not_null(title_label, "TitleLabel must exist.")
		assert_not_null(subtitle_label, "SubtitleLabel must exist.")
		assert_not_null(daily_btn, "DailyButton must exist.")
		assert_not_null(free_play_btn, "FreePlayButton must exist.")
		assert_not_null(separator, "MenuSeparator HSeparator must exist.")
		assert_not_null(stats_btn, "StatsButton must exist.")
		assert_not_null(how_to_play_btn, "HowToPlayButton must exist.")
		assert_not_null(credits_btn, "CreditsButton must exist.")

		if mascot != null:
			assert_not_null(mascot.texture, "MascotRect must assign a texture.")
			if mascot.texture != null:
				assert_eq(mascot.texture.resource_path, ICON_PATH, "MascotRect texture must be res://assets/icons/icon.png.")
			assert_eq(mascot.expand_mode, TextureRect.EXPAND_IGNORE_SIZE, "MascotRect expand_mode must be EXPAND_IGNORE_SIZE.")
			assert_eq(mascot.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "MascotRect stretch_mode must be STRETCH_KEEP_ASPECT_CENTERED.")
			assert_gte(mascot.custom_minimum_size.y, 220.0, "MascotRect minimum height must be >= 220px.")
			assert_approx(mascot.rotation, 0.0, 0.0001, "MascotRect must be static with zero rotation.")

		if title_label != null:
			assert_eq(title_label.text, "FIVE LETTER DRAW", "TitleLabel text must match branding.")
			assert_eq(title_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "TitleLabel must be centered.")
			assert_gte(float(title_label.get_theme_font_size("font_size")), 64.0, "TitleLabel font size must be >= 64px.")
			var title_font: Font = title_label.get_theme_font("font")
			assert_not_null(title_font, "TitleLabel must resolve a font.")
			assert_false(title_font is SystemFont, "TitleLabel font must not be a SystemFont.")
			if title_font is FontVariation:
				var fb_paths: Array[String] = []
				for fb: Font in title_font.fallbacks:
					fb_paths.append(fb.resource_path)
				assert_true("res://assets/fonts/NotoSansSymbols-Regular.ttf" in fb_paths, "TitleLabel font must retain NotoSansSymbols fallback.")
				assert_true("res://assets/fonts/DejaVuSans.ttf" in fb_paths, "TitleLabel font must retain DejaVuSans fallback.")
				_assert_text_supported_by_font(title_font, title_label.text, "TitleLabel")

		if subtitle_label != null:
			assert_eq(subtitle_label.text, "100 Tiles. Five Letters.", "SubtitleLabel text must match spec.")
			assert_eq(subtitle_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "SubtitleLabel must be centered.")
			assert_true(subtitle_label.get_theme_color("font_color").is_equal_approx(ThemeConstants.COLOR_MUTED_TEXT), "SubtitleLabel color must be #b3b3b3.")
			assert_gte(float(subtitle_label.get_theme_font_size("font_size")), 28.0, "SubtitleLabel font size must be >= 28px.")

		if daily_btn != null and free_play_btn != null:
			assert_approx(daily_btn.custom_minimum_size.y, 112.0, 0.01, "DailyButton min height must be 112px.")
			assert_approx(free_play_btn.custom_minimum_size.y, 112.0, 0.01, "FreePlayButton min height must be 112px.")
			assert_gte(float(daily_btn.get_theme_font_size("font_size")), 36.0, "DailyButton font size must be >= 36px.")
			assert_gte(float(free_play_btn.get_theme_font_size("font_size")), 36.0, "FreePlayButton font size must be >= 36px.")

		if separator != null and free_play_btn != null and stats_btn != null:
			assert_gt(float(separator.get_index()), float(free_play_btn.get_index()), "HSeparator must follow FreePlayButton.")
			assert_lt(float(separator.get_index()), float(stats_btn.get_index()), "HSeparator must precede StatsButton.")
			var sep_style: StyleBoxLine = separator.get_theme_stylebox("separator") as StyleBoxLine
			assert_not_null(sep_style, "HSeparator must resolve StyleBoxLine.")
			if sep_style != null:
				assert_eq(sep_style.thickness, 2, "HSeparator thickness must be 2px.")
				assert_true(sep_style.color.is_equal_approx(ThemeConstants.COLOR_FOREGROUND), "HSeparator color must be solid white.")

		if stats_btn != null and how_to_play_btn != null and credits_btn != null:
			assert_approx(stats_btn.custom_minimum_size.y, 76.0, 0.01, "StatsButton min height must be 76px.")
			assert_approx(how_to_play_btn.custom_minimum_size.y, 76.0, 0.01, "HowToPlayButton min height must be 76px.")
			assert_approx(credits_btn.custom_minimum_size.y, 76.0, 0.01, "CreditsButton min height must be 76px.")
			assert_eq(stats_btn.text, "Statistics", "StatsButton label mismatch.")
			assert_eq(how_to_play_btn.text, "How to Play", "HowToPlayButton label mismatch.")
			assert_eq(credits_btn.text, "Credits", "CreditsButton label mismatch.")
			assert_lt(float(mascot.get_index()), float(title_box.get_index()), "MascotRect must precede TitleBox.")
			assert_lt(float(title_box.get_index()), float(daily_btn.get_index()), "TitleBox must precede DailyButton.")
			assert_lt(float(daily_btn.get_index()), float(free_play_btn.get_index()), "DailyButton must precede FreePlayButton.")
			assert_lt(float(stats_btn.get_index()), float(how_to_play_btn.get_index()), "StatsButton must precede HowToPlayButton.")
			assert_lt(float(how_to_play_btn.get_index()), float(credits_btn.get_index()), "HowToPlayButton must precede CreditsButton.")

		var menu_theme_font: Font = menu.theme.default_font
		assert_not_null(menu_theme_font, "MainMenu theme default_font must exist.")
		if menu_theme_font != null:
			var sample_ui_text: String = "Daily Bag - Completed [Next in: 23:59:59] Resume Free Play 100 Tiles. Five Letters. Statistics How to Play Credits"
			_assert_text_supported_by_font(menu_theme_font, sample_ui_text, "theme_1930s.tres default_font")

	var main_packed: PackedScene = load(MAIN_SCENE_PATH) as PackedScene
	assert_not_null(main_packed, "main.tscn must load cleanly.")
	if main_packed != null:
		var main_instance: Node = main_packed.instantiate()
		assert_true(main_instance is MainMenu, "main.tscn root must be a MainMenu instance.")
		main_instance.free()

	menu.free()
	daily_mock.free()
	save_mock.free()
	game_mock.free()
	time_mock.free()


func test_main_menu_fresh_resume_and_completed_labels() -> void:
	var menu: MainMenu = _instantiate_menu()
	var daily_mock: MockDailyManager = MockDailyManager.new()
	var save_mock: MockSaveManager = MockSaveManager.new()
	var game_mock: MockGameManager = MockGameManager.new()
	var time_mock: MockTimeManager = MockTimeManager.new()
	menu.set_managers(daily_mock, save_mock, game_mock, time_mock)

	test_root_window.add_child(menu)
	menu._ready()

	var daily_btn: Button = menu.get_node("SafeAreaLayout/ContentVBox/DailyButton") as Button
	var free_play_btn: Button = menu.get_node("SafeAreaLayout/ContentVBox/FreePlayButton") as Button

	assert_eq(daily_btn.text, "Daily Bag\n[2026-12-23]", "Fresh DailyButton label mismatch.")
	assert_eq(free_play_btn.text, "Free Play", "Fresh FreePlayButton label mismatch.")

	save_mock.daily_save_exists = true
	save_mock.free_play_save_exists = true
	menu.refresh_menu_state()
	assert_eq(daily_btn.text, "Resume Daily Bag\n[2026-12-23]", "Resume DailyButton label mismatch.")
	assert_eq(free_play_btn.text, "Resume Free Play", "Resume FreePlayButton label mismatch.")

	daily_mock.completed = true
	daily_mock.countdown = "04:15:32"
	menu.refresh_menu_state()
	assert_eq(daily_btn.text, "Daily Bag - Completed\n[Next in: 04:15:32]", "Completed DailyButton label mismatch.")
	assert_eq(free_play_btn.text, "Resume Free Play", "FreePlayButton must stay independent of completed daily state.")

	menu.free()
	daily_mock.free()
	save_mock.free()
	game_mock.free()
	time_mock.free()


func test_main_menu_stale_rollover_focus_and_timer_refresh() -> void:
	# Part 1: Mock verification for focus-in and 1-second timer tick refresh.
	var menu: MainMenu = _instantiate_menu()
	var daily_mock: MockDailyManager = MockDailyManager.new()
	var save_mock: MockSaveManager = MockSaveManager.new()
	var game_mock: MockGameManager = MockGameManager.new()
	var time_mock: MockTimeManager = MockTimeManager.new()
	daily_mock.save_manager_ref = save_mock
	daily_mock.completed = false
	daily_mock.purge_clears_save = true
	save_mock.daily_save_exists = true
	menu.set_managers(daily_mock, save_mock, game_mock, time_mock)

	test_root_window.add_child(menu)
	menu._ready()

	var daily_btn: Button = menu.get_node("SafeAreaLayout/ContentVBox/DailyButton") as Button
	var timer: Timer = menu.get_node("CountdownTimer") as Timer
	assert_eq(daily_mock.purge_calls, 1, "_ready() must invoke purge_stale_daily_save().")
	assert_false(save_mock.daily_save_exists, "Stale daily save must be purged on refresh.")
	assert_eq(daily_btn.text, "Daily Bag\n[2026-12-23]", "DailyButton must revert to fresh state after stale purge.")

	daily_mock.purge_clears_save = false
	daily_mock.completed = true
	daily_mock.countdown = "00:05:10"
	menu.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_eq(daily_mock.purge_calls, 2, "Focus-in must call purge_stale_daily_save().")
	assert_eq(daily_btn.text, "Daily Bag - Completed\n[Next in: 00:05:10]", "Focus-in must refresh countdown label.")

	daily_mock.countdown = "00:05:09"
	timer.timeout.emit()
	assert_eq(daily_mock.purge_calls, 3, "Countdown timer tick must call purge_stale_daily_save().")
	assert_eq(daily_btn.text, "Daily Bag - Completed\n[Next in: 00:05:09]", "Countdown timer tick must update live countdown.")

	menu.free()
	daily_mock.free()
	save_mock.free()
	game_mock.free()
	time_mock.free()

	# Part 2: Real DailyManagerAutoLoad + SaveManagerAutoLoad stale rollover integration.
	_remove_temp_dir(TEST_TEMP_DIR)
	var real_daily: DailyManagerAutoLoad = DailyManagerAutoLoad.new()
	var real_save: SaveManagerAutoLoad = SaveManagerAutoLoad.new()
	var real_game: GameManagerAutoLoad = GameManagerAutoLoad.new()
	var real_time: TimeManagerAutoLoad = TimeManagerAutoLoad.new()

	real_daily.set_ledger_path(TEST_TEMP_DIR.path_join("daily_records.json"))
	real_save.set_save_dir(TEST_TEMP_DIR.path_join("saves"))
	real_daily.set_save_manager(real_save)

	var stale_session: GameSession = real_game.start_daily_run(987654, "2020-01-01")
	assert_true(real_save.save_session("daily", stale_session.to_dict()), "Stale daily save fixture must write cleanly.")
	assert_true(real_save.has_save("daily"), "Stale daily save fixture must exist prior to MainMenu._ready().")

	var live_menu: MainMenu = _instantiate_menu()
	live_menu.set_managers(real_daily, real_save, real_game, real_time)
	test_root_window.add_child(live_menu)
	live_menu._ready()

	var live_daily_btn: Button = live_menu.get_node("SafeAreaLayout/ContentVBox/DailyButton") as Button
	var today_utc: String = real_daily.get_current_utc_date_string()
	assert_false(real_save.has_save("daily"), "Real DailyManager must purge stale IN_PROGRESS daily save.")
	assert_eq(live_daily_btn.text, "Daily Bag\n[%s]" % today_utc, "Live MainMenu must show fresh Daily Bag after rollover purge.")

	live_menu.free()
	real_daily.free()
	real_save.free()
	real_game.free()
	real_time.free()


func test_main_menu_daily_button_flows() -> void:
	var menu: MainMenu = _instantiate_menu()
	var daily_mock: MockDailyManager = MockDailyManager.new()
	var save_mock: MockSaveManager = MockSaveManager.new()
	var game_mock: MockGameManager = MockGameManager.new()
	var time_mock: MockTimeManager = MockTimeManager.new()
	menu.set_managers(daily_mock, save_mock, game_mock, time_mock)

	var daily_events: Array[bool] = []
	menu.daily_requested.connect(func(is_completed_review: bool) -> void:
		daily_events.append(is_completed_review)
	)

	test_root_window.add_child(menu)
	menu._ready()

	var daily_btn: Button = menu.get_node("SafeAreaLayout/ContentVBox/DailyButton") as Button

	# 1. Fresh Daily Bag launch.
	daily_btn.pressed.emit()
	assert_eq(game_mock.start_daily_calls.size(), 1, "Fresh daily click must call start_daily_run().")
	assert_eq(int(game_mock.start_daily_calls[0]["seed"]), 123456789, "start_daily_run must use DailyManager date seed.")
	assert_eq(str(game_mock.start_daily_calls[0]["utc_date"]), "2026-12-23", "start_daily_run must use current UTC date.")
	assert_eq(time_mock.start_calls, [0], "Fresh daily click must call time_manager.start(0).")
	assert_eq(daily_events, [false], "Fresh daily click must emit daily_requested(false).")

	# 2. Resume valid Daily Bag save.
	save_mock.daily_save_exists = true
	save_mock.daily_save_data = {"mode": "daily", "elapsed_seconds": 145}
	daily_btn.pressed.emit()
	assert_eq(save_mock.load_calls, ["daily"], "Resume daily click must load 'daily' save.")
	assert_eq(game_mock.restore_calls.size(), 1, "Resume daily click must call restore_session().")
	assert_eq(time_mock.start_calls, [0, 145], "Resume daily click must call time_manager.start(145).")
	assert_eq(daily_events, [false, false], "Resume daily click must emit daily_requested(false).")

	# 3. Corrupted/invalid save falls back cleanly to fresh seeded daily run.
	game_mock.restore_return_value = false
	daily_btn.pressed.emit()
	assert_eq(game_mock.start_daily_calls.size(), 2, "Invalid daily save must fall back to start_daily_run().")
	assert_eq(time_mock.start_calls, [0, 145, 0], "Invalid daily fallback must call time_manager.start(0).")
	assert_eq(daily_events, [false, false, false], "Fallback daily click must emit daily_requested(false).")

	# 4. Completed Daily Bag opens summary review without overwriting session.
	daily_mock.completed = true
	daily_btn.pressed.emit()
	assert_eq(time_mock.reset_calls, 1, "Completed daily click must call time_manager.reset().")
	assert_eq(game_mock.start_daily_calls.size(), 2, "Completed daily click must not start a new run.")
	assert_eq(game_mock.restore_calls.size(), 2, "Completed daily click must not restore a run.")
	assert_eq(daily_events, [false, false, false, true], "Completed daily click must emit daily_requested(true).")

	menu.free()
	daily_mock.free()
	save_mock.free()
	game_mock.free()
	time_mock.free()


func test_main_menu_free_play_button_flows() -> void:
	var menu: MainMenu = _instantiate_menu()
	var daily_mock: MockDailyManager = MockDailyManager.new()
	var save_mock: MockSaveManager = MockSaveManager.new()
	var game_mock: MockGameManager = MockGameManager.new()
	var time_mock: MockTimeManager = MockTimeManager.new()
	menu.set_managers(daily_mock, save_mock, game_mock, time_mock)

	var free_play_count: Array[int] = [0]
	menu.free_play_requested.connect(func() -> void:
		free_play_count[0] += 1
	)

	test_root_window.add_child(menu)
	menu._ready()

	var free_play_btn: Button = menu.get_node("SafeAreaLayout/ContentVBox/FreePlayButton") as Button

	# 1. Fresh Free Play launch.
	free_play_btn.pressed.emit()
	assert_eq(game_mock.start_free_play_calls.size(), 1, "Fresh Free Play click must call start_free_play_run().")
	assert_gt(float(game_mock.start_free_play_calls[0]), 0.0, "Free Play seed must be strictly positive.")
	assert_eq(time_mock.start_calls, [0], "Fresh Free Play click must call time_manager.start(0).")
	assert_eq(free_play_count[0], 1, "Fresh Free Play click must emit free_play_requested.")

	# 2. Resume valid Free Play save.
	save_mock.free_play_save_exists = true
	save_mock.free_play_save_data = {"mode": "free_play", "elapsed_seconds": 88}
	free_play_btn.pressed.emit()
	assert_eq(save_mock.load_calls, ["free_play"], "Resume Free Play click must load 'free_play' save.")
	assert_eq(game_mock.restore_calls.size(), 1, "Resume Free Play click must call restore_session().")
	assert_eq(time_mock.start_calls, [0, 88], "Resume Free Play click must call time_manager.start(88).")
	assert_eq(free_play_count[0], 2, "Resume Free Play click must emit free_play_requested.")

	# 3. Invalid Free Play save falls back cleanly to fresh run.
	game_mock.restore_return_value = false
	free_play_btn.pressed.emit()
	assert_eq(game_mock.start_free_play_calls.size(), 2, "Invalid Free Play save must fall back to start_free_play_run().")
	assert_gt(float(game_mock.start_free_play_calls[1]), 0.0, "Fallback Free Play seed must be positive.")
	assert_eq(time_mock.start_calls, [0, 88, 0], "Fallback Free Play click must call time_manager.start(0).")
	assert_eq(free_play_count[0], 3, "Fallback Free Play click must emit free_play_requested.")

	menu.free()
	daily_mock.free()
	save_mock.free()
	game_mock.free()
	time_mock.free()


func test_main_menu_utility_buttons_emit_signals() -> void:
	var menu: MainMenu = _instantiate_menu()
	var daily_mock: MockDailyManager = MockDailyManager.new()
	var save_mock: MockSaveManager = MockSaveManager.new()
	var game_mock: MockGameManager = MockGameManager.new()
	var time_mock: MockTimeManager = MockTimeManager.new()
	menu.set_managers(daily_mock, save_mock, game_mock, time_mock)

	var stats_count: Array[int] = [0]
	var how_to_count: Array[int] = [0]
	var credits_count: Array[int] = [0]
	menu.statistics_requested.connect(func() -> void:
		stats_count[0] += 1
	)
	menu.how_to_play_requested.connect(func() -> void:
		how_to_count[0] += 1
	)
	menu.credits_requested.connect(func() -> void:
		credits_count[0] += 1
	)

	test_root_window.add_child(menu)
	menu._ready()

	(menu.get_node("SafeAreaLayout/ContentVBox/StatsButton") as Button).pressed.emit()
	(menu.get_node("SafeAreaLayout/ContentVBox/HowToPlayButton") as Button).pressed.emit()
	(menu.get_node("SafeAreaLayout/ContentVBox/CreditsButton") as Button).pressed.emit()

	assert_eq(stats_count[0], 1, "StatsButton must emit statistics_requested.")
	assert_eq(how_to_count[0], 1, "HowToPlayButton must emit how_to_play_requested.")
	assert_eq(credits_count[0], 1, "CreditsButton must emit credits_requested.")

	menu.free()
	daily_mock.free()
	save_mock.free()
	game_mock.free()
	time_mock.free()


func test_main_menu_dynamic_sibling_autoload_lookup() -> void:
	var daily_mock: MockDailyManager = MockDailyManager.new()
	daily_mock.name = "DailyManager"
	daily_mock.utc_date = "2026-12-24"
	var save_mock: MockSaveManager = MockSaveManager.new()
	save_mock.name = "SaveManager"
	save_mock.free_play_save_exists = true
	var game_mock: MockGameManager = MockGameManager.new()
	game_mock.name = "GameManager"
	var time_mock: MockTimeManager = MockTimeManager.new()
	time_mock.name = "TimeManager"

	test_root_window.add_child(daily_mock)
	test_root_window.add_child(save_mock)
	test_root_window.add_child(game_mock)
	test_root_window.add_child(time_mock)

	var menu: MainMenu = _instantiate_menu()
	test_root_window.add_child(menu)
	menu._ready()

	var daily_btn: Button = menu.get_node("SafeAreaLayout/ContentVBox/DailyButton") as Button
	var free_play_btn: Button = menu.get_node("SafeAreaLayout/ContentVBox/FreePlayButton") as Button
	assert_eq(daily_btn.text, "Daily Bag\n[2026-12-24]", "MainMenu must discover DailyManager sibling dynamically.")
	assert_eq(free_play_btn.text, "Resume Free Play", "MainMenu must discover SaveManager sibling dynamically.")

	menu.free()
	daily_mock.free()
	save_mock.free()
	game_mock.free()
	time_mock.free()


func test_main_menu_layout_fits_720x1280_without_overlap() -> void:
	var menu: MainMenu = _instantiate_menu()
	var daily_mock: MockDailyManager = MockDailyManager.new()
	var save_mock: MockSaveManager = MockSaveManager.new()
	var game_mock: MockGameManager = MockGameManager.new()
	var time_mock: MockTimeManager = MockTimeManager.new()
	daily_mock.completed = true
	daily_mock.countdown = "23:59:59"
	menu.set_managers(daily_mock, save_mock, game_mock, time_mock)

	test_root_window.add_child(menu)
	menu._ready()
	menu.set_anchors_preset(Control.PRESET_TOP_LEFT)
	menu.size = Vector2(720.0, 1280.0)

	var bg: ColorRect = menu.get_node("Background") as ColorRect
	var safe_area: SafeAreaLayout = menu.get_node("SafeAreaLayout") as SafeAreaLayout
	var content_vbox: VBoxContainer = menu.get_node("SafeAreaLayout/ContentVBox") as VBoxContainer
	var title_box: VBoxContainer = content_vbox.get_node("TitleBox") as VBoxContainer

	bg.set_anchors_preset(Control.PRESET_TOP_LEFT)
	bg.size = Vector2(720.0, 1280.0)
	safe_area.set_anchors_preset(Control.PRESET_TOP_LEFT)
	safe_area.position = Vector2.ZERO
	safe_area.size = Vector2(720.0, 1280.0)
	safe_area.notification(Container.NOTIFICATION_SORT_CHILDREN)
	content_vbox.notification(Container.NOTIFICATION_SORT_CHILDREN)
	title_box.notification(Container.NOTIFICATION_SORT_CHILDREN)

	var min_size: Vector2 = content_vbox.get_combined_minimum_size()
	assert_lte(min_size.x, 720.0 - 64.0, "ContentVBox minimum width must fit inside 656px safe width.")
	assert_lte(min_size.y, 1280.0 - 96.0, "ContentVBox minimum height must fit inside 1184px safe height.")

	var viewport_bounds: Rect2 = Rect2(Vector2.ZERO, Vector2(720.0, 1280.0))
	var ordered_names: Array[String] = [
		"MascotRect",
		"TitleBox",
		"DailyButton",
		"FreePlayButton",
		"MenuSeparator",
		"StatsButton",
		"HowToPlayButton",
		"CreditsButton",
	]
	var prev_end_y: float = -1.0
	for child_name: String in ordered_names:
		var ctrl: Control = content_vbox.get_node(child_name) as Control
		var global_rect: Rect2 = Rect2(content_vbox.position + safe_area.position + ctrl.position, ctrl.size)
		assert_true(viewport_bounds.encloses(global_rect), "%s rect %s must stay within 720x1280 viewport." % [child_name, str(global_rect)])
		if prev_end_y >= 0.0:
			assert_gte(global_rect.position.y, prev_end_y, "%s must not overlap previous sibling vertically." % child_name)
		prev_end_y = global_rect.end.y

	var daily_btn: Button = content_vbox.get_node("DailyButton") as Button
	var btn_font: Font = daily_btn.get_theme_font("font")
	var btn_font_size: int = daily_btn.get_theme_font_size("font_size")
	var longest_line_width: float = btn_font.get_string_size("Daily Bag - Completed", HORIZONTAL_ALIGNMENT_LEFT, -1.0, btn_font_size).x
	assert_lte(longest_line_width, 628.0, "Longest DailyButton line must fit horizontally inside 656px button inner width.")

	menu.free()
	daily_mock.free()
	save_mock.free()
	game_mock.free()
	time_mock.free()


func _instantiate_menu() -> MainMenu:
	var packed: PackedScene = load(MAIN_MENU_SCENE_PATH) as PackedScene
	if packed == null:
		return null
	return packed.instantiate() as MainMenu


func _assert_text_supported_by_font(font: Font, text: String, label: String) -> void:
	for i: int in range(text.length()):
		var ch: String = text[i]
		if ch == "\n":
			continue
		assert_true(font.has_char(ord(ch)), "%s must support character '%s' (U+%04X)." % [label, ch, ord(ch)])


func _remove_temp_dir(dir_path: String) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while name != "":
		if name != "." and name != "..":
			var full_path: String = dir_path.path_join(name)
			if dir.current_is_dir():
				_remove_temp_dir(full_path)
			else:
				DirAccess.remove_absolute(full_path)
		name = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(dir_path)
