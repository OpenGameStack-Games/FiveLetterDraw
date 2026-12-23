extends "res://tests/test_base.gd"

## Unit tests covering reusable 1930s gameplay tile widgets:
## LetterTile, WordStage (rotating 2x badge & feedback tweens), and TileRack (3x4).

const LETTER_TILE_SCENE_PATH: String = "res://scenes/letter_tile.tscn"
const LETTER_TILE_SCRIPT_PATH: String = "res://scripts/letter_tile.gd"
const WORD_STAGE_SCENE_PATH: String = "res://scenes/word_stage.tscn"
const WORD_STAGE_SCRIPT_PATH: String = "res://scripts/word_stage.gd"
const TILE_RACK_SCENE_PATH: String = "res://scenes/tile_rack.tscn"
const TILE_RACK_SCRIPT_PATH: String = "res://scripts/tile_rack.gd"
const DEJAVU_FONT_PATH: String = "res://assets/fonts/DejaVuSans.ttf"
const SYMBOLS_FONT_PATH: String = "res://assets/fonts/NotoSansSymbols-Regular.ttf"

const GameSessionScript: GDScript = preload("res://scripts/game_session.gd")


func test_widget_files_exist() -> void:
	for path: String in [
		LETTER_TILE_SCENE_PATH,
		LETTER_TILE_SCRIPT_PATH,
		WORD_STAGE_SCENE_PATH,
		WORD_STAGE_SCRIPT_PATH,
		TILE_RACK_SCENE_PATH,
		TILE_RACK_SCRIPT_PATH,
	]:
		assert_file_exists(path, "Widget asset must exist: %s" % path)


func test_letter_tile_binding_states_and_signals() -> void:
	var scene: PackedScene = load(LETTER_TILE_SCENE_PATH) as PackedScene
	assert_not_null(scene, "letter_tile.tscn must load as a PackedScene.")
	if scene == null:
		return

	var tile: LetterTile = scene.instantiate() as LetterTile
	assert_not_null(tile, "letter_tile.tscn root must be a LetterTile.")
	if tile == null:
		return

	tile.slot_index = 7
	test_root_window.add_child(tile)
	tile._ready()

	# Verify initial empty state preserves visibility and disables interaction.
	tile.clear_tile()
	assert_true(tile.visible, "Empty LetterTile must remain visible.")
	assert_true(tile.disabled, "Empty LetterTile must be disabled.")
	assert_true(tile.is_empty(), "Cleared LetterTile must report is_empty() == true.")
	assert_eq(tile.get_letter_label().text, "", "Empty LetterTile LetterLabel must be blank.")
	assert_eq(tile.get_points_label().text, "", "Empty LetterTile PointsLabel must be blank.")
	assert_eq(tile.get_visual_state(), LetterTile.VisualState.EMPTY, "Cleared tile state must be EMPTY.")
	var empty_style: StyleBoxFlat = tile.get_theme_stylebox("disabled") as StyleBoxFlat
	assert_not_null(empty_style, "EMPTY tile must assign a StyleBoxFlat.")
	if empty_style != null:
		assert_true(empty_style.bg_color.is_equal_approx(ThemeConstants.COLOR_PANEL_BG), "EMPTY fill must match COLOR_PANEL_BG.")
		assert_eq(empty_style.border_width_left, ThemeConstants.BORDER_WIDTH_BUTTON, "EMPTY border width must be 2px.")
		assert_eq(empty_style.corner_radius_top_left, ThemeConstants.CORNER_RADIUS_BUTTON, "EMPTY corner radius must be 8px.")

	# Verify LetterBag point lookup across representative letters including 10-pt Q and Z.
	var expected_points: Dictionary = {
		"A": 1,
		"E": 1,
		"D": 2,
		"M": 3,
		"F": 4,
		"W": 4,
		"K": 5,
		"J": 8,
		"Q": 10,
		"Z": 10,
	}
	for letter_key: String in expected_points.keys():
		tile.set_tile(letter_key, LetterTile.VisualState.NORMAL)
		var expected_pts: int = int(expected_points[letter_key])
		assert_eq(tile.get_letter(), letter_key, "Tile letter must match '%s'." % letter_key)
		assert_eq(tile.get_points(), expected_pts, "Tile points for '%s' must match LetterBag." % letter_key)
		assert_eq(tile.get_letter_label().text, letter_key, "LetterLabel must show '%s'." % letter_key)
		assert_eq(tile.get_points_label().text, str(expected_pts), "PointsLabel must show '%d'." % expected_pts)
		assert_false(tile.disabled, "Occupied tile must be interactive.")

	# Lowercase and whitespace normalize cleanly.
	tile.set_tile(" q ", LetterTile.VisualState.NORMAL)
	assert_eq(tile.get_letter(), "Q", "Lowercase padded letter must normalize to uppercase 'Q'.")
	assert_eq(tile.get_points(), 10, "Normalized 'Q' must score 10 points.")

	# Verify every visual state border color and corner radius against ThemeConstants.
	var normal_style: StyleBoxFlat = tile.get_theme_stylebox("normal") as StyleBoxFlat
	assert_not_null(normal_style, "NORMAL stylebox must exist.")
	if normal_style != null:
		assert_true(normal_style.bg_color.is_equal_approx(ThemeConstants.COLOR_SURFACE_NORMAL), "NORMAL bg must match COLOR_SURFACE_NORMAL.")
		assert_true(normal_style.border_color.is_equal_approx(ThemeConstants.COLOR_FOREGROUND), "NORMAL border must match COLOR_FOREGROUND.")
		assert_eq(normal_style.border_width_left, ThemeConstants.BORDER_WIDTH_BUTTON, "NORMAL border width must be 2px.")
		assert_eq(normal_style.corner_radius_top_left, ThemeConstants.CORNER_RADIUS_BUTTON, "NORMAL corner radius must be 8px.")

	var state_border_checks: Array[Dictionary] = [
		{"state": LetterTile.VisualState.BONUS_2X, "color": ThemeConstants.COLOR_BONUS_2X},
		{"state": LetterTile.VisualState.VALID_FLASH, "color": ThemeConstants.COLOR_VALID_WORD},
		{"state": LetterTile.VisualState.INVALID_FLASH, "color": ThemeConstants.COLOR_INVALID_ERROR},
		{"state": LetterTile.VisualState.SWAP_TARGET, "color": ThemeConstants.COLOR_SWAP_HIGHLIGHT},
		{"state": LetterTile.VisualState.DISCARD_TARGET, "color": ThemeConstants.COLOR_INVALID_ERROR},
	]
	for check: Dictionary in state_border_checks:
		var state: LetterTile.VisualState = check["state"] as LetterTile.VisualState
		var expected_color: Color = check["color"] as Color
		tile.set_visual_state(state)
		var style: StyleBoxFlat = tile.get_theme_stylebox("normal") as StyleBoxFlat
		assert_not_null(style, "Visual state %d must produce a StyleBoxFlat." % int(state))
		if style != null:
			assert_true(style.border_color.is_equal_approx(expected_color), "Visual state %d border must match ThemeConstants accent." % int(state))
			assert_eq(style.border_width_left, 3, "Highlighted state %d border width must be 3px." % int(state))
			assert_eq(style.corner_radius_top_left, ThemeConstants.CORNER_RADIUS_BUTTON, "State %d corner radius must stay 8px." % int(state))

	# Empty tile keeps BONUS_2X border while non-bonus tactical states coerce to EMPTY.
	tile.set_tile("", LetterTile.VisualState.BONUS_2X)
	assert_true(tile.visible, "Empty BONUS_2X tile must stay visible.")
	assert_true(tile.disabled, "Empty BONUS_2X tile must stay disabled.")
	assert_eq(tile.get_visual_state(), LetterTile.VisualState.BONUS_2X, "Empty active slot must keep BONUS_2X visual state.")
	var empty_bonus_style: StyleBoxFlat = tile.get_theme_stylebox("disabled") as StyleBoxFlat
	assert_not_null(empty_bonus_style, "Empty BONUS_2X disabled stylebox must exist.")
	if empty_bonus_style != null:
		assert_true(empty_bonus_style.border_color.is_equal_approx(ThemeConstants.COLOR_BONUS_2X), "Empty BONUS_2X border must stay gold.")

	tile.set_visual_state(LetterTile.VisualState.SWAP_TARGET)
	assert_eq(tile.get_visual_state(), LetterTile.VisualState.EMPTY, "Empty tile must coerce SWAP_TARGET to EMPTY.")
	tile.set_visual_state(LetterTile.VisualState.DISCARD_TARGET)
	assert_eq(tile.get_visual_state(), LetterTile.VisualState.EMPTY, "Empty tile must coerce DISCARD_TARGET to EMPTY.")

	# Font size setters update label overrides.
	tile.letter_font_size = 56
	tile.points_font_size = 22
	assert_eq(tile.get_letter_label().get_theme_font_size("font_size"), 56, "letter_font_size setter must update LetterLabel.")
	assert_eq(tile.get_points_label().get_theme_font_size("font_size"), 22, "points_font_size setter must update PointsLabel.")

	# Signal emits slot_index when occupied and ignores taps when empty.
	var emitted: Array[int] = []
	tile.tile_pressed.connect(func(idx: int) -> void: emitted.append(idx))

	tile._on_button_pressed()
	assert_eq(emitted.size(), 0, "Empty tile must not emit tile_pressed.")

	tile.set_tile("W", LetterTile.VisualState.NORMAL)
	tile.pressed.emit()
	assert_eq(emitted.size(), 1, "Occupied tile press must emit tile_pressed once.")
	assert_eq(emitted[0], 7, "tile_pressed must pass exact slot_index.")

	tile.free()


func test_word_stage_slots_badge_rotation_signals_and_feedback() -> void:
	var scene: PackedScene = load(WORD_STAGE_SCENE_PATH) as PackedScene
	assert_not_null(scene, "word_stage.tscn must load as a PackedScene.")
	if scene == null:
		return

	var stage: WordStage = scene.instantiate() as WordStage
	assert_not_null(stage, "word_stage.tscn root must be a WordStage.")
	if stage == null:
		return

	test_root_window.add_child(stage)
	stage._ready()
	for i: int in range(GameSession.WORD_LENGTH):
		stage.get_slot_tile(i)._ready()

	assert_eq(stage.get_slot_count(), GameSession.WORD_LENGTH, "WordStage must have 5 persistent slots.")
	for i: int in range(GameSession.WORD_LENGTH):
		var slot: LetterTile = stage.get_slot_tile(i)
		assert_not_null(slot, "WordStage slot %d must exist." % i)
		assert_eq(slot.slot_index, i, "WordStage slot %d index must match." % i)
		assert_gte(slot.custom_minimum_size.x, 96.0, "WordStage slot %d min width must be >= 96px." % i)
		assert_gte(slot.custom_minimum_size.y, 96.0, "WordStage slot %d min height must be >= 96px." % i)

	var staged: Array[Dictionary] = [
		{"letter": "Q", "origin_rack_index": 0},
		{"letter": "U", "origin_rack_index": 1},
		{"letter": "", "origin_rack_index": -1},
		{"letter": "A", "origin_rack_index": 3},
		{"letter": "W", "origin_rack_index": 4},
	]

	# Rotate 2x badge across all 5 slots and verify exact alignment & non-collapsing empty slot.
	for bonus_slot: int in range(GameSession.WORD_LENGTH):
		stage.set_stage_state(staged, bonus_slot)
		assert_eq(stage.get_active_2x_slot(), bonus_slot, "active_2x_slot must update to %d." % bonus_slot)
		for i: int in range(GameSession.WORD_LENGTH):
			var pill: Control = stage.get_badge_pill(i)
			assert_not_null(pill, "Badge pill %d must exist." % i)
			assert_true(pill.visible, "Badge pill %d must remain visible to keep layout stable." % i)
			if i == bonus_slot:
				assert_true(stage.is_badge_active(i), "Badge %d must be active when active_2x_slot=%d." % [i, bonus_slot])
				assert_eq(stage.get_slot_tile(i).get_visual_state(), LetterTile.VisualState.BONUS_2X, "Active slot %d must show BONUS_2X state." % i)
			else:
				assert_false(stage.is_badge_active(i), "Badge %d must be inactive when active_2x_slot=%d." % [i, bonus_slot])

			var badge_label: Label = stage.get_badge_label(i)
			assert_eq(badge_label.text, "2x", "Badge label %d must display '2x'." % i)
			var badge_style: StyleBoxFlat = pill.get_theme_stylebox("panel") as StyleBoxFlat
			assert_not_null(badge_style, "Badge pill %d must have StyleBoxFlat panel." % i)
			if badge_style != null:
				assert_true(badge_style.bg_color.is_equal_approx(ThemeConstants.COLOR_BONUS_2X), "Badge pill fill must match COLOR_BONUS_2X.")

		# Slot 2 is empty and must always stay visible and non-interactive.
		var empty_slot: LetterTile = stage.get_slot_tile(2)
		assert_true(empty_slot.visible, "Empty WordStage slot 2 must remain visible.")
		assert_true(empty_slot.disabled, "Empty WordStage slot 2 must remain disabled.")
		assert_eq(empty_slot.get_letter_label().text, "", "Empty WordStage slot 2 letter must stay blank.")
		assert_eq(empty_slot.get_points_label().text, "", "Empty WordStage slot 2 points must stay blank.")

	# Verify out-of-range clamping.
	stage.set_stage_state(staged, -2)
	assert_eq(stage.get_active_2x_slot(), 0, "Negative active_2x_slot must clamp to 0.")
	stage.set_stage_state(staged, 9)
	assert_eq(stage.get_active_2x_slot(), GameSession.WORD_LENGTH - 1, "High active_2x_slot must clamp to 4.")

	# Verify stage_slot_pressed emits only for occupied slots.
	stage.set_stage_state(staged, 1)
	var pressed_indices: Array[int] = []
	stage.stage_slot_pressed.connect(func(idx: int) -> void: pressed_indices.append(idx))
	stage.get_slot_tile(2)._on_button_pressed()
	assert_eq(pressed_indices.size(), 0, "Empty stage slot must not emit stage_slot_pressed.")
	stage.get_slot_tile(3).pressed.emit()
	assert_eq(pressed_indices.size(), 1, "Occupied stage slot must emit stage_slot_pressed.")
	assert_eq(pressed_indices[0], 3, "stage_slot_pressed must report exact index 3.")

	# Verify feedback animations update visual flash states cleanly without collapsing layout.
	var min_size_before: Vector2 = stage.get_combined_minimum_size()
	stage.play_valid_pop()
	assert_eq(stage.get_slot_tile(0).get_visual_state(), LetterTile.VisualState.VALID_FLASH, "play_valid_pop must flash occupied slot green.")
	assert_eq(stage.get_slot_tile(2).get_visual_state(), LetterTile.VisualState.EMPTY, "play_valid_pop must leave empty slot EMPTY.")
	assert_eq(stage.get_combined_minimum_size(), min_size_before, "play_valid_pop must not alter WordStage minimum size.")
	stage._on_feedback_finished()
	assert_eq(stage.get_slot_tile(1).get_visual_state(), LetterTile.VisualState.BONUS_2X, "Feedback cleanup must restore BONUS_2X state on active slot.")
	assert_eq(stage.get_slot_tile(0).get_visual_state(), LetterTile.VisualState.NORMAL, "Feedback cleanup must restore NORMAL state on occupied non-bonus slot.")

	stage.play_invalid_shake()
	assert_eq(stage.get_slot_tile(0).get_visual_state(), LetterTile.VisualState.INVALID_FLASH, "play_invalid_shake must flash occupied slot red.")
	assert_eq(stage.get_slot_tile(2).get_visual_state(), LetterTile.VisualState.EMPTY, "play_invalid_shake must leave empty slot EMPTY.")
	assert_eq(stage.get_combined_minimum_size(), min_size_before, "play_invalid_shake must not alter WordStage minimum size.")
	stage._on_feedback_finished()
	assert_eq(stage.get_slot_tile(1).get_visual_state(), LetterTile.VisualState.BONUS_2X, "Shake cleanup must restore BONUS_2X state.")

	stage.free()


func test_tile_rack_grid_non_collapsing_tactical_modes_and_signals() -> void:
	var scene: PackedScene = load(TILE_RACK_SCENE_PATH) as PackedScene
	assert_not_null(scene, "tile_rack.tscn must load as a PackedScene.")
	if scene == null:
		return

	var rack: TileRack = scene.instantiate() as TileRack
	assert_not_null(rack, "tile_rack.tscn root must be a TileRack.")
	if rack == null:
		return

	test_root_window.add_child(rack)
	rack._ready()
	for i: int in range(GameSession.RACK_SIZE):
		rack.get_tile(i)._ready()

	assert_eq(rack.columns, 4, "TileRack must use 4 columns for a 3x4 portrait grid.")
	assert_eq(rack.get_tile_count(), GameSession.RACK_SIZE, "TileRack must contain 12 persistent LetterTile slots.")
	assert_eq(rack.get_child_count(), GameSession.RACK_SIZE, "TileRack must have exactly 12 GridContainer children.")

	var letters: Array[String] = ["Q", "Z", "", "W", "M", "A", "", "E", "J", "K", "T", ""]
	rack.set_rack_tiles(letters)

	for i: int in range(GameSession.RACK_SIZE):
		var tile: LetterTile = rack.get_tile(i)
		assert_not_null(tile, "Rack tile %d must exist." % i)
		assert_eq(tile.slot_index, i, "Rack tile %d slot_index must match." % i)
		assert_true(tile.visible, "Rack tile %d must stay visible even when empty." % i)
		assert_eq(tile.get_index(), i, "Rack tile %d grid child order must never shift." % i)
		if letters[i].is_empty():
			assert_true(tile.is_empty(), "Empty rack slot %d must report empty." % i)
			assert_eq(tile.get_visual_state(), LetterTile.VisualState.EMPTY, "Empty rack slot %d must use EMPTY state." % i)
		else:
			assert_eq(tile.get_letter(), letters[i], "Rack slot %d letter must match." % i)
			assert_eq(tile.get_visual_state(), LetterTile.VisualState.NORMAL, "Occupied rack slot %d must start NORMAL." % i)

	# Verify Swap highlight mode.
	rack.set_tactical_mode("swap")
	assert_eq(rack.get_tactical_mode(), "swap", "Tactical mode must report 'swap'.")
	assert_eq(rack.get_tile(0).get_visual_state(), LetterTile.VisualState.SWAP_TARGET, "Occupied tile in swap mode must be SWAP_TARGET.")
	assert_eq(rack.get_tile(2).get_visual_state(), LetterTile.VisualState.EMPTY, "Empty tile in swap mode must stay EMPTY.")
	assert_true(rack.get_tile(2).visible, "Empty tile in swap mode must stay visible.")
	var swap_style: StyleBoxFlat = rack.get_tile(0).get_theme_stylebox("normal") as StyleBoxFlat
	assert_not_null(swap_style, "Swap tile stylebox must exist.")
	if swap_style != null:
		assert_true(swap_style.border_color.is_equal_approx(ThemeConstants.COLOR_SWAP_HIGHLIGHT), "Swap border must match COLOR_SWAP_HIGHLIGHT.")

	# Verify Discard highlight mode.
	rack.set_tactical_mode("discard")
	assert_eq(rack.get_tactical_mode(), "discard", "Tactical mode must report 'discard'.")
	assert_eq(rack.get_tile(1).get_visual_state(), LetterTile.VisualState.DISCARD_TARGET, "Occupied tile in discard mode must be DISCARD_TARGET.")
	assert_eq(rack.get_tile(6).get_visual_state(), LetterTile.VisualState.EMPTY, "Empty tile in discard mode must stay EMPTY.")
	assert_true(rack.get_tile(6).visible, "Empty tile in discard mode must stay visible.")
	var discard_style: StyleBoxFlat = rack.get_tile(1).get_theme_stylebox("normal") as StyleBoxFlat
	assert_not_null(discard_style, "Discard tile stylebox must exist.")
	if discard_style != null:
		assert_true(discard_style.border_color.is_equal_approx(ThemeConstants.COLOR_INVALID_ERROR), "Discard border must match COLOR_INVALID_ERROR.")

	# Verify invalid tactical mode falls back cleanly to normal.
	rack.set_tactical_mode("unknown_mode")
	assert_eq(rack.get_tactical_mode(), "normal", "Unknown tactical mode must fall back to 'normal'.")
	assert_eq(rack.get_tile(0).get_visual_state(), LetterTile.VisualState.NORMAL, "Fallback normal mode must restore NORMAL state.")

	# Verify rack_tile_pressed emits only for occupied slots.
	var pressed_rack: Array[int] = []
	rack.rack_tile_pressed.connect(func(idx: int) -> void: pressed_rack.append(idx))
	rack.get_tile(2)._on_button_pressed()
	assert_eq(pressed_rack.size(), 0, "Empty rack slot must not emit rack_tile_pressed.")
	rack.get_tile(8).pressed.emit()
	assert_eq(pressed_rack.size(), 1, "Occupied rack slot must emit rack_tile_pressed.")
	assert_eq(pressed_rack[0], 8, "rack_tile_pressed must report exact index 8.")

	rack.free()


func test_widget_fonts_fallbacks_and_glyph_coverage() -> void:
	var tile_scene: PackedScene = load(LETTER_TILE_SCENE_PATH) as PackedScene
	var stage_scene: PackedScene = load(WORD_STAGE_SCENE_PATH) as PackedScene
	assert_not_null(tile_scene, "letter_tile.tscn must load.")
	assert_not_null(stage_scene, "word_stage.tscn must load.")
	if tile_scene == null or stage_scene == null:
		return

	var tile: LetterTile = tile_scene.instantiate() as LetterTile
	var stage: WordStage = stage_scene.instantiate() as WordStage
	test_root_window.add_child(tile)
	test_root_window.add_child(stage)
	tile._ready()
	stage._ready()

	var font_checks: Array[Dictionary] = [
		{"name": "LetterTile/LetterLabel", "font": tile.get_letter_label().get_theme_font("font")},
		{"name": "LetterTile/PointsLabel", "font": tile.get_points_label().get_theme_font("font")},
		{"name": "WordStage/BadgeLabel", "font": stage.get_badge_label(0).get_theme_font("font")},
	]

	var required_chars: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789x×"
	for entry: Dictionary in font_checks:
		var name: String = str(entry["name"])
		var font: Font = entry["font"] as Font
		assert_not_null(font, "%s font must be assigned." % name)
		if font == null:
			continue
		assert_true(font is FontVariation, "%s must use a FontVariation." % name)
		assert_false(font is SystemFont, "%s must not use SystemFont." % name)
		if font is FontVariation:
			var variation: FontVariation = font as FontVariation
			assert_not_null(variation.base_font, "%s FontVariation must bind base_font." % name)
			if variation.base_font != null:
				assert_eq(variation.base_font.resource_path, DEJAVU_FONT_PATH, "%s base_font must be DejaVuSans.ttf." % name)
			assert_gte(variation.variation_embolden, 0.35, "%s variation_embolden must be >= 0.35." % name)
			assert_lte(variation.variation_embolden, 0.50, "%s variation_embolden must be <= 0.50." % name)
			var fallback_paths: Array[String] = []
			for fb: Font in variation.fallbacks:
				fallback_paths.append(fb.resource_path)
			assert_true(SYMBOLS_FONT_PATH in fallback_paths, "%s must attach NotoSansSymbols-Regular.ttf fallback." % name)
			assert_true(DEJAVU_FONT_PATH in fallback_paths, "%s must attach DejaVuSans.ttf fallback." % name)
		for idx: int in range(required_chars.length()):
			var ch: String = required_chars.substr(idx, 1)
			assert_true(font.has_char(ord(ch)), "%s font must support glyph '%s' (U+%04X)." % [name, ch, ord(ch)])

	tile.free()
	stage.free()


func test_game_session_compatibility() -> void:
	var stage_scene: PackedScene = load(WORD_STAGE_SCENE_PATH) as PackedScene
	var rack_scene: PackedScene = load(TILE_RACK_SCENE_PATH) as PackedScene
	assert_not_null(stage_scene, "word_stage.tscn must load.")
	assert_not_null(rack_scene, "tile_rack.tscn must load.")
	if stage_scene == null or rack_scene == null:
		return

	var session: GameSession = GameSessionScript.new() as GameSession
	session.start_new_run(GameSession.MODE_FREE_PLAY, 12345, "2026-12-23")
	assert_true(session.stage_rack_tile(0), "GameSession should stage rack tile 0.")
	assert_true(session.stage_rack_tile(4), "GameSession should stage rack tile 4.")

	var stage: WordStage = stage_scene.instantiate() as WordStage
	var rack: TileRack = rack_scene.instantiate() as TileRack
	test_root_window.add_child(stage)
	test_root_window.add_child(rack)
	stage._ready()
	rack._ready()

	stage.set_stage_state(session.get_staged_tiles(), session.get_active_2x_slot())
	rack.set_rack_tiles(session.get_rack_tiles())

	assert_eq(stage.get_slot_tile(0).get_letter(), session.get_staged_tile(0)["letter"] as String, "WordStage slot 0 must match GameSession.")
	assert_eq(stage.get_slot_tile(1).get_letter(), session.get_staged_tile(1)["letter"] as String, "WordStage slot 1 must match GameSession.")
	assert_true(stage.get_slot_tile(2).is_empty(), "WordStage slot 2 must remain empty.")
	assert_true(rack.get_tile(0).is_empty(), "Origin rack slot 0 must render empty while staged.")
	assert_true(rack.get_tile(0).visible, "Origin rack slot 0 must remain visible while empty.")
	assert_true(rack.get_tile(4).is_empty(), "Origin rack slot 4 must render empty while staged.")
	assert_true(rack.get_tile(4).visible, "Origin rack slot 4 must remain visible while empty.")
	assert_eq(rack.get_tile(1).get_letter(), session.get_rack_tile(1), "Unstaged rack slot 1 must match GameSession.")

	stage.free()
	rack.free()
