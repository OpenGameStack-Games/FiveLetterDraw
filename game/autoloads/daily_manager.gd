class_name DailyManagerAutoLoad
extends Node

## UTC Daily Bag scheduling and atomic completion ledger AutoLoad.
##
## Registered as the `DailyManager` singleton in `project.godot`. Uses the distinct
## `class_name DailyManagerAutoLoad` so headless unit tests can instantiate it
## directly without colliding with the autoload singleton identifier. Derives a
## deterministic positive 64-bit integer seed from the UTC calendar date (`YYYY-MM-DD`),
## computes live countdowns to the next UTC midnight, purges stale in-progress Daily
## Bag saves after UTC rollover, and persists completed daily summaries atomically to
## `user://daily_records.json` with strict integer coercion on reload.

const GameSessionScript: GDScript = preload("res://scripts/game_session.gd")

const DEFAULT_LEDGER_PATH: String = "user://daily_records.json"
const TEMP_SUFFIX: String = ".tmp"
const SECONDS_PER_DAY: int = 86400
const SEED_NAMESPACE: String = "FiveLetterDraw:DailyBag:"
const ASCII_DIGIT_0: int = 48
const ASCII_DIGIT_9: int = 57
const DAYS_IN_MONTH: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]

signal daily_completed(date_str: String, record: Dictionary)

var _ledger_path: String = DEFAULT_LEDGER_PATH
var _records: Dictionary = {}
var _save_manager: Node = null


func _ready() -> void:
	load_records()


## Overrides the JSON ledger path and reloads records from the new path.
func set_ledger_path(path: String) -> void:
	var normalized: String = path.strip_edges()
	if normalized.is_empty():
		push_warning("DailyManager: Ignoring empty ledger path.")
		return
	_ledger_path = normalized
	load_records()


func get_ledger_path() -> String:
	return _ledger_path


## Injects or clears the SaveManager node used by `purge_stale_daily_save()`.
func set_save_manager(save_manager: Node) -> void:
	if save_manager == null:
		_save_manager = null
		return
	if (
		not save_manager.has_method("has_save")
		or not save_manager.has_method("load_session")
		or not save_manager.has_method("clear_save")
	):
		push_warning("DailyManager: Injected save_manager does not expose required SaveManager methods.")
		_save_manager = null
		return
	_save_manager = save_manager


## Returns the current system UTC date formatted as `YYYY-MM-DD`.
func get_current_utc_date_string() -> String:
	var dt: Dictionary = Time.get_datetime_dict_from_system(true)
	return "%04d-%02d-%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"])]


## Validates strict `YYYY-MM-DD` calendar date strings including leap years.
static func is_valid_utc_date_string(date_str: String) -> bool:
	if date_str.length() != 10:
		return false
	if date_str[4] != "-" or date_str[7] != "-":
		return false
	for idx: int in [0, 1, 2, 3, 5, 6, 8, 9]:
		var code_point: int = date_str.unicode_at(idx)
		if code_point < ASCII_DIGIT_0 or code_point > ASCII_DIGIT_9:
			return false

	var year: int = date_str.substr(0, 4).to_int()
	var month: int = date_str.substr(5, 2).to_int()
	var day: int = date_str.substr(8, 2).to_int()
	if year <= 0 or month < 1 or month > 12:
		return false

	var max_day: int = DAYS_IN_MONTH[month - 1]
	if month == 2 and _is_leap_year(year):
		max_day = 29
	return day >= 1 and day <= max_day


## Derives a deterministic positive 64-bit integer seed from `date_str` (`YYYY-MM-DD`).
## Uses SHA-256 over a namespaced UTF-8 string so seeds are identical across platforms
## and engine builds. Defaults to `get_current_utc_date_string()` when empty.
func get_date_seed(date_str: String = "") -> int:
	var target_date: String = date_str.strip_edges()
	if target_date.is_empty():
		target_date = get_current_utc_date_string()
	elif not is_valid_utc_date_string(target_date):
		push_warning("DailyManager: get_date_seed() received non-canonical UTC date '%s'." % target_date)

	var ctx: HashingContext = HashingContext.new()
	var start_err: Error = ctx.start(HashingContext.HASH_SHA256)
	if start_err != OK:
		push_error("DailyManager: Failed to initialize SHA-256 context (error %d); using FNV-1a fallback." % start_err)
		return _fnv1a_positive_64(SEED_NAMESPACE + target_date)

	ctx.update((SEED_NAMESPACE + target_date).to_utf8_buffer())
	var digest: PackedByteArray = ctx.finish()
	if digest.size() < 8:
		push_error("DailyManager: SHA-256 digest was unexpectedly short; using FNV-1a fallback.")
		return _fnv1a_positive_64(SEED_NAMESPACE + target_date)

	# Masking bit 63 keeps the value non-negative inside GDScript signed 64-bit int.
	var seed_value: int = (
		((int(digest[0]) & 0x7F) << 56)
		| (int(digest[1]) << 48)
		| (int(digest[2]) << 40)
		| (int(digest[3]) << 32)
		| (int(digest[4]) << 24)
		| (int(digest[5]) << 16)
		| (int(digest[6]) << 8)
		| int(digest[7])
	)
	if seed_value == 0:
		seed_value = 1
	return seed_value


## Returns whole seconds remaining until `00:00:00 UTC` (always in `1..86400`).
func get_seconds_until_next_utc_midnight() -> int:
	var dt: Dictionary = Time.get_datetime_dict_from_system(true)
	return compute_seconds_until_midnight(dt)


## Computes seconds until next midnight from a datetime dict, clamped to `1..86400`.
static func compute_seconds_until_midnight(datetime_dict: Dictionary) -> int:
	var hour: int = _coerce_int(datetime_dict.get("hour", 0), 0)
	var minute: int = _coerce_int(datetime_dict.get("minute", 0), 0)
	var second: int = _coerce_int(datetime_dict.get("second", 0), 0)
	var elapsed_today: int = clampi(hour * 3600 + minute * 60 + second, 0, SECONDS_PER_DAY - 1)
	return SECONDS_PER_DAY - elapsed_today


## Returns the UTC midnight countdown formatted as `HH:MM:SS`.
func get_formatted_countdown_to_next_utc() -> String:
	return format_countdown(get_seconds_until_next_utc_midnight())


## Formats a non-negative duration in seconds as `HH:MM:SS`.
static func format_countdown(total_seconds: int) -> String:
	var safe_seconds: int = maxi(0, total_seconds)
	var hours: int = safe_seconds / 3600
	var minutes: int = (safe_seconds % 3600) / 60
	var seconds: int = safe_seconds % 60
	return "%02d:%02d:%02d" % [hours, minutes, seconds]


## Loads completion records from `_ledger_path`, coercing all numeric values to `int`.
## Returns true if an existing ledger file loaded cleanly; resets to empty and returns
## false when missing (quietly) or corrupted (with `push_warning`).
func load_records() -> bool:
	_records = {}

	if not FileAccess.file_exists(_ledger_path):
		return false

	var file: FileAccess = FileAccess.open(_ledger_path, FileAccess.READ)
	if file == null:
		push_warning("DailyManager: Failed to open ledger '%s' (error %d)." % [_ledger_path, FileAccess.get_open_error()])
		return false

	var raw_text: String = file.get_as_text()
	file.close()

	if raw_text.strip_edges().is_empty():
		push_warning("DailyManager: Ledger file '%s' is empty; resetting in-memory records." % _ledger_path)
		return false

	var json: JSON = JSON.new()
	var parse_err: Error = json.parse(raw_text)
	if parse_err != OK:
		push_warning("DailyManager: Corrupted JSON in '%s' at line %d: %s." % [_ledger_path, json.get_error_line(), json.get_error_message()])
		return false

	if not (json.data is Dictionary):
		push_warning("DailyManager: Ledger '%s' root JSON value is not a Dictionary." % _ledger_path)
		return false

	var root_data: Dictionary = json.data as Dictionary
	var loaded: Dictionary = {}
	for key_variant: Variant in root_data.keys():
		if typeof(key_variant) != TYPE_STRING:
			push_warning("DailyManager: Skipping non-String date key in ledger '%s'." % _ledger_path)
			continue
		var date_key: String = (key_variant as String).strip_edges()
		if not is_valid_utc_date_string(date_key):
			push_warning("DailyManager: Skipping invalid date key '%s' in ledger '%s'." % [date_key, _ledger_path])
			continue
		var value_variant: Variant = root_data[key_variant]
		if not (value_variant is Dictionary):
			push_warning("DailyManager: Skipping non-Dictionary record for '%s' in ledger '%s'." % [date_key, _ledger_path])
			continue
		loaded[date_key] = _normalize_record(value_variant as Dictionary)

	_records = loaded
	return true


## Returns true if the specified UTC date (defaulting to today) is marked completed.
func is_daily_completed(date_str: String = "") -> bool:
	var target_date: String = date_str.strip_edges()
	if target_date.is_empty():
		target_date = get_current_utc_date_string()
	return _records.has(target_date)


## Returns a normalized copy of the completed record for `date_str` (defaulting to
## today), or an empty Dictionary if not yet completed.
func get_daily_record(date_str: String = "") -> Dictionary:
	var target_date: String = date_str.strip_edges()
	if target_date.is_empty():
		target_date = get_current_utc_date_string()
	if not _records.has(target_date):
		return {}
	return (_records[target_date] as Dictionary).duplicate(true)


## Atomically records a completed Daily Bag summary for `date_str`.
## Refuses invalid dates or duplicate completion attempts so locked records remain immutable.
func mark_daily_completed(date_str: String, summary: Dictionary) -> bool:
	var target_date: String = date_str.strip_edges()
	if not is_valid_utc_date_string(target_date):
		push_warning("DailyManager: mark_daily_completed() rejected invalid UTC date '%s'." % date_str)
		return false

	if _records.has(target_date):
		push_warning("DailyManager: Daily Bag for UTC date '%s' is already marked completed." % target_date)
		return false

	var record: Dictionary = _normalize_record(summary)
	var candidate: Dictionary = _records.duplicate(true)
	candidate[target_date] = record

	if not _write_json_atomically(_ledger_path, candidate):
		return false

	_records[target_date] = record
	print_debug("DailyManager: Marked Daily Bag '%s' completed (score=%d, words=%d, full_clear=%s)." % [
		target_date,
		int(record["score"]),
		int(record["words_built"]),
		str(record["full_bag_cleared"]),
	])
	daily_completed.emit(target_date, record.duplicate(true))
	return true


## Inspects SaveManager's `"daily"` slot and clears any `"IN_PROGRESS"` save whose
## `utc_date` differs from `current_utc_date` (defaulting to today's UTC date).
## Returns true if a stale save was cleared.
func purge_stale_daily_save(current_utc_date: String = "") -> bool:
	var target_date: String = current_utc_date.strip_edges()
	if target_date.is_empty():
		target_date = get_current_utc_date_string()

	var save_manager: Node = _resolve_save_manager()
	if save_manager == null:
		return false

	if not bool(save_manager.call("has_save", GameSessionScript.MODE_DAILY)):
		return false

	var raw_save: Variant = save_manager.call("load_session", GameSessionScript.MODE_DAILY)
	if not (raw_save is Dictionary):
		return false

	var save_data: Dictionary = raw_save as Dictionary
	if save_data.is_empty():
		return false

	var saved_status: String = str(save_data.get("status", ""))
	var saved_utc_date: String = str(save_data.get("utc_date", "")).strip_edges()
	if saved_status == GameSessionScript.STATUS_IN_PROGRESS and saved_utc_date != target_date:
		save_manager.call("clear_save", GameSessionScript.MODE_DAILY)
		print_debug("DailyManager: Purged stale IN_PROGRESS daily save from '%s' (current UTC date: '%s')." % [saved_utc_date, target_date])
		return true

	return false


func _normalize_record(raw: Dictionary) -> Dictionary:
	var best_info: Dictionary = _extract_best_word(raw)
	return {
		"score": maxi(0, _coerce_int(raw.get("score", 0), 0)),
		"words_built": maxi(0, _coerce_int(raw.get("words_built", 0), 0)),
		"best_word": best_info["best_word"] as String,
		"best_word_score": int(best_info["best_word_score"]),
		"full_bag_cleared": bool(raw.get("full_bag_cleared", false)),
		"elapsed_seconds": maxi(0, _coerce_int(raw.get("elapsed_seconds", 0), 0)),
	}


func _extract_best_word(summary: Dictionary) -> Dictionary:
	var best_word: String = ""
	var best_word_score: int = 0

	var raw_best: Variant = summary.get("best_word", "")
	if raw_best is Dictionary:
		var best_dict: Dictionary = raw_best as Dictionary
		best_word = str(best_dict.get("word", "")).strip_edges().to_upper()
		best_word_score = maxi(0, _coerce_int(best_dict.get("score", 0), 0))
	elif typeof(raw_best) == TYPE_STRING:
		best_word = (raw_best as String).strip_edges().to_upper()
		best_word_score = maxi(0, _coerce_int(summary.get("best_word_score", 0), 0))

	if best_word.is_empty():
		best_word_score = 0

	return {
		"best_word": best_word,
		"best_word_score": best_word_score,
	}


func _write_json_atomically(target_path: String, data: Dictionary) -> bool:
	var base_dir: String = target_path.get_base_dir()
	if not base_dir.is_empty() and base_dir != "user://":
		var mkdir_err: Error = DirAccess.make_dir_recursive_absolute(base_dir)
		if mkdir_err != OK:
			push_error("DailyManager: Failed to create directory '%s' (error %d)." % [base_dir, mkdir_err])
			return false

	var json_text: String = JSON.stringify(data)
	if json_text.is_empty():
		push_error("DailyManager: JSON.stringify() produced empty output for '%s'." % target_path)
		return false

	var tmp_path: String = target_path + TEMP_SUFFIX
	var write_file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if write_file == null:
		push_error("DailyManager: Failed to open temp ledger '%s' (error %d)." % [tmp_path, FileAccess.get_open_error()])
		return false

	write_file.store_string(json_text)
	var write_err: Error = write_file.get_error()
	write_file.flush()
	write_file.close()
	if write_err != OK:
		push_error("DailyManager: Failed writing temp ledger '%s' (error %d)." % [tmp_path, write_err])
		_remove_file_if_exists(tmp_path)
		return false

	if not _verify_temp_file(tmp_path):
		_remove_file_if_exists(tmp_path)
		return false

	if not _replace_target_atomically(tmp_path, target_path):
		return false

	return true


func _verify_temp_file(tmp_path: String) -> bool:
	if not FileAccess.file_exists(tmp_path):
		push_error("DailyManager: Temp ledger '%s' does not exist after write." % tmp_path)
		return false

	var verify_file: FileAccess = FileAccess.open(tmp_path, FileAccess.READ)
	if verify_file == null:
		push_error("DailyManager: Could not reopen temp ledger '%s' for verification (error %d)." % [tmp_path, FileAccess.get_open_error()])
		return false

	var byte_length: int = verify_file.get_length()
	verify_file.close()
	if byte_length <= 0:
		push_error("DailyManager: Temp ledger '%s' is empty; aborting overwrite." % tmp_path)
		return false

	return true


func _replace_target_atomically(tmp_path: String, target_path: String) -> bool:
	# Windows rename fails when the destination exists, so unlink only after the
	# closed temp file is verified non-empty. POSIX rename replaces atomically.
	if OS.get_name() == "Windows" and FileAccess.file_exists(target_path):
		var remove_err: Error = DirAccess.remove_absolute(target_path)
		if remove_err != OK:
			push_error("DailyManager: Failed to remove existing ledger '%s' (error %d)." % [target_path, remove_err])
			_remove_file_if_exists(tmp_path)
			return false

	var rename_err: Error = DirAccess.rename_absolute(tmp_path, target_path)
	if rename_err != OK:
		push_error("DailyManager: Failed to rename temp ledger '%s' to '%s' (error %d)." % [tmp_path, target_path, rename_err])
		return false

	return true


func _remove_file_if_exists(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var err: Error = DirAccess.remove_absolute(path)
	if err != OK:
		push_warning("DailyManager: Failed to remove file '%s' (error %d)." % [path, err])


func _resolve_save_manager() -> Node:
	if (
		_save_manager != null
		and is_instance_valid(_save_manager)
		and _save_manager.has_method("has_save")
		and _save_manager.has_method("load_session")
		and _save_manager.has_method("clear_save")
	):
		return _save_manager
	return _lookup_autoload("SaveManager", "load_session")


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


static func _is_leap_year(year: int) -> bool:
	return (year % 4 == 0 and year % 100 != 0) or (year % 400 == 0)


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


static func _fnv1a_positive_64(text: String) -> int:
	var bytes: PackedByteArray = text.to_utf8_buffer()
	# Signed-safe offset basis and prime representation for FNV-1a 64-bit fallback.
	var hash_value: int = -3750763034362895579
	for byte_val: int in bytes:
		hash_value = hash_value ^ byte_val
		hash_value = hash_value * 1099511628211
	var positive_hash: int = hash_value & 0x7FFFFFFFFFFFFFFF
	if positive_hash == 0:
		positive_hash = 1
	return positive_hash
