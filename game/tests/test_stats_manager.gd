extends "res://tests/test_base.gd"

## Unit tests for StatsManagerAutoLoad segregated mode persistence, integer
## rounding and JSON float coercion, duplicate Daily Bag recording guards,
## atomic writes, and corruption recovery.

const StatsManagerScript: GDScript = preload("res://autoloads/stats_manager.gd")

const TEST_DIR: String = "user://test_stats_issue4"
const TEST_STATS_PATH: String = "user://test_stats_issue4/stats.json"

var _stats_manager: StatsManagerAutoLoad = null


func before_each() -> void:
	_clean_test_dir()
	_stats_manager = StatsManagerScript.new() as StatsManagerAutoLoad
	_stats_manager.set_stats_path(TEST_STATS_PATH)


func after_each() -> void:
	if _stats_manager != null:
		if _stats_manager.get_parent() != null:
			_stats_manager.get_parent().remove_child(_stats_manager)
		_stats_manager.free()
		_stats_manager = null
	_clean_test_dir()


func cleanup() -> void:
	_clean_test_dir()


func _clean_test_dir() -> void:
	var dir: DirAccess = DirAccess.open(TEST_DIR)
	if dir != null:
		dir.list_dir_begin()
		var entry: String = dir.get_next()
		while entry != "":
			if not dir.current_is_dir():
				DirAccess.remove_absolute(TEST_DIR.path_join(entry))
			entry = dir.get_next()
		dir.list_dir_end()
		DirAccess.remove_absolute(TEST_DIR)


func _list_tmp_files() -> Array[String]:
	var found: Array[String] = []
	var dir: DirAccess = DirAccess.open(TEST_DIR)
	if dir == null:
		return found
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.ends_with(".tmp"):
			found.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	return found


func _write_raw_file(path: String, content: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "Raw test fixture file should open for writing: %s" % path)
	if file != null:
		file.store_string(content)
		file.flush()
		file.close()


func test_autoload_registration_and_file_existence() -> void:
	assert_file_exists("res://autoloads/stats_manager.gd", "StatsManager autoload script must exist.")

	var project_file: FileAccess = FileAccess.open("res://project.godot", FileAccess.READ)
	assert_not_null(project_file, "project.godot should be readable.")
	if project_file != null:
		var project_text: String = project_file.get_as_text()
		project_file.close()
		assert_contains(
			project_text,
			"StatsManager=\"*res://autoloads/stats_manager.gd\"",
			"project.godot must register StatsManager autoload."
		)


func test_default_empty_buckets_and_invalid_mode_guards() -> void:
	for mode: String in ["daily", "free_play"]:
		var bucket: Dictionary = _stats_manager.get_mode_stats(mode)
		assert_eq(bucket["games_played"], 0, "%s games_played default mismatch." % mode)
		assert_eq(bucket["total_score"], 0, "%s total_score default mismatch." % mode)
		assert_eq(bucket["best_score"], 0, "%s best_score default mismatch." % mode)
		assert_eq(bucket["average_score"], 0, "%s average_score default must be 0." % mode)
		assert_eq(bucket["best_word"], "", "%s best_word default must be empty string." % mode)
		assert_eq(bucket["best_word_score"], 0, "%s best_word_score default mismatch." % mode)
		assert_eq(bucket["total_words_built"], 0, "%s total_words_built default mismatch." % mode)
		assert_eq(bucket["full_bag_clears"], 0, "%s full_bag_clears default mismatch." % mode)
		for key: String in ["games_played", "total_score", "best_score", "average_score", "best_word_score", "total_words_built", "full_bag_clears"]:
			assert_eq(typeof(bucket[key]), TYPE_INT, "%s.%s must be TYPE_INT." % [mode, key])

	assert_eq(_stats_manager.get_mode_stats("invalid"), {}, "Invalid mode stats lookup must return empty Dictionary.")
	assert_false(_stats_manager.record_run("invalid", {"score": 100}), "Invalid mode record_run() must return false.")


func test_segregated_daily_and_free_play_recording() -> void:
	var updated_modes: Array[String] = []
	_stats_manager.stats_updated.connect(func(mode: String, _bucket: Dictionary) -> void:
		updated_modes.append(mode)
	)

	# Daily runs: 100, 100, 1 -> total 201 / 3 = 67; also test nested best_word dictionary format.
	assert_true(_stats_manager.record_run("daily", {
		"score": 50,
		"words_built": 4,
		"best_word": {"word": "apple", "score": 18, "bonus_slot": 1},
		"full_bag_cleared": false,
	}, "2026-12-21"), "First daily run should record.")

	assert_true(_stats_manager.record_run("daily", {
		"score": 50,
		"words_built": 5,
		"best_word": {"word": "zebra", "score": 30, "bonus_slot": 0},
		"full_bag_cleared": false,
	}, "2026-12-22"), "Second daily run should record.")

	# Tie on best_word_score (30) should preserve earlier "ZEBRA".
	assert_true(_stats_manager.record_run("daily", {
		"score": 101,
		"words_built": 20,
		"best_word": "quart",
		"best_word_score": 30,
		"full_bag_cleared": true,
	}, "2026-12-23"), "Third daily run should record.")

	# Free Play runs: 40, 61 -> total 101 / 2 = 50.5 -> rounds to 51.
	assert_true(_stats_manager.record_run("free_play", {
		"score": 40,
		"words_built": 3,
		"best_word": "trees",
		"best_word_score": 16,
		"full_bag_cleared": false,
	}), "First Free Play run should record.")

	assert_true(_stats_manager.record_run("free_play", {
		"score": 61,
		"words_built": 6,
		"best_word": {"word": "joker", "score": 25, "bonus_slot": 2},
		"full_bag_cleared": false,
	}), "Second Free Play run should record.")

	assert_eq(updated_modes.size(), 5, "stats_updated must emit once per recorded run.")
	assert_eq(_list_tmp_files().size(), 0, "No .tmp files should remain after atomic stats writes.")

	var daily: Dictionary = _stats_manager.get_mode_stats("daily")
	assert_eq(daily["games_played"], 3, "Daily games_played mismatch.")
	assert_eq(daily["total_score"], 201, "Daily total_score mismatch.")
	assert_eq(daily["best_score"], 101, "Daily best_score mismatch.")
	assert_eq(daily["average_score"], 67, "Daily average_score (201/3) mismatch.")
	assert_eq(daily["best_word"], "ZEBRA", "Daily best_word should keep first tie holder.")
	assert_eq(daily["best_word_score"], 30, "Daily best_word_score mismatch.")
	assert_eq(daily["total_words_built"], 29, "Daily total_words_built mismatch.")
	assert_eq(daily["full_bag_clears"], 1, "Daily full_bag_clears mismatch.")

	var free_play: Dictionary = _stats_manager.get_mode_stats("free_play")
	assert_eq(free_play["games_played"], 2, "Free Play games_played mismatch.")
	assert_eq(free_play["total_score"], 101, "Free Play total_score mismatch.")
	assert_eq(free_play["best_score"], 61, "Free Play best_score mismatch.")
	assert_eq(free_play["average_score"], 51, "Free Play average_score (round(101/2)) must be 51.")
	assert_eq(free_play["best_word"], "JOKER", "Free Play best_word mismatch.")
	assert_eq(free_play["best_word_score"], 25, "Free Play best_word_score mismatch.")
	assert_eq(free_play["total_words_built"], 9, "Free Play total_words_built mismatch.")
	assert_eq(free_play["full_bag_clears"], 0, "Free Play full_bag_clears must remain isolated from Daily.")

	# Verify rounding down on 100 / 3 = 33.33 -> 33.
	assert_true(_stats_manager.record_run("free_play", {"score": -1, "words_built": 0}), "Zero-clamped Free Play run should record.")
	# Total is 101 + 0 = 101 over 3 games -> 33.66 -> 34; verify with fresh instance for 100/3 = 33.
	var round_down_stats: StatsManagerAutoLoad = StatsManagerScript.new() as StatsManagerAutoLoad
	round_down_stats.set_stats_path(TEST_DIR.path_join("stats_round.json"))
	assert_true(round_down_stats.record_run("free_play", {"score": 33, "words_built": 2}), "Round test 1.")
	assert_true(round_down_stats.record_run("free_play", {"score": 33, "words_built": 2}), "Round test 2.")
	assert_true(round_down_stats.record_run("free_play", {"score": 34, "words_built": 2}), "Round test 3.")
	assert_eq(round_down_stats.get_mode_stats("free_play")["average_score"], 33, "round(100/3) must be 33.")
	round_down_stats.free()


func test_duplicate_daily_stats_guard_and_persistence() -> void:
	assert_true(_stats_manager.record_run("daily", {
		"utc_date": "2026-12-23",
		"score": 120,
		"words_built": 10,
		"best_word": "crane",
		"best_word_score": 19,
		"full_bag_cleared": false,
	}), "Initial Daily Bag recording should succeed.")
	assert_true(_stats_manager.has_recorded_daily("2026-12-23"), "UTC date must be recorded.")

	# Re-recording with explicit date arg or summary['utc_date'] must be blocked.
	assert_false(_stats_manager.record_run("daily", {
		"score": 120,
		"words_built": 10,
		"best_word": "crane",
		"best_word_score": 19,
	}, "2026-12-23"), "Duplicate Daily Bag recording via arg must be blocked.")
	assert_false(_stats_manager.record_run("daily", {
		"utc_date": "2026-12-23",
		"score": 250,
		"words_built": 20,
		"full_bag_cleared": true,
	}), "Duplicate Daily Bag recording via summary utc_date must be blocked.")

	# Reload into fresh instance and confirm duplicate guard survives restart.
	var reloaded: StatsManagerAutoLoad = StatsManagerScript.new() as StatsManagerAutoLoad
	reloaded.set_stats_path(TEST_STATS_PATH)
	assert_true(reloaded.has_recorded_daily("2026-12-23"), "Recorded UTC date must survive reload.")
	assert_false(reloaded.record_run("daily", {"score": 120, "words_built": 10}, "2026-12-23"), "Duplicate must stay blocked after reload.")
	assert_eq(reloaded.get_mode_stats("daily")["games_played"], 1, "Daily games_played must stay 1.")
	assert_eq(reloaded.get_mode_stats("daily")["total_score"], 120, "Daily total_score must stay 120.")

	# Next UTC date is allowed.
	assert_true(reloaded.record_run("daily", {"score": 140, "words_built": 11}, "2026-12-24"), "Next UTC date must be allowed.")
	assert_eq(reloaded.get_mode_stats("daily")["games_played"], 2, "Daily games_played should increment to 2.")
	assert_eq(reloaded.get_recorded_daily_dates().size(), 2, "Two distinct UTC dates should be recorded.")

	# Free Play allows unlimited runs on the same day.
	assert_true(reloaded.record_run("free_play", {"score": 50, "words_built": 4}, "2026-12-23"), "Free Play run 1 should record.")
	assert_true(reloaded.record_run("free_play", {"score": 60, "words_built": 5}, "2026-12-23"), "Free Play run 2 on same date should record.")
	assert_eq(reloaded.get_mode_stats("free_play")["games_played"], 2, "Free Play must not apply daily lockout.")
	reloaded.free()


func test_strict_integer_coercion_after_float_json_reload() -> void:
	var float_json: String = JSON.stringify({
		"daily": {
			"games_played": 2.0,
			"total_score": 250.0,
			"best_score": 140.0,
			"average_score": 125.0,
			"best_word": "sleep",
			"best_word_score": 12.0,
			"total_words_built": 18.0,
			"full_bag_clears": 1.0,
		},
		"free_play": {
			"games_played": 0.0,
			"total_score": 0.0,
			"best_score": 0.0,
			"average_score": 12.0,
			"best_word": "",
			"best_word_score": 99.0,
			"total_words_built": 0.0,
			"full_bag_clears": 0.0,
		},
		"recorded_daily_dates": ["2026-12-23"],
	})
	_write_raw_file(TEST_STATS_PATH, float_json)

	assert_true(_stats_manager.load_stats(), "Float-formatted stats.json must load cleanly.")
	var daily: Dictionary = _stats_manager.get_mode_stats("daily")
	var numeric_keys: Array[String] = [
		"games_played",
		"total_score",
		"best_score",
		"average_score",
		"best_word_score",
		"total_words_built",
		"full_bag_clears",
	]
	for key: String in numeric_keys:
		assert_eq(typeof(daily[key]), TYPE_INT, "daily.%s must be TYPE_INT." % key)
		assert_false(str(daily[key]).contains("."), "daily.%s string '%s' must not contain decimals." % [key, str(daily[key])])
	assert_eq(str(daily["best_word_score"]), "12", "12.0 must coerce to '12'.")
	assert_eq(daily["best_word"], "SLEEP", "best_word must normalize to uppercase.")

	var free_play: Dictionary = _stats_manager.get_mode_stats("free_play")
	assert_eq(free_play["average_score"], 0, "average_score must force 0 when games_played == 0.")
	assert_eq(free_play["best_word_score"], 0, "best_word_score must force 0 when best_word is empty.")

	# Missing average_score falls back to rounded total_score / games_played.
	_write_raw_file(TEST_STATS_PATH, JSON.stringify({
		"daily": {
			"games_played": 3.0,
			"total_score": 200.0,
		}
	}))
	assert_true(_stats_manager.load_stats(), "Partial stats JSON should load cleanly.")
	assert_eq(_stats_manager.get_mode_stats("daily")["average_score"], 67, "Missing average_score must compute rounded integer 67.")
	assert_eq(typeof(_stats_manager.get_mode_stats("daily")["average_score"]), TYPE_INT, "Computed average_score must be TYPE_INT.")
	assert_eq(_stats_manager.get_recorded_daily_dates().size(), 0, "Missing recorded_daily_dates must default to empty array.")


func test_corruption_recovery_and_defensive_copies() -> void:
	assert_true(_stats_manager.record_run("free_play", {"score": 88, "words_built": 7}), "Baseline save should succeed.")
	var copy: Dictionary = _stats_manager.get_mode_stats("free_play")
	copy["games_played"] = 999
	assert_eq(_stats_manager.get_mode_stats("free_play")["games_played"], 1, "Mutating get_mode_stats() copy must not alter internal state.")

	var all_copy: Dictionary = _stats_manager.get_all_stats()
	(all_copy["free_play"] as Dictionary)["best_score"] = 999
	assert_eq(_stats_manager.get_mode_stats("free_play")["best_score"], 88, "Mutating get_all_stats() copy must not alter internal state.")

	_stats_manager.set_stats_path("   ")
	assert_eq(_stats_manager.get_stats_path(), TEST_STATS_PATH, "Empty stats path must be ignored.")

	_write_raw_file(TEST_STATS_PATH, "{corrupt json")
	assert_false(_stats_manager.load_stats(), "Corrupted JSON must fail load_stats().")
	assert_eq(_stats_manager.get_mode_stats("free_play")["games_played"], 0, "Corrupted load must reset stats cleanly.")

	_write_raw_file(TEST_STATS_PATH, "  \n ")
	assert_false(_stats_manager.load_stats(), "Whitespace-only JSON must fail load_stats().")

	_write_raw_file(TEST_STATS_PATH, "[\"not\", \"a\", \"dict\"]")
	assert_false(_stats_manager.load_stats(), "Non-Dictionary JSON root must fail load_stats().")
