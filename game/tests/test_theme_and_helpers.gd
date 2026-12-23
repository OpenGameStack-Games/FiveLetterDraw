extends "res://tests/test_base.gd"

## Unit tests covering ThemeConstants, theme_1930s.tres, SafeAreaLayout,
## RulesTextScaler, and 1930s monochrome mascot / studio icon assets.

const THEME_PATH: String = "res://resources/theme_1930s.tres"
const ICON_PATH: String = "res://assets/icons/icon.png"
const ICON_FG_PATH: String = "res://assets/icons/icon_foreground.png"
const ICON_BG_PATH: String = "res://assets/icons/icon_background.png"
const STUDIO_BADGE_PATH: String = "res://assets/icons/AudrainEntertainment.png"

func test_theme_constants_palette_and_accents() -> void:
	assert_eq(ThemeConstants.COLOR_BG_DARK, Color("#121212"), "COLOR_BG_DARK must equal #121212.")
	assert_eq(ThemeConstants.COLOR_PANEL_BG, Color("#0e0e10"), "COLOR_PANEL_BG must equal #0e0e10.")
	assert_eq(ThemeConstants.COLOR_SURFACE_NORMAL, Color("#1c1c1e"), "COLOR_SURFACE_NORMAL must equal #1c1c1e.")
	assert_eq(ThemeConstants.COLOR_SURFACE_HOVER, Color("#2c2c30"), "COLOR_SURFACE_HOVER must equal #2c2c30.")
	assert_eq(ThemeConstants.COLOR_SURFACE_DISABLED, Color("#141416"), "COLOR_SURFACE_DISABLED must equal #141416.")
	assert_eq(ThemeConstants.COLOR_FOREGROUND, Color("#ffffff"), "COLOR_FOREGROUND must equal #ffffff.")
	assert_eq(ThemeConstants.COLOR_MUTED_TEXT, Color("#b3b3b3"), "COLOR_MUTED_TEXT must equal #b3b3b3.")

	assert_eq(ThemeConstants.COLOR_BONUS_2X, Color("#d4a017"), "COLOR_BONUS_2X must equal #d4a017.")
	assert_eq(ThemeConstants.COLOR_VALID_WORD, Color("#538d4e"), "COLOR_VALID_WORD must equal #538d4e.")
	assert_eq(ThemeConstants.COLOR_INVALID_ERROR, Color("#b53b3b"), "COLOR_INVALID_ERROR must equal #b53b3b.")
	assert_eq(ThemeConstants.COLOR_SWAP_HIGHLIGHT, Color("#f57c00"), "COLOR_SWAP_HIGHLIGHT must equal #f57c00.")

func test_theme_resource_assigned_and_valid_styles() -> void:
	assert_file_exists(THEME_PATH, "theme_1930s.tres must exist.")
	var configured_theme: String = str(ProjectSettings.get_setting("gui/theme/custom", ""))
	assert_eq(configured_theme, THEME_PATH, "project.godot gui/theme/custom must point to theme_1930s.tres.")
	var configured_font: String = str(ProjectSettings.get_setting("gui/theme/custom_font", ""))
	assert_eq(configured_font, "res://resources/default_font.tres", "project.godot gui/theme/custom_font must remain default_font.tres.")

	var theme_file: FileAccess = FileAccess.open(THEME_PATH, FileAccess.READ)
	assert_not_null(theme_file, "theme_1930s.tres must be readable.")
	if theme_file != null:
		var raw_text: String = theme_file.get_as_text()
		assert_contains(raw_text, "\n\n[resource]", "theme_1930s.tres must preserve a blank line before [resource].")
		assert_false("SystemFont" in raw_text, "theme_1930s.tres must not reference SystemFont.")

	var theme: Theme = load(THEME_PATH) as Theme
	assert_not_null(theme, "theme_1930s.tres must load as a valid Theme.")
	if theme == null:
		return

	_assert_button_style(theme, "normal", ThemeConstants.COLOR_SURFACE_NORMAL)
	_assert_button_style(theme, "hover", ThemeConstants.COLOR_SURFACE_HOVER)
	_assert_button_style(theme, "focus", ThemeConstants.COLOR_SURFACE_HOVER)
	_assert_button_style(theme, "pressed", ThemeConstants.COLOR_PANEL_BG)
	_assert_button_style(theme, "disabled", ThemeConstants.COLOR_SURFACE_DISABLED)

	for panel_type: String in ["Panel", "PanelContainer"]:
		var panel_style: StyleBoxFlat = theme.get_stylebox("panel", panel_type) as StyleBoxFlat
		assert_not_null(panel_style, "%s/styles/panel must be a StyleBoxFlat." % panel_type)
		if panel_style != null:
			assert_true(panel_style.bg_color.is_equal_approx(ThemeConstants.COLOR_PANEL_BG), "%s bg_color must match COLOR_PANEL_BG." % panel_type)
			assert_true(panel_style.border_color.is_equal_approx(ThemeConstants.COLOR_FOREGROUND), "%s border_color must be white." % panel_type)
			assert_eq(panel_style.border_width_left, 3, "%s left border width must be 3px." % panel_type)
			assert_eq(panel_style.border_width_top, 3, "%s top border width must be 3px." % panel_type)
			assert_eq(panel_style.border_width_right, 3, "%s right border width must be 3px." % panel_type)
			assert_eq(panel_style.border_width_bottom, 3, "%s bottom border width must be 3px." % panel_type)
			assert_eq(panel_style.corner_radius_top_left, 12, "%s top-left corner radius must be 12px." % panel_type)
			assert_eq(panel_style.corner_radius_top_right, 12, "%s top-right corner radius must be 12px." % panel_type)
			assert_eq(panel_style.corner_radius_bottom_left, 12, "%s bottom-left corner radius must be 12px." % panel_type)
			assert_eq(panel_style.corner_radius_bottom_right, 12, "%s bottom-right corner radius must be 12px." % panel_type)

	var hsep_style: StyleBoxLine = theme.get_stylebox("separator", "HSeparator") as StyleBoxLine
	assert_not_null(hsep_style, "HSeparator/styles/separator must be a StyleBoxLine.")
	if hsep_style != null:
		assert_true(hsep_style.color.is_equal_approx(ThemeConstants.COLOR_FOREGROUND), "HSeparator color must be white.")
		assert_eq(hsep_style.thickness, 2, "HSeparator thickness must be 2px.")

func test_theme_fonts_and_unicode_fallbacks() -> void:
	var theme: Theme = load(THEME_PATH) as Theme
	assert_not_null(theme, "theme_1930s.tres must load cleanly.")
	if theme == null:
		return

	var default_font: Font = theme.default_font
	var button_font: Font = theme.get_font("font", "Button")
	var label_font: Font = theme.get_font("font", "Label")
	var required_symbols: Array[String] = ["☰", "✕", "▸", "▾", "★", "↺", "↻", "⌫", "▶", "→", "<", "|"]

	var font_entries: Array[Dictionary] = [
		{"name": "default_font", "font": default_font},
		{"name": "Button/fonts/font", "font": button_font},
		{"name": "Label/fonts/font", "font": label_font},
	]
	for entry: Dictionary in font_entries:
		var label: String = str(entry["name"])
		var font: Font = entry["font"] as Font
		assert_not_null(font, "%s must be assigned." % label)
		if font == null:
			continue
		assert_true(font is FontVariation, "%s must be a FontVariation." % label)
		assert_false(font is SystemFont, "%s must not be a SystemFont." % label)
		assert_gte(float(font.fallbacks.size()), 2.0, "%s must attach both bundled fallback fonts." % label)
		var fallback_paths: Array[String] = []
		for fb: Font in font.fallbacks:
			fallback_paths.append(fb.resource_path)
		assert_true("res://assets/fonts/NotoSansSymbols-Regular.ttf" in fallback_paths, "%s must include NotoSansSymbols-Regular.ttf fallback." % label)
		assert_true("res://assets/fonts/DejaVuSans.ttf" in fallback_paths, "%s must include DejaVuSans.ttf fallback." % label)
		for sym: String in required_symbols:
			assert_true(font.has_char(ord(sym)), "%s must support symbol '%s' (U+%04X)." % [label, sym, ord(sym)])

func test_safe_area_layout_math_and_headless_behavior() -> void:
	# Zero cutout insets yield zero offset.
	var zero_result: Dictionary = SafeAreaLayout.calculate_safe_insets(
		Rect2i(0, 0, 1080, 2400),
		Vector2i(1080, 2400),
		Vector2(720.0, 1600.0)
	)
	assert_eq(int(zero_result["left"]), 0, "Zero safe area left inset must be 0.")
	assert_eq(int(zero_result["top"]), 0, "Zero safe area top inset must be 0.")
	assert_eq(int(zero_result["right"]), 0, "Zero safe area right inset must be 0.")
	assert_eq(int(zero_result["bottom"]), 0, "Zero safe area bottom inset must be 0.")

	# Cutout insets scale accurately from 1080x2400 window pixels to 720x1600 logical viewport.
	var scaled_result: Dictionary = SafeAreaLayout.calculate_safe_insets(
		Rect2i(30, 120, 1020, 2190),
		Vector2i(1080, 2400),
		Vector2(720.0, 1600.0)
	)
	assert_eq(int(scaled_result["left"]), 20, "Left inset 30px * (720/1080) must equal 20.")
	assert_eq(int(scaled_result["top"]), 80, "Top inset 120px * (1600/2400) must equal 80.")
	assert_eq(int(scaled_result["right"]), 20, "Right inset 30px * (720/1080) must equal 20.")
	assert_eq(int(scaled_result["bottom"]), 60, "Bottom inset 90px * (1600/2400) must equal 60.")

	# Desktop window offset from screen origin must not generate bogus insets.
	var windowed_result: Dictionary = SafeAreaLayout.calculate_safe_insets(
		Rect2i(0, 0, 1920, 1040),
		Vector2i(405, 720),
		Vector2(720.0, 1280.0),
		Vector2i(500, 150)
	)
	assert_eq(int(windowed_result["left"]), 0, "Windowed desktop left inset must clamp to 0.")
	assert_eq(int(windowed_result["top"]), 0, "Windowed desktop top inset must clamp to 0.")
	assert_eq(int(windowed_result["right"]), 0, "Windowed desktop right inset must clamp to 0.")
	assert_eq(int(windowed_result["bottom"]), 0, "Windowed desktop bottom inset must clamp to 0.")

	# Base margin preservation and headless zero-offset check on live node.
	var layout: SafeAreaLayout = SafeAreaLayout.new()
	layout.base_margin_left = 16
	layout.base_margin_top = 24
	layout.base_margin_right = 18
	layout.base_margin_bottom = 32
	test_root_window.add_child(layout)
	layout._ready()
	if DisplayServer.get_name() == "headless":
		assert_eq(layout.get_theme_constant("margin_left"), 16, "Headless left margin must equal base margin.")
		assert_eq(layout.get_theme_constant("margin_top"), 24, "Headless top margin must equal base margin.")
		assert_eq(layout.get_theme_constant("margin_right"), 18, "Headless right margin must equal base margin.")
		assert_eq(layout.get_theme_constant("margin_bottom"), 32, "Headless bottom margin must equal base margin.")

	layout.apply_insets({"left": 10, "top": 40, "right": 12, "bottom": 28})
	assert_eq(layout.get_theme_constant("margin_left"), 26, "apply_insets must add left inset to base margin.")
	assert_eq(layout.get_theme_constant("margin_top"), 64, "apply_insets must add top inset to base margin.")
	assert_eq(layout.get_theme_constant("margin_right"), 30, "apply_insets must add right inset to base margin.")
	assert_eq(layout.get_theme_constant("margin_bottom"), 60, "apply_insets must add bottom inset to base margin.")
	layout.free()

class MockRulesTextScaler extends RulesTextScaler:
	var height_per_font_px: int = 10

	func _get_current_content_height() -> int:
		return get_theme_font_size("normal_font_size") * height_per_font_px

func test_rules_text_scaler_clamping_and_scroll_disabled() -> void:
	var scaler: MockRulesTextScaler = MockRulesTextScaler.new()
	assert_false(scaler.scroll_active, "RulesTextScaler must disable scroll_active in _init.")
	assert_eq(scaler.max_font_size, 32, "Default max_font_size must be 32.")
	assert_eq(scaler.min_font_size, 14, "Default min_font_size must be 14.")

	scaler.size = Vector2(460.0, 220.0)
	scaler.scroll_active = true
	test_root_window.add_child(scaler)
	scaler._ready()
	assert_false(scaler.scroll_active, "RulesTextScaler must enforce scroll_active == false on _ready.")

	# Short text stays at max_font_size (32 * 5 = 160 <= 220).
	scaler.height_per_font_px = 5
	var short_size: int = scaler.scale_text_to_fit()
	assert_eq(short_size, scaler.max_font_size, "Short text should remain at max_font_size.")
	assert_eq(scaler.get_theme_font_size("normal_font_size"), scaler.max_font_size, "normal_font_size override should match max_font_size for short text.")
	assert_eq(scaler.get_theme_font_size("bold_font_size"), scaler.max_font_size, "bold_font_size override should match max_font_size for short text.")

	# Medium text shrinks to exact largest size that fits (220 / 10 = 22).
	scaler.height_per_font_px = 10
	var medium_size: int = scaler.scale_text_to_fit()
	assert_eq(medium_size, 22, "Medium text must shrink to exact fitting size 22.")
	assert_eq(scaler.get_theme_font_size("normal_font_size"), 22, "normal_font_size must match fitted size 22.")
	assert_eq(scaler.get_theme_font_size("bold_font_size"), 22, "bold_font_size must match fitted size 22.")

	# Overflowing text shrinks downward and clamps at min_font_size (14 * 30 = 420 > 220).
	scaler.height_per_font_px = 30
	var shrunk_size: int = scaler.scale_text_to_fit()
	assert_eq(shrunk_size, scaler.min_font_size, "Overflowing rules text must clamp cleanly at min_font_size.")
	assert_eq(scaler.get_theme_font_size("normal_font_size"), scaler.min_font_size, "normal_font_size must clamp at min_font_size.")
	assert_eq(scaler.get_theme_font_size("bold_font_size"), scaler.min_font_size, "bold_font_size must clamp at min_font_size.")
	assert_false(scaler.scroll_active, "scroll_active must stay false after scale_text_to_fit().")

	# Custom bounds clamp both normal and bold font sizes.
	scaler.max_font_size = 24
	scaler.min_font_size = 18
	scaler.height_per_font_px = 30
	var custom_clamped: int = scaler.scale_text_to_fit()
	assert_eq(custom_clamped, 18, "Overflowing text with custom bounds must clamp to min_font_size 18.")
	scaler.height_per_font_px = 5
	var custom_short: int = scaler.scale_text_to_fit()
	assert_eq(custom_short, 24, "Short text with custom bounds must cap at max_font_size 24.")
	scaler.free()

func test_icon_assets_dimensions_monochrome_and_safe_zone() -> void:
	for path: String in [ICON_PATH, ICON_FG_PATH, ICON_BG_PATH, STUDIO_BADGE_PATH]:
		assert_file_exists(path, "Icon asset must exist: %s" % path)
		var tex: Texture2D = load(path) as Texture2D
		assert_not_null(tex, "Icon asset must load as a Texture2D: %s" % path)

	var icon_img: Image = Image.load_from_file(ProjectSettings.globalize_path(ICON_PATH))
	assert_not_null(icon_img, "icon.png must load as an Image.")
	if icon_img != null:
		assert_eq(icon_img.get_width(), 512, "icon.png width must be 512px.")
		assert_eq(icon_img.get_height(), 512, "icon.png height must be 512px.")
		_assert_corners_transparent(icon_img, "icon.png")
		_assert_image_monochrome(icon_img, "icon.png")

	var fg_img: Image = Image.load_from_file(ProjectSettings.globalize_path(ICON_FG_PATH))
	assert_not_null(fg_img, "icon_foreground.png must load as an Image.")
	if fg_img != null:
		assert_eq(fg_img.get_width(), 432, "icon_foreground.png width must be 432px.")
		assert_eq(fg_img.get_height(), 432, "icon_foreground.png height must be 432px.")
		_assert_corners_transparent(fg_img, "icon_foreground.png")
		var used: Rect2i = fg_img.get_used_rect()
		assert_gte(float(used.position.x), 74.0, "icon_foreground.png artwork must stay inside left 66% safe zone.")
		assert_gte(float(used.position.y), 74.0, "icon_foreground.png artwork must stay inside top 66% safe zone.")
		assert_lte(float(used.end.x), 358.0, "icon_foreground.png artwork must stay inside right 66% safe zone.")
		assert_lte(float(used.end.y), 358.0, "icon_foreground.png artwork must stay inside bottom 66% safe zone.")
		_assert_circular_safe_zone(fg_img, 142.0, "icon_foreground.png")
		_assert_image_monochrome(fg_img, "icon_foreground.png")

	var bg_img: Image = Image.load_from_file(ProjectSettings.globalize_path(ICON_BG_PATH))
	assert_not_null(bg_img, "icon_background.png must load as an Image.")
	if bg_img != null:
		assert_eq(bg_img.get_width(), 432, "icon_background.png width must be 432px.")
		assert_eq(bg_img.get_height(), 432, "icon_background.png height must be 432px.")
		assert_true(bg_img.get_pixel(0, 0).is_equal_approx(ThemeConstants.COLOR_BG_DARK), "icon_background.png corner must be #121212.")
		assert_true(bg_img.get_pixel(216, 216).is_equal_approx(ThemeConstants.COLOR_BG_DARK), "icon_background.png center must be #121212.")
		_assert_image_monochrome(bg_img, "icon_background.png")

	var badge_img: Image = Image.load_from_file(ProjectSettings.globalize_path(STUDIO_BADGE_PATH))
	assert_not_null(badge_img, "AudrainEntertainment.png must load as an Image.")
	if badge_img != null:
		assert_gt(float(badge_img.get_width()), 0.0, "AudrainEntertainment.png must have positive width.")
		assert_gt(float(badge_img.get_height()), 0.0, "AudrainEntertainment.png must have positive height.")

func _assert_button_style(theme: Theme, state: String, expected_bg: Color) -> void:
	var style: StyleBoxFlat = theme.get_stylebox(state, "Button") as StyleBoxFlat
	assert_not_null(style, "Button/styles/%s must be a StyleBoxFlat." % state)
	if style == null:
		return
	assert_true(style.bg_color.is_equal_approx(expected_bg), "Button %s bg_color mismatch." % state)
	assert_true(style.border_color.is_equal_approx(ThemeConstants.COLOR_FOREGROUND), "Button %s border_color must be white." % state)
	assert_eq(style.border_width_left, 2, "Button %s left border width must be 2px." % state)
	assert_eq(style.border_width_top, 2, "Button %s top border width must be 2px." % state)
	assert_eq(style.border_width_right, 2, "Button %s right border width must be 2px." % state)
	assert_eq(style.border_width_bottom, 2, "Button %s bottom border width must be 2px." % state)
	assert_eq(style.corner_radius_top_left, 8, "Button %s top-left corner radius must be 8px." % state)
	assert_eq(style.corner_radius_top_right, 8, "Button %s top-right corner radius must be 8px." % state)
	assert_eq(style.corner_radius_bottom_left, 8, "Button %s bottom-left corner radius must be 8px." % state)
	assert_eq(style.corner_radius_bottom_right, 8, "Button %s bottom-right corner radius must be 8px." % state)

func _assert_corners_transparent(img: Image, label: String) -> void:
	var max_x: int = img.get_width() - 1
	var max_y: int = img.get_height() - 1
	var corners: Array[Vector2i] = [
		Vector2i(0, 0),
		Vector2i(max_x, 0),
		Vector2i(0, max_y),
		Vector2i(max_x, max_y),
	]
	for pt: Vector2i in corners:
		assert_approx(img.get_pixel(pt.x, pt.y).a, 0.0, 0.01, "%s corner (%d, %d) must be transparent." % [label, pt.x, pt.y])

func _assert_circular_safe_zone(img: Image, max_radius: float, label: String) -> void:
	var rgba_img: Image = img.duplicate() as Image
	if rgba_img.get_format() != Image.FORMAT_RGBA8:
		rgba_img.convert(Image.FORMAT_RGBA8)
	var width: int = rgba_img.get_width()
	var height: int = rgba_img.get_height()
	var data: PackedByteArray = rgba_img.get_data()
	var cx: float = float(width - 1) * 0.5
	var cy: float = float(height - 1) * 0.5
	var max_r_sq: float = max_radius * max_radius
	var outside_count: int = 0
	var idx: int = 0
	for y: int in range(height):
		var dy: float = float(y) - cy
		var dy_sq: float = dy * dy
		for x: int in range(width):
			var alpha: int = data[idx + 3]
			if alpha > 0:
				var dx: float = float(x) - cx
				if (dx * dx + dy_sq) > max_r_sq:
					outside_count += 1
			idx += 4
	assert_eq(outside_count, 0, "%s must keep all visible pixels inside circular r=%.1f safe zone." % [label, max_radius])

func _assert_image_monochrome(img: Image, label: String) -> void:
	var rgba_img: Image = img.duplicate() as Image
	if rgba_img.get_format() != Image.FORMAT_RGBA8:
		rgba_img.convert(Image.FORMAT_RGBA8)
	var data: PackedByteArray = rgba_img.get_data()
	var total_bytes: int = data.size()
	var chromatic_count: int = 0
	var idx: int = 0
	while idx < total_bytes:
		if data[idx + 3] > 0:
			var r: int = data[idx]
			var g: int = data[idx + 1]
			var b: int = data[idx + 2]
			if r != g or g != b:
				chromatic_count += 1
		idx += 4
	assert_eq(chromatic_count, 0, "%s must remain strictly monochrome (0 chromatic pixels)." % label)
