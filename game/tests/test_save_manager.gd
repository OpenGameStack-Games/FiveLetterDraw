extends "res://tests/test_base.gd"

## Unit tests for SaveManagerAutoLoad atomic persistence, REQ-5.1 schema round-trips,
## GameManager/TimeManager integration, notification flushes, corruption recovery,
## and isolated user:// directory cleanup.

const SaveManagerScript: GDScript = preload("res://autoloads/save_manager.gd")
const GameManagerScript: GDScript = preload("res://autoloads/game_manager.gd")
const TimeManagerScript: GDScript = preload("res://autoloads/time_manager.gd")
const GameSessionScript: GDScript = preload("res://scripts/game_session.gd")

const TEST_SAVE_DIR: String = "user://test_saves_issue5"
const REQUIRED_KEYS: Array[String] = [
	"schema_version",
	"mode",
	"utc_date",
	"rng_seed",
	"rng_state",
	"bag_tiles",
	"rack_tiles",
	"staged_tiles",
	"score",
	"word_history",
	"active_2x_slot",
	"swaps_remaining",
	"discards_used",
	"elapsed_seconds",
	"status",
	"full_bag_cleared",
]


class AcceptAllWordBank extends Node:
	func is_valid_word(word: String) -> bool:
		return word.strip_edges().length() == 5


var _word_bank: AcceptAllWordBank = null
var _game_manager: GameManagerAutoLoad = null
var _time_manager: TimeManagerAutoLoad = null
var _save_manager: SaveManagerAutoLoad = null


func before_each() -> void:
	_clean_test_save_dir()
	_word_bank = AcceptAllWordBank.new()
	_game_manager = GameManagerScript.new() as GameManagerAutoLoad
	_game_manager.set_word_bank(_word_bank)
	_time_manager = TimeManagerScript.new() as TimeManagerAutoLoad
	_save_manager = SaveManagerScript.new() as SaveManagerAutoLoad
	_save_manager.set_save_dir(TEST_SAVE_DIR)


func after_each() -> void:
	if _save_manager != null:
		_save_manager.set_game_manager(null)
		_save_manager.set_time_manager(null)
		if _save_manager.get_parent() != null:
			_save_manager.get_parent().remove_child(_save_manager)
		_save_manager.free()
		_save_manager = null

	if _time_manager != null:
		if _time_manager.get_parent() != null:
			_time_manager.get_parent().remove_child(_time_manager)
		_time_manager.free()
		_time_manager = null

	if _game_manager != null:
		if _game_manager.get_parent() != null:
			_game_manager.get_parent().remove_child(_game_manager)
		_game_manager.free()
		_game_manager = null

	if _word_bank != null:
		if _word_bank.get_parent() != null:
			_word_bank.get_parent().remove_child(_word_bank)
		_word_bank.free()
		_word_bank = null

	_clean_test_save_dir()


func cleanup() -> void:
	_clean_test_save_dir()


func _clean_test_save_dir() -> void:
	var dir: DirAccess = DirAccess.open(TEST_SAVE_DIR)
	if dir != null:
		dir.list_dir_begin()
		var entry: String = dir.get_next()
		while entry != "":
			if not dir.current_is_dir():
				DirAccess.remove_absolute(TEST_SAVE_DIR.path_join(entry))
			entry = dir.get_next()
		dir.list_dir_end()
		DirAccess.remove_absolute(TEST_SAVE_DIR)


func _list_tmp_files() -> Array[String]:
	var found: Array[String] = []
	var dir: DirAccess = DirAccess.open(TEST_SAVE_DIR)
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
	DirAccess.make_dir_recursive_absolute(TEST_SAVE_DIR)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "Raw test fixture file should open for writing: %s" % path)
	if file != null:
		file.store_string(content)
		file.flush()
		file.close()


func test_autoload_registration_and_file_existence() -> void:
	assert_file_exists("res://autoloads/save_manager.gd", "SaveManager autoload script must exist.")

	var project_file: FileAccess = FileAccess.open("res://project.godot", FileAccess.READ)
	assert_not_null(project_file, "project.godot should be readable.")
	if project_file != null:
		var project_text: String = project_file.get_as_text()
		project_file.close()
		assert_contains(
			project_text,
			"SaveManager=\"*res://autoloads/save_manager.gd\"",
			"project.godot must register SaveManager autoload pointing to res://autoloads/save_manager.gd."
		)


func test_save_paths_and_mode_validation() -> void:
	assert_eq(_save_manager.get_save_dir(), TEST_SAVE_DIR, "Save dir override should apply.")
	assert_eq(_save_manager.get_save_path("daily"), TEST_SAVE_DIR.path_join("save_daily.json"), "Daily path mismatch.")
	assert_eq(_save_manager.get_save_path("free_play"), TEST_SAVE_DIR.path_join("save_freeplay.json"), "Free Play path mismatch.")
	assert_eq(_save_manager.get_save_path("invalid"), "", "Invalid mode must return empty path.")
	assert_false(_save_manager.has_save("invalid"), "has_save() must return false for invalid mode.")

	_save_manager.set_save_dir("user://test_saves_issue5/")
	assert_eq(_save_manager.get_save_dir(), TEST_SAVE_DIR, "Trailing slash must be normalized.")
	_save_manager.set_save_dir("   ")
	assert_eq(_save_manager.get_save_dir(), TEST_SAVE_DIR, "Empty save dir must be ignored.")

	var session: GameSession = GameSessionScript.new(_word_bank) as GameSession
	session.start_new_run(GameSessionScript.MODE_DAILY, 12345, "2026-12-23")
	assert_false(_save_manager.save_session("invalid", session.to_dict()), "save_session() must reject invalid mode.")


func test_daily_and_free_play_round_trip_with_full_schema() -> void:
	var daily_session: GameSession = GameSessionScript.new(_word_bank) as GameSession
	# Large 64-bit seed above float64's 2^53 exact integer limit.
	var large_seed: int = 4918273645123456789
	daily_session.start_new_run(GameSessionScript.MODE_DAILY, large_seed, "2026-12-23")
	assert_true(daily_session.swap_rack_tile(0), "Daily swap should succeed.")
	for _i: int in range(5):
		assert_true(daily_session.stage_rack_tile(_find_first_occupied_rack(daily_session)), "Staging for daily word should succeed.")
	var submitted_entry: Dictionary = daily_session.submit_word()
	assert_false(submitted_entry.is_empty(), "Daily word submission should succeed.")
	assert_true(daily_session.stage_rack_tile(3), "Staging rack index 3 should succeed.")
	assert_true(daily_session.stage_rack_tile(8), "Staging rack index 8 should succeed.")
	daily_session.set_elapsed_seconds(142)

	var daily_payload: Dictionary = daily_session.to_dict()
	assert_true(_save_manager.save_session("daily", daily_payload), "Daily save should succeed.")
	assert_true(_save_manager.has_save("daily"), "has_save('daily') should be true.")
	assert_false(_save_manager.has_save("free_play"), "Free Play save should not exist yet.")
	assert_eq(_list_tmp_files().size(), 0, "No .tmp files should remain after daily save.")

	# Overwrite existing daily save to verify Windows safe replace behavior.
	daily_session.set_elapsed_seconds(160)
	daily_payload = daily_session.to_dict()
	assert_true(_save_manager.save_session("daily", daily_payload), "Overwriting existing daily save should succeed.")
	assert_eq(_list_tmp_files().size(), 0, "No .tmp files should remain after overwriting daily save.")

	var free_session: GameSession = GameSessionScript.new(_word_bank) as GameSession
	free_session.start_new_run(GameSessionScript.MODE_FREE_PLAY, 9876543210123456)
	assert_true(free_session.discard_rack_tile(4), "Free Play discard should succeed.")
	free_session.set_elapsed_seconds(55)
	var free_payload: Dictionary = free_session.to_dict()
	assert_true(_save_manager.save_session("free_play", free_payload), "Free Play save should succeed.")
	assert_true(_save_manager.has_save("free_play"), "has_save('free_play') should be true.")
	assert_eq(_list_tmp_files().size(), 0, "No .tmp files should remain after Free Play save.")

	var loaded_daily: Dictionary = _save_manager.load_session("daily")
	var loaded_free: Dictionary = _save_manager.load_session("free_play")
	for key: String in REQUIRED_KEYS:
		assert_contains(loaded_daily, key, "Loaded daily save must contain '%s'." % key)
		assert_contains(loaded_free, key, "Loaded free_play save must contain '%s'." % key)

	assert_eq(typeof(loaded_daily["rng_seed"]), TYPE_STRING, "rng_seed must round-trip as canonical decimal String.")
	assert_eq(typeof(loaded_daily["rng_state"]), TYPE_STRING, "rng_state must round-trip as canonical decimal String.")
	assert_eq(loaded_daily["rng_seed"] as String, str(daily_session.get_rng_seed()), "64-bit rng_seed must not lose precision.")
	assert_eq(loaded_daily["rng_state"] as String, str(daily_session.get_rng_state()), "64-bit rng_state must not lose precision.")

	var restored_daily: GameSession = GameSessionScript.new(_word_bank) as GameSession
	assert_true(restored_daily.from_dict(loaded_daily), "GameSession must restore loaded daily save.")
	assert_eq(restored_daily.get_mode(), GameSessionScript.MODE_DAILY, "Restored daily mode mismatch.")
	assert_eq(restored_daily.get_utc_date(), "2026-12-23", "Restored utc_date mismatch.")
	assert_eq(restored_daily.get_rng_seed(), daily_session.get_rng_seed(), "Restored daily rng_seed mismatch.")
	assert_eq(restored_daily.get_rng_state(), daily_session.get_rng_state(), "Restored daily rng_state mismatch.")
	assert_eq(restored_daily.get_bag_tiles(), daily_session.get_bag_tiles(), "Restored daily bag_tiles mismatch.")
	assert_eq(restored_daily.get_rack_tiles(), daily_session.get_rack_tiles(), "Restored daily rack_tiles mismatch.")
	assert_eq(restored_daily.get_staged_tiles(), daily_session.get_staged_tiles(), "Restored daily staged_tiles mismatch.")
	assert_eq(restored_daily.get_score(), daily_session.get_score(), "Restored daily score mismatch.")
	assert_eq(restored_daily.get_word_history(), daily_session.get_word_history(), "Restored daily word_history mismatch.")
	assert_eq(restored_daily.get_active_2x_slot(), daily_session.get_active_2x_slot(), "Restored daily active_2x_slot mismatch.")
	assert_eq(restored_daily.get_swaps_remaining(), daily_session.get_swaps_remaining(), "Restored daily swaps_remaining mismatch.")
	assert_eq(restored_daily.get_discards_used(), daily_session.get_discards_used(), "Restored daily discards_used mismatch.")
	assert_eq(restored_daily.get_elapsed_seconds(), 160, "Restored daily elapsed_seconds mismatch.")
	assert_eq(restored_daily.get_status(), GameSessionScript.STATUS_IN_PROGRESS, "Restored daily status mismatch.")
	assert_false(restored_daily.is_full_bag_cleared(), "Restored daily full_bag_cleared mismatch.")

	var restored_free: GameSession = GameSessionScript.new(_word_bank) as GameSession
	assert_true(restored_free.from_dict(loaded_free), "GameSession must restore loaded free_play save.")
	assert_eq(restored_free.get_discards_used(), 1, "Restored free_play discards_used mismatch.")
	assert_eq(restored_free.get_elapsed_seconds(), 55, "Restored free_play elapsed_seconds mismatch.")
	assert_eq(restored_free.get_bag_tiles(), free_session.get_bag_tiles(), "Restored free_play bag_tiles mismatch.")


func test_clear_save_removes_target_and_leftover_tmp() -> void:
	var daily_session: GameSession = GameSessionScript.new(_word_bank) as GameSession
	daily_session.start_new_run(GameSessionScript.MODE_DAILY, 111, "2026-12-23")
	assert_true(_save_manager.save_session("daily", daily_session.to_dict()), "Daily save should succeed.")

	var free_session: GameSession = GameSessionScript.new(_word_bank) as GameSession
	free_session.start_new_run(GameSessionScript.MODE_FREE_PLAY, 222)
	assert_true(_save_manager.save_session("free_play", free_session.to_dict()), "Free Play save should succeed.")

	var leftover_tmp: String = _save_manager.get_save_path("daily") + ".tmp"
	_write_raw_file(leftover_tmp, "{partial")
	assert_true(FileAccess.file_exists(leftover_tmp), "Fixture .tmp file should exist.")

	_save_manager.clear_save("daily")
	assert_false(_save_manager.has_save("daily"), "clear_save('daily') must remove save_daily.json.")
	assert_false(FileAccess.file_exists(leftover_tmp), "clear_save('daily') must remove leftover .tmp file.")
	assert_true(_save_manager.has_save("free_play"), "clear_save('daily') must not remove save_freeplay.json.")


func test_load_session_missing_and_corrupted_recovery() -> void:
	var daily_path: String = _save_manager.get_save_path("daily")

	assert_eq(_save_manager.load_session("daily"), {}, "Missing save file must return empty Dictionary.")

	_write_raw_file(daily_path, "{not valid json")
	assert_eq(_save_manager.load_session("daily"), {}, "Malformed JSON must return empty Dictionary.")

	_write_raw_file(daily_path, "   \n\t  ")
	assert_eq(_save_manager.load_session("daily"), {}, "Whitespace-only save must return empty Dictionary.")

	_write_raw_file(daily_path, "[1, 2, 3]")
	assert_eq(_save_manager.load_session("daily"), {}, "Non-Dictionary JSON root must return empty Dictionary.")

	var session: GameSession = GameSessionScript.new(_word_bank) as GameSession
	session.start_new_run(GameSessionScript.MODE_DAILY, 333, "2026-12-23")
	var incomplete: Dictionary = session.to_dict()
	incomplete.erase("score")
	_write_raw_file(daily_path, JSON.stringify(incomplete))
	assert_eq(_save_manager.load_session("daily"), {}, "Save missing required key must return empty Dictionary.")

	var mismatched: Dictionary = session.to_dict()
	mismatched["mode"] = GameSessionScript.MODE_FREE_PLAY
	_write_raw_file(daily_path, JSON.stringify(mismatched))
	assert_eq(_save_manager.load_session("daily"), {}, "Save with mismatched mode must return empty Dictionary.")


func test_save_session_rejects_invalid_payloads() -> void:
	assert_false(_save_manager.save_session("daily", {}), "Empty payload must be rejected.")
	assert_false(_save_manager.has_save("daily"), "Rejected empty save must not create a file.")

	var session: GameSession = GameSessionScript.new(_word_bank) as GameSession
	session.start_new_run(GameSessionScript.MODE_DAILY, 444, "2026-12-23")
	assert_true(_save_manager.save_session("daily", session.to_dict()), "Baseline daily save should succeed.")

	var incomplete: Dictionary = session.to_dict()
	incomplete.erase("bag_tiles")
	assert_false(_save_manager.save_session("daily", incomplete), "Incomplete payload must be rejected.")

	var mismatched: Dictionary = session.to_dict()
	mismatched["mode"] = GameSessionScript.MODE_FREE_PLAY
	assert_false(_save_manager.save_session("daily", mismatched), "Mismatched mode payload must be rejected.")

	var loaded: Dictionary = _save_manager.load_session("daily")
	assert_eq(loaded["rng_seed"] as String, "444", "Existing valid save must stay untouched after rejected writes.")


func test_auto_flush_on_game_manager_state_changes_and_time_sync() -> void:
	_save_manager.set_game_manager(_game_manager)
	_save_manager.set_time_manager(_time_manager)

	_time_manager.start(0)
	var session: GameSession = _game_manager.start_daily_run(7777777, "2026-12-23")
	assert_true(_save_manager.has_save("daily"), "Starting a run via GameManager must auto-flush daily save.")

	_time_manager._process(18.0)
	assert_true(session.stage_rack_tile(2), "Staging rack tile 2 should succeed.")
	var loaded_after_stage: Dictionary = _save_manager.load_session("daily")
	assert_eq(int(loaded_after_stage["elapsed_seconds"]), 18, "Auto-flush must sync elapsed_seconds from active TimeManager.")
	assert_eq((loaded_after_stage["rack_tiles"] as Array)[2] as String, "", "Auto-flush must persist staged rack slot.")
	assert_eq(_list_tmp_files().size(), 0, "Auto-flush must leave no .tmp files.")

	for _i: int in range(4):
		assert_true(session.stage_rack_tile(_find_first_occupied_rack(session)), "Staging remaining tiles should succeed.")
	assert_false(session.submit_word().is_empty(), "Submitting valid word should succeed.")
	var loaded_after_submit: Dictionary = _save_manager.load_session("daily")
	assert_gt(int(loaded_after_submit["score"]), 0, "Auto-flush must persist submitted score.")
	assert_eq((loaded_after_submit["word_history"] as Array).size(), 1, "Auto-flush must persist word_history.")
	assert_eq(int(loaded_after_submit["active_2x_slot"]), 1, "Auto-flush must persist rotated active_2x_slot.")

	# Clearing in-memory session must not erase existing saved file.
	_game_manager.clear_session()
	assert_true(_save_manager.has_save("daily"), "clear_session() must not delete existing save_daily.json.")

	var restored_gm: GameManagerAutoLoad = GameManagerScript.new() as GameManagerAutoLoad
	restored_gm.set_word_bank(_word_bank)
	assert_true(restored_gm.restore_session(_save_manager.load_session("daily")), "Fresh GameManager must restore saved session.")
	assert_eq(restored_gm.get_active_session().get_score(), int(loaded_after_submit["score"]), "Restored score must match.")
	assert_eq(restored_gm.get_active_session().get_elapsed_seconds(), 18, "Restored elapsed_seconds must match.")
	restored_gm.free()


func test_flush_save_preserves_session_elapsed_when_timer_inactive() -> void:
	_save_manager.set_game_manager(_game_manager)
	_save_manager.set_time_manager(_time_manager)

	var session: GameSession = _game_manager.start_free_play_run(555)
	session.set_elapsed_seconds(95)
	_save_manager.flush_save()
	var loaded_idle: Dictionary = _save_manager.load_session("free_play")
	assert_eq(int(loaded_idle["elapsed_seconds"]), 95, "Inactive TimeManager must not overwrite session elapsed_seconds with 0.")

	_time_manager.start(0)
	_time_manager._process(5.0)
	_save_manager.flush_save()
	var loaded_active: Dictionary = _save_manager.load_session("free_play")
	assert_eq(int(loaded_active["elapsed_seconds"]), 5, "Active TimeManager elapsed_seconds must be written on flush.")


func test_flush_save_on_lifecycle_notifications() -> void:
	_save_manager.set_game_manager(_game_manager)
	_save_manager.set_time_manager(_time_manager)

	_time_manager.start(33)
	_game_manager.start_free_play_run(8888)

	var notifications: Array[int] = [
		Node.NOTIFICATION_APPLICATION_FOCUS_OUT,
		Node.NOTIFICATION_APPLICATION_PAUSED,
		Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT,
		Node.NOTIFICATION_WM_CLOSE_REQUEST,
	]
	for notif: int in notifications:
		_save_manager.clear_save("free_play")
		assert_false(_save_manager.has_save("free_play"), "Save should be cleared before notification %d." % notif)
		_save_manager.notification(notif)
		assert_true(_save_manager.has_save("free_play"), "Notification %d must trigger flush_save()." % notif)
		var loaded: Dictionary = _save_manager.load_session("free_play")
		assert_eq(int(loaded["elapsed_seconds"]), 33, "Notification %d flush must persist elapsed_seconds." % notif)
		assert_eq(_list_tmp_files().size(), 0, "Notification %d flush must leave no .tmp files." % notif)


func test_dynamic_root_autoload_resolution() -> void:
	if test_root_window == null:
		return

	if test_root_window.get_node_or_null("GameManager") != null or test_root_window.get_node_or_null("TimeManager") != null:
		# Skip only if another autoload instance is already attached to root.
		assert_true(true, "Root already hosts GameManager or TimeManager.")
		return

	_game_manager.name = "GameManager"
	_time_manager.name = "TimeManager"
	test_root_window.add_child(_game_manager)
	test_root_window.add_child(_time_manager)

	# Do not inject dependencies; SaveManager must discover /root/GameManager and /root/TimeManager in _ready().
	# SceneTree._init() runs before root enters the main loop, so invoke _ready() explicitly.
	test_root_window.add_child(_save_manager)
	_save_manager._ready()

	_time_manager.start(21)
	_game_manager.start_daily_run(99999, "2026-12-23")
	assert_true(_save_manager.has_save("daily"), "Dynamic /root/GameManager wiring must auto-flush save_daily.json.")
	var loaded: Dictionary = _save_manager.load_session("daily")
	assert_eq(int(loaded.get("elapsed_seconds", -1)), 21, "Dynamic /root/TimeManager lookup must supply elapsed_seconds.")


func _find_first_occupied_rack(session: GameSession) -> int:
	var rack: Array[String] = session.get_rack_tiles()
	for i: int in range(rack.size()):
		if not rack[i].is_empty():
			return i
	return -1
