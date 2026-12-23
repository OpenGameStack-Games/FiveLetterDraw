extends "res://tests/test_base.gd"

## Unit tests for LetterBag distribution, deterministic seeding, swaps, and serialization.

const LetterBagScript: GDScript = preload("res://scripts/letter_bag.gd")

const EXPECTED_COUNTS: Dictionary = {
	"A": 10, "B": 2, "C": 2, "D": 4, "E": 13, "F": 2, "G": 3, "H": 2, "I": 9,
	"J": 1, "K": 1, "L": 4, "M": 2, "N": 6, "O": 8, "P": 2, "Q": 1, "R": 6,
	"S": 4, "T": 6, "U": 4, "V": 2, "W": 2, "X": 1, "Y": 2, "Z": 1,
}

const EXPECTED_POINTS: Dictionary = {
	"A": 1, "B": 3, "C": 3, "D": 2, "E": 1, "F": 4, "G": 2, "H": 4, "I": 1,
	"J": 8, "K": 5, "L": 1, "M": 3, "N": 1, "O": 1, "P": 3, "Q": 10, "R": 1,
	"S": 1, "T": 1, "U": 1, "V": 4, "W": 4, "X": 8, "Y": 4, "Z": 10,
}

var _bag: LetterBag = null


func before_each() -> void:
	_bag = LetterBagScript.new() as LetterBag


func after_each() -> void:
	_bag = null


func test_distribution_has_100_tiles_zero_blanks_and_189_face_points() -> void:
	_bag.setup(20261223)
	assert_eq(_bag.remaining_count(), 100, "New bag must contain exactly 100 tiles.")
	assert_false(_bag.is_empty(), "New bag must not be empty.")

	var all_tiles: Array[String] = _bag.draw_tiles(100)
	assert_eq(all_tiles.size(), 100, "Drawing 100 tiles from a fresh bag must return 100 tiles.")
	assert_eq(_bag.remaining_count(), 0, "Bag must have 0 tiles remaining after drawing all 100.")
	assert_true(_bag.is_empty(), "Bag must report empty after drawing all 100 tiles.")

	var actual_counts: Dictionary = {}
	var total_points: int = 0
	for tile: String in all_tiles:
		assert_eq(tile.length(), 1, "Every tile must be a single character (no blanks/multi-char).")
		assert_true(EXPECTED_COUNTS.has(tile), "Tile '%s' must be an uppercase A..Z letter." % tile)
		actual_counts[tile] = int(actual_counts.get(tile, 0)) + 1
		total_points += LetterBagScript.get_letter_points(tile)

	assert_eq(actual_counts.size(), 26, "Bag must contain all 26 letters A..Z.")
	for letter_key: Variant in EXPECTED_COUNTS.keys():
		var letter: String = letter_key as String
		assert_eq(
			int(actual_counts.get(letter, 0)),
			int(EXPECTED_COUNTS[letter]),
			"Frequency mismatch for letter '%s'." % letter
		)
	assert_eq(total_points, 189, "Total face points across all 100 tiles must equal 189.")


func test_get_letter_points_all_valid_and_invalid_inputs() -> void:
	for letter_key: Variant in EXPECTED_POINTS.keys():
		var letter: String = letter_key as String
		assert_eq(
			LetterBagScript.get_letter_points(letter),
			int(EXPECTED_POINTS[letter]),
			"Point mismatch for letter '%s'." % letter
		)

	var invalid_inputs: Array[String] = ["", " ", "a", "e", "z", "AB", "1", "?", "*", "\n"]
	for invalid: String in invalid_inputs:
		assert_eq(
			LetterBagScript.get_letter_points(invalid),
			0,
			"Invalid input '%s' must return 0 points." % invalid
		)


func test_deterministic_seeding_matches_and_differs_across_seeds() -> void:
	var seed_a: int = 987654321012345
	var seed_b: int = 123456789098765

	var bag_a1: LetterBag = LetterBagScript.new() as LetterBag
	var bag_a2: LetterBag = LetterBagScript.new() as LetterBag
	var bag_b: LetterBag = LetterBagScript.new() as LetterBag

	bag_a1.setup(seed_a)
	bag_a2.setup(seed_a)
	bag_b.setup(seed_b)

	var seq_a1: Array[String] = bag_a1.draw_tiles(100)
	var seq_a2: Array[String] = bag_a2.draw_tiles(100)
	var seq_b: Array[String] = bag_b.draw_tiles(100)

	assert_eq(seq_a1, seq_a2, "Identical 64-bit seeds must yield identical 100-tile sequences.")
	assert_ne(seq_a1, seq_b, "Distinct seeds must yield distinct 100-tile sequences.")

	# Negative 64-bit seeds must also produce deterministic sequences.
	var neg_seed: int = -4242424242424242
	bag_a1.setup(neg_seed)
	bag_a2.setup(neg_seed)
	assert_eq(
		bag_a1.draw_tiles(100),
		bag_a2.draw_tiles(100),
		"Identical negative 64-bit seeds must yield identical sequences."
	)


func test_draw_methods_peek_and_empty_edge_cases() -> void:
	assert_true(_bag.is_empty(), "Uninitialized bag starts empty.")
	assert_eq(_bag.remaining_count(), 0, "Uninitialized bag has 0 remaining tiles.")
	assert_eq(_bag.draw_one(), "", "draw_one() on empty bag must return empty string.")
	assert_eq(_bag.draw_tiles(5).size(), 0, "draw_tiles() on empty bag must return empty array.")

	_bag.setup(42)
	var snapshot: Array[String] = _bag.peek_remaining()
	assert_eq(snapshot.size(), 100, "peek_remaining() must return all 100 tiles.")
	snapshot[0] = "Z"
	snapshot.clear()
	assert_eq(_bag.remaining_count(), 100, "Mutating peek_remaining() copy must not alter bag.")

	var zero_draw: Array[String] = _bag.draw_tiles(0)
	var neg_draw: Array[String] = _bag.draw_tiles(-3)
	assert_eq(zero_draw.size(), 0, "draw_tiles(0) must return empty array.")
	assert_eq(neg_draw.size(), 0, "draw_tiles(-3) must return empty array.")
	assert_eq(_bag.remaining_count(), 100, "Non-positive draw counts must not remove tiles.")

	var expected_next: String = _bag.peek_remaining()[0]
	var drawn_one: String = _bag.draw_one()
	assert_eq(drawn_one, expected_next, "draw_one() must match index 0 of peek_remaining().")
	assert_eq(_bag.remaining_count(), 99, "remaining_count() must decrement after draw_one().")

	var batch: Array[String] = _bag.draw_tiles(96)
	assert_eq(batch.size(), 96, "draw_tiles(96) must return 96 tiles.")
	assert_eq(_bag.remaining_count(), 3, "3 tiles should remain after drawing 97 total.")

	var partial_batch: Array[String] = _bag.draw_tiles(10)
	assert_eq(partial_batch.size(), 3, "Over-drawing must return only the remaining 3 tiles.")
	assert_true(_bag.is_empty(), "Bag must be empty after partial final draw.")
	assert_eq(_bag.draw_one(), "", "draw_one() after depletion must return empty string.")
	assert_eq(_bag.peek_remaining().size(), 0, "peek_remaining() on empty bag must be empty.")


func test_swap_tile_preserves_count_is_deterministic_and_handles_edge_cases() -> void:
	# Empty bag cannot swap.
	assert_eq(_bag.swap_tile("E"), "", "swap_tile() on empty bag must return empty string.")

	var bag_a: LetterBag = LetterBagScript.new() as LetterBag
	var bag_b: LetterBag = LetterBagScript.new() as LetterBag
	bag_a.setup(777777)
	bag_b.setup(777777)

	var hand_a: Array[String] = bag_a.draw_tiles(12)
	var hand_b: Array[String] = bag_b.draw_tiles(12)
	assert_eq(bag_a.remaining_count(), 88, "88 tiles must remain after opening 12-tile draw.")

	# Invalid inputs must leave remaining tiles and RNG state unchanged.
	var before_invalid: Array[String] = bag_a.peek_remaining()
	var invalid_inputs: Array[String] = ["", "a", "AB", "1", "?"]
	for invalid: String in invalid_inputs:
		assert_eq(bag_a.swap_tile(invalid), "", "Invalid swap '%s' must return empty string." % invalid)
	assert_eq(bag_a.peek_remaining(), before_invalid, "Invalid swaps must not alter bag order.")
	assert_eq(bag_a.remaining_count(), 88, "Invalid swaps must not alter remaining count.")

	# Valid swap must preserve count, conserve multiset, and stay deterministic.
	var counts_before: Dictionary = _count_letters(bag_a.peek_remaining())
	counts_before[hand_a[0]] = int(counts_before.get(hand_a[0], 0)) + 1

	var replacement_a: String = bag_a.swap_tile(hand_a[0])
	var replacement_b: String = bag_b.swap_tile(hand_b[0])

	assert_eq(replacement_a.length(), 1, "Valid swap must return a single tile.")
	assert_eq(replacement_a, replacement_b, "Swaps with identical seed and input must return the same tile.")
	assert_eq(bag_a.remaining_count(), 88, "swap_tile() must preserve remaining tile count.")
	assert_eq(bag_a.peek_remaining(), bag_b.peek_remaining(), "Post-swap bag order must be identical for matching seeds.")

	var counts_after: Dictionary = _count_letters(bag_a.peek_remaining())
	counts_after[replacement_a] = int(counts_after.get(replacement_a, 0)) + 1
	assert_eq(counts_after, counts_before, "swap_tile() must conserve total tile multiset.")

	# Verify deterministic swap when only 1 tile remains in the bag.
	bag_a.draw_tiles(87)
	assert_eq(bag_a.remaining_count(), 1, "Bag should have exactly 1 tile remaining.")
	var final_replacement: String = bag_a.swap_tile("Q")
	assert_true(EXPECTED_COUNTS.has(final_replacement), "Swap with 1 remaining tile must return a valid letter.")
	assert_eq(bag_a.remaining_count(), 1, "Swap with 1 remaining tile must preserve count of 1.")


func test_to_dict_and_from_dict_round_trip_preserves_order_and_rng_state() -> void:
	_bag.setup(314159265358979)
	_bag.draw_tiles(12)
	_bag.swap_tile("A")
	_bag.draw_tiles(5)

	var saved: Dictionary = _bag.to_dict()
	assert_true(saved.has("tiles"), "Serialized dict must include 'tiles'.")
	assert_true(saved.has("rng_seed"), "Serialized dict must include 'rng_seed'.")
	assert_true(saved.has("rng_state"), "Serialized dict must include 'rng_state'.")

	var restored: LetterBag = LetterBagScript.new() as LetterBag
	assert_true(restored.from_dict(saved), "from_dict() must succeed for valid saved dictionary.")
	assert_eq(restored.remaining_count(), _bag.remaining_count(), "Restored remaining count must match.")
	assert_eq(restored.peek_remaining(), _bag.peek_remaining(), "Restored tile draw order must match.")

	var restored_dict: Dictionary = restored.to_dict()
	assert_eq(int(restored_dict["rng_seed"]), int(saved["rng_seed"]), "Restored RNG seed must match.")
	assert_eq(int(restored_dict["rng_state"]), int(saved["rng_state"]), "Restored RNG state must match.")

	# Subsequent draws and swaps must remain identical because RNG state was preserved.
	assert_eq(restored.draw_tiles(7), _bag.draw_tiles(7), "Post-restore draws must match original bag.")
	assert_eq(restored.swap_tile("E"), _bag.swap_tile("E"), "Post-restore swap must return identical tile.")
	assert_eq(restored.draw_tiles(100), _bag.draw_tiles(100), "All remaining draws after swap must match.")


func test_from_dict_handles_json_float_numbers_and_empty_bag() -> void:
	# Simulate JSON-deserialized integral float numbers and an empty depleted bag.
	var empty_json_like: Dictionary = {
		"tiles": [],
		"rng_seed": 12345.0,
		"rng_state": 67890.0,
	}
	assert_true(_bag.from_dict(empty_json_like), "from_dict() must accept empty tiles and integral floats.")
	assert_true(_bag.is_empty(), "Restored depleted bag must report empty.")
	var saved_empty: Dictionary = _bag.to_dict()
	assert_eq(int(saved_empty["rng_seed"]), 12345, "Float rng_seed must convert cleanly to int.")
	assert_eq(int(saved_empty["rng_state"]), 67890, "Float rng_state must convert cleanly to int.")


func test_from_dict_rejects_malformed_inputs_without_mutating_state() -> void:
	_bag.setup(55555)
	_bag.draw_tiles(12)
	var expected_tiles: Array[String] = _bag.peek_remaining()
	var expected_dict: Dictionary = _bag.to_dict()

	var oversized_tiles: Array[String] = []
	for _i: int in range(101):
		oversized_tiles.append("E")

	var invalid_payloads: Array[Dictionary] = [
		{},
		{"tiles": ["A"], "rng_seed": 1},
		{"tiles": ["A"], "rng_state": 1},
		{"rng_seed": 1, "rng_state": 1},
		{"tiles": "ABC", "rng_seed": 1, "rng_state": 1},
		{"tiles": ["a"], "rng_seed": 1, "rng_state": 1},
		{"tiles": [""], "rng_seed": 1, "rng_state": 1},
		{"tiles": ["AB"], "rng_seed": 1, "rng_state": 1},
		{"tiles": [123], "rng_seed": 1, "rng_state": 1},
		{"tiles": oversized_tiles, "rng_seed": 1, "rng_state": 1},
		{"tiles": ["A"], "rng_seed": "1", "rng_state": 1},
		{"tiles": ["A"], "rng_seed": 1, "rng_state": "1"},
		{"tiles": ["A"], "rng_seed": true, "rng_state": 1},
		{"tiles": ["A"], "rng_seed": 1.5, "rng_state": 1},
		{"tiles": ["A"], "rng_seed": NAN, "rng_state": 1},
		{"tiles": ["A"], "rng_seed": 1, "rng_state": INF},
	]

	for payload: Dictionary in invalid_payloads:
		assert_false(_bag.from_dict(payload), "from_dict() must reject malformed payload.")
		assert_eq(_bag.peek_remaining(), expected_tiles, "Failed from_dict() must preserve existing tiles.")
		assert_eq(int(_bag.to_dict()["rng_seed"]), int(expected_dict["rng_seed"]), "Failed from_dict() must preserve RNG seed.")
		assert_eq(int(_bag.to_dict()["rng_state"]), int(expected_dict["rng_state"]), "Failed from_dict() must preserve RNG state.")


func _count_letters(tiles: Array[String]) -> Dictionary:
	var counts: Dictionary = {}
	for tile: String in tiles:
		counts[tile] = int(counts.get(tile, 0)) + 1
	return counts
