extends "res://tests/test_base.gd"

## Unit tests for ShareManagerAutoLoad spoiler-free Daily Bag share text
## formatting, summary schema normalization, UTC date fallback lookup, JS string
## escaping, font symbol parity, and injectable clipboard/Web/Android dispatch.

const ShareManagerScript: GDScript = preload("res://autoloads/share_manager.gd")
const TimeManagerScript: GDScript = preload("res://autoloads/time_manager.gd")
const THEME_PATH: String = "res://resources/theme_1930s.tres"


class MockDailyManager extends Node:
	var fixed_date: String = "2026-12-25"

	func get_current_utc_date_string() -> String:
		return fixed_date


var _share_manager: ShareManagerAutoLoad = null
var _mock_daily: MockDailyManager = null


func before_each() -> void:
	_share_manager = ShareManagerScript.new() as ShareManagerAutoLoad
	_mock_daily = MockDailyManager.new()


func after_each() -> void:
	if _share_manager != null:
		_share_manager.set_daily_manager(null)
		_share_manager.set_clipboard_handler(Callable())
		_share_manager.set_js_eval_handler(Callable())
		_share_manager.set_android_share_handler(Callable())
		_share_manager.set_platform_override("")
		if _share_manager.get_parent() != null:
			_share_manager.get_parent().remove_child(_share_manager)
		_share_manager.free()
		_share_manager = null

	if _mock_daily != null:
		if _mock_daily.get_parent() != null:
			_mock_daily.get_parent().remove_child(_mock_daily)
		_mock_daily.free()
		_mock_daily = null


func test_autoload_registration_and_file_existence() -> void:
	assert_file_exists("res://autoloads/share_manager.gd", "ShareManager autoload script must exist.")
	assert_eq(
		ShareManagerScript.GAME_SHARE_URL,
		"https://example.com/five-letter-draw",
		"GAME_SHARE_URL must remain the isolated placeholder URL constant."
	)

	var project_file: FileAccess = FileAccess.open("res://project.godot", FileAccess.READ)
	assert_not_null(project_file, "project.godot should be readable.")
	if project_file != null:
		var project_text: String = project_file.get_as_text()
		project_file.close()
		assert_contains(
			project_text,
			"ShareManager=\"*res://autoloads/share_manager.gd\"",
			"project.godot must register ShareManager autoload."
		)


func test_share_badge_symbol_supported_by_bundled_theme_fonts() -> void:
	var theme: Theme = load(THEME_PATH) as Theme
	assert_not_null(theme, "theme_1930s.tres must load cleanly.")
	if theme == null:
		return

	var default_font: Font = theme.default_font
	assert_not_null(default_font, "theme_1930s.tres default_font must be assigned.")
	if default_font != null:
		assert_true(
			default_font.has_char(ord("★")),
			"Bundled default_font must support star badge glyph '★' (U+2605) for Web/HTML5 parity."
		)


func test_generate_daily_share_text_default_and_custom_url() -> void:
	var summary: Dictionary = {
		"utc_date": "2026-12-23",
		"score": 168,
		"elapsed_seconds": 195,
		"words_built": 11,
		"best_word_score": 26,
		"full_bag_cleared": false,
	}

	var default_text: String = _share_manager.generate_daily_share_text(summary)
	var expected_default: String = "\n".join([
		"Five Letter Draw 2026-12-23",
		"Score: 168",
		"Time: 03:15",
		"Words: 11/20",
		"Best Word: +26 pts",
		"Play now: https://example.com/five-letter-draw",
	])
	assert_eq(default_text, expected_default, "Default share text format mismatch.")

	var custom_url: String = "https://audrain.games/five-letter-draw"
	var custom_text: String = _share_manager.generate_daily_share_text(summary, custom_url)
	assert_contains(custom_text, "Play now: " + custom_url, "Custom share_url override must appear in footer.")
	assert_false(custom_text.contains(ShareManagerScript.GAME_SHARE_URL), "Custom share_url should replace default URL.")

	var blank_url_text: String = _share_manager.generate_daily_share_text(summary, "   ")
	assert_contains(
		blank_url_text,
		"Play now: " + ShareManagerScript.GAME_SHARE_URL,
		"Blank share_url must fall back to GAME_SHARE_URL."
	)


func test_full_bag_clear_badge_and_time_formatting() -> void:
	var short_clear: Dictionary = {
		"utc_date": "2026-12-23",
		"score": 312,
		"elapsed_seconds": 3599,
		"words_built": 20,
		"best_word_score": 34,
		"full_bag_cleared": true,
	}
	var short_text: String = _share_manager.generate_daily_share_text(short_clear)
	assert_contains(short_text, "Five Letter Draw 2026-12-23 ★ FULL BAG CLEAR!", "Full Bag Clear header badge must appear.")
	assert_contains(short_text, "Time: " + TimeManagerScript.format_time(3599), "Sub-hour time must format as MM:SS.")
	assert_contains(short_text, "Time: 59:59", "3599s must format as 59:59.")
	assert_contains(short_text, "Words: 20/20", "Full Bag Clear must show 20/20 words.")

	var long_run: Dictionary = {
		"utc_date": "2026-12-23",
		"score": 140,
		"elapsed_seconds": 3661,
		"words_built": 9,
		"best_word_score": 24,
		"full_bag_cleared": false,
	}
	var long_text: String = _share_manager.generate_daily_share_text(long_run)
	assert_false(long_text.contains("FULL BAG CLEAR"), "Incomplete run must not include Full Bag Clear badge.")
	assert_false(long_text.contains("★"), "Incomplete run must not include star badge.")
	assert_contains(long_text, "Time: " + TimeManagerScript.format_time(3661), "Hour+ time must format as HH:MM:SS.")
	assert_contains(long_text, "Time: 01:01:01", "3661s must format as 01:01:01.")


func test_spoiler_free_output_and_summary_normalization() -> void:
	# Nested GameSession.build_run_summary() shape with sensitive word strings.
	var nested_summary: Dictionary = {
		"utc_date": "2026-12-23",
		"score": 215.0,
		"elapsed_seconds": 242.0,
		"words_built": 12.0,
		"best_word": {
			"word": "APPLE",
			"score": 29.0,
			"bonus_slot": 2,
		},
		"word_history": [
			{"word": "APPLE", "score": 29, "bonus_slot": 2},
			{"word": "QUIET", "score": 24, "bonus_slot": 0},
			{"word": "MAPLE", "score": 19, "bonus_slot": 1},
		],
		"full_bag_cleared": false,
	}
	var nested_text: String = _share_manager.generate_daily_share_text(nested_summary)
	assert_contains(nested_text, "Score: 215", "Float score must coerce to whole integer string.")
	assert_contains(nested_text, "Words: 12/20", "Float words_built must coerce to whole integer string.")
	assert_contains(nested_text, "Best Word: +29 pts", "Nested best_word dictionary score must be extracted.")
	for forbidden_word: String in ["APPLE", "QUIET", "MAPLE", "apple", "quiet", "maple"]:
		assert_false(nested_text.contains(forbidden_word), "Share text must never leak spelled word '%s'." % forbidden_word)

	# Flat DailyManager.get_daily_record() shape with string best_word and int best_word_score.
	var flat_summary: Dictionary = {
		"utc_date": "2026-12-24",
		"score": 198,
		"elapsed_seconds": 180,
		"words_built": 10,
		"best_word": "ZEBRA",
		"best_word_score": 31,
		"full_bag_cleared": false,
	}
	var flat_text: String = _share_manager.generate_daily_share_text(flat_summary)
	assert_contains(flat_text, "Best Word: +31 pts", "Flat best_word_score must be included.")
	assert_false(flat_text.contains("ZEBRA"), "Share text must never leak flat best_word string.")
	assert_false(flat_text.contains("zebra"), "Share text must never leak lowercased best_word string.")

	# Zero words built suppresses Best Word line even if best_word_score is non-zero.
	var zero_words_summary: Dictionary = {
		"utc_date": "2026-12-24",
		"score": 0,
		"elapsed_seconds": 45,
		"words_built": 0,
		"best_word": {},
		"best_word_score": 15,
		"full_bag_cleared": false,
	}
	var zero_words_text: String = _share_manager.generate_daily_share_text(zero_words_summary)
	assert_contains(zero_words_text, "Words: 0/20", "Zero-word run must display Words: 0/20.")
	assert_false(zero_words_text.contains("Best Word:"), "Zero-word run must omit Best Word line.")

	# Omitting words_built falls back to word_history length without leaking word strings.
	var history_only_summary: Dictionary = {
		"utc_date": "2026-12-24",
		"score": 43,
		"elapsed_seconds": 55,
		"word_history": [
			{"word": "APPLE", "score": 25},
			{"word": "CRANE", "score": 18},
		],
		"best_word_score": 25,
	}
	var history_only_text: String = _share_manager.generate_daily_share_text(history_only_summary)
	assert_contains(history_only_text, "Words: 2/20", "Missing words_built must fall back to word_history size.")
	assert_contains(history_only_text, "Best Word: +25 pts", "History-only summary should include best_word_score.")
	assert_false(history_only_text.contains("APPLE"), "History-only summary must not leak APPLE.")
	assert_false(history_only_text.contains("CRANE"), "History-only summary must not leak CRANE.")


func test_utc_date_fallback_dynamic_daily_manager_and_system_date() -> void:
	var missing_date_summary: Dictionary = {
		"score": 100,
		"elapsed_seconds": 60,
		"words_built": 5,
		"best_word_score": 20,
		"full_bag_cleared": false,
	}

	# Dynamic sibling lookup inside root Window when utc_date is omitted.
	if test_root_window != null and test_root_window.get_node_or_null("DailyManager") == null:
		_mock_daily.name = "DailyManager"
		test_root_window.add_child(_mock_daily)
		test_root_window.add_child(_share_manager)
		var dynamic_text: String = _share_manager.generate_daily_share_text(missing_date_summary)
		assert_contains(
			dynamic_text,
			"Five Letter Draw 2026-12-25",
			"Omitted utc_date must resolve dynamically via DailyManager sibling lookup."
		)
		_share_manager.get_parent().remove_child(_share_manager)
		_mock_daily.get_parent().remove_child(_mock_daily)

	# Explicit DailyManager injection also resolves blank utc_date.
	_mock_daily.fixed_date = "2027-01-02"
	_share_manager.set_daily_manager(_mock_daily)
	var blank_date_summary: Dictionary = missing_date_summary.duplicate()
	blank_date_summary["utc_date"] = "   "
	assert_contains(
		_share_manager.generate_daily_share_text(blank_date_summary),
		"Five Letter Draw 2027-01-02",
		"Blank utc_date must resolve via injected DailyManager."
	)

	# When no DailyManager is attached, fall back directly to system UTC date.
	_share_manager.set_daily_manager(null)
	var dt: Dictionary = Time.get_datetime_dict_from_system(true)
	var expected_system_date: String = "%04d-%02d-%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"])]
	var system_text: String = _share_manager.generate_daily_share_text(missing_date_summary)
	assert_contains(
		system_text,
		"Five Letter Draw " + expected_system_date,
		"Omitted utc_date without DailyManager must fall back to system UTC date."
	)


func test_js_string_escaping_handles_quotes_backslashes_and_control_chars() -> void:
	var raw_input: String = "a\\b'c\"d`e\nf\rg\th\u0007i\u2028j\u2029k"
	var escaped: String = ShareManagerScript.escape_js_string(raw_input)
	assert_eq(escaped, "a\\\\b\\'c\\\"d\\`e\\nf\\rg\\th\\u0007i\\u2028j\\u2029k", "escape_js_string() must escape special, separator, and control chars.")


func test_share_daily_results_desktop_clipboard_and_headless_guard() -> void:
	var summary: Dictionary = {
		"utc_date": "2026-12-23",
		"score": 150,
		"elapsed_seconds": 125,
		"words_built": 8,
		"best_word": {"word": "APPLE", "score": 25},
		"full_bag_cleared": false,
	}

	var copied_texts: Array[String] = []
	var emitted: Array[Dictionary] = []
	_share_manager.results_shared.connect(func(share_text: String, method: String) -> void:
		emitted.append({"text": share_text, "method": method})
	)

	_share_manager.set_platform_override("desktop")
	_share_manager.set_clipboard_handler(func(text: String) -> bool:
		copied_texts.append(text)
		return true
	)

	var result: Dictionary = _share_manager.share_daily_results(summary)
	assert_eq(result["clipboard_copied"], true, "Desktop share must report clipboard_copied = true.")
	assert_eq(result["native_triggered"], false, "Desktop share must report native_triggered = false.")
	assert_eq(copied_texts.size(), 1, "Clipboard handler must be called once.")
	assert_eq(result["text"], copied_texts[0], "Returned text must match copied text.")
	assert_false(str(result["text"]).contains("APPLE"), "Dispatched clipboard text must remain spoiler-free.")
	assert_eq(emitted.size(), 1, "results_shared must emit once.")
	assert_eq(emitted[0]["method"], ShareManagerScript.METHOD_CLIPBOARD, "Desktop signal method must be 'clipboard'.")
	assert_eq(emitted[0]["text"], result["text"], "Signal text must match return dictionary text.")

	# Without an injected handler in headless mode, DisplayServer.clipboard_set is skipped safely.
	if DisplayServer.get_name() == "headless":
		_share_manager.set_clipboard_handler(Callable())
		var headless_result: Dictionary = _share_manager.share_daily_results(summary)
		assert_eq(headless_result["clipboard_copied"], false, "Headless default clipboard must return false safely.")
		assert_eq(headless_result["native_triggered"], false, "Headless default share must not trigger native share.")
		assert_eq(emitted.size(), 2, "results_shared must still emit on headless no-op.")
		assert_eq(emitted[1]["method"], ShareManagerScript.METHOD_NONE, "Headless no-op method must be 'none'.")


func test_share_daily_results_web_share_and_clipboard_fallback() -> void:
	var summary: Dictionary = {
		"utc_date": "2026-12-23",
		"score": 210,
		"elapsed_seconds": 300,
		"words_built": 14,
		"best_word_score": 28,
		"full_bag_cleared": false,
	}

	var js_calls: Array[String] = []
	var clipboard_calls: Array[String] = []
	var emitted_methods: Array[String] = []
	_share_manager.results_shared.connect(func(_text: String, method: String) -> void:
		emitted_methods.append(method)
	)

	_share_manager.set_platform_override("web")
	_share_manager.set_clipboard_handler(func(text: String) -> bool:
		clipboard_calls.append(text)
		return true
	)
	_share_manager.set_js_eval_handler(func(js_code: String) -> bool:
		js_calls.append(js_code)
		return true
	)

	# Web Share succeeds: native triggered, clipboard fallback skipped.
	var web_ok: Dictionary = _share_manager.share_daily_results(summary, "https://example.com/a'b`c\\d")
	assert_eq(web_ok["native_triggered"], true, "Successful Web Share must set native_triggered = true.")
	assert_eq(web_ok["clipboard_copied"], false, "Successful Web Share should not fall back to clipboard.")
	assert_eq(js_calls.size(), 1, "JS eval handler must be invoked once.")
	assert_eq(clipboard_calls.size(), 0, "Clipboard fallback must not run when Web Share succeeds.")
	assert_contains(js_calls[0], "navigator.share", "Web JS payload must invoke navigator.share.")
	assert_contains(js_calls[0], "\\'", "Web JS payload must escape single quotes.")
	assert_contains(js_calls[0], "\\`", "Web JS payload must escape backticks.")
	assert_contains(js_calls[0], "\\\\", "Web JS payload must escape backslashes.")
	assert_contains(js_calls[0], "\\n", "Web JS payload must escape newlines.")
	assert_eq(emitted_methods[0], ShareManagerScript.METHOD_WEB_SHARE, "Successful Web Share method must be 'web_share'.")

	# Web Share unavailable or rejected: falls back to clipboard cleanly.
	_share_manager.set_js_eval_handler(func(_js_code: String) -> bool:
		return false
	)
	var web_fallback: Dictionary = _share_manager.share_daily_results(summary)
	assert_eq(web_fallback["native_triggered"], false, "Rejected Web Share must set native_triggered = false.")
	assert_eq(web_fallback["clipboard_copied"], true, "Rejected Web Share must fall back to clipboard.")
	assert_eq(clipboard_calls.size(), 1, "Clipboard fallback must be invoked once on Web Share failure.")
	assert_eq(emitted_methods[1], ShareManagerScript.METHOD_CLIPBOARD, "Web fallback signal method must be 'clipboard'.")


func test_share_daily_results_android_share_and_missing_plugin_fallback() -> void:
	var summary: Dictionary = {
		"utc_date": "2026-12-23",
		"score": 255,
		"elapsed_seconds": 400,
		"words_built": 17,
		"best_word_score": 30,
		"full_bag_cleared": false,
	}

	var android_calls: Array[String] = []
	var clipboard_calls: Array[String] = []
	var emitted_methods: Array[String] = []
	_share_manager.results_shared.connect(func(_text: String, method: String) -> void:
		emitted_methods.append(method)
	)

	_share_manager.set_platform_override("android")
	_share_manager.set_clipboard_handler(func(text: String) -> bool:
		clipboard_calls.append(text)
		return true
	)
	_share_manager.set_android_share_handler(func(text: String) -> bool:
		android_calls.append(text)
		return true
	)

	# Android native share succeeds.
	var android_ok: Dictionary = _share_manager.share_daily_results(summary)
	assert_eq(android_ok["native_triggered"], true, "Successful Android share must set native_triggered = true.")
	assert_eq(android_ok["clipboard_copied"], false, "Successful Android share should skip clipboard fallback.")
	assert_eq(android_calls.size(), 1, "Android share handler must be called once.")
	assert_eq(clipboard_calls.size(), 0, "Clipboard fallback must not run when Android share succeeds.")
	assert_eq(emitted_methods[0], ShareManagerScript.METHOD_ANDROID_SHARE, "Android share method must be 'android_share'.")

	# Android native share returns false -> falls back to clipboard.
	_share_manager.set_android_share_handler(func(_text: String) -> bool:
		return false
	)
	var android_declined: Dictionary = _share_manager.share_daily_results(summary)
	assert_eq(android_declined["native_triggered"], false, "Declined Android share must set native_triggered = false.")
	assert_eq(android_declined["clipboard_copied"], true, "Declined Android share must fall back to clipboard.")
	assert_eq(clipboard_calls.size(), 1, "Clipboard fallback must run once when Android share declines.")
	assert_eq(emitted_methods[1], ShareManagerScript.METHOD_CLIPBOARD, "Declined Android share method must be 'clipboard'.")

	# Absent SharePlugin without handler falls back gracefully to clipboard without error.
	_share_manager.set_android_share_handler(Callable())
	var android_missing: Dictionary = _share_manager.share_daily_results(summary)
	assert_eq(android_missing["native_triggered"], false, "Absent SharePlugin must set native_triggered = false.")
	assert_eq(android_missing["clipboard_copied"], true, "Absent SharePlugin must fall back to clipboard.")
	assert_eq(clipboard_calls.size(), 2, "Clipboard fallback must run when SharePlugin is absent.")
	assert_eq(emitted_methods[2], ShareManagerScript.METHOD_CLIPBOARD, "Absent SharePlugin method must be 'clipboard'.")
