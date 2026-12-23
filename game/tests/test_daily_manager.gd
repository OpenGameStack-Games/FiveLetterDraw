extends "res://tests/test_base.gd"

## Unit tests for DailyManagerAutoLoad UTC date seeding, midnight countdowns,
## atomic completion ledger persistence, strict integer coercion, and stale
## Daily Bag save rollover cleanup.

const DailyManagerScript: GDScript = preload("res://autoloads/daily_manager.gd")
const SaveManagerScript: GDScript = preload("res://autoloads/save_manager.gd")
const GameSessionScript: GDScript = preload("res://scripts/game_session.gd")
const LetterBagScript: GDScript = preload("res://scripts/letter_bag.gd")

const TEST_DIR: String = "user://test_daily_issue4"
const TEST_LEDGER_PATH: String = "user://test_daily_issue4/daily_records.json"
const TEST_SAVE_DIR: String = "user://test_daily_issue4/saves"


class AcceptAllWordBank extends Node:
	func is_valid_word(word: String) -> bool:
		return word.strip_edges().length() == 5


var _daily_manager: DailyManagerAutoLoad = null
var _save_manager: SaveManagerAutoLoad = null
var _word_bank: AcceptAllWordBank = null


func before_each() -> void:
	_clean_test_dir()
	_word_bank = AcceptAllWordBank.new()
	_save_manager = SaveManagerScript.new() as SaveManagerAutoLoad
	_save_manager.set_save_dir(TEST_SAVE_DIR)
	_daily_manager = DailyManagerScript.new() as DailyManagerAutoLoad
	_daily_manager.set_ledger_path(TEST_LEDGER_PATH)


func after_each() -> void:
	if _daily_manager != null:
		_daily_manager.set_save_manager(null)
		if _daily_manager.get_parent() != null:
			_daily_manager.get_parent().remove_child(_daily_manager)
		_daily_manager.free()
		_daily_manager = null

	if _save_manager != null:
		if _save_manager.get_parent() != null:
			_save_manager.get_parent().remove_child(_save_manager)
		_save_manager.free()
		_save_manager = null

	if _word_bank != null:
		if _word_bank.get_parent() != null:
			_word_bank.get_parent().remove_child(_word_bank)
		_word_bank.free()
		_word_bank = null

	_clean_test_dir()


func cleanup() -> void:
	_clean_test_dir()


func _clean_dir_recursive(dir_path: String) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		var full_path: String = dir_path.path_join(entry)
		if dir.current_is_dir():
			_clean_dir_recursive(full_path)
		else:
			DirAccess.remove_absolute(full_path)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(dir_path)


func _clean_test_dir() -> void:
	_clean_dir_recursive(TEST_DIR)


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
	assert_file_exists("res://autoloads/daily_manager.gd", "DailyManager autoload script must exist.")

	var project_file: FileAccess = FileAccess.open("res://project.godot", FileAccess.READ)
	assert_not_null(project_file, "project.godot should be readable.")
	if project_file != null:
		var project_text: String = project_file.get_as_text()
		project_file.close()
		assert_contains(
			project_text,
			"DailyManager=\"*res://autoloads/daily_manager.gd\"",
			"project.godot must register DailyManager autoload."
		)


func test_utc_date_string_and_date_validation() -> void:
	var today: String = _daily_manager.get_current_utc_date_string()
	assert_eq(today.length(), 10, "UTC date string must be 10 characters (YYYY-MM-DD).")
	assert_true(DailyManagerScript.is_valid_utc_date_string(today), "Current UTC date '%s' must be valid." % today)

	assert_true(DailyManagerScript.is_valid_utc_date_string("2024-02-29"), "Leap year 2024-02-29 must be valid.")
	assert_true(DailyManagerScript.is_valid_utc_date_string("2000-02-29"), "Century leap year 2000-02-29 must be valid.")
	assert_false(DailyManagerScript.is_valid_utc_date_string("2025-02-29"), "Non-leap year 2025-02-29 must be invalid.")
	assert_false(DailyManagerScript.is_valid_utc_date_string("1900-02-29"), "Non-leap century 1900-02-29 must be invalid.")
	assert_false(DailyManagerScript.is_valid_utc_date_string("2026-13-01"), "Month 13 must be invalid.")
	assert_false(DailyManagerScript.is_valid_utc_date_string("2026-04-31"), "April 31 must be invalid.")
	assert_false(DailyManagerScript.is_valid_utc_date_string("2026-1-1"), "Non-zero-padded date must be invalid.")
	assert_false(DailyManagerScript.is_valid_utc_date_string("not-a-date"), "Malformed date must be invalid.")


func test_get_date_seed_determinism_and_letter_bag_parity() -> void:
	var seed_a1: int = _daily_manager.get_date_seed("2026-12-23")
	var seed_a2: int = _daily_manager.get_date_seed("2026-12-23")
	var seed_b: int = _daily_manager.get_date_seed("2026-12-24")
	var seed_default: int = _daily_manager.get_date_seed()
	var seed_today: int = _daily_manager.get_date_seed(_daily_manager.get_current_utc_date_string())

	assert_gt(float(seed_a1), 0.0, "Date seed must be strictly positive.")
	assert_eq(seed_a1, seed_a2, "Same UTC date must always derive identical seed.")
	assert_ne(seed_a1, seed_b, "Distinct UTC dates must derive distinct seeds.")
	assert_eq(seed_default, seed_today, "Empty date_str must default to current UTC date.")

	var bag_1: LetterBag = LetterBagScript.new() as LetterBag
	var bag_2: LetterBag = LetterBagScript.new() as LetterBag
	var bag_other: LetterBag = LetterBagScript.new() as LetterBag
	bag_1.setup(seed_a1)
	bag_2.setup(seed_a2)
	bag_other.setup(seed_b)

	assert_eq(bag_1.peek_remaining(), bag_2.peek_remaining(), "Identical date seeds must produce identical 100-tile sequences.")
	assert_ne(bag_1.peek_remaining(), bag_other.peek_remaining(), "Different date seeds must produce different 100-tile sequences.")


func test_utc_midnight_countdown_bounds_and_format() -> void:
	var secs: int = _daily_manager.get_seconds_until_next_utc_midnight()
	assert_gte(float(secs), 1.0, "Seconds until next UTC midnight must be >= 1.")
	assert_lte(float(secs), 86400.0, "Seconds until next UTC midnight must be <= 86400.")

	var formatted: String = _daily_manager.get_formatted_countdown_to_next_utc()
	assert_eq(formatted.length(), 8, "Countdown must match HH:MM:SS length.")
	assert_eq(formatted[2], ":", "Countdown must have colon at index 2.")
	assert_eq(formatted[5], ":", "Countdown must have colon at index 5.")
	for idx: int in [0, 1, 3, 4, 6, 7]:
		var cp: int = formatted.unicode_at(idx)
		assert_true(cp >= 48 and cp <= 57, "Countdown char at %d must be ASCII digit." % idx)

	assert_eq(DailyManagerScript.compute_seconds_until_midnight({"hour": 0, "minute": 0, "second": 0}), 86400, "00:00:00 UTC has 86400s remaining.")
	assert_eq(DailyManagerScript.format_countdown(86400), "24:00:00", "86400s formats as 24:00:00.")
	assert_eq(DailyManagerScript.compute_seconds_until_midnight({"hour": 23, "minute": 59, "second": 59}), 1, "23:59:59 UTC has 1s remaining.")
	assert_eq(DailyManagerScript.format_countdown(1), "00:00:01", "1s formats as 00:00:01.")
	assert_eq(DailyManagerScript.compute_seconds_until_midnight({"hour": 22, "minute": 58, "second": 59}), 3661, "22:58:59 UTC has 3661s remaining.")
	assert_eq(DailyManagerScript.format_countdown(3661), "01:01:01", "3661s formats as 01:01:01.")
	assert_eq(DailyManagerScript.compute_seconds_until_midnight({"hour": 23, "minute": 59, "second": 60}), 1, "Leap second 60 clamps safely to 1s remaining.")


func test_daily_ledger_persistence_reload_and_immutability() -> void:
	var emitted_dates: Array[String] = []
	_daily_manager.daily_completed.connect(func(date_str: String, _record: Dictionary) -> void:
		emitted_dates.append(date_str)
	)

	var nested_summary: Dictionary = {
		"score": 284,
		"words_built": 20,
		"best_word": {"word": "quart", "score": 32, "bonus_slot": 0},
		"full_bag_cleared": true,
		"elapsed_seconds": 315,
	}
	assert_false(_daily_manager.is_daily_completed("2026-12-23"), "Date should not be completed initially.")
	assert_eq(_daily_manager.get_daily_record("2026-12-23"), {}, "Missing record must return empty Dictionary.")
	assert_true(_daily_manager.mark_daily_completed("2026-12-23", nested_summary), "First completion must succeed.")
	assert_eq(emitted_dates.size(), 1, "daily_completed signal must emit once.")
	assert_eq(emitted_dates[0], "2026-12-23", "daily_completed signal date mismatch.")
	assert_eq(_list_tmp_files().size(), 0, "No .tmp files should remain after atomic ledger write.")

	# Duplicate attempt must be rejected without mutating the locked record.
	var second_attempt: Dictionary = {
		"score": 999,
		"words_built": 1,
		"best_word": "ZZZZZ",
		"best_word_score": 99,
		"full_bag_cleared": false,
		"elapsed_seconds": 5,
	}
	assert_false(_daily_manager.mark_daily_completed("2026-12-23", second_attempt), "Duplicate completion for same date must fail.")
	assert_eq(emitted_dates.size(), 1, "Rejected duplicate completion must not re-emit signal.")
	assert_false(_daily_manager.mark_daily_completed("bad-date", nested_summary), "Invalid date must be rejected.")

	# Second valid date overwrites existing ledger file cleanly on Windows.
	assert_true(_daily_manager.mark_daily_completed("2026-12-24", {
		"score": 110,
		"words_built": 8,
		"best_word": "maple",
		"best_word_score": 21,
		"full_bag_cleared": false,
		"elapsed_seconds": 120,
	}), "Completing a second UTC date must succeed.")
	assert_eq(_list_tmp_files().size(), 0, "No .tmp files should remain after ledger update.")

	var reloaded: DailyManagerAutoLoad = DailyManagerScript.new() as DailyManagerAutoLoad
	reloaded.set_ledger_path(TEST_LEDGER_PATH)
	assert_true(reloaded.is_daily_completed("2026-12-23"), "Completed date must persist across reload.")
	assert_true(reloaded.is_daily_completed("2026-12-24"), "Second completed date must persist across reload.")

	var rec1: Dictionary = reloaded.get_daily_record("2026-12-23")
	assert_eq(rec1["score"], 284, "Reloaded score mismatch.")
	assert_eq(rec1["words_built"], 20, "Reloaded words_built mismatch.")
	assert_eq(rec1["best_word"], "QUART", "Reloaded best_word must be uppercased.")
	assert_eq(rec1["best_word_score"], 32, "Reloaded best_word_score mismatch.")
	assert_true(bool(rec1["full_bag_cleared"]), "Reloaded full_bag_cleared mismatch.")
	assert_eq(rec1["elapsed_seconds"], 315, "Reloaded elapsed_seconds mismatch.")

	# Returned copy must not alias internal ledger state.
	rec1["score"] = 0
	assert_eq(reloaded.get_daily_record("2026-12-23")["score"], 284, "Mutating returned record copy must not affect internal state.")
	reloaded.free()


func test_daily_ledger_strict_integer_coercion_and_corruption_recovery() -> void:
	var float_json: String = JSON.stringify({
		"2026-12-23": {
			"score": 142.0,
			"words_built": 12.0,
			"best_word": "apple",
			"best_word_score": 28.0,
			"full_bag_cleared": false,
			"elapsed_seconds": 195.0,
		},
		"invalid-key": {"score": 50.0},
	})
	_write_raw_file(TEST_LEDGER_PATH, float_json)

	assert_true(_daily_manager.load_records(), "Ledger with valid entry should load cleanly.")
	assert_true(_daily_manager.is_daily_completed("2026-12-23"), "Valid entry should survive skipping invalid key.")
	assert_false(_daily_manager.is_daily_completed("invalid-key"), "Invalid date key must be skipped.")

	var rec: Dictionary = _daily_manager.get_daily_record("2026-12-23")
	for numeric_key: String in ["score", "words_built", "best_word_score", "elapsed_seconds"]:
		assert_eq(typeof(rec[numeric_key]), TYPE_INT, "Field '%s' must be coerced to TYPE_INT." % numeric_key)
	assert_eq(str(rec["score"]), "142", "score string must not include decimal '.0'.")
	assert_eq(str(rec["words_built"]), "12", "words_built string must not include decimal '.0'.")
	assert_eq(str(rec["best_word_score"]), "28", "best_word_score string must not include decimal '.0'.")
	assert_eq(str(rec["elapsed_seconds"]), "195", "elapsed_seconds string must not include decimal '.0'.")

	_write_raw_file(TEST_LEDGER_PATH, "{broken")
	assert_false(_daily_manager.load_records(), "Malformed JSON must fail load_records().")
	assert_false(_daily_manager.is_daily_completed("2026-12-23"), "Corrupted reload must reset in-memory records.")

	_write_raw_file(TEST_LEDGER_PATH, "   \t\n  ")
	assert_false(_daily_manager.load_records(), "Whitespace-only ledger must fail load_records().")

	_write_raw_file(TEST_LEDGER_PATH, "[1, 2, 3]")
	assert_false(_daily_manager.load_records(), "Non-Dictionary JSON root must fail load_records().")


func test_purge_stale_daily_save_rollover_and_preservation() -> void:
	_daily_manager.set_save_manager(_save_manager)
	assert_false(_daily_manager.purge_stale_daily_save("2026-12-23"), "Missing daily save must return false.")

	# Stale prior-day IN_PROGRESS save must be purged.
	var stale_session: GameSession = GameSessionScript.new(_word_bank) as GameSession
	stale_session.start_new_run(GameSessionScript.MODE_DAILY, 11111, "2026-12-22")
	assert_true(_save_manager.save_session("daily", stale_session.to_dict()), "Stale daily save fixture should persist.")
	assert_true(_daily_manager.purge_stale_daily_save("2026-12-23"), "Stale prior-day IN_PROGRESS save must be purged.")
	assert_false(_save_manager.has_save("daily"), "Purged stale daily save must be deleted from disk.")

	# Current-day IN_PROGRESS save must be preserved.
	var current_session: GameSession = GameSessionScript.new(_word_bank) as GameSession
	current_session.start_new_run(GameSessionScript.MODE_DAILY, 22222, "2026-12-23")
	assert_true(_save_manager.save_session("daily", current_session.to_dict()), "Current daily save fixture should persist.")
	assert_false(_daily_manager.purge_stale_daily_save("2026-12-23"), "Current-day IN_PROGRESS save must not be purged.")
	assert_true(_save_manager.has_save("daily"), "Current-day daily save must remain on disk.")

	# Prior-day COMPLETED save must not be purged by stale IN_PROGRESS cleanup.
	current_session.finish_run()
	var completed_payload: Dictionary = current_session.to_dict()
	completed_payload["utc_date"] = "2026-12-22"
	assert_true(_save_manager.save_session("daily", completed_payload), "Completed prior-day fixture should persist.")
	assert_false(_daily_manager.purge_stale_daily_save("2026-12-23"), "COMPLETED daily save must not be purged.")
	assert_true(_save_manager.has_save("daily"), "COMPLETED daily save must remain on disk.")


func test_dynamic_root_save_manager_lookup() -> void:
	if test_root_window == null or test_root_window.get_node_or_null("SaveManager") != null:
		assert_true(true, "Root already hosts SaveManager or test_root_window unavailable.")
		return

	_save_manager.name = "SaveManager"
	test_root_window.add_child(_save_manager)
	test_root_window.add_child(_daily_manager)

	var stale_session: GameSession = GameSessionScript.new(_word_bank) as GameSession
	stale_session.start_new_run(GameSessionScript.MODE_DAILY, 33333, "2026-12-20")
	assert_true(_save_manager.save_session("daily", stale_session.to_dict()), "Stale fixture save should persist.")
	assert_true(_daily_manager.purge_stale_daily_save("2026-12-23"), "Dynamic /root/SaveManager lookup must purge stale save.")
	assert_false(_save_manager.has_save("daily"), "Stale save must be removed via dynamic SaveManager lookup.")


func test_path_override_and_empty_path_guard() -> void:
	assert_eq(_daily_manager.get_ledger_path(), TEST_LEDGER_PATH, "Ledger path override should apply.")
	_daily_manager.set_ledger_path("   ")
	assert_eq(_daily_manager.get_ledger_path(), TEST_LEDGER_PATH, "Empty ledger path must be ignored.")
