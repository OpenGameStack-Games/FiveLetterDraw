class_name WordBankAutoLoad
extends Node

## Runtime dictionary AutoLoad providing O(1) validation for 5-letter English words.
##
## Registered as the `WordBank` singleton in `project.godot`. Uses the distinct
## `class_name WordBankAutoLoad` so headless unit tests can instantiate and test
## it directly without colliding with the autoload singleton identifier.

const DEFAULT_WORDS_PATH: String = "res://assets/words/words.txt"
const WORD_LENGTH: int = 5
const ASCII_UPPER_A: int = 65
const ASCII_UPPER_Z: int = 90

var _words: Dictionary = {}


func _ready() -> void:
	var loaded: bool = load_words(DEFAULT_WORDS_PATH)
	if not loaded:
		push_error("WordBank: Startup failed to load default dictionary at '%s'." % DEFAULT_WORDS_PATH)


## Loads valid uppercase 5-letter English words from a plain-text file (1 word per line).
## Clears any previously loaded entries first and fails loudly if the file is missing,
## unreadable, or contains zero valid 5-letter words.
func load_words(path: String = DEFAULT_WORDS_PATH) -> bool:
	_words.clear()

	if path.is_empty() or not FileAccess.file_exists(path):
		push_error("WordBank: Word list file not found at '%s'." % path)
		return false

	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("WordBank: Failed to open word list at '%s' (error %d)." % [path, FileAccess.get_open_error()])
		return false

	while not file.eof_reached():
		var candidate: String = file.get_line().strip_edges().to_upper()
		if candidate.is_empty():
			continue
		if _is_ascii_upper_word(candidate):
			_words[candidate] = true

	file.close()

	if _words.is_empty():
		push_error("WordBank: Word list at '%s' contained zero valid %d-letter words." % [path, WORD_LENGTH])
		return false

	print_debug("WordBank: Loaded %d valid %d-letter words from '%s'." % [_words.size(), WORD_LENGTH, path])
	return true


## Returns true if `word` (trimmed and uppercased) exists in the loaded 5-letter dictionary.
func is_valid_word(word: String) -> bool:
	var normalized: String = word.strip_edges().to_upper()
	if normalized.length() != WORD_LENGTH:
		return false
	return _words.has(normalized)


## Returns the total number of unique valid 5-letter words currently loaded.
func word_count() -> int:
	return _words.size()


func _is_ascii_upper_word(candidate: String) -> bool:
	if candidate.length() != WORD_LENGTH:
		return false
	for i: int in range(WORD_LENGTH):
		var code_point: int = candidate.unicode_at(i)
		if code_point < ASCII_UPPER_A or code_point > ASCII_UPPER_Z:
			return false
	return true
