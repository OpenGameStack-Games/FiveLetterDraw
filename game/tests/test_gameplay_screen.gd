extends "res://tests/test_base.gd"

## Unit and layout tests covering GameplayScreen (res://scenes/gameplay_screen.tscn),
## responsive 720x1280 layout bounds, zero-jitter ToastOverlay, HUD bindings,
## Swap/Discard/Shuffle tactical controls, FinishConfirmModal, keyboard shortcuts,
## and Web/HTML5 font glyph coverage.

const GAMEPLAY_SCENE_PATH: String = "res://scenes/gameplay_screen.tscn"
const GAMEPLAY_SCRIPT_PATH: String = "res://scripts/gameplay_screen.gd"
const THEME_PATH: String = "res://resources/theme_1930s.tres"
const DEJAVU_FONT_PATH: String = "res://assets/fonts/DejaVuSans.ttf"
const SYMBOLS_FONT_PATH: String = "res://assets/fonts/NotoSansSymbols-Regular.ttf"

const GameSessionScript: GDScript = preload("res://scripts/game_session.gd")


class MockWordBank extends Node:
	var valid_words: Dictionary = {}

	func is_valid_word(word: String) -> bool:
		return valid_words.has(word.strip_edges().to_upper())


class MockGameManager extends Node:
	var active_session: GameSession = null
	var start_free_play_calls: Array[int] = []
	var word_bank_ref: Node = null

	func get_active_session() -> GameSession:
		return active_session

	func has_active_session() -> bool:
		return active_session != null

	func start_free_play_run(seed_value: int) -> GameSession:
		start_free_play_calls.append(seed_value)
		var session: GameSession = GameSessionScript.new(word_bank_ref) as GameSession
		session.start_new_run(GameSessionScript.MODE_FREE_PLAY, seed_value, "")
		active_session = session
		return session


class MockTimeManager extends Node:
	signal time_updated(seconds: int, formatted_str: String)

	var elapsed_seconds: int = 0
	var active: bool = false
	var paused: bool = false
	var start_calls: Array[int] = []
	var pause_calls: int = 0
	var resume_calls: int = 0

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

	func is_active() -> bool:
		return active

	func get_elapsed_seconds() -> int:
		return elapsed_seconds

	func get_formatted_time() -> String:
		return TimeManagerAutoLoad.format_time(elapsed_seconds)

	func advance_to(seconds: int) -> void:
		elapsed_seconds = maxi(0, seconds)
		time_updated.emit(elapsed_seconds, get_formatted_time())


class MockSaveManager extends Node:
	var flush_calls: int = 0

	func flush_save() -> void:
		flush_calls += 1


func test_scene_hierarchy_layout_bounds_and_ergonomic_heights() -> void:
	assert_file_exists(GAMEPLAY_SCENE_PATH, "gameplay_screen.tscn must exist.")
	assert_file_exists(GAMEPLAY_SCRIPT_PATH, "gameplay_screen.gd must exist.")

	var wb: MockWordBank = MockWordBank.new()
	var gm: MockGameManager = MockGameManager.new()
	gm.word_bank_ref = wb
	var tm: MockTimeManager = MockTimeManager.new()
	var sm: MockSaveManager = MockSaveManager.new()

	var screen: GameplayScreen = _instantiate_screen(gm, tm, sm, wb)
	assert_not_null(screen, "gameplay_screen.tscn must instantiate as GameplayScreen.")
	if screen == null:
		_free_nodes([wb, gm, tm, sm])
		return

	var bg: ColorRect = screen.get_node_or_null("Background") as ColorRect
	assert_not_null(bg, "Background ColorRect must exist.")
	if bg != null:
		assert_true(bg.color.is_equal_approx(ThemeConstants.COLOR_BG_DARK), "Background must be #121212.")

	var safe_area: SafeAreaLayout = screen.get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	var content_vbox: VBoxContainer = screen.get_node_or_null("SafeAreaLayout/ContentVBox") as VBoxContainer
	assert_not_null(safe_area, "SafeAreaLayout must exist.")
	assert_not_null(content_vbox, "ContentVBox must exist under SafeAreaLayout.")

	# Force portrait 720x1280 layout pass and verify zero overflow or overlap.
	screen.set_size(Vector2(720.0, 1280.0))
	if safe_area != null:
		safe_area.apply_insets({"left": 0, "top": 0, "right": 0, "bottom": 0})
		safe_area.set_size(Vector2(720.0, 1280.0))
	if content_vbox != null:
		var min_content_size: Vector2 = content_vbox.get_combined_minimum_size()
		var max_inner_height: float = 1280.0 - float(safe_area.base_margin_top + safe_area.base_margin_bottom)
		assert_lte(min_content_size.y, max_inner_height, "ContentVBox minimum height must fit inside 720x1280 safe area.")
		assert_lte(min_content_size.x, 720.0 - float(safe_area.base_margin_left + safe_area.base_margin_right), "ContentVBox minimum width must fit inside 720x1280 safe area.")

		# Verify direct layout order and zero vertical overlap across primary sections.
		var section_paths: Array[String] = [
			"HeaderRow",
			"HudPanel",
			"ToastOverlay",
			"WordStage",
			"TileRack",
			"PrimaryActionsRow",
			"TacticalActionsRow",
		]
		var prev_bottom: float = -1.0
		var y_cursor: float = float(safe_area.base_margin_top)
		var separation: float = float(content_vbox.get_theme_constant("separation"))
		for i: int in range(section_paths.size()):
			var ctrl: Control = content_vbox.get_node_or_null(section_paths[i]) as Control
			assert_not_null(ctrl, "Section '%s' must exist under ContentVBox." % section_paths[i])
			if ctrl != null:
				var h: float = maxf(ctrl.size.y, ctrl.get_combined_minimum_size().y)
				if prev_bottom >= 0.0:
					assert_gte(y_cursor, prev_bottom, "Section '%s' must not overlap previous section." % section_paths[i])
				prev_bottom = y_cursor + h
				y_cursor = prev_bottom + separation
		assert_lte(prev_bottom, 1280.0 - float(safe_area.base_margin_bottom), "All vertical sections must fit within 720x1280 height.")

	# Verify ergonomic touch button minimum dimensions.
	var back_btn: Button = screen.get_node_or_null("SafeAreaLayout/ContentVBox/HeaderRow/BackButton") as Button
	var pause_btn: Button = screen.get_node_or_null("SafeAreaLayout/ContentVBox/HeaderRow/PauseButton") as Button
	var stats_btn: Button = screen.get_node_or_null("SafeAreaLayout/ContentVBox/HeaderRow/StatsButton") as Button
	assert_not_null(back_btn, "BackButton must exist.")
	assert_not_null(pause_btn, "PauseButton must exist.")
	assert_not_null(stats_btn, "StatsButton must exist.")
	if back_btn != null:
		assert_gte(back_btn.custom_minimum_size.x, 64.0, "BackButton width must be >= 64px.")
		assert_gte(back_btn.custom_minimum_size.y, 64.0, "BackButton height must be >= 64px.")
	if pause_btn != null:
		assert_gte(pause_btn.custom_minimum_size.y, 64.0, "PauseButton height must be >= 64px.")
	if stats_btn != null:
		assert_gte(stats_btn.custom_minimum_size.y, 64.0, "StatsButton height must be >= 64px.")

	for btn_path: String in [
		"SafeAreaLayout/ContentVBox/PrimaryActionsRow/BackspaceButton",
		"SafeAreaLayout/ContentVBox/PrimaryActionsRow/ClearButton",
		"SafeAreaLayout/ContentVBox/PrimaryActionsRow/SubmitButton",
		"SafeAreaLayout/ContentVBox/TacticalActionsRow/ShuffleButton",
		"SafeAreaLayout/ContentVBox/TacticalActionsRow/SwapButton",
		"SafeAreaLayout/ContentVBox/TacticalActionsRow/DiscardButton",
		"SafeAreaLayout/ContentVBox/TacticalActionsRow/FinishButton",
	]:
		var btn: Button = screen.get_node_or_null(btn_path) as Button
		assert_not_null(btn, "Button must exist: %s" % btn_path)
		if btn != null:
			assert_gte(btn.custom_minimum_size.y, 56.0, "Button '%s' must be >= 56px tall." % btn.name)

	# Verify FinishConfirmModal styling and mouse blocking.
	var modal: Control = screen.get_node_or_null("FinishConfirmModal") as Control
	var card: PanelContainer = screen.get_node_or_null("FinishConfirmModal/SafeAreaLayout/CenterContainer/CardPanel") as PanelContainer
	assert_not_null(modal, "FinishConfirmModal must exist.")
	assert_not_null(card, "FinishConfirmModal CardPanel must exist.")
	if modal != null:
		assert_false(modal.visible, "FinishConfirmModal must start hidden.")
		assert_eq(modal.mouse_filter, Control.MOUSE_FILTER_STOP, "FinishConfirmModal must block pointer events.")
	if card != null:
		var card_style: StyleBoxFlat = card.get_theme_stylebox("panel") as StyleBoxFlat
		assert_not_null(card_style, "CardPanel must have a StyleBoxFlat panel override.")
		if card_style != null:
			assert_true(card_style.bg_color.is_equal_approx(ThemeConstants.COLOR_PANEL_BG), "CardPanel fill must be #0e0e10.")
			assert_true(card_style.border_color.is_equal_approx(ThemeConstants.COLOR_FOREGROUND), "CardPanel border must be #ffffff.")
			assert_eq(card_style.border_width_left, ThemeConstants.BORDER_WIDTH_PANEL, "CardPanel border must be 3px.")
			assert_eq(card_style.corner_radius_top_left, ThemeConstants.CORNER_RADIUS_PANEL, "CardPanel corner radius must be 12px.")

	_free_nodes([screen, wb, gm, tm, sm])


func test_font_symbol_glyph_coverage_and_fallbacks() -> void:
	var theme: Theme = load(THEME_PATH) as Theme
	assert_not_null(theme, "theme_1930s.tres must load.")
	if theme == null:
		return

	var default_font: Font = theme.default_font
	assert_not_null(default_font, "theme_1930s.tres default_font must not be null.")
	if default_font != null:
		assert_true(default_font is FontVariation, "Theme default_font must remain a FontVariation.")
		var symbols: Array[String] = ["<", "|", "⌫", "•"]
		for sym: String in symbols:
			assert_true(default_font.has_char(ord(sym)), "Theme default_font must contain glyph '%s' (U+%04X)." % [sym, ord(sym)])

		var variation: FontVariation = default_font as FontVariation
		var found_dejavu: bool = false
		var found_symbols: bool = false
		for fb: Font in variation.fallbacks:
			if fb != null and fb.resource_path == DEJAVU_FONT_PATH:
				found_dejavu = true
			if fb != null and fb.resource_path == SYMBOLS_FONT_PATH:
				found_symbols = true
		assert_true(found_dejavu, "Theme font fallbacks must include DejaVuSans.ttf.")
		assert_true(found_symbols, "Theme font fallbacks must include NotoSansSymbols-Regular.ttf.")

	var wb: MockWordBank = MockWordBank.new()
	var gm: MockGameManager = MockGameManager.new()
	gm.word_bank_ref = wb
	var tm: MockTimeManager = MockTimeManager.new()
	var sm: MockSaveManager = MockSaveManager.new()
	var screen: GameplayScreen = _instantiate_screen(gm, tm, sm, wb)
	if screen != null:
		var checks: Array[Dictionary] = [
			{"path": "SafeAreaLayout/ContentVBox/HeaderRow/BackButton", "glyph": "<"},
			{"path": "SafeAreaLayout/ContentVBox/HeaderRow/PauseButton", "glyph": "|"},
			{"path": "SafeAreaLayout/ContentVBox/PrimaryActionsRow/BackspaceButton", "glyph": "⌫"},
			{"path": "SafeAreaLayout/ContentVBox/HeaderRow/HeaderCenter/ModeTitleLabel", "glyph": "•"},
		]
		for check: Dictionary in checks:
			var ctrl: Control = screen.get_node_or_null(check["path"] as String) as Control
			var glyph: String = check["glyph"] as String
			assert_not_null(ctrl, "Control must exist for glyph check: %s" % (check["path"] as String))
			if ctrl != null:
				var ctrl_font: Font = ctrl.get_theme_font("font")
				assert_not_null(ctrl_font, "Control '%s' must resolve a valid font." % ctrl.name)
				if ctrl_font != null:
					assert_true(ctrl_font.has_char(ord(glyph)), "Control '%s' font must contain glyph '%s'." % [ctrl.name, glyph])
				if ctrl_font is FontVariation:
					var fv: FontVariation = ctrl_font as FontVariation
					assert_not_null(fv.base_font, "FontVariation on '%s' must explicitly bind base_font." % ctrl.name)
					assert_gte(fv.fallbacks.size(), 2, "FontVariation on '%s' must retain both bundled fallbacks." % ctrl.name)
					if fv.variation_embolden > 0.0:
						assert_gte(fv.variation_embolden, 0.35, "variation_embolden must stay >= 0.35.")
						assert_lte(fv.variation_embolden, 0.50, "variation_embolden must stay <= 0.50.")

	_free_nodes([screen, wb, gm, tm, sm])


func test_direct_launch_fallback_and_daily_hud_binding() -> void:
	var wb: MockWordBank = MockWordBank.new()
	var gm: MockGameManager = MockGameManager.new()
	gm.word_bank_ref = wb
	var tm: MockTimeManager = MockTimeManager.new()
	var sm: MockSaveManager = MockSaveManager.new()

	# Direct launch fallback initializes Free Play and starts TimeManager at 0.
	var screen: GameplayScreen = _instantiate_screen(gm, tm, sm, wb)
	assert_not_null(screen, "GameplayScreen must instantiate.")
	assert_eq(gm.start_free_play_calls.size(), 1, "Direct launch must start Free Play when no session is active.")
	assert_eq(tm.start_calls, [0], "Direct launch must start TimeManager at 0.")
	assert_eq(_get_label_text(screen, "SafeAreaLayout/ContentVBox/HeaderRow/HeaderCenter/ModeTitleLabel"), "FREE PLAY", "Free Play title must display 'FREE PLAY'.")
	assert_eq(_get_label_text(screen, "SafeAreaLayout/ContentVBox/HeaderRow/HeaderCenter/TimerLabel"), "00:00", "TimerLabel must initialize to '00:00'.")
	assert_eq(_get_label_text(screen, "SafeAreaLayout/ContentVBox/HudPanel/HudVBox/HudMetricsRow/ScoreLabel"), "SCORE: 0", "ScoreLabel must show initial score.")
	assert_eq(_get_label_text(screen, "SafeAreaLayout/ContentVBox/HudPanel/HudVBox/HudMetricsRow/BagLabel"), "BAG: 88", "BagLabel must show 88 remaining tiles.")
	assert_eq(_get_label_text(screen, "SafeAreaLayout/ContentVBox/HudPanel/HudVBox/HudMetricsRow/WordsLabel"), "WORDS: 0/20", "WordsLabel must show 'WORDS: 0/20'.")
	assert_eq(_get_label_text(screen, "SafeAreaLayout/ContentVBox/HudPanel/HudVBox/LastWordLabel"), "STAGE A 5-LETTER WORD", "LastWordLabel must show starter prompt.")

	# Timer updates live via time_updated signal.
	tm.advance_to(125)
	assert_eq(_get_label_text(screen, "SafeAreaLayout/ContentVBox/HeaderRow/HeaderCenter/TimerLabel"), "02:05", "TimerLabel must update to '02:05'.")
	tm.advance_to(3661)
	assert_eq(_get_label_text(screen, "SafeAreaLayout/ContentVBox/HeaderRow/HeaderCenter/TimerLabel"), "01:01:01", "TimerLabel must format hours cleanly.")

	# Binding an active Daily Bag session displays UTC date header cleanly.
	var daily_session: GameSession = GameSessionScript.new(wb) as GameSession
	daily_session.start_new_run(GameSessionScript.MODE_DAILY, 98765, "2026-12-23")
	screen.bind_session(daily_session)
	assert_eq(
		_get_label_text(screen, "SafeAreaLayout/ContentVBox/HeaderRow/HeaderCenter/ModeTitleLabel"),
		"DAILY BAG • 2026-12-23",
		"Daily Bag title must include UTC date with bullet."
	)

	_free_nodes([screen, wb, gm, tm, sm])


func test_staging_submission_toasts_and_zero_jitter_layout() -> void:
	var wb: MockWordBank = MockWordBank.new()
	wb.valid_words["APPLE"] = true
	var gm: MockGameManager = MockGameManager.new()
	gm.word_bank_ref = wb
	var tm: MockTimeManager = MockTimeManager.new()
	var sm: MockSaveManager = MockSaveManager.new()

	var session: GameSession = _make_custom_session(
		wb,
		GameSessionScript.MODE_FREE_PLAY,
		"",
		["A", "P", "P", "L", "E", "S", "T", "R", "O", "N", "I", "C"],
		["D", "G", "B", "M", "F", "H", "V", "W", "Y", "K"],
		0,
		3,
		0
	)
	gm.active_session = session

	var screen: GameplayScreen = _instantiate_screen(gm, tm, sm, wb)
	var toast: PanelContainer = screen.get_node_or_null("SafeAreaLayout/ContentVBox/ToastOverlay") as PanelContainer
	var word_stage: WordStage = screen.get_node_or_null("SafeAreaLayout/ContentVBox/WordStage") as WordStage
	var tile_rack: TileRack = screen.get_node_or_null("SafeAreaLayout/ContentVBox/TileRack") as TileRack
	assert_not_null(toast, "ToastOverlay must exist.")
	assert_true(toast.visible, "ToastOverlay must remain visible even when idle.")
	assert_approx(toast.modulate.a, 0.0, 0.001, "Idle ToastOverlay must have modulate.a == 0.0.")

	var initial_stage_pos_y: float = word_stage.position.y
	var initial_stage_h: float = word_stage.size.y
	var initial_rack_pos_y: float = tile_rack.position.y
	var initial_rack_h: float = tile_rack.size.y

	# Submitting with < 5 letters triggers non-destructive rejection toast.
	tile_rack.rack_tile_pressed.emit(0) # A
	tile_rack.rack_tile_pressed.emit(1) # P
	assert_eq(session.get_staged_word(), "AP", "Tapping rack tiles must stage letters.")
	(screen.get_node("SafeAreaLayout/ContentVBox/PrimaryActionsRow/SubmitButton") as Button).pressed.emit()
	assert_eq(screen.get_toast_text(), "Need 5 letters", "Incomplete submit must show 'Need 5 letters'.")
	assert_true(screen.get_toast_accent_color().is_equal_approx(ThemeConstants.COLOR_INVALID_ERROR), "Rejection toast must use COLOR_INVALID_ERROR.")
	assert_approx(toast.modulate.a, 1.0, 0.001, "Active toast must be opaque.")
	assert_eq(session.get_staged_word(), "AP", "Rejected submission must keep staged tiles intact.")
	assert_eq(session.get_active_2x_slot(), 0, "Rejected submission must not rotate active_2x_slot.")

	# Backspace and Clear restore origin slots accurately.
	(screen.get_node("SafeAreaLayout/ContentVBox/PrimaryActionsRow/BackspaceButton") as Button).pressed.emit()
	assert_eq(session.get_staged_word(), "A", "BackspaceButton must return rightmost staged tile.")
	(screen.get_node("SafeAreaLayout/ContentVBox/PrimaryActionsRow/ClearButton") as Button).pressed.emit()
	assert_eq(session.get_staged_word(), "", "ClearButton must return all staged tiles.")

	# Invalid 5-letter word triggers 'Not in word list' non-destructively.
	for i: int in [1, 0, 2, 3, 4]: # PAPLE
		tile_rack.rack_tile_pressed.emit(i)
	(screen.get_node("SafeAreaLayout/ContentVBox/PrimaryActionsRow/SubmitButton") as Button).pressed.emit()
	assert_eq(screen.get_toast_text(), "Not in word list", "Invalid word must show 'Not in word list'.")
	assert_eq(session.get_staged_word(), "PAPLE", "Invalid word must remain staged for editing.")
	assert_eq(session.get_active_2x_slot(), 0, "Invalid word must not rotate active_2x_slot.")

	# Verify zero vertical jitter on WordStage and TileRack while ToastOverlay is visible.
	assert_approx(word_stage.position.y, initial_stage_pos_y, 0.001, "WordStage position.y must not shift when toast displays.")
	assert_approx(word_stage.size.y, initial_stage_h, 0.001, "WordStage height must not shift when toast displays.")
	assert_approx(tile_rack.position.y, initial_rack_pos_y, 0.001, "TileRack position.y must not shift when toast displays.")
	assert_approx(tile_rack.size.y, initial_rack_h, 0.001, "TileRack height must not shift when toast displays.")

	# Unstage via WordStage tap, build APPLE (A=1*2, P=3, P=3, L=1, E=1 -> 10+9+1 = 20 pts), and submit.
	word_stage.stage_slot_pressed.emit(0)
	word_stage.stage_slot_pressed.emit(1)
	assert_eq(session.get_staged_word(), "PLE", "Tapping stage slots must unstage letters.")
	(screen.get_node("SafeAreaLayout/ContentVBox/PrimaryActionsRow/ClearButton") as Button).pressed.emit()
	for i: int in range(5):
		tile_rack.rack_tile_pressed.emit(i)
	assert_eq(session.get_staged_word(), "APPLE", "APPLE must be staged.")
	(screen.get_node("SafeAreaLayout/ContentVBox/PrimaryActionsRow/SubmitButton") as Button).pressed.emit()

	assert_eq(screen.get_toast_text(), "+20 PTS!", "Valid submission toast must show exact points.")
	assert_true(screen.get_toast_accent_color().is_equal_approx(ThemeConstants.COLOR_VALID_WORD), "Valid toast must use COLOR_VALID_WORD.")
	assert_eq(_get_label_text(screen, "SafeAreaLayout/ContentVBox/HudPanel/HudVBox/HudMetricsRow/ScoreLabel"), "SCORE: 20", "ScoreLabel must update to 20.")
	assert_eq(_get_label_text(screen, "SafeAreaLayout/ContentVBox/HudPanel/HudVBox/HudMetricsRow/WordsLabel"), "WORDS: 1/20", "WordsLabel must update to 1/20.")
	assert_eq(_get_label_text(screen, "SafeAreaLayout/ContentVBox/HudPanel/HudVBox/HudMetricsRow/BagLabel"), "BAG: 05", "BagLabel must update to 05.")
	assert_eq(_get_label_text(screen, "SafeAreaLayout/ContentVBox/HudPanel/HudVBox/LastWordLabel"), "LAST: APPLE (+20)", "LastWordLabel must show recent word breakdown.")
	assert_eq(word_stage.get_active_2x_slot(), 1, "active_2x_slot must rotate to slot 1.")

	_free_nodes([screen, wb, gm, tm, sm])


func test_tactical_swap_discard_and_shuffle_modes() -> void:
	var wb: MockWordBank = MockWordBank.new()
	var gm: MockGameManager = MockGameManager.new()
	gm.word_bank_ref = wb
	var tm: MockTimeManager = MockTimeManager.new()
	var sm: MockSaveManager = MockSaveManager.new()

	var session: GameSession = _make_custom_session(
		wb,
		GameSessionScript.MODE_FREE_PLAY,
		"",
		["A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L"],
		["M", "N", "O"],
		0,
		2,
		0
	)
	gm.active_session = session

	var screen: GameplayScreen = _instantiate_screen(gm, tm, sm, wb)
	var word_stage: WordStage = screen.get_node("SafeAreaLayout/ContentVBox/WordStage") as WordStage
	var tile_rack: TileRack = screen.get_node("SafeAreaLayout/ContentVBox/TileRack") as TileRack
	var swap_btn: Button = screen.get_node("SafeAreaLayout/ContentVBox/TacticalActionsRow/SwapButton") as Button
	var discard_btn: Button = screen.get_node("SafeAreaLayout/ContentVBox/TacticalActionsRow/DiscardButton") as Button
	var shuffle_btn: Button = screen.get_node("SafeAreaLayout/ContentVBox/TacticalActionsRow/ShuffleButton") as Button
	var orig_swap_style: StyleBoxFlat = swap_btn.get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(swap_btn.text, "Swap (2)", "SwapButton must reflect current swaps_remaining.")

	# Stage slot 0 so we verify tactical highlights apply to BOTH rack and stage tiles.
	tile_rack.rack_tile_pressed.emit(0)
	assert_eq(session.get_staged_word(), "A", "Rack slot 0 must be staged.")

	# Toggle Swap mode on and verify highlights + toast.
	swap_btn.pressed.emit()
	assert_eq(screen.get_tactical_mode(), GameplayScreen.MODE_SWAP, "SwapButton must enter 'swap' mode.")
	assert_eq(screen.get_toast_text(), "Tap a tile to Swap (2 left)", "Swap mode must prompt with remaining count.")
	assert_eq(tile_rack.get_tactical_mode(), TileRack.MODE_SWAP, "TileRack must switch to MODE_SWAP.")
	assert_eq(word_stage.get_slot_tile(0).get_visual_state(), LetterTile.VisualState.SWAP_TARGET, "Occupied stage tile must highlight SWAP_TARGET.")
	assert_eq(word_stage.get_slot_tile(1).get_visual_state(), LetterTile.VisualState.EMPTY, "Empty stage tile must stay EMPTY.")
	assert_eq(tile_rack.get_tile(1).get_visual_state(), LetterTile.VisualState.SWAP_TARGET, "Occupied rack tile must highlight SWAP_TARGET.")
	assert_eq(tile_rack.get_tile(0).get_visual_state(), LetterTile.VisualState.EMPTY, "Empty rack slot must stay EMPTY.")

	# Cancel Swap mode by pressing SwapButton again without spending a charge.
	swap_btn.pressed.emit()
	assert_eq(screen.get_tactical_mode(), GameplayScreen.MODE_NORMAL, "Pressing SwapButton again must cancel swap mode.")
	assert_eq(session.get_swaps_remaining(), 2, "Canceling swap mode must not spend a charge.")
	var restored_swap_style: StyleBoxFlat = swap_btn.get_theme_stylebox("normal") as StyleBoxFlat
	if orig_swap_style != null and restored_swap_style != null:
		assert_eq(restored_swap_style.content_margin_left, orig_swap_style.content_margin_left, "SwapButton original stylebox margins must be restored on cancel.")

	# Cancel Swap mode via Escape key.
	swap_btn.pressed.emit()
	assert_eq(screen.get_tactical_mode(), GameplayScreen.MODE_SWAP, "Re-entering swap mode must succeed.")
	var esc_event: InputEventKey = _make_key_event(KEY_ESCAPE)
	screen._unhandled_input(esc_event)
	assert_eq(screen.get_tactical_mode(), GameplayScreen.MODE_NORMAL, "Escape must cancel active swap mode.")
	assert_eq(session.get_swaps_remaining(), 2, "Escape cancel must not spend a charge.")

	# Execute Swap on staged tile (slot 0).
	swap_btn.pressed.emit()
	word_stage.stage_slot_pressed.emit(0)
	assert_eq(screen.get_tactical_mode(), GameplayScreen.MODE_NORMAL, "Executing swap must exit swap mode.")
	assert_eq(session.get_swaps_remaining(), 1, "Swap on stage tile must decrement swaps_remaining.")
	assert_eq(session.get_bag_remaining(), 3, "Swap must preserve bag_remaining.")
	assert_eq(swap_btn.text, "Swap (1)", "SwapButton label must update to 'Swap (1)'.")

	# Execute Swap on rack tile (slot 1), bringing charges to 0 and disabling SwapButton.
	swap_btn.pressed.emit()
	tile_rack.rack_tile_pressed.emit(1)
	assert_eq(session.get_swaps_remaining(), 0, "Second swap must reduce swaps_remaining to 0.")
	assert_true(swap_btn.disabled, "SwapButton must disable when swaps_remaining == 0.")
	assert_eq(swap_btn.text, "Swap (0)", "SwapButton label must update to 'Swap (0)'.")

	# Toggle Discard mode and verify highlights + warning toast + execution on rack tile.
	discard_btn.pressed.emit()
	assert_eq(screen.get_tactical_mode(), GameplayScreen.MODE_DISCARD, "DiscardButton must enter 'discard' mode.")
	assert_eq(screen.get_toast_text(), "Tap a tile to Discard (forfeits Full Bag Clear)", "Discard mode must show warning toast.")
	assert_true(screen.get_toast_accent_color().is_equal_approx(ThemeConstants.COLOR_INVALID_ERROR), "Discard toast must use COLOR_INVALID_ERROR.")
	assert_eq(tile_rack.get_tile(1).get_visual_state(), LetterTile.VisualState.DISCARD_TARGET, "Rack tile must highlight DISCARD_TARGET.")

	tile_rack.rack_tile_pressed.emit(1)
	assert_eq(screen.get_tactical_mode(), GameplayScreen.MODE_NORMAL, "Executing discard must exit discard mode.")
	assert_eq(session.get_discards_used(), 1, "Discard must increment discards_used.")
	assert_eq(session.get_bag_remaining(), 2, "Discard must draw 1 replacement from bag.")

	# Stage a tile and execute discard on stage slot 0.
	tile_rack.rack_tile_pressed.emit(0)
	discard_btn.pressed.emit()
	assert_eq(word_stage.get_slot_tile(0).get_visual_state(), LetterTile.VisualState.DISCARD_TARGET, "Staged tile must highlight DISCARD_TARGET.")
	word_stage.stage_slot_pressed.emit(0)
	assert_eq(session.get_discards_used(), 2, "Discard on stage tile must increment discards_used.")
	assert_eq(session.get_bag_remaining(), 1, "Stage discard must draw 1 replacement from bag.")

	# Shuffle changes rack order without altering bag count or 2x slot.
	var before_rack: Array[String] = session.get_rack_tiles()
	var before_2x: int = session.get_active_2x_slot()
	shuffle_btn.pressed.emit()
	assert_ne(session.get_rack_tiles(), before_rack, "ShuffleButton must permute unstaged rack tiles.")
	assert_eq(session.get_bag_remaining(), 1, "Shuffle must not alter bag count.")
	assert_eq(session.get_active_2x_slot(), before_2x, "Shuffle must not rotate 2x slot.")

	# Verify SwapButton disables when bag_remaining == 0 even if swaps_remaining > 0.
	var empty_bag_session: GameSession = _make_custom_session(
		wb,
		GameSessionScript.MODE_FREE_PLAY,
		"",
		["A", "B", "C", "D", "E", "", "", "", "", "", "", ""],
		[],
		0,
		3,
		0
	)
	screen.bind_session(empty_bag_session)
	assert_true(swap_btn.disabled, "SwapButton must disable when bag_remaining == 0.")

	_free_nodes([screen, wb, gm, tm, sm])


func test_finish_confirm_modal_header_buttons_and_keyboard_shortcuts() -> void:
	var wb: MockWordBank = MockWordBank.new()
	wb.valid_words["CATES"] = true
	var gm: MockGameManager = MockGameManager.new()
	gm.word_bank_ref = wb
	var tm: MockTimeManager = MockTimeManager.new()
	tm.start(42)
	var sm: MockSaveManager = MockSaveManager.new()

	var session: GameSession = _make_custom_session(
		wb,
		GameSessionScript.MODE_FREE_PLAY,
		"",
		["C", "A", "T", "E", "S", "R", "N", "O", "I", "L", "D", "G"],
		["B", "M", "F", "H", "V"],
		0,
		3,
		0
	)
	gm.active_session = session

	var screen: GameplayScreen = _instantiate_screen(gm, tm, sm, wb)
	var finish_btn: Button = screen.get_node("SafeAreaLayout/ContentVBox/TacticalActionsRow/FinishButton") as Button
	var keep_playing_btn: Button = screen.get_node("FinishConfirmModal/SafeAreaLayout/CenterContainer/CardPanel/CardVBox/ButtonRow/KeepPlayingButton") as Button
	var confirm_finish_btn: Button = screen.get_node("FinishConfirmModal/SafeAreaLayout/CenterContainer/CardPanel/CardVBox/ButtonRow/ConfirmFinishButton") as Button
	var back_btn: Button = screen.get_node("SafeAreaLayout/ContentVBox/HeaderRow/BackButton") as Button
	var stats_btn: Button = screen.get_node("SafeAreaLayout/ContentVBox/HeaderRow/StatsButton") as Button
	var pause_btn: Button = screen.get_node("SafeAreaLayout/ContentVBox/HeaderRow/PauseButton") as Button

	# Signal trackers (wrapped in Arrays because GDScript lambdas capture primitives by value).
	var back_emitted: Array[int] = [0]
	var stats_emitted: Array[int] = [0]
	var pause_emitted: Array[int] = [0]
	var finished_summaries: Array[Dictionary] = []
	screen.back_requested.connect(func() -> void: back_emitted[0] += 1)
	screen.statistics_requested.connect(func() -> void: stats_emitted[0] += 1)
	screen.pause_requested.connect(func() -> void: pause_emitted[0] += 1)
	screen.run_finished.connect(func(summary: Dictionary) -> void: finished_summaries.append(summary))

	# Keyboard A-Z stages matching unstaged rack tiles; Backspace unstages; Enter submits.
	screen._unhandled_input(_make_key_event(KEY_C))
	screen._unhandled_input(_make_key_event(KEY_A))
	screen._unhandled_input(_make_key_event(KEY_T))
	screen._unhandled_input(_make_key_event(KEY_E))
	screen._unhandled_input(_make_key_event(KEY_S))
	assert_eq(session.get_staged_word(), "CATES", "A-Z keyboard shortcuts must stage matching letters.")
	screen._unhandled_input(_make_key_event(KEY_BACKSPACE))
	assert_eq(session.get_staged_word(), "CATE", "Backspace key must unstage rightmost tile.")
	screen._unhandled_input(_make_key_event(KEY_S))
	screen._unhandled_input(_make_key_event(KEY_KP_ENTER))
	assert_eq(session.get_words_built(), 1, "KP_Enter must submit staged valid word.")
	assert_eq(session.get_elapsed_seconds(), 42, "Submitting a word must sync elapsed seconds from TimeManager.")

	# Header Back, Stats, and Pause utility buttons.
	back_btn.pressed.emit()
	assert_eq(sm.flush_calls, 1, "BackButton must call SaveManager.flush_save().")
	assert_gte(tm.pause_calls, 1, "BackButton must call TimeManager.pause().")
	assert_eq(back_emitted[0], 1, "BackButton must emit back_requested.")

	stats_btn.pressed.emit()
	assert_eq(stats_emitted[0], 1, "StatsButton must emit statistics_requested.")
	assert_gte(tm.pause_calls, 2, "StatsButton must pause TimeManager.")
	var opened_stats: StatisticsScreen = screen.get_node_or_null("StatisticsScreen") as StatisticsScreen
	if opened_stats != null and opened_stats.visible:
		opened_stats.close_modal()

	# PauseButton fallback toggles manual pause cleanly and blocks keyboard staging while paused.
	pause_btn.pressed.emit()
	assert_eq(pause_emitted[0], 1, "PauseButton must emit pause_requested.")
	assert_true(screen.is_manual_pause_active(), "PauseButton fallback must activate manual pause when PauseOverlay is absent.")
	screen._unhandled_input(_make_key_event(KEY_R))
	assert_eq(session.get_staged_word(), "", "Keyboard shortcuts must be blocked while paused.")
	pause_btn.pressed.emit()
	assert_false(screen.is_manual_pause_active(), "Second PauseButton press must resume from manual pause.")
	assert_gte(tm.resume_calls, 1, "Resuming manual pause must call TimeManager.resume().")

	# FinishConfirmModal: KeepPlaying dismisses without ending run; Escape also dismisses.
	finish_btn.pressed.emit()
	assert_true(screen.is_finish_confirm_open(), "FinishButton must open FinishConfirmModal.")
	screen._unhandled_input(_make_key_event(KEY_R))
	assert_eq(session.get_staged_word(), "", "Keyboard staging must be blocked while FinishConfirmModal is open.")
	keep_playing_btn.pressed.emit()
	assert_false(screen.is_finish_confirm_open(), "KeepPlayingButton must dismiss FinishConfirmModal.")
	assert_true(session.is_in_progress(), "KeepPlayingButton must keep run in progress.")

	finish_btn.pressed.emit()
	assert_true(screen.is_finish_confirm_open(), "FinishButton must reopen FinishConfirmModal.")
	screen._unhandled_input(_make_key_event(KEY_ESCAPE))
	assert_false(screen.is_finish_confirm_open(), "Escape must dismiss FinishConfirmModal.")
	assert_true(session.is_in_progress(), "Escape dismiss must keep run in progress.")

	# Confirm Finish Run ends the session, pauses TimeManager, syncs elapsed time, and emits run_finished.
	tm.advance_to(99)
	finish_btn.pressed.emit()
	confirm_finish_btn.pressed.emit()
	assert_false(screen.is_finish_confirm_open(), "ConfirmFinishButton must close FinishConfirmModal.")
	assert_eq(session.get_status(), GameSessionScript.STATUS_COMPLETED, "ConfirmFinishButton must finalize the run.")
	assert_true(finish_btn.disabled, "FinishButton must disable after run completion.")
	assert_eq(finished_summaries.size(), 1, "Completing run must emit run_finished(summary) once.")
	assert_eq(int(finished_summaries[0].get("elapsed_seconds", -1)), 99, "run_finished summary must include synced elapsed_seconds.")

	_free_nodes([screen, wb, gm, tm, sm])


func test_full_bag_clear_toast_message() -> void:
	var wb: MockWordBank = MockWordBank.new()
	wb.valid_words["APPLE"] = true
	var gm: MockGameManager = MockGameManager.new()
	gm.word_bank_ref = wb
	var tm: MockTimeManager = MockTimeManager.new()
	var sm: MockSaveManager = MockSaveManager.new()

	var history: Array[Dictionary] = []
	for i: int in range(19):
		history.append({"word": "APPLE", "score": 18, "bonus_slot": i % 5})

	var session: GameSession = _make_custom_session(
		wb,
		GameSessionScript.MODE_FREE_PLAY,
		"",
		["A", "P", "P", "L", "E", "", "", "", "", "", "", ""],
		[],
		4,
		3,
		0,
		history,
		342
	)
	gm.active_session = session

	var screen: GameplayScreen = _instantiate_screen(gm, tm, sm, wb)
	var tile_rack: TileRack = screen.get_node("SafeAreaLayout/ContentVBox/TileRack") as TileRack
	for i: int in range(5):
		tile_rack.rack_tile_pressed.emit(i)
	(screen.get_node("SafeAreaLayout/ContentVBox/PrimaryActionsRow/SubmitButton") as Button).pressed.emit()

	assert_true(session.is_full_bag_cleared(), "20th valid word clearing last 5 tiles with 0 discards must trigger Full Bag Clear.")
	assert_eq(screen.get_toast_text(), "Full Bag Clear! +100", "Full Bag Clear must show '+100' celebration toast.")
	assert_true(screen.get_toast_accent_color().is_equal_approx(ThemeConstants.COLOR_VALID_WORD), "Full Bag Clear toast must use COLOR_VALID_WORD.")

	_free_nodes([screen, wb, gm, tm, sm])


func _instantiate_screen(
	gm: Node,
	tm: Node,
	sm: Node,
	wb: Node
) -> GameplayScreen:
	var scene: PackedScene = load(GAMEPLAY_SCENE_PATH) as PackedScene
	if scene == null:
		return null
	var screen: GameplayScreen = scene.instantiate() as GameplayScreen
	if screen == null:
		return null

	screen.set_managers(gm, tm, sm, wb)
	test_root_window.add_child(screen)

	# In SceneTree._init() headless runs, _ready() is not automatically invoked.
	var safe_area: SafeAreaLayout = screen.get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	if safe_area != null:
		safe_area._ready()
	var modal_safe: SafeAreaLayout = screen.get_node_or_null("FinishConfirmModal/SafeAreaLayout") as SafeAreaLayout
	if modal_safe != null:
		modal_safe._ready()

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


func _make_key_event(key_code: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key_code
	event.pressed = true
	event.echo = false
	return event


func _get_label_text(root: Node, path: String) -> String:
	var lbl: Label = root.get_node_or_null(path) as Label
	return lbl.text if lbl != null else ""


func _free_nodes(nodes: Array) -> void:
	for node: Variant in nodes:
		if node is Node and is_instance_valid(node):
			(node as Node).free()
