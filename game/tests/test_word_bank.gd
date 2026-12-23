extends "res://tests/test_base.gd"

## Unit tests for WordBankAutoLoad dictionary loading and O(1) word validation.

const WordBankScript: GDScript = preload("res://autoloads/word_bank.gd")
const MIN_EXPECTED_WORDS: int = 8000
const TEMP_EMPTY_PATH: String = "user://test_word_bank_empty.txt"
const TEMP_INVALID_PATH: String = "user://test_word_bank_invalid.txt"
const TEMP_MISSING_PATH: String = "user://test_word_bank_does_not_exist.txt"

var _word_bank: WordBankAutoLoad = null
var _temp_paths_to_cleanup: Array[String] = []


func before_each() -> void:
	_word_bank = WordBankScript.new() as WordBankAutoLoad
	_temp_paths_to_cleanup.clear()


func after_each() -> void:
	if _word_bank != null:
		if _word_bank.get_parent() != null:
			_word_bank.get_parent().remove_child(_word_bank)
		_word_bank.free()
		_word_bank = null

	for temp_path: String in _temp_paths_to_cleanup:
		if FileAccess.file_exists(temp_path):
			var abs_path: String = ProjectSettings.globalize_path(temp_path)
			DirAccess.remove_absolute(abs_path)
	_temp_paths_to_cleanup.clear()


func _write_temp_file(path: String, content: String) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(content)
	file.close()
	_temp_paths_to_cleanup.append(path)
	return true


func test_word_bank_asset_and_autoload_registration() -> void:
	assert_file_exists("res://assets/words/words.txt", "Curated dictionary file must exist at res://assets/words/words.txt.")
	assert_file_exists("res://autoloads/word_bank.gd", "WordBank autoload script must exist.")

	var project_file: FileAccess = FileAccess.open("res://project.godot", FileAccess.READ)
	assert_not_null(project_file, "project.godot should be readable.")
	if project_file != null:
		var project_text: String = project_file.get_as_text()
		project_file.close()
		assert_contains(
			project_text,
			"WordBank=\"*res://autoloads/word_bank.gd\"",
			"project.godot must register WordBank autoload pointing to res://autoloads/word_bank.gd."
		)


func test_default_dictionary_loads_cleanly() -> void:
	var loaded: bool = _word_bank.load_words()
	assert_true(loaded, "Default dictionary should load successfully.")
	assert_gte(float(_word_bank.word_count()), float(MIN_EXPECTED_WORDS), "Dictionary must contain at least 8,000 words.")


func test_ready_loads_default_dictionary_in_scene_tree() -> void:
	# SceneTree._init() runs before root enters the main loop, so invoke _ready()
	# explicitly after attaching to test_root_window.
	test_root_window.add_child(_word_bank)
	_word_bank._ready()
	assert_gte(float(_word_bank.word_count()), float(MIN_EXPECTED_WORDS), "_ready() must load default dictionary automatically.")
	assert_true(_word_bank.is_valid_word("APPLE"), "APPLE should be valid after _ready().")


func test_accepts_repeating_letters_plurals_and_inflections() -> void:
	assert_true(_word_bank.load_words(), "Default dictionary should load.")

	var repeating_words: Array[String] = ["APPLE", "SLEEP", "PIZZA", "EERIE"]
	for word: String in repeating_words:
		assert_true(_word_bank.is_valid_word(word), "Repeating-letter word '%s' must be accepted." % word)

	var inflected_words: Array[String] = ["TREES", "WORDS", "BAKED", "PLAYS", "OLDER"]
	for word: String in inflected_words:
		assert_true(_word_bank.is_valid_word(word), "Plural/inflected word '%s' must be accepted." % word)


func test_case_insensitivity_and_whitespace_trimming() -> void:
	assert_true(_word_bank.load_words(), "Default dictionary should load.")
	assert_true(_word_bank.is_valid_word("  apple \n"), "Lowercase input with surrounding whitespace must be accepted.")
	assert_true(_word_bank.is_valid_word("\tSlEeP\r\n"), "Mixed-case input with tabs/newlines must be accepted.")
	assert_true(_word_bank.is_valid_word("  pizza  "), "Padded lowercase word must be accepted.")


func test_rejects_invalid_words_lengths_and_non_alpha() -> void:
	assert_true(_word_bank.load_words(), "Default dictionary should load.")

	var rejected_inputs: Array[String] = [
		"",
		"   ",
		"CAT",
		"WORD",
		"APPLES",
		"ZZZZZ",
		"QXJWK",
		"12345",
		"APP1E",
		"AP-LE",
		"AP LE",
		"APPL!",
		"CRWTH",
		"PHPHT",
	]
	for entry: String in rejected_inputs:
		assert_false(_word_bank.is_valid_word(entry), "Input '%s' must be rejected." % entry)


func test_load_words_fails_loudly_on_missing_file_and_resets_count() -> void:
	assert_true(_word_bank.load_words(), "Initial load should populate dictionary.")
	assert_gt(float(_word_bank.word_count()), 0.0, "Word count should be non-zero after initial load.")

	var result: bool = _word_bank.load_words(TEMP_MISSING_PATH)
	assert_false(result, "load_words() must return false for a missing file.")
	assert_eq(_word_bank.word_count(), 0, "word_count() must reset to 0 after failed load.")
	assert_false(_word_bank.is_valid_word("APPLE"), "Previously loaded words must be cleared after failed load.")


func test_load_words_fails_loudly_on_empty_or_invalid_only_file() -> void:
	assert_true(_write_temp_file(TEMP_EMPTY_PATH, "\n   \n\t\n"), "Should create temp empty word file.")
	var empty_result: bool = _word_bank.load_words(TEMP_EMPTY_PATH)
	assert_false(empty_result, "load_words() must return false for an empty/whitespace-only file.")
	assert_eq(_word_bank.word_count(), 0, "word_count() must remain 0 for an empty file.")

	assert_true(_write_temp_file(TEMP_INVALID_PATH, "CAT\nAPPLES\n12345\nAP-LE\n"), "Should create temp invalid-only word file.")
	var invalid_result: bool = _word_bank.load_words(TEMP_INVALID_PATH)
	assert_false(invalid_result, "load_words() must return false when file contains zero valid 5-letter words.")
	assert_eq(_word_bank.word_count(), 0, "word_count() must remain 0 when no valid entries exist.")
