class_name ShareManagerAutoLoad
extends Node

## Spoiler-free Daily Bag result formatting and cross-platform sharing AutoLoad.
##
## Registered as the `ShareManager` singleton in `project.godot`. Uses the distinct
## `class_name ShareManagerAutoLoad` so headless unit tests can instantiate it
## directly without colliding with the autoload singleton identifier. Formats
## spoiler-free Daily Bag summaries (never revealing spelled 5-letter words) and
## dispatches sharing via Web Share API (`navigator.share`), optional Android
## native share (`res://addons/SharePlugin/Share.gd`), or system clipboard fallback.

const TimeManagerScript: GDScript = preload("res://autoloads/time_manager.gd")
const GameSessionScript: GDScript = preload("res://scripts/game_session.gd")

const GAME_SHARE_URL: String = "https://example.com/five-letter-draw"
const SHARE_TITLE: String = "Five Letter Draw"
const FULL_BAG_CLEAR_BADGE: String = " ★ FULL BAG CLEAR!"
const ANDROID_SHARE_PLUGIN_PATH: String = "res://addons/SharePlugin/Share.gd"

const PLATFORM_DESKTOP: String = "desktop"
const PLATFORM_WEB: String = "web"
const PLATFORM_ANDROID: String = "android"

const METHOD_WEB_SHARE: String = "web_share"
const METHOD_ANDROID_SHARE: String = "android_share"
const METHOD_CLIPBOARD: String = "clipboard"
const METHOD_NONE: String = "none"

signal results_shared(share_text: String, method: String)

var _clipboard_handler: Callable = Callable()
var _js_eval_handler: Callable = Callable()
var _android_share_handler: Callable = Callable()
var _platform_override: String = ""
var _daily_manager: Node = null


## Injects or clears the clipboard callback used by `share_daily_results()`.
## Passing an invalid `Callable()` restores the default `DisplayServer.clipboard_set` path.
func set_clipboard_handler(handler: Callable) -> void:
	_clipboard_handler = handler


## Injects or clears the JS evaluation callback used for Web Share API dispatch.
## Passing an invalid `Callable()` restores the default `JavaScriptBridge.eval` path.
func set_js_eval_handler(handler: Callable) -> void:
	_js_eval_handler = handler


## Injects or clears the Android native share callback used on Android builds.
## Passing an invalid `Callable()` restores dynamic `SharePlugin` lookup.
func set_android_share_handler(handler: Callable) -> void:
	_android_share_handler = handler


## Overrides runtime platform detection (`"web"`, `"android"`, or `"desktop"`).
## Passing an empty string restores automatic `OS` feature detection.
func set_platform_override(platform: String) -> void:
	var normalized: String = platform.strip_edges().to_lower()
	if normalized.is_empty():
		_platform_override = ""
		return
	if normalized != PLATFORM_WEB and normalized != PLATFORM_ANDROID and normalized != PLATFORM_DESKTOP:
		push_warning("ShareManager: Ignoring unrecognized platform override '%s'." % platform)
		return
	_platform_override = normalized


## Injects or clears the DailyManager node used to resolve missing `utc_date` values.
func set_daily_manager(daily_manager: Node) -> void:
	if daily_manager == null:
		_daily_manager = null
		return
	if not daily_manager.has_method("get_current_utc_date_string"):
		push_warning("ShareManager: Injected daily_manager does not expose get_current_utc_date_string().")
		_daily_manager = null
		return
	_daily_manager = daily_manager


## Generates a spoiler-free plain-text summary for a completed Daily Bag run.
## Accepts both nested `GameSession.build_run_summary()` `best_word` dictionaries
## and flat `DailyManager` `best_word_score` integers without exposing any spelled word.
func generate_daily_share_text(summary: Dictionary, share_url: String = GAME_SHARE_URL) -> String:
	var utc_date: String = _resolve_utc_date(summary)
	var full_bag_cleared: bool = bool(summary.get("full_bag_cleared", false))
	var score: int = maxi(0, _coerce_int(summary.get("score", 0), 0))
	var elapsed_seconds: int = maxi(0, _coerce_int(summary.get("elapsed_seconds", 0), 0))
	var formatted_time: String = TimeManagerScript.format_time(elapsed_seconds)
	var words_built: int = _extract_words_built(summary)
	var best_word_score: int = _extract_best_word_score(summary)
	var resolved_url: String = share_url.strip_edges()
	if resolved_url.is_empty():
		resolved_url = GAME_SHARE_URL

	var badge_suffix: String = FULL_BAG_CLEAR_BADGE if full_bag_cleared else ""
	var lines: Array[String] = [
		"%s %s%s" % [SHARE_TITLE, utc_date, badge_suffix],
		"Score: %d" % score,
		"Time: %s" % formatted_time,
		"Words: %d/%d" % [words_built, GameSessionScript.FULL_BAG_CLEAR_WORDS],
	]
	if words_built > 0 and best_word_score > 0:
		lines.append("Best Word: +%d pts" % best_word_score)
	lines.append("Play now: %s" % resolved_url)
	return "\n".join(lines)


## Shares a completed Daily Bag summary via native Web/Android sharing when available,
## falling back to clipboard copy. Emits `results_shared(share_text, method)` and returns
## `{"text": share_text, "clipboard_copied": bool, "native_triggered": bool}`.
func share_daily_results(summary: Dictionary, share_url: String = GAME_SHARE_URL) -> Dictionary:
	var share_text: String = generate_daily_share_text(summary, share_url)
	var platform: String = _get_active_platform()
	var native_triggered: bool = false
	var clipboard_copied: bool = false
	var method: String = METHOD_NONE

	if platform == PLATFORM_WEB:
		if _try_web_share(share_text):
			native_triggered = true
			method = METHOD_WEB_SHARE
	elif platform == PLATFORM_ANDROID:
		if _try_android_share(share_text):
			native_triggered = true
			method = METHOD_ANDROID_SHARE

	if not native_triggered:
		clipboard_copied = _copy_to_clipboard(share_text)
		if clipboard_copied:
			method = METHOD_CLIPBOARD

	results_shared.emit(share_text, method)
	return {
		"text": share_text,
		"clipboard_copied": clipboard_copied,
		"native_triggered": native_triggered,
	}


## Escapes backslashes, quotes, backticks, and control characters for safe JS string literals.
static func escape_js_string(value: String) -> String:
	var escaped: PackedStringArray = PackedStringArray()
	for idx: int in range(value.length()):
		var ch: String = value[idx]
		var code: int = value.unicode_at(idx)
		match code:
			92:
				escaped.append("\\\\")
			39:
				escaped.append("\\'")
			34:
				escaped.append("\\\"")
			96:
				escaped.append("\\`")
			8:
				escaped.append("\\b")
			9:
				escaped.append("\\t")
			10:
				escaped.append("\\n")
			12:
				escaped.append("\\f")
			13:
				escaped.append("\\r")
			0x2028:
				escaped.append("\\u2028")
			0x2029:
				escaped.append("\\u2029")
			_:
				if code < 0x20:
					escaped.append("\\u%04x" % code)
				else:
					escaped.append(ch)
	return "".join(escaped)


func _copy_to_clipboard(share_text: String) -> bool:
	if _clipboard_handler.is_valid():
		var result: Variant = _clipboard_handler.call(share_text)
		if result == null:
			return true
		return bool(result)

	if DisplayServer.get_name() == "headless":
		print_debug("ShareManager: Skipping DisplayServer.clipboard_set() in headless mode.")
		return false

	if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		push_warning("ShareManager: Platform does not advertise FEATURE_CLIPBOARD; cannot copy share text.")
		return false

	DisplayServer.clipboard_set(share_text)
	print_debug("ShareManager: Copied Daily Bag share text to clipboard.")
	return true


func _try_web_share(share_text: String) -> bool:
	var js_code: String = _build_web_share_script(share_text)
	var js_result: Variant = null
	if _js_eval_handler.is_valid():
		js_result = _js_eval_handler.call(js_code)
	else:
		js_result = _default_js_eval(js_code)

	var triggered: bool = typeof(js_result) == TYPE_BOOL and bool(js_result)
	if triggered:
		print_debug("ShareManager: Triggered Web Share API.")
	else:
		print_debug("ShareManager: Web Share API unavailable or rejected; falling back to clipboard.")
	return triggered


func _default_js_eval(script: String) -> Variant:
	if not Engine.has_singleton("JavaScriptBridge"):
		push_warning("ShareManager: JavaScriptBridge singleton is unavailable; cannot invoke Web Share API.")
		return false
	return JavaScriptBridge.eval(script)


func _try_android_share(share_text: String) -> bool:
	if _android_share_handler.is_valid():
		var result: Variant = _android_share_handler.call(share_text)
		var handled: bool = result == null or bool(result)
		if handled:
			print_debug("ShareManager: Triggered injected Android share handler.")
		else:
			print_debug("ShareManager: Android share handler declined; falling back to clipboard.")
		return handled

	if not ResourceLoader.exists(ANDROID_SHARE_PLUGIN_PATH):
		print_debug("ShareManager: Android SharePlugin absent at '%s'; falling back to clipboard." % ANDROID_SHARE_PLUGIN_PATH)
		return false

	var plugin_resource: Resource = ResourceLoader.load(ANDROID_SHARE_PLUGIN_PATH)
	if plugin_resource == null:
		push_warning("ShareManager: Failed to load Android SharePlugin at '%s'." % ANDROID_SHARE_PLUGIN_PATH)
		return false

	if plugin_resource.has_method("share_text"):
		var static_result: Variant = plugin_resource.call("share_text", share_text)
		return static_result == null or bool(static_result)

	if plugin_resource is GDScript:
		var plugin_instance: Object = (plugin_resource as GDScript).new()
		if plugin_instance != null and plugin_instance.has_method("share_text"):
			var instance_result: Variant = plugin_instance.call("share_text", share_text)
			return instance_result == null or bool(instance_result)

	push_warning("ShareManager: Android SharePlugin at '%s' does not expose share_text()." % ANDROID_SHARE_PLUGIN_PATH)
	return false


func _build_web_share_script(share_text: String) -> String:
	var escaped_title: String = escape_js_string(SHARE_TITLE)
	var escaped_text: String = escape_js_string(share_text)
	return (
		"(function(){"
		+ "if (typeof navigator !== 'undefined' && typeof navigator.share === 'function') {"
		+ "try { var p = navigator.share({title: '%s', text: '%s'}); "
		+ "if (p && typeof p.catch === 'function') { p.catch(function(){}); } "
		+ "return true; } catch (_e) { return false; }"
		+ "} return false; })()"
	) % [escaped_title, escaped_text]


func _get_active_platform() -> String:
	if not _platform_override.is_empty():
		return _platform_override
	if OS.has_feature("web"):
		return PLATFORM_WEB
	if OS.get_name() == "Android":
		return PLATFORM_ANDROID
	return PLATFORM_DESKTOP


func _resolve_utc_date(summary: Dictionary) -> String:
	var raw_date: Variant = summary.get("utc_date", "")
	if typeof(raw_date) == TYPE_STRING:
		var stripped: String = (raw_date as String).strip_edges()
		if not stripped.is_empty():
			return stripped

	var daily_manager: Node = _resolve_daily_manager()
	if daily_manager != null:
		var resolved: Variant = daily_manager.call("get_current_utc_date_string")
		if typeof(resolved) == TYPE_STRING:
			var resolved_date: String = (resolved as String).strip_edges()
			if not resolved_date.is_empty():
				return resolved_date

	var dt: Dictionary = Time.get_datetime_dict_from_system(true)
	return "%04d-%02d-%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"])]


func _resolve_daily_manager() -> Node:
	if (
		_daily_manager != null
		and is_instance_valid(_daily_manager)
		and _daily_manager.has_method("get_current_utc_date_string")
	):
		return _daily_manager
	return _lookup_autoload("DailyManager", "get_current_utc_date_string")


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


static func _extract_words_built(summary: Dictionary) -> int:
	if summary.has("words_built"):
		return maxi(0, _coerce_int(summary.get("words_built", 0), 0))
	var history_variant: Variant = summary.get("word_history", null)
	if history_variant is Array:
		return (history_variant as Array).size()
	return 0


static func _extract_best_word_score(summary: Dictionary) -> int:
	# Intentionally ignores any `word` field so spelled 5-letter words can never leak.
	var raw_best: Variant = summary.get("best_word", null)
	if raw_best is Dictionary:
		var best_dict: Dictionary = raw_best as Dictionary
		return maxi(0, _coerce_int(best_dict.get("score", 0), 0))
	return maxi(0, _coerce_int(summary.get("best_word_score", 0), 0))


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
