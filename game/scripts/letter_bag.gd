class_name LetterBag
extends RefCounted

## Deterministic 100-tile weighted English letter bag for Five Letter Draw.
##
## Uses the Option A distribution (no blank/wild tiles, 100 tiles total, 189 total
## face points, values 1..10). Maintains an internal `RandomNumberGenerator` so
## Daily Bag seeds produce identical cross-platform draw and swap sequences, and
## supports lossless serialization/restoration of remaining tiles plus RNG state.

const TOTAL_TILES: int = 100
const ASCII_UPPER_A: int = 65
const ASCII_UPPER_Z: int = 90
const MIN_INT64_FLOAT: float = -9223372036854775808.0
const EXCLUSIVE_MAX_INT64_FLOAT: float = 9223372036854775808.0

# Explicit alphabetical order guarantees identical pre-shuffle tile order across platforms.
const CANONICAL_LETTERS: Array[String] = [
	"A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M",
	"N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z",
]

const LETTER_COUNTS: Dictionary = {
	"A": 10,
	"B": 2,
	"C": 2,
	"D": 4,
	"E": 13,
	"F": 2,
	"G": 3,
	"H": 2,
	"I": 9,
	"J": 1,
	"K": 1,
	"L": 4,
	"M": 2,
	"N": 6,
	"O": 8,
	"P": 2,
	"Q": 1,
	"R": 6,
	"S": 4,
	"T": 6,
	"U": 4,
	"V": 2,
	"W": 2,
	"X": 1,
	"Y": 2,
	"Z": 1,
}

const LETTER_POINTS: Dictionary = {
	"A": 1,
	"B": 3,
	"C": 3,
	"D": 2,
	"E": 1,
	"F": 4,
	"G": 2,
	"H": 4,
	"I": 1,
	"J": 8,
	"K": 5,
	"L": 1,
	"M": 3,
	"N": 1,
	"O": 1,
	"P": 3,
	"Q": 10,
	"R": 1,
	"S": 1,
	"T": 1,
	"U": 1,
	"V": 4,
	"W": 4,
	"X": 8,
	"Y": 4,
	"Z": 10,
}

# Index 0 is the next tile to be drawn.
var _tiles: Array[String] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Returns the point value (1..10) for a single uppercase ASCII letter A..Z.
## Logs a warning and returns 0 for any invalid input.
static func get_letter_points(letter: String) -> int:
	if not _is_valid_letter(letter):
		push_warning("LetterBag: Invalid letter '%s' passed to get_letter_points()." % letter)
		return 0
	return int(LETTER_POINTS[letter])


## Populates the bag with the canonical 100-tile distribution, seeds the internal
## RandomNumberGenerator with `seed_value`, and runs a deterministic Fisher-Yates shuffle.
func setup(seed_value: int) -> void:
	_tiles.clear()
	for letter: String in CANONICAL_LETTERS:
		var count: int = int(LETTER_COUNTS[letter])
		for _i: int in range(count):
			_tiles.append(letter)

	_rng = RandomNumberGenerator.new()
	_rng.seed = seed_value
	_shuffle_tiles()


## Draws up to `count` tiles in order from the front of the bag.
## Returns an empty array when `count <= 0` or the bag is empty.
func draw_tiles(count: int) -> Array[String]:
	var drawn: Array[String] = []
	if count <= 0 or _tiles.is_empty():
		return drawn

	var draw_count: int = mini(count, _tiles.size())
	for _i: int in range(draw_count):
		drawn.append(_tiles.pop_front() as String)
	return drawn


## Draws and returns the next tile, or "" if the bag is empty.
func draw_one() -> String:
	if _tiles.is_empty():
		return ""
	return _tiles.pop_front() as String


## Returns a valid uppercase tile to the remaining bag, shuffles deterministically
## using the internal RandomNumberGenerator, and draws 1 replacement tile so
## `remaining_count()` stays unchanged. Returns "" without mutating state if the
## bag is empty or `returned_letter` is invalid.
func swap_tile(returned_letter: String) -> String:
	if _tiles.is_empty():
		return ""
	if not _is_valid_letter(returned_letter):
		push_warning("LetterBag: Invalid letter '%s' passed to swap_tile()." % returned_letter)
		return ""

	_tiles.append(returned_letter)
	_shuffle_tiles()
	return _tiles.pop_front() as String


## Returns the number of tiles remaining in the bag.
func remaining_count() -> int:
	return _tiles.size()


## Returns true if no tiles remain in the bag.
func is_empty() -> bool:
	return _tiles.is_empty()


## Returns a non-mutating copy of remaining tiles in exact draw order (index 0 next).
func peek_remaining() -> Array[String]:
	var copy: Array[String] = _tiles.duplicate()
	return copy


## Serializes remaining tiles in draw order along with RNG seed and state.
func to_dict() -> Dictionary:
	var tiles_copy: Array[String] = _tiles.duplicate()
	return {
		"tiles": tiles_copy,
		"rng_seed": _rng.seed,
		"rng_state": _rng.state,
	}


## Restores remaining tiles and RNG seed/state from a dictionary produced by `to_dict()`.
## Safely accepts JSON-deserialized integral floats via `int()` conversion.
## Returns false without modifying existing state if `data` is missing keys or malformed.
func from_dict(data: Dictionary) -> bool:
	if not data.has("tiles") or not data.has("rng_seed") or not data.has("rng_state"):
		push_warning("LetterBag: from_dict() failed because required keys are missing.")
		return false

	var raw_tiles: Variant = data["tiles"]
	if not (raw_tiles is Array):
		push_warning("LetterBag: from_dict() failed because 'tiles' is not an Array.")
		return false

	var raw_seed: Variant = data["rng_seed"]
	var raw_state: Variant = data["rng_state"]
	if not _is_valid_int_variant(raw_seed) or not _is_valid_int_variant(raw_state):
		push_warning("LetterBag: from_dict() failed because RNG seed/state must be valid integers.")
		return false

	var tile_array: Array = raw_tiles as Array
	if tile_array.size() > TOTAL_TILES:
		push_warning("LetterBag: from_dict() failed because 'tiles' exceeds %d entries." % TOTAL_TILES)
		return false

	var parsed_tiles: Array[String] = []
	for item: Variant in tile_array:
		if typeof(item) != TYPE_STRING:
			push_warning("LetterBag: from_dict() failed because a tile entry is not a String.")
			return false
		var letter: String = item as String
		if not _is_valid_letter(letter):
			push_warning("LetterBag: from_dict() failed because tile entry '%s' is invalid." % letter)
			return false
		parsed_tiles.append(letter)

	var restored_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	# Assigning seed resets state internally in Godot, so restore seed before state.
	restored_rng.seed = int(raw_seed)
	restored_rng.state = int(raw_state)

	_tiles = parsed_tiles
	_rng = restored_rng
	return true


func _shuffle_tiles() -> void:
	for i: int in range(_tiles.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		if i != j:
			var temp: String = _tiles[i]
			_tiles[i] = _tiles[j]
			_tiles[j] = temp


static func _is_valid_letter(letter: String) -> bool:
	if letter.length() != 1:
		return false
	var code_point: int = letter.unicode_at(0)
	return code_point >= ASCII_UPPER_A and code_point <= ASCII_UPPER_Z


static func _is_valid_int_variant(value: Variant) -> bool:
	var value_type: int = typeof(value)
	if value_type == TYPE_INT:
		return true
	if value_type == TYPE_FLOAT:
		var float_value: float = value as float
		return (
			is_finite(float_value)
			and floor(float_value) == float_value
			and float_value >= MIN_INT64_FLOAT
			and float_value < EXCLUSIVE_MAX_INT64_FLOAT
		)
	return false
