extends "res://tests/test_base.gd"

## Unit tests covering HowToPlayModal, CreditsModal, studio badges, URL-opener
## injection (zero real browser launches), RulesTextScaler integration,
## MOUSE_FILTER_STOP backdrop blocking, and MainMenu open/dismiss/reopen flows.

const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const HOW_TO_PLAY_SCENE_PATH: String = "res://scenes/how_to_play_modal.tscn"
const HOW_TO_PLAY_SCRIPT_PATH: String = "res://scripts/how_to_play_modal.gd"
const CREDITS_SCENE_PATH: String = "res://scenes/credits_modal.tscn"
const CREDITS_SCRIPT_PATH: String = "res://scripts/credits_modal.gd"
const THEME_PATH: String = "res://resources/theme_1930s.tres"
const OGS_BADGE_PATH: String = "res://assets/icons/OpenGameStackMonoChrome.png"
const AUDRAIN_BADGE_PATH: String = "res://assets/icons/AudrainEntertainment.png"
const GITHUB_BADGE_PATH: String = "res://assets/icons/github_icon.png"
const WEB_ICON_PATH: String = "res://assets/icons/web_icon.png"


class MockDailyManager extends Node:
	func purge_stale_daily_save(_current_utc_date: String = "") -> bool:
		return false

	func is_daily_completed(_date_str: String = "") -> bool:
		return false

	func get_formatted_countdown_to_next_utc() -> String:
		return "00:00:00"

	func get_current_utc_date_string() -> String:
		return "2026-12-23"

	func get_date_seed(_date_str: String = "") -> int:
		return 12345


class MockSaveManager extends Node:
	func has_save(_mode: String) -> bool:
		return false

	func load_session(_mode: String) -> Dictionary:
		return {}


class MockGameManager extends Node:
	func start_daily_run(_seed_value: int, _utc_date: String) -> Node:
		return null

	func start_free_play_run(_seed_value: int) -> Node:
		return null

	func restore_session(_data: Dictionary) -> bool:
		return false


class MockTimeManager extends Node:
	func start(_initial_seconds: int = 0) -> void:
		pass

	func reset() -> void:
		pass


func test_how_to_play_modal_hierarchy_fonts_and_rules_copy() -> void:
	assert_file_exists(HOW_TO_PLAY_SCENE_PATH, "how_to_play_modal.tscn must exist.")
	assert_file_exists(HOW_TO_PLAY_SCRIPT_PATH, "how_to_play_modal.gd must exist.")

	var modal: HowToPlayModal = _instantiate_how_to_play()
	assert_not_null(modal, "how_to_play_modal.tscn must instantiate as HowToPlayModal.")
	if modal == null:
		return

	test_root_window.add_child(modal)
	modal._ready()

	assert_eq(modal.mouse_filter, Control.MOUSE_FILTER_STOP, "HowToPlayModal root must block pointer events.")
	assert_not_null(modal.theme, "HowToPlayModal must assign a theme.")
	assert_eq(modal.theme.resource_path, THEME_PATH, "HowToPlayModal theme must be theme_1930s.tres.")

	var backdrop: ColorRect = modal.get_node_or_null("Backdrop") as ColorRect
	assert_not_null(backdrop, "HowToPlayModal Backdrop ColorRect must exist.")
	if backdrop != null:
		assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_STOP, "Backdrop must use MOUSE_FILTER_STOP.")
		assert_gte(backdrop.color.a, 0.85, "Backdrop must be dimmed or nearly opaque.")
		assert_approx(backdrop.anchor_right, 1.0, 0.001, "Backdrop must fill horizontally.")
		assert_approx(backdrop.anchor_bottom, 1.0, 0.001, "Backdrop must fill vertically.")

	var safe_area: SafeAreaLayout = modal.get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	assert_not_null(safe_area, "SafeAreaLayout must exist.")
	if safe_area != null:
		assert_eq(safe_area.base_margin_left, 24, "HowToPlayModal left base margin must be 24px.")
		assert_eq(safe_area.base_margin_right, 24, "HowToPlayModal right base margin must be 24px.")
		assert_eq(safe_area.base_margin_top, 48, "HowToPlayModal top base margin must be 48px.")
		assert_eq(safe_area.base_margin_bottom, 48, "HowToPlayModal bottom base margin must be 48px.")

	var card_panel: PanelContainer = modal.get_node_or_null("SafeAreaLayout/CardPanel") as PanelContainer
	assert_not_null(card_panel, "CardPanel must exist.")
	if card_panel != null:
		_assert_modal_card_style(card_panel, "HowToPlayModal CardPanel")

	var title_label: Label = modal.get_node_or_null("SafeAreaLayout/CardPanel/ContentVBox/TitleLabel") as Label
	assert_not_null(title_label, "HOW TO PLAY TitleLabel must exist.")
	if title_label != null:
		assert_eq(title_label.text, "HOW TO PLAY", "TitleLabel text mismatch.")
		assert_eq(title_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "TitleLabel must be centered.")
		assert_gte(float(title_label.get_theme_font_size("font_size")), 64.0, "TitleLabel font size must be >= 64px.")
		_assert_faux_bold_font_with_fallbacks(title_label.get_theme_font("font"), "HowToPlayModal TitleLabel")

	var rules_text: RulesTextScaler = modal.get_node_or_null("SafeAreaLayout/CardPanel/ContentVBox/RulesText") as RulesTextScaler
	assert_not_null(rules_text, "RulesText must use RulesTextScaler.")
	if rules_text != null:
		assert_false(rules_text.scroll_active, "RulesText scroll_active must be false.")
		assert_true(rules_text.bbcode_enabled, "RulesText bbcode_enabled must be true.")
		assert_gte(float(rules_text.max_font_size), 30.0, "RulesText max_font_size must be >= 30.")
		assert_lte(float(rules_text.max_font_size), 32.0, "RulesText max_font_size must be <= 32.")
		assert_eq(rules_text.min_font_size, 14, "RulesText min_font_size must be 14.")

		var normal_font: Font = rules_text.get_theme_font("normal_font")
		var bold_font: Font = rules_text.get_theme_font("bold_font")
		_assert_font_with_fallbacks(normal_font, "RulesText normal_font")
		_assert_faux_bold_font_with_fallbacks(bold_font, "RulesText bold_font")

		var parsed: String = rules_text.get_parsed_text()
		if normal_font != null:
			_assert_text_supported_by_font(normal_font, parsed, "RulesText normal_font")
		if bold_font != null:
			_assert_text_supported_by_font(bold_font, parsed, "RulesText bold_font")

		var required_keywords: Array[String] = [
			"100-tile",
			"1 to 10",
			"no blanks",
			"3x4",
			"12-tile",
			"5-letter",
			"Repeating letters",
			"plurals",
			"inflections",
			"+10",
			"2x Letter",
			"Slot 1",
			"+100",
			"Full Bag Clear",
			"Swap",
			"3 charges",
			"Discard",
			"unlimited",
			"Daily Bag",
			"UTC",
			"Free Play",
		]
		for keyword: String in required_keywords:
			assert_contains(parsed, keyword, "RulesText must include gameplay keyword '%s'." % keyword)

	var close_btn: Button = modal.get_node_or_null("SafeAreaLayout/CardPanel/ContentVBox/CloseButton") as Button
	assert_not_null(close_btn, "CloseButton must exist.")
	if close_btn != null:
		assert_eq(close_btn.text, "Got It!", "CloseButton label must be 'Got It!'.")
		assert_approx(close_btn.custom_minimum_size.y, 80.0, 0.01, "CloseButton height must be 80px.")
		assert_eq(close_btn.get_theme_font_size("font_size"), 36, "CloseButton font size must be 36px.")

	modal.free()


func test_how_to_play_modal_scaling_and_dismissal() -> void:
	var modal: HowToPlayModal = _instantiate_how_to_play()
	test_root_window.add_child(modal)
	modal._ready()

	var closed_count: Array[int] = [0]
	modal.closed.connect(func() -> void:
		closed_count[0] += 1
	)

	var rules_text: RulesTextScaler = modal.get_node("SafeAreaLayout/CardPanel/ContentVBox/RulesText") as RulesTextScaler
	var close_btn: Button = modal.get_node("SafeAreaLayout/CardPanel/ContentVBox/CloseButton") as Button

	# Standard 720x1280 card interior allocation for RulesText.
	rules_text.size = Vector2(624.0, 912.0)
	var tall_size: int = modal.refresh_layout()
	assert_gte(float(tall_size), 14.0, "Tall viewport font size must stay >= 14.")
	assert_lte(float(tall_size), 30.0, "Tall viewport font size must stay <= 30.")
	assert_false(rules_text.scroll_active, "scroll_active must stay false after tall layout scaling.")

	# Shorter portrait screen allocation triggers clean shrink-to-fit.
	rules_text.size = Vector2(624.0, 520.0)
	var short_size: int = modal.refresh_layout()
	assert_gte(float(short_size), 14.0, "Short viewport font size must stay >= 14.")
	assert_lte(float(short_size), float(tall_size), "Shorter viewport must shrink or match tall viewport font size.")
	assert_false(rules_text.scroll_active, "scroll_active must stay false after short layout scaling.")

	# Dismissal via CloseButton.
	modal.open_modal()
	assert_true(modal.visible, "open_modal() must show HowToPlayModal.")
	close_btn.pressed.emit()
	assert_false(modal.visible, "CloseButton must hide HowToPlayModal.")
	assert_eq(closed_count[0], 1, "CloseButton must emit closed once.")

	# Dismissal via Escape (ui_cancel).
	modal.open_modal()
	var esc_event: InputEventAction = InputEventAction.new()
	esc_event.action = "ui_cancel"
	esc_event.pressed = true
	modal._unhandled_input(esc_event)
	assert_false(modal.visible, "Escape (ui_cancel) must hide HowToPlayModal.")
	assert_eq(closed_count[0], 2, "Escape must emit closed once.")

	# Pressing Escape while hidden does nothing.
	modal._unhandled_input(esc_event)
	assert_eq(closed_count[0], 2, "Escape while hidden must not re-emit closed.")

	# Dismissal via Android hardware Back request.
	modal.open_modal()
	modal.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(modal.visible, "Android Back notification must hide HowToPlayModal.")
	assert_eq(closed_count[0], 3, "Android Back must emit closed once.")

	modal.free()


func test_credits_modal_hierarchy_badges_urls_and_dismissal() -> void:
	assert_file_exists(CREDITS_SCENE_PATH, "credits_modal.tscn must exist.")
	assert_file_exists(CREDITS_SCRIPT_PATH, "credits_modal.gd must exist.")
	assert_file_exists(OGS_BADGE_PATH, "OpenGameStackMonoChrome.png must exist.")
	assert_file_exists(AUDRAIN_BADGE_PATH, "AudrainEntertainment.png must exist.")
	assert_file_exists(GITHUB_BADGE_PATH, "github_icon.png must exist.")
	assert_file_exists(WEB_ICON_PATH, "web_icon.png must exist.")

	var modal: CreditsModal = _instantiate_credits()
	assert_not_null(modal, "credits_modal.tscn must instantiate as CreditsModal.")
	if modal == null:
		return

	var opened_urls: Array[String] = []
	var signal_urls: Array[String] = []
	modal.set_url_opener(func(url: String) -> void:
		opened_urls.append(url)
	)
	modal.link_opened.connect(func(url: String) -> void:
		signal_urls.append(url)
	)

	var closed_count: Array[int] = [0]
	modal.closed.connect(func() -> void:
		closed_count[0] += 1
	)

	test_root_window.add_child(modal)
	modal._ready()

	assert_eq(modal.mouse_filter, Control.MOUSE_FILTER_STOP, "CreditsModal root must block pointer events.")
	assert_eq(modal.theme.resource_path, THEME_PATH, "CreditsModal theme must be theme_1930s.tres.")

	var backdrop: ColorRect = modal.get_node_or_null("Backdrop") as ColorRect
	assert_not_null(backdrop, "CreditsModal Backdrop must exist.")
	if backdrop != null:
		assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_STOP, "CreditsModal Backdrop must use MOUSE_FILTER_STOP.")
		assert_gte(backdrop.color.a, 0.85, "CreditsModal Backdrop must be nearly opaque.")

	var safe_area: SafeAreaLayout = modal.get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	assert_not_null(safe_area, "CreditsModal SafeAreaLayout must exist.")
	if safe_area != null:
		assert_eq(safe_area.base_margin_left, 24, "CreditsModal left base margin must be 24px.")
		assert_eq(safe_area.base_margin_right, 24, "CreditsModal right base margin must be 24px.")
		assert_eq(safe_area.base_margin_top, 48, "CreditsModal top base margin must be 48px.")
		assert_eq(safe_area.base_margin_bottom, 48, "CreditsModal bottom base margin must be 48px.")

	var card_panel: PanelContainer = modal.get_node_or_null("SafeAreaLayout/CardPanel") as PanelContainer
	assert_not_null(card_panel, "CreditsModal CardPanel must exist.")
	if card_panel != null:
		_assert_modal_card_style(card_panel, "CreditsModal CardPanel")

	var title_label: Label = modal.get_node_or_null("SafeAreaLayout/CardPanel/ContentVBox/TitleLabel") as Label
	assert_not_null(title_label, "CREDITS TitleLabel must exist.")
	if title_label != null:
		assert_eq(title_label.text, "CREDITS", "Credits title text mismatch.")
		assert_eq(title_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "Credits title must be centered.")
		assert_eq(title_label.get_theme_font_size("font_size"), 64, "Credits title font size must be 64px.")
		_assert_faux_bold_font_with_fallbacks(title_label.get_theme_font("font"), "CreditsModal TitleLabel")

	var rows_path: String = "SafeAreaLayout/CardPanel/ContentVBox/RowsContainer"
	var expected_rows: Array[Dictionary] = [
		{
			"row": "OpenGameStackRow",
			"badge": OGS_BADGE_PATH,
			"text": "Developed by Open Game Stack",
			"button": "OgsLinkButton",
			"url": "https://opengamestack.org/",
		},
		{
			"row": "AudrainRow",
			"badge": AUDRAIN_BADGE_PATH,
			"text": "Published by Audrain Entertainment",
			"button": "AudrainLinkButton",
			"url": "https://audrain.games/",
		},
		{
			"row": "GitHubRow",
			"badge": GITHUB_BADGE_PATH,
			"text": "Five Letter Draw is an open-source game hosted on GitHub",
			"button": "GitHubLinkButton",
			"url": "https://github.com/OpenGameStack-Games/FiveLetterDraw",
		},
	]

	for entry: Dictionary in expected_rows:
		var row_name: String = str(entry["row"])
		var row: HBoxContainer = modal.get_node_or_null(rows_path + "/" + row_name) as HBoxContainer
		assert_not_null(row, "%s must exist as an HBoxContainer." % row_name)
		if row == null:
			continue

		var badge: TextureRect = row.get_node_or_null("BadgeTexture") as TextureRect
		assert_not_null(badge, "%s BadgeTexture must exist." % row_name)
		if badge != null:
			assert_eq(badge.custom_minimum_size, Vector2(144.0, 144.0), "%s badge must be 144x144." % row_name)
			assert_not_null(badge.texture, "%s badge texture must load." % row_name)
			if badge.texture != null:
				assert_eq(badge.texture.resource_path, str(entry["badge"]), "%s badge texture path mismatch." % row_name)

		var label: Label = row.get_node_or_null("InfoVBox/AttributionLabel") as Label
		assert_not_null(label, "%s AttributionLabel must exist." % row_name)
		if label != null:
			assert_eq(label.text, str(entry["text"]), "%s attribution copy mismatch." % row_name)
			assert_eq(label.get_theme_font_size("font_size"), 24, "%s attribution font size must be 24px." % row_name)
			assert_ne(label.autowrap_mode, TextServer.AUTOWRAP_OFF, "%s attribution label must wrap." % row_name)

		var btn: Button = row.get_node_or_null("InfoVBox/" + str(entry["button"])) as Button
		assert_not_null(btn, "%s link button must exist." % row_name)
		if btn != null:
			assert_eq(btn.custom_minimum_size, Vector2(48.0, 48.0), "%s link button must be 48x48." % row_name)
			assert_not_null(btn.icon, "%s link button icon must load." % row_name)
			if btn.icon != null:
				assert_eq(btn.icon.resource_path, WEB_ICON_PATH, "%s link button icon must be web_icon.png." % row_name)
			assert_eq(btn.text, "", "%s link button must not print URL text." % row_name)
			btn.pressed.emit()

	assert_eq(opened_urls, [
		"https://opengamestack.org/",
		"https://audrain.games/",
		"https://github.com/OpenGameStack-Games/FiveLetterDraw",
	], "Injected URL opener must receive exact expected URLs.")
	assert_eq(signal_urls, opened_urls, "link_opened signal must emit exact expected URLs.")

	# Confirm no visible label, RichTextLabel, button text, or tooltip contains raw URLs.
	_assert_no_raw_urls_in_tree(modal)

	var close_btn: Button = modal.get_node_or_null("SafeAreaLayout/CardPanel/ContentVBox/CloseButton") as Button
	assert_not_null(close_btn, "CreditsModal CloseButton must exist.")
	if close_btn != null:
		assert_eq(close_btn.text, "Got It!", "CreditsModal CloseButton label must be 'Got It!'.")
		assert_approx(close_btn.custom_minimum_size.y, 80.0, 0.01, "CreditsModal CloseButton height must be 80px.")
		assert_eq(close_btn.get_theme_font_size("font_size"), 36, "CreditsModal CloseButton font size must be 36px.")
		close_btn.pressed.emit()
		assert_false(modal.visible, "CreditsModal CloseButton must hide modal.")
		assert_eq(closed_count[0], 1, "CreditsModal CloseButton must emit closed once.")

	modal.open_modal()
	var esc_event: InputEventAction = InputEventAction.new()
	esc_event.action = "ui_cancel"
	esc_event.pressed = true
	modal._unhandled_input(esc_event)
	assert_false(modal.visible, "Escape must hide CreditsModal.")
	assert_eq(closed_count[0], 2, "Escape must emit closed once.")

	modal.open_modal()
	modal.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(modal.visible, "Android Back must hide CreditsModal.")
	assert_eq(closed_count[0], 3, "Android Back must emit closed once.")

	modal.free()


func test_credits_modal_layout_fits_720x1280() -> void:
	var modal: CreditsModal = _instantiate_credits()
	test_root_window.add_child(modal)
	modal._ready()
	_layout_modal_to_720x1280(modal)

	var card_panel: PanelContainer = modal.get_node("SafeAreaLayout/CardPanel") as PanelContainer
	var content_vbox: VBoxContainer = card_panel.get_node("ContentVBox") as VBoxContainer
	var rows_container: VBoxContainer = content_vbox.get_node("RowsContainer") as VBoxContainer
	rows_container.notification(Container.NOTIFICATION_SORT_CHILDREN)

	var min_size: Vector2 = content_vbox.get_combined_minimum_size()
	assert_lte(min_size.x, 720.0 - 48.0 - 48.0, "CreditsModal content minimum width must fit inside 624px card width.")
	assert_lte(min_size.y, 1280.0 - 96.0 - 48.0, "CreditsModal content minimum height must fit inside 1136px card height.")

	var viewport_bounds: Rect2 = Rect2(Vector2.ZERO, Vector2(720.0, 1280.0))
	var card_rect: Rect2 = Rect2(card_panel.position, card_panel.size)
	assert_true(viewport_bounds.encloses(card_rect), "CreditsModal CardPanel %s must fit in 720x1280." % str(card_rect))

	modal.free()


func test_main_menu_opens_dismisses_and_reopens_modals_without_duplicates() -> void:
	var packed: PackedScene = load(MAIN_MENU_SCENE_PATH) as PackedScene
	assert_not_null(packed, "main_menu.tscn must load cleanly.")
	if packed == null:
		return

	var menu: MainMenu = packed.instantiate() as MainMenu
	var daily_mock: MockDailyManager = MockDailyManager.new()
	var save_mock: MockSaveManager = MockSaveManager.new()
	var game_mock: MockGameManager = MockGameManager.new()
	var time_mock: MockTimeManager = MockTimeManager.new()
	menu.set_managers(daily_mock, save_mock, game_mock, time_mock)

	test_root_window.add_child(menu)
	var pre_how_to: HowToPlayModal = menu.get_node_or_null("HowToPlayModal") as HowToPlayModal
	var pre_credits: CreditsModal = menu.get_node_or_null("CreditsModal") as CreditsModal
	if pre_how_to != null:
		pre_how_to._ready()
	if pre_credits != null:
		pre_credits._ready()
	menu._ready()

	var initial_child_count: int = menu.get_child_count()
	var how_to_modal: HowToPlayModal = menu.get_node_or_null("HowToPlayModal") as HowToPlayModal
	var credits_modal: CreditsModal = menu.get_node_or_null("CreditsModal") as CreditsModal
	var how_to_btn: Button = menu.get_node("SafeAreaLayout/ContentVBox/HowToPlayButton") as Button
	var credits_btn: Button = menu.get_node("SafeAreaLayout/ContentVBox/CreditsButton") as Button

	assert_not_null(how_to_modal, "HowToPlayModal must be pre-instanced in main_menu.tscn.")
	assert_not_null(credits_modal, "CreditsModal must be pre-instanced in main_menu.tscn.")
	if how_to_modal == null or credits_modal == null:
		menu.free()
		daily_mock.free()
		save_mock.free()
		game_mock.free()
		time_mock.free()
		return

	assert_false(how_to_modal.visible, "HowToPlayModal must be hidden by default.")
	assert_false(credits_modal.visible, "CreditsModal must be hidden by default.")

	var esc_event: InputEventAction = InputEventAction.new()
	esc_event.action = "ui_cancel"
	esc_event.pressed = true

	# Open, close via Got It, re-open, and close via Escape for HowToPlayModal.
	how_to_btn.pressed.emit()
	assert_true(how_to_modal.visible, "HowToPlayButton must open HowToPlayModal.")
	assert_false(credits_modal.visible, "CreditsModal must stay hidden.")
	assert_eq(menu.get_child_count(), initial_child_count, "Opening HowToPlayModal must not duplicate nodes.")

	(how_to_modal.get_node("SafeAreaLayout/CardPanel/ContentVBox/CloseButton") as Button).pressed.emit()
	assert_false(how_to_modal.visible, "Got It button must hide HowToPlayModal.")

	how_to_btn.pressed.emit()
	assert_true(how_to_modal.visible, "HowToPlayModal must re-open cleanly after dismissal.")
	assert_eq(menu.get_child_count(), initial_child_count, "Re-opening HowToPlayModal must not duplicate nodes.")
	how_to_modal._unhandled_input(esc_event)
	assert_false(how_to_modal.visible, "Escape must dismiss re-opened HowToPlayModal.")

	# Open, close via Got It, re-open, and close via Back for CreditsModal.
	credits_btn.pressed.emit()
	assert_true(credits_modal.visible, "CreditsButton must open CreditsModal.")
	assert_false(how_to_modal.visible, "HowToPlayModal must stay hidden.")
	assert_eq(menu.get_child_count(), initial_child_count, "Opening CreditsModal must not duplicate nodes.")

	(credits_modal.get_node("SafeAreaLayout/CardPanel/ContentVBox/CloseButton") as Button).pressed.emit()
	assert_false(credits_modal.visible, "Got It button must hide CreditsModal.")

	credits_btn.pressed.emit()
	assert_true(credits_modal.visible, "CreditsModal must re-open cleanly after dismissal.")
	assert_eq(menu.get_child_count(), initial_child_count, "Re-opening CreditsModal must not duplicate nodes.")
	credits_modal.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(credits_modal.visible, "Android Back must dismiss re-opened CreditsModal.")

	# Switching directly from HowToPlayModal to CreditsModal closes the prior overlay.
	how_to_btn.pressed.emit()
	assert_true(how_to_modal.visible, "HowToPlayModal must open.")
	credits_btn.pressed.emit()
	assert_true(credits_modal.visible, "CreditsModal must open on switch.")
	assert_false(how_to_modal.visible, "Switching to CreditsModal must close HowToPlayModal.")
	assert_eq(credits_modal.get_index(), menu.get_child_count() - 1, "Active modal must sit on top of siblings.")
	assert_eq(menu.get_child_count(), initial_child_count, "Switching modals must not create duplicates.")

	menu.free()
	daily_mock.free()
	save_mock.free()
	game_mock.free()
	time_mock.free()


func _instantiate_how_to_play() -> HowToPlayModal:
	var packed: PackedScene = load(HOW_TO_PLAY_SCENE_PATH) as PackedScene
	if packed == null:
		return null
	return packed.instantiate() as HowToPlayModal


func _instantiate_credits() -> CreditsModal:
	var packed: PackedScene = load(CREDITS_SCENE_PATH) as PackedScene
	if packed == null:
		return null
	return packed.instantiate() as CreditsModal


func _assert_modal_card_style(card_panel: PanelContainer, label: String) -> void:
	var style: StyleBoxFlat = card_panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(style, "%s must resolve a StyleBoxFlat." % label)
	if style == null:
		return
	assert_true(style.bg_color.is_equal_approx(ThemeConstants.COLOR_PANEL_BG), "%s bg_color must be #0e0e10." % label)
	assert_true(style.border_color.is_equal_approx(ThemeConstants.COLOR_FOREGROUND), "%s border_color must be white." % label)
	assert_eq(style.border_width_left, 3, "%s left border width must be 3px." % label)
	assert_eq(style.border_width_top, 3, "%s top border width must be 3px." % label)
	assert_eq(style.border_width_right, 3, "%s right border width must be 3px." % label)
	assert_eq(style.border_width_bottom, 3, "%s bottom border width must be 3px." % label)
	assert_eq(style.corner_radius_top_left, 12, "%s top-left corner radius must be 12px." % label)
	assert_eq(style.corner_radius_top_right, 12, "%s top-right corner radius must be 12px." % label)
	assert_eq(style.corner_radius_bottom_left, 12, "%s bottom-left corner radius must be 12px." % label)
	assert_eq(style.corner_radius_bottom_right, 12, "%s bottom-right corner radius must be 12px." % label)
	assert_approx(style.content_margin_left, 24.0, 0.01, "%s content_margin_left must be 24px." % label)
	assert_approx(style.content_margin_top, 24.0, 0.01, "%s content_margin_top must be 24px." % label)
	assert_approx(style.content_margin_right, 24.0, 0.01, "%s content_margin_right must be 24px." % label)
	assert_approx(style.content_margin_bottom, 24.0, 0.01, "%s content_margin_bottom must be 24px." % label)


func _assert_font_with_fallbacks(font: Font, label: String) -> void:
	assert_not_null(font, "%s must resolve a font." % label)
	if font == null:
		return
	assert_true(font is FontVariation, "%s must be a FontVariation." % label)
	assert_false(font is SystemFont, "%s must not be a SystemFont." % label)
	if font is FontVariation:
		var fb_paths: Array[String] = []
		for fb: Font in font.fallbacks:
			fb_paths.append(fb.resource_path)
		assert_true("res://assets/fonts/NotoSansSymbols-Regular.ttf" in fb_paths, "%s must include NotoSansSymbols-Regular.ttf fallback." % label)
		assert_true("res://assets/fonts/DejaVuSans.ttf" in fb_paths, "%s must include DejaVuSans.ttf fallback." % label)


func _assert_faux_bold_font_with_fallbacks(font: Font, label: String) -> void:
	_assert_font_with_fallbacks(font, label)
	if font is FontVariation:
		assert_gte(font.variation_embolden, 0.35, "%s variation_embolden must be >= 0.35." % label)
		assert_lte(font.variation_embolden, 0.5, "%s variation_embolden must be <= 0.5 so letters do not touch." % label)


func _assert_text_supported_by_font(font: Font, text: String, label: String) -> void:
	for i: int in range(text.length()):
		var ch: String = text[i]
		if ch == "\n" or ch == "\r" or ch == "\t":
			continue
		assert_true(font.has_char(ord(ch)), "%s must support character '%s' (U+%04X)." % [label, ch, ord(ch)])


func _assert_no_raw_urls_in_tree(node: Node) -> void:
	if node is Label:
		var lbl: Label = node as Label
		assert_false("https://" in lbl.text or "http://" in lbl.text, "Label '%s' must not display raw URL." % lbl.name)
	elif node is RichTextLabel:
		var rlbl: RichTextLabel = node as RichTextLabel
		assert_false("https://" in rlbl.text or "http://" in rlbl.text, "RichTextLabel '%s' must not display raw URL." % rlbl.name)
	elif node is Button:
		var btn: Button = node as Button
		assert_false("https://" in btn.text or "http://" in btn.text, "Button '%s' text must not display raw URL." % btn.name)

	if node is Control:
		var ctrl: Control = node as Control
		assert_false("https://" in ctrl.tooltip_text or "http://" in ctrl.tooltip_text, "Control '%s' tooltip must not display raw URL." % ctrl.name)

	for child: Node in node.get_children():
		_assert_no_raw_urls_in_tree(child)


func _layout_modal_to_720x1280(modal: Control) -> void:
	modal.set_anchors_preset(Control.PRESET_TOP_LEFT)
	modal.size = Vector2(720.0, 1280.0)
	var safe_area: SafeAreaLayout = modal.get_node("SafeAreaLayout") as SafeAreaLayout
	safe_area.set_anchors_preset(Control.PRESET_TOP_LEFT)
	safe_area.position = Vector2.ZERO
	safe_area.size = Vector2(720.0, 1280.0)
	safe_area.notification(Container.NOTIFICATION_SORT_CHILDREN)
	var card_panel: PanelContainer = safe_area.get_node("CardPanel") as PanelContainer
	card_panel.notification(Container.NOTIFICATION_SORT_CHILDREN)
	var content_vbox: VBoxContainer = card_panel.get_node("ContentVBox") as VBoxContainer
	content_vbox.notification(Container.NOTIFICATION_SORT_CHILDREN)
