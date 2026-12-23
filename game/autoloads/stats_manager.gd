class_name StatsManagerAutoLoad
extends Node

## Segregated lifetime statistics AutoLoad for Daily Bag and Free Play.
##
## Registered as the `StatsManager` singleton in `project.godot`. Uses the distinct
## `class_name StatsManagerAutoLoad` so headless unit tests can instantiate it
## directly without colliding with the autoload singleton identifier. Persists
## separate `"daily"` and `"free_play"` buckets plus a UTC date duplicate-recording
## guard atomically to `user://stats.json`, enforcing strict `int(...)` coercion so
## JSON floats (such as `12.0`) never enter runtime state or UI labels.

const DEFAULT_STATS_PATH: String = "user://stats.json"
const TEMP_SUFFIX: String = ".tmp"
const MODE_DAILY: String = "daily"
const MODE_FREE_PLAY: String = "free_play"
const RECORDED_DAILY_DATES_KEY: String = "recorded_daily_dates"

signal stats_updated(mode: String, mode_stats: Dictionary)

var _stats_path: String = DEFAULT_STATS_PATH
var _stats: Dictionary = {}
var _recorded_daily_dates: Array[String] = []


func _init() -> void:
	_reset_in_memory()


func _ready() -> void:
	load_stats()


## Overrides the JSON statistics path and reloads stats from the new path.
func set_stats_path(path: String) -> void:
	var normalized: String = path.strip_edges()
	if normalized.is_empty():
		push_warning("StatsManager: Ignoring empty stats path.")
		return
	_stats_path = normalized
	load_stats()


func get_stats_path() -> String:
	return _stats_path


## Loads segregated stats buckets and recorded UTC dates from `_stats_path`.
## Enforces explicit `int(...)` conversion for every numeric field. Returns true when
## an existing stats file loads cleanly; resets to defaults and returns false when
## missing (quietly) or corrupted (with `push_warning`).
func load_stats() -> bool:
	_reset_in_memory()

	if not FileAccess.file_exists(_stats_path):
		return false

	var file: FileAccess = FileAccess.open(_stats_path, FileAccess.READ)
	if file == null:
		push_warning("StatsManager: Failed to open stats file '%s' (error %d)." % [_stats_path, FileAccess.get_open_error()])
		return false

	var raw_text: String = file.get_as_text()
	file.close()

	if raw_text.strip_edges().is_empty():
		push_warning("StatsManager: Stats file '%s' is empty; resetting in-memory stats." % _stats_path)
		return false

	var json: JSON = JSON.new()
	var parse_err: Error = json.parse(raw_text)
	if parse_err != OK:
		push_warning("StatsManager: Corrupted JSON in '%s' at line %d: %s." % [_stats_path, json.get_error_line(), json.get_error_message()])
		return false

	if not (json.data is Dictionary):
		push_warning("StatsManager: Stats file '%s' root JSON value is not a Dictionary." % _stats_path)
		return false

	var root_data: Dictionary = json.data as Dictionary
	if root_data.has(MODE_DAILY) and root_data[MODE_DAILY] is Dictionary:
		_stats[MODE_DAILY] = _normalize_mode_bucket(root_data[MODE_DAILY] as Dictionary)
	if root_data.has(MODE_FREE_PLAY) and root_data[MODE_FREE_PLAY] is Dictionary:
		_stats[MODE_FREE_PLAY] = _normalize_mode_bucket(root_data[MODE_FREE_PLAY] as Dictionary)

	var loaded_dates: Array[String] = []
	if root_data.has(RECORDED_DAILY_DATES_KEY) and root_data[RECORDED_DAILY_DATES_KEY] is Array:
		var raw_dates: Array = root_data[RECORDED_DAILY_DATES_KEY] as Array
		for item: Variant in raw_dates:
			if typeof(item) == TYPE_STRING:
				var date_str: String = (item as String).strip_edges()
				if not date_str.is_empty() and not loaded_dates.has(date_str):
					loaded_dates.append(date_str)
	_recorded_daily_dates = loaded_dates

	return true


## Records a completed run summary under `"daily"` or `"free_play"` and writes atomically.
## Prevents duplicate recording for the same Daily Bag UTC date across summary reviews
## and restarts. Supports both nested `GameSession.build_run_summary()` `best_word`
## dictionaries and flat `best_word` / `best_word_score` dictionaries.
func record_run(mode: String, summary: Dictionary, utc_date: String = "") -> bool:
	if not _is_valid_mode(mode):
		push_warning("StatsManager: record_run() rejected invalid mode '%s'." % mode)
		return false

	var effective_date: String = ""
	if mode == MODE_DAILY:
		effective_date = utc_date.strip_edges()
		if effective_date.is_empty():
			effective_date = str(summary.get("utc_date", "")).strip_edges()
		if not effective_date.is_empty() and has_recorded_daily(effective_date):
			print_debug("StatsManager: Skipping duplicate Daily Bag stats recording for UTC date '%s'." % effective_date)
			return false

	var candidate_stats: Dictionary = {
		MODE_DAILY: (_stats[MODE_DAILY] as Dictionary).duplicate(true),
		MODE_FREE_PLAY: (_stats[MODE_FREE_PLAY] as Dictionary).duplicate(true),
	}
	var candidate_dates: Array[String] = _recorded_daily_dates.duplicate()

	var bucket: Dictionary = candidate_stats[mode] as Dictionary
	var games_played: int = int(bucket["games_played"]) + 1
	var run_score: int = maxi(0, _coerce_int(summary.get("score", 0), 0))
	var total_score: int = int(bucket["total_score"]) + run_score
	var best_score: int = maxi(int(bucket["best_score"]), run_score)
	var average_score: int = int(round(float(total_score) / float(games_played)))
	var words_built: int = maxi(0, _coerce_int(summary.get("words_built", 0), 0))
	var total_words_built: int = int(bucket["total_words_built"]) + words_built
	var best_word: String = bucket["best_word"] as String
	var best_word_score: int = int(bucket["best_word_score"])
	var full_bag_clears: int = int(bucket["full_bag_clears"])

	var extracted_best: Dictionary = _extract_best_word(summary)
	var candidate_word: String = extracted_best["best_word"] as String
	var candidate_word_score: int = int(extracted_best["best_word_score"])
	if not candidate_word.is_empty() and candidate_word_score > best_word_score:
		best_word = candidate_word
		best_word_score = candidate_word_score

	if bool(summary.get("full_bag_cleared", false)):
		full_bag_clears += 1

	bucket["games_played"] = games_played
	bucket["total_score"] = total_score
	bucket["best_score"] = best_score
	bucket["average_score"] = average_score
	bucket["best_word"] = best_word
	bucket["best_word_score"] = best_word_score
	bucket["total_words_built"] = total_words_built
	bucket["full_bag_clears"] = full_bag_clears

	if mode == MODE_DAILY and not effective_date.is_empty():
		candidate_dates.append(effective_date)

	var payload: Dictionary = {
		MODE_DAILY: candidate_stats[MODE_DAILY],
		MODE_FREE_PLAY: candidate_stats[MODE_FREE_PLAY],
		RECORDED_DAILY_DATES_KEY: candidate_dates,
	}

	if not _write_json_atomically(_stats_path, payload):
		return false

	_stats = candidate_stats
	_recorded_daily_dates = candidate_dates
	print_debug("StatsManager: Recorded %s run (games=%d, score=%d, avg=%d, full_clears=%d)." % [
		mode,
		games_played,
		run_score,
		average_score,
		full_bag_clears,
	])
	stats_updated.emit(mode, get_mode_stats(mode))
	return true


## Returns a deep copy of the stats bucket for `"daily"` or `"free_play"`, or `{}` if invalid.
func get_mode_stats(mode: String) -> Dictionary:
	if not _is_valid_mode(mode):
		push_warning("StatsManager: get_mode_stats() rejected invalid mode '%s'." % mode)
		return {}
	return (_stats[mode] as Dictionary).duplicate(true)


## Returns a deep copy of both mode stats buckets plus recorded Daily Bag UTC dates.
func get_all_stats() -> Dictionary:
	return {
		MODE_DAILY: get_mode_stats(MODE_DAILY),
		MODE_FREE_PLAY: get_mode_stats(MODE_FREE_PLAY),
		RECORDED_DAILY_DATES_KEY: _recorded_daily_dates.duplicate(),
	}


## Returns true if a Daily Bag run for `date_str` has already been recorded into stats.
func has_recorded_daily(date_str: String) -> bool:
	var target: String = date_str.strip_edges()
	if target.is_empty():
		return false
	return _recorded_daily_dates.has(target)


## Returns a copy of UTC dates already recorded into Daily Bag stats.
func get_recorded_daily_dates() -> Array[String]:
	var copy: Array[String] = _recorded_daily_dates.duplicate()
	return copy


func _reset_in_memory() -> void:
	_stats = {
		MODE_DAILY: _make_empty_bucket(),
		MODE_FREE_PLAY: _make_empty_bucket(),
	}
	_recorded_daily_dates = []


static func _make_empty_bucket() -> Dictionary:
	return {
		"games_played": 0,
		"total_score": 0,
		"best_score": 0,
		"average_score": 0,
		"best_word": "",
		"best_word_score": 0,
		"total_words_built": 0,
		"full_bag_clears": 0,
	}


static func _is_valid_mode(mode: String) -> bool:
	return mode == MODE_DAILY or mode == MODE_FREE_PLAY


static func _normalize_mode_bucket(raw: Dictionary) -> Dictionary:
	var games_played: int = maxi(0, _coerce_int(raw.get("games_played", 0), 0))
	var total_score: int = maxi(0, _coerce_int(raw.get("total_score", 0), 0))
	var best_score: int = maxi(0, _coerce_int(raw.get("best_score", 0), 0))
	var average_score: int = 0
	if games_played > 0:
		if raw.has("average_score"):
			average_score = maxi(0, _coerce_int(raw.get("average_score", 0), 0))
		else:
			average_score = int(round(float(total_score) / float(games_played)))

	var best_word: String = str(raw.get("best_word", "")).strip_edges().to_upper()
	var best_word_score: int = maxi(0, _coerce_int(raw.get("best_word_score", 0), 0))
	if best_word.is_empty():
		best_word_score = 0

	var total_words_built: int = maxi(0, _coerce_int(raw.get("total_words_built", 0), 0))
	var full_bag_clears: int = maxi(0, _coerce_int(raw.get("full_bag_clears", 0), 0))

	return {
		"games_played": games_played,
		"total_score": total_score,
		"best_score": best_score,
		"average_score": average_score,
		"best_word": best_word,
		"best_word_score": best_word_score,
		"total_words_built": total_words_built,
		"full_bag_clears": full_bag_clears,
	}


static func _extract_best_word(summary: Dictionary) -> Dictionary:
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
			push_error("StatsManager: Failed to create directory '%s' (error %d)." % [base_dir, mkdir_err])
			return false

	var json_text: String = JSON.stringify(data)
	if json_text.is_empty():
		push_error("StatsManager: JSON.stringify() produced empty output for '%s'." % target_path)
		return false

	var tmp_path: String = target_path + TEMP_SUFFIX
	var write_file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if write_file == null:
		push_error("StatsManager: Failed to open temp stats '%s' (error %d)." % [tmp_path, FileAccess.get_open_error()])
		return false

	write_file.store_string(json_text)
	var write_err: Error = write_file.get_error()
	write_file.flush()
	write_file.close()
	if write_err != OK:
		push_error("StatsManager: Failed writing temp stats '%s' (error %d)." % [tmp_path, write_err])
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
		push_error("StatsManager: Temp stats '%s' does not exist after write." % tmp_path)
		return false

	var verify_file: FileAccess = FileAccess.open(tmp_path, FileAccess.READ)
	if verify_file == null:
		push_error("StatsManager: Could not reopen temp stats '%s' for verification (error %d)." % [tmp_path, FileAccess.get_open_error()])
		return false

	var byte_length: int = verify_file.get_length()
	verify_file.close()
	if byte_length <= 0:
		push_error("StatsManager: Temp stats '%s' is empty; aborting overwrite." % tmp_path)
		return false

	return true


func _replace_target_atomically(tmp_path: String, target_path: String) -> bool:
	# Windows rename fails when the destination exists, so unlink only after the
	# closed temp file is verified non-empty. POSIX rename replaces atomically.
	if OS.get_name() == "Windows" and FileAccess.file_exists(target_path):
		var remove_err: Error = DirAccess.remove_absolute(target_path)
		if remove_err != OK:
			push_error("StatsManager: Failed to remove existing stats '%s' (error %d)." % [target_path, remove_err])
			_remove_file_if_exists(tmp_path)
			return false

	var rename_err: Error = DirAccess.rename_absolute(tmp_path, target_path)
	if rename_err != OK:
		push_error("StatsManager: Failed to rename temp stats '%s' to '%s' (error %d)." % [tmp_path, target_path, rename_err])
		return false

	return true


func _remove_file_if_exists(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var err: Error = DirAccess.remove_absolute(path)
	if err != OK:
		push_warning("StatsManager: Failed to remove file '%s' (error %d)." % [path, err])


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
