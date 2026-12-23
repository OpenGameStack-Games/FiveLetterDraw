class_name GameSession
extends RefCounted

## Pure-domain run state machine for a single 100-tile Five Letter Draw session.
##
## Manages the 12-slot rack (stable indices so UI grids never collapse), the 5-slot
## Word Stage with origin rack tracking, WordBank validation (injected or looked up
## dynamically at `/root/WordBank`), rotating 2x Letter scoring, Swap/Discard/Shuffle
## tactical actions, automatic and manual run completion, Full Bag Clear bonus logic,
## and lossless JSON-safe serialization (including 64-bit RNG seed/state strings).

const LetterBagScript: GDScript = preload("res://scripts/letter_bag.gd")

const SCHEMA_VERSION: int = 1
const MODE_DAILY: String = "daily"
const MODE_FREE_PLAY: String = "free_play"
const STATUS_IN_PROGRESS: String = "IN_PROGRESS"
const STATUS_COMPLETED: String = "COMPLETED"

const RACK_SIZE: int = 12
const WORD_LENGTH: int = 5
const BASE_WORD_BONUS: int = 10
const INITIAL_SWAPS: int = 3
const FULL_BAG_CLEAR_BONUS: int = 100
const FULL_BAG_CLEAR_WORDS: int = 20

const REJECT_REASON_NEED_5_LETTERS: String = "need_5_letters"
const REJECT_REASON_INVALID_WORD: String = "invalid_word"
const REJECT_REASON_NOT_IN_PROGRESS: String = "not_in_progress"
const REJECT_REASON_NO_WORD_BANK: String = "no_word_bank"

const ASCII_UPPER_A: int = 65
const ASCII_UPPER_Z: int = 90
const MIN_INT64_FLOAT: float = -9223372036854775808.0
const EXCLUSIVE_MAX_INT64_FLOAT: float = 9223372036854775808.0

const REQUIRED_SERIALIZATION_KEYS: Array[String] = [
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

signal state_changed()
signal word_submitted(entry: Dictionary)
signal submission_rejected(reason: String)
signal run_completed(summary: Dictionary)

var _word_bank: Node = null
var _letter_bag: LetterBag = LetterBagScript.new() as LetterBag
# Kept separate from LetterBag's RNG so rack shuffles never alter bag draws or swaps.
var _shuffle_rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _mode: String = MODE_FREE_PLAY
var _utc_date: String = ""
var _rack_tiles: Array[String] = []
var _staged_tiles: Array[Dictionary] = []
var _score: int = 0
var _word_history: Array[Dictionary] = []
var _active_2x_slot: int = 0
var _swaps_remaining: int = INITIAL_SWAPS
var _discards_used: int = 0
var _elapsed_seconds: int = 0
var _status: String = STATUS_COMPLETED
var _full_bag_cleared: bool = false


func _init(word_bank: Node = null) -> void:
	_shuffle_rng.randomize()
	_reset_empty_slots()
	if word_bank != null:
		set_word_bank(word_bank)


## Injects a WordBank node exposing `is_valid_word(word: String) -> bool`.
## Passing null clears the injected reference and falls back to `/root/WordBank`.
func set_word_bank(word_bank: Node) -> void:
	if word_bank != null and not word_bank.has_method("is_valid_word"):
		push_warning("GameSession: Injected word_bank does not expose is_valid_word().")
		_word_bank = null
		return
	_word_bank = word_bank


## Starts a fresh 100-tile run for `"daily"` or `"free_play"` from `seed_value`.
func start_new_run(mode: String, seed_value: int, utc_date: String = "") -> void:
	if mode != MODE_DAILY and mode != MODE_FREE_PLAY:
		push_error("GameSession: Invalid mode '%s'; defaulting to '%s'." % [mode, MODE_FREE_PLAY])
		_mode = MODE_FREE_PLAY
	else:
		_mode = mode

	_utc_date = utc_date
	_letter_bag = LetterBagScript.new() as LetterBag
	_letter_bag.setup(seed_value)
	_reset_empty_slots()

	var opening_draw: Array[String] = _letter_bag.draw_tiles(RACK_SIZE)
	for i: int in range(opening_draw.size()):
		_rack_tiles[i] = opening_draw[i]

	_score = 0
	_word_history.clear()
	_active_2x_slot = 0
	_swaps_remaining = INITIAL_SWAPS
	_discards_used = 0
	_elapsed_seconds = 0
	_status = STATUS_IN_PROGRESS
	_full_bag_cleared = false

	print_debug("GameSession: Started %s run (date='%s', seed=%d, bag=%d)." % [_mode, _utc_date, seed_value, _letter_bag.remaining_count()])
	state_changed.emit()


## Moves the rack tile at `rack_index` into the leftmost empty Word Stage slot,
## recording its origin rack index and leaving the rack slot empty.
func stage_rack_tile(rack_index: int) -> bool:
	if _status != STATUS_IN_PROGRESS:
		return false
	if rack_index < 0 or rack_index >= RACK_SIZE:
		return false

	var letter: String = _rack_tiles[rack_index]
	if letter.is_empty():
		return false

	var target_stage_index: int = _find_leftmost_empty_stage_slot()
	if target_stage_index == -1:
		return false

	_rack_tiles[rack_index] = ""
	_staged_tiles[target_stage_index] = _make_stage_slot(letter, rack_index)
	state_changed.emit()
	return true


## Returns the staged tile at `stage_index` back to its exact origin rack slot.
func unstage_slot(stage_index: int) -> bool:
	if _status != STATUS_IN_PROGRESS:
		return false
	if stage_index < 0 or stage_index >= WORD_LENGTH:
		return false

	var slot: Dictionary = _staged_tiles[stage_index]
	var letter: String = slot["letter"] as String
	if letter.is_empty():
		return false

	var origin_rack_index: int = int(slot["origin_rack_index"])
	if origin_rack_index < 0 or origin_rack_index >= RACK_SIZE:
		push_error("GameSession: Stage slot %d has invalid origin_rack_index %d." % [stage_index, origin_rack_index])
		return false
	if not _rack_tiles[origin_rack_index].is_empty():
		push_error("GameSession: Origin rack slot %d is unexpectedly occupied." % origin_rack_index)
		return false

	_rack_tiles[origin_rack_index] = letter
	_staged_tiles[stage_index] = _make_empty_stage_slot()
	state_changed.emit()
	return true


## Returns the rightmost staged tile to its origin rack slot.
func backspace_stage() -> bool:
	if _status != STATUS_IN_PROGRESS:
		return false

	for i: int in range(WORD_LENGTH - 1, -1, -1):
		var letter: String = _staged_tiles[i]["letter"] as String
		if not letter.is_empty():
			return unstage_slot(i)
	return false


## Returns all currently staged tiles back to their exact origin rack slots.
func clear_stage() -> void:
	if _status != STATUS_IN_PROGRESS:
		return

	var changed: bool = false
	for i: int in range(WORD_LENGTH):
		var slot: Dictionary = _staged_tiles[i]
		var letter: String = slot["letter"] as String
		if letter.is_empty():
			continue
		var origin_rack_index: int = int(slot["origin_rack_index"])
		if origin_rack_index < 0 or origin_rack_index >= RACK_SIZE:
			push_error("GameSession: Stage slot %d has invalid origin_rack_index %d during clear_stage()." % [i, origin_rack_index])
			continue
		if not _rack_tiles[origin_rack_index].is_empty():
			push_error("GameSession: Origin rack slot %d is unexpectedly occupied during clear_stage()." % origin_rack_index)
			continue
		_rack_tiles[origin_rack_index] = letter
		_staged_tiles[i] = _make_empty_stage_slot()
		changed = true

	if changed:
		state_changed.emit()


## Validates and submits the 5 staged tiles as a word.
## Returns the recorded history entry dictionary on success, or an empty dictionary on rejection.
func submit_word() -> Dictionary:
	if _status != STATUS_IN_PROGRESS:
		submission_rejected.emit(REJECT_REASON_NOT_IN_PROGRESS)
		return {}

	if get_staged_count() < WORD_LENGTH:
		submission_rejected.emit(REJECT_REASON_NEED_5_LETTERS)
		return {}

	var word: String = get_staged_word()
	var word_bank: Node = _resolve_word_bank()
	if word_bank == null:
		push_error("GameSession: WordBank is unavailable; cannot validate word '%s'." % word)
		submission_rejected.emit(REJECT_REASON_NO_WORD_BANK)
		return {}

	var is_valid: bool = bool(word_bank.call("is_valid_word", word))
	if not is_valid:
		submission_rejected.emit(REJECT_REASON_INVALID_WORD)
		return {}

	var bonus_slot: int = _active_2x_slot
	var tile_sum: int = 0
	var bonus_points: int = 0
	for i: int in range(WORD_LENGTH):
		var letter: String = _staged_tiles[i]["letter"] as String
		var points: int = LetterBagScript.get_letter_points(letter)
		tile_sum += points
		if i == bonus_slot:
			bonus_points = points

	var word_score: int = BASE_WORD_BONUS + tile_sum + bonus_points
	var entry: Dictionary = {
		"word": word,
		"score": word_score,
		"bonus_slot": bonus_slot,
	}

	_score += word_score
	_word_history.append(entry)

	for i: int in range(WORD_LENGTH):
		_staged_tiles[i] = _make_empty_stage_slot()

	_active_2x_slot = (_active_2x_slot + 1) % WORD_LENGTH
	_refill_empty_rack_slots()

	var completed: bool = _check_auto_complete()
	print_debug("GameSession: Submitted '%s' for %d pts (2x slot %d, score=%d, bag=%d)." % [word, word_score, bonus_slot, _score, _letter_bag.remaining_count()])
	word_submitted.emit(entry.duplicate())
	state_changed.emit()
	if completed:
		run_completed.emit(build_run_summary())

	return entry.duplicate()


## Swaps the rack tile at `rack_index` back into the bag and draws 1 replacement tile.
## Preserves bag count and Full Bag Clear eligibility.
func swap_rack_tile(rack_index: int) -> bool:
	if not can_swap():
		return false
	if rack_index < 0 or rack_index >= RACK_SIZE:
		return false

	var old_letter: String = _rack_tiles[rack_index]
	if old_letter.is_empty():
		return false

	var replacement: String = _letter_bag.swap_tile(old_letter)
	if replacement.is_empty():
		return false

	_swaps_remaining -= 1
	_rack_tiles[rack_index] = replacement
	print_debug("GameSession: Swapped rack slot %d ('%s' -> '%s', swaps_left=%d)." % [rack_index, old_letter, replacement, _swaps_remaining])
	state_changed.emit()
	return true


## Swaps a staged tile at `stage_index` back into the bag, clears its stage slot,
## and places the replacement tile into the tile's origin rack slot.
func swap_stage_tile(stage_index: int) -> bool:
	if not can_swap():
		return false
	if stage_index < 0 or stage_index >= WORD_LENGTH:
		return false

	var slot: Dictionary = _staged_tiles[stage_index]
	var old_letter: String = slot["letter"] as String
	if old_letter.is_empty():
		return false

	var origin_rack_index: int = int(slot["origin_rack_index"])
	if origin_rack_index < 0 or origin_rack_index >= RACK_SIZE:
		push_error("GameSession: Stage slot %d has invalid origin_rack_index %d during swap." % [stage_index, origin_rack_index])
		return false
	if not _rack_tiles[origin_rack_index].is_empty():
		push_error("GameSession: Origin rack slot %d is unexpectedly occupied during swap." % origin_rack_index)
		return false

	var replacement: String = _letter_bag.swap_tile(old_letter)
	if replacement.is_empty():
		return false

	_swaps_remaining -= 1
	_staged_tiles[stage_index] = _make_empty_stage_slot()
	_rack_tiles[origin_rack_index] = replacement
	print_debug("GameSession: Swapped stage slot %d ('%s' -> '%s' into rack %d, swaps_left=%d)." % [stage_index, old_letter, replacement, origin_rack_index, _swaps_remaining])
	state_changed.emit()
	return true


## Permanently discards the rack tile at `rack_index`, increments `discards_used`,
## draws a replacement if the bag is non-empty, and evaluates automatic run completion.
func discard_rack_tile(rack_index: int) -> bool:
	if not can_discard():
		return false
	if rack_index < 0 or rack_index >= RACK_SIZE:
		return false

	var old_letter: String = _rack_tiles[rack_index]
	if old_letter.is_empty():
		return false

	_discards_used += 1
	if not _letter_bag.is_empty():
		_rack_tiles[rack_index] = _letter_bag.draw_one()
	else:
		_rack_tiles[rack_index] = ""

	var completed: bool = _check_auto_complete()
	print_debug("GameSession: Discarded rack slot %d ('%s', discards_used=%d, bag=%d)." % [rack_index, old_letter, _discards_used, _letter_bag.remaining_count()])
	state_changed.emit()
	if completed:
		run_completed.emit(build_run_summary())
	return true


## Permanently discards the staged tile at `stage_index`, clears the stage slot,
## refills its origin rack slot if the bag is non-empty, and checks auto-completion.
func discard_stage_tile(stage_index: int) -> bool:
	if not can_discard():
		return false
	if stage_index < 0 or stage_index >= WORD_LENGTH:
		return false

	var slot: Dictionary = _staged_tiles[stage_index]
	var old_letter: String = slot["letter"] as String
	if old_letter.is_empty():
		return false

	var origin_rack_index: int = int(slot["origin_rack_index"])
	if origin_rack_index < 0 or origin_rack_index >= RACK_SIZE:
		push_error("GameSession: Stage slot %d has invalid origin_rack_index %d during discard." % [stage_index, origin_rack_index])
		return false
	if not _rack_tiles[origin_rack_index].is_empty():
		push_error("GameSession: Origin rack slot %d is unexpectedly occupied during discard." % origin_rack_index)
		return false

	_discards_used += 1
	_staged_tiles[stage_index] = _make_empty_stage_slot()
	if not _letter_bag.is_empty():
		_rack_tiles[origin_rack_index] = _letter_bag.draw_one()

	var completed: bool = _check_auto_complete()
	print_debug("GameSession: Discarded stage slot %d ('%s', discards_used=%d, bag=%d)." % [stage_index, old_letter, _discards_used, _letter_bag.remaining_count()])
	state_changed.emit()
	if completed:
		run_completed.emit(build_run_summary())
	return true


## Visually permutes unstaged rack tiles without spending charges, touching LetterBag,
## or rotating `active_2x_slot`. Staged tiles keep their exact origin rack slots empty.
func shuffle_rack() -> void:
	if _status != STATUS_IN_PROGRESS:
		return

	var unstaged_indices: Array[int] = []
	var original_letters: Array[String] = []
	var unique_letters: Dictionary = {}

	for i: int in range(RACK_SIZE):
		var letter: String = _rack_tiles[i]
		if not letter.is_empty():
			unstaged_indices.append(i)
			original_letters.append(letter)
			unique_letters[letter] = true

	var count: int = unstaged_indices.size()
	if count >= 2:
		var shuffled: Array[String] = original_letters.duplicate()
		for i: int in range(count - 1, 0, -1):
			var j: int = _shuffle_rng.randi_range(0, i)
			if i != j:
				var temp: String = shuffled[i]
				shuffled[i] = shuffled[j]
				shuffled[j] = temp

		# Guarantee a visible change whenever at least two distinct letters exist on the rack.
		if unique_letters.size() >= 2 and shuffled == original_letters:
			for i: int in range(1, count):
				if shuffled[i] != shuffled[0]:
					var temp: String = shuffled[0]
					shuffled[0] = shuffled[i]
					shuffled[i] = temp
					break

		for i: int in range(count):
			_rack_tiles[unstaged_indices[i]] = shuffled[i]

	state_changed.emit()


## Manually ends an in-progress run without awarding the Full Bag Clear Bonus.
func finish_run() -> void:
	if _status != STATUS_IN_PROGRESS:
		return

	_status = STATUS_COMPLETED
	print_debug("GameSession: Finished %s run manually (score=%d, words=%d)." % [_mode, _score, _word_history.size()])
	state_changed.emit()
	run_completed.emit(build_run_summary())


## Updates the active elapsed time counter in whole seconds (clamped >= 0).
func set_elapsed_seconds(seconds: int) -> void:
	_elapsed_seconds = maxi(0, seconds)


## Serializes the full deterministic session state into a JSON-safe Dictionary.
## Stores 64-bit `rng_seed` and `rng_state` as canonical decimal strings to preserve
## full precision across `JSON.stringify()` / `JSON.parse_string()` (float64).
func to_dict() -> Dictionary:
	var bag_dict: Dictionary = _letter_bag.to_dict()
	var staged_copy: Array[Dictionary] = []
	for slot: Dictionary in _staged_tiles:
		staged_copy.append({
			"letter": slot["letter"] as String,
			"origin_rack_index": int(slot["origin_rack_index"]),
		})

	var history_copy: Array[Dictionary] = []
	for entry: Dictionary in _word_history:
		history_copy.append({
			"word": entry["word"] as String,
			"score": int(entry["score"]),
			"bonus_slot": int(entry["bonus_slot"]),
		})

	var bag_tiles_copy: Array[String] = _letter_bag.peek_remaining()
	var rack_tiles_copy: Array[String] = _rack_tiles.duplicate()

	return {
		"schema_version": SCHEMA_VERSION,
		"mode": _mode,
		"utc_date": _utc_date,
		"rng_seed": str(int(bag_dict["rng_seed"])),
		"rng_state": str(int(bag_dict["rng_state"])),
		"bag_tiles": bag_tiles_copy,
		"rack_tiles": rack_tiles_copy,
		"staged_tiles": staged_copy,
		"score": _score,
		"word_history": history_copy,
		"active_2x_slot": _active_2x_slot,
		"swaps_remaining": _swaps_remaining,
		"discards_used": _discards_used,
		"elapsed_seconds": _elapsed_seconds,
		"status": _status,
		"full_bag_cleared": _full_bag_cleared,
	}


## Atomically validates and restores complete session state from `data`.
## Accepts `rng_seed` and `rng_state` as decimal strings, `int`, or integral floats.
## Returns false without modifying existing state if any field is missing or invalid.
func from_dict(data: Dictionary) -> bool:
	for required_key: String in REQUIRED_SERIALIZATION_KEYS:
		if not data.has(required_key):
			push_warning("GameSession: from_dict() missing required key '%s'." % required_key)
			return false

	var schema_parsed: Dictionary = _parse_int64_variant(data["schema_version"], false)
	if not bool(schema_parsed["ok"]) or int(schema_parsed["value"]) != SCHEMA_VERSION:
		push_warning("GameSession: from_dict() rejected unsupported schema_version.")
		return false

	if typeof(data["mode"]) != TYPE_STRING:
		push_warning("GameSession: from_dict() rejected non-String mode.")
		return false
	var parsed_mode: String = data["mode"] as String
	if parsed_mode != MODE_DAILY and parsed_mode != MODE_FREE_PLAY:
		push_warning("GameSession: from_dict() rejected invalid mode '%s'." % parsed_mode)
		return false

	if typeof(data["utc_date"]) != TYPE_STRING:
		push_warning("GameSession: from_dict() rejected non-String utc_date.")
		return false
	var parsed_utc_date: String = data["utc_date"] as String

	var seed_parsed: Dictionary = _parse_int64_variant(data["rng_seed"], true)
	var state_parsed: Dictionary = _parse_int64_variant(data["rng_state"], true)
	if not bool(seed_parsed["ok"]) or not bool(state_parsed["ok"]):
		push_warning("GameSession: from_dict() rejected invalid rng_seed/rng_state.")
		return false

	if not (data["bag_tiles"] is Array):
		push_warning("GameSession: from_dict() rejected non-Array bag_tiles.")
		return false
	var raw_bag_tiles: Array = data["bag_tiles"] as Array

	var restored_bag: LetterBag = LetterBagScript.new() as LetterBag
	var bag_payload: Dictionary = {
		"tiles": raw_bag_tiles,
		"rng_seed": int(seed_parsed["value"]),
		"rng_state": int(state_parsed["value"]),
	}
	if not restored_bag.from_dict(bag_payload):
		push_warning("GameSession: from_dict() failed to restore LetterBag state.")
		return false

	if not (data["rack_tiles"] is Array):
		push_warning("GameSession: from_dict() rejected non-Array rack_tiles.")
		return false
	var raw_rack: Array = data["rack_tiles"] as Array
	if raw_rack.size() != RACK_SIZE:
		push_warning("GameSession: from_dict() expected %d rack_tiles, got %d." % [RACK_SIZE, raw_rack.size()])
		return false

	var parsed_rack: Array[String] = []
	var rack_tile_count: int = 0
	for item: Variant in raw_rack:
		if typeof(item) != TYPE_STRING:
			push_warning("GameSession: from_dict() rejected non-String rack tile.")
			return false
		var letter: String = item as String
		if not letter.is_empty():
			if not _is_valid_letter(letter):
				push_warning("GameSession: from_dict() rejected invalid rack letter '%s'." % letter)
				return false
			rack_tile_count += 1
		parsed_rack.append(letter)

	if not (data["staged_tiles"] is Array):
		push_warning("GameSession: from_dict() rejected non-Array staged_tiles.")
		return false
	var raw_staged: Array = data["staged_tiles"] as Array
	if raw_staged.size() != WORD_LENGTH:
		push_warning("GameSession: from_dict() expected %d staged_tiles, got %d." % [WORD_LENGTH, raw_staged.size()])
		return false

	var parsed_staged: Array[Dictionary] = []
	var used_origins: Dictionary = {}
	var staged_tile_count: int = 0
	for item: Variant in raw_staged:
		if not (item is Dictionary):
			push_warning("GameSession: from_dict() rejected non-Dictionary staged slot.")
			return false
		var slot: Dictionary = item as Dictionary
		if not slot.has("letter") or not slot.has("origin_rack_index"):
			push_warning("GameSession: from_dict() rejected staged slot missing keys.")
			return false
		if typeof(slot["letter"]) != TYPE_STRING:
			push_warning("GameSession: from_dict() rejected staged slot with non-String letter.")
			return false
		var letter: String = slot["letter"] as String
		var origin_parsed: Dictionary = _parse_int64_variant(slot["origin_rack_index"], false)
		if not bool(origin_parsed["ok"]):
			push_warning("GameSession: from_dict() rejected staged slot with invalid origin_rack_index.")
			return false
		var origin_idx: int = int(origin_parsed["value"])

		if letter.is_empty():
			if origin_idx != -1:
				push_warning("GameSession: from_dict() rejected empty staged slot with origin_rack_index %d." % origin_idx)
				return false
		else:
			if not _is_valid_letter(letter):
				push_warning("GameSession: from_dict() rejected invalid staged letter '%s'." % letter)
				return false
			if origin_idx < 0 or origin_idx >= RACK_SIZE:
				push_warning("GameSession: from_dict() rejected staged origin_rack_index %d out of range." % origin_idx)
				return false
			if used_origins.has(origin_idx):
				push_warning("GameSession: from_dict() rejected duplicate staged origin_rack_index %d." % origin_idx)
				return false
			if not parsed_rack[origin_idx].is_empty():
				push_warning("GameSession: from_dict() rejected staged origin_rack_index %d while rack slot is occupied." % origin_idx)
				return false
			used_origins[origin_idx] = true
			staged_tile_count += 1

		parsed_staged.append(_make_stage_slot(letter, origin_idx))

	if restored_bag.remaining_count() + rack_tile_count + staged_tile_count > LetterBagScript.TOTAL_TILES:
		push_warning("GameSession: from_dict() rejected tile total exceeding %d." % LetterBagScript.TOTAL_TILES)
		return false

	var score_parsed: Dictionary = _parse_int64_variant(data["score"], false)
	var active_slot_parsed: Dictionary = _parse_int64_variant(data["active_2x_slot"], false)
	var swaps_parsed: Dictionary = _parse_int64_variant(data["swaps_remaining"], false)
	var discards_parsed: Dictionary = _parse_int64_variant(data["discards_used"], false)
	var elapsed_parsed: Dictionary = _parse_int64_variant(data["elapsed_seconds"], false)

	if not bool(score_parsed["ok"]) or int(score_parsed["value"]) < 0:
		push_warning("GameSession: from_dict() rejected invalid score.")
		return false
	if not bool(active_slot_parsed["ok"]) or int(active_slot_parsed["value"]) < 0 or int(active_slot_parsed["value"]) >= WORD_LENGTH:
		push_warning("GameSession: from_dict() rejected invalid active_2x_slot.")
		return false
	if not bool(swaps_parsed["ok"]) or int(swaps_parsed["value"]) < 0 or int(swaps_parsed["value"]) > INITIAL_SWAPS:
		push_warning("GameSession: from_dict() rejected invalid swaps_remaining.")
		return false
	if not bool(discards_parsed["ok"]) or int(discards_parsed["value"]) < 0:
		push_warning("GameSession: from_dict() rejected invalid discards_used.")
		return false
	if not bool(elapsed_parsed["ok"]) or int(elapsed_parsed["value"]) < 0:
		push_warning("GameSession: from_dict() rejected invalid elapsed_seconds.")
		return false

	if typeof(data["status"]) != TYPE_STRING:
		push_warning("GameSession: from_dict() rejected non-String status.")
		return false
	var parsed_status: String = data["status"] as String
	if parsed_status != STATUS_IN_PROGRESS and parsed_status != STATUS_COMPLETED:
		push_warning("GameSession: from_dict() rejected invalid status '%s'." % parsed_status)
		return false

	if typeof(data["full_bag_cleared"]) != TYPE_BOOL:
		push_warning("GameSession: from_dict() rejected non-bool full_bag_cleared.")
		return false
	var parsed_full_clear: bool = bool(data["full_bag_cleared"])

	if not (data["word_history"] is Array):
		push_warning("GameSession: from_dict() rejected non-Array word_history.")
		return false
	var raw_history: Array = data["word_history"] as Array
	var parsed_history: Array[Dictionary] = []
	for item: Variant in raw_history:
		if not (item is Dictionary):
			push_warning("GameSession: from_dict() rejected non-Dictionary word_history entry.")
			return false
		var entry: Dictionary = item as Dictionary
		if not entry.has("word") or not entry.has("score") or not entry.has("bonus_slot"):
			push_warning("GameSession: from_dict() rejected word_history entry missing keys.")
			return false
		if typeof(entry["word"]) != TYPE_STRING:
			push_warning("GameSession: from_dict() rejected word_history entry with non-String word.")
			return false
		var word: String = entry["word"] as String
		if not _is_valid_five_letter_word(word):
			push_warning("GameSession: from_dict() rejected invalid word_history word '%s'." % word)
			return false
		var entry_score_parsed: Dictionary = _parse_int64_variant(entry["score"], false)
		var entry_slot_parsed: Dictionary = _parse_int64_variant(entry["bonus_slot"], false)
		if not bool(entry_score_parsed["ok"]) or int(entry_score_parsed["value"]) < 0:
			push_warning("GameSession: from_dict() rejected invalid word_history score.")
			return false
		if not bool(entry_slot_parsed["ok"]) or int(entry_slot_parsed["value"]) < 0 or int(entry_slot_parsed["value"]) >= WORD_LENGTH:
			push_warning("GameSession: from_dict() rejected invalid word_history bonus_slot.")
			return false
		parsed_history.append({
			"word": word,
			"score": int(entry_score_parsed["value"]),
			"bonus_slot": int(entry_slot_parsed["value"]),
		})

	_mode = parsed_mode
	_utc_date = parsed_utc_date
	_letter_bag = restored_bag
	_rack_tiles = parsed_rack
	_staged_tiles = parsed_staged
	_score = int(score_parsed["value"])
	_word_history = parsed_history
	_active_2x_slot = int(active_slot_parsed["value"])
	_swaps_remaining = int(swaps_parsed["value"])
	_discards_used = int(discards_parsed["value"])
	_elapsed_seconds = int(elapsed_parsed["value"])
	_status = parsed_status
	_full_bag_cleared = parsed_full_clear

	state_changed.emit()
	return true


## Builds a snapshot summary dictionary for Game Over UI, StatsManager, DailyManager, and sharing.
func build_run_summary() -> Dictionary:
	var best_word: Dictionary = {}
	var best_score: int = -1
	for entry: Dictionary in _word_history:
		var entry_score: int = int(entry["score"])
		if entry_score > best_score:
			best_score = entry_score
			best_word = {
				"word": entry["word"] as String,
				"score": entry_score,
				"bonus_slot": int(entry["bonus_slot"]),
			}

	return {
		"mode": _mode,
		"utc_date": _utc_date,
		"score": _score,
		"words_built": _word_history.size(),
		"best_word": best_word,
		"elapsed_seconds": _elapsed_seconds,
		"discards_used": _discards_used,
		"swaps_used": INITIAL_SWAPS - _swaps_remaining,
		"swaps_remaining": _swaps_remaining,
		"full_bag_cleared": _full_bag_cleared,
		"full_bag_clear_bonus": FULL_BAG_CLEAR_BONUS if _full_bag_cleared else 0,
		"bag_remaining": _letter_bag.remaining_count(),
		"playable_tiles": get_playable_tile_count(),
		"word_history": get_word_history(),
		"status": _status,
	}


func get_mode() -> String:
	return _mode


func get_utc_date() -> String:
	return _utc_date


func get_status() -> String:
	return _status


func is_in_progress() -> bool:
	return _status == STATUS_IN_PROGRESS


func get_score() -> int:
	return _score


func get_active_2x_slot() -> int:
	return _active_2x_slot


func get_swaps_remaining() -> int:
	return _swaps_remaining


func get_discards_used() -> int:
	return _discards_used


func get_elapsed_seconds() -> int:
	return _elapsed_seconds


func is_full_bag_cleared() -> bool:
	return _full_bag_cleared


func can_swap() -> bool:
	return _status == STATUS_IN_PROGRESS and _swaps_remaining > 0 and not _letter_bag.is_empty()


func can_discard() -> bool:
	return _status == STATUS_IN_PROGRESS and get_playable_tile_count() > 0


func get_bag_remaining() -> int:
	return _letter_bag.remaining_count()


func get_bag_tiles() -> Array[String]:
	return _letter_bag.peek_remaining()


func get_rack_tiles() -> Array[String]:
	var copy: Array[String] = _rack_tiles.duplicate()
	return copy


func get_rack_tile(rack_index: int) -> String:
	if rack_index < 0 or rack_index >= RACK_SIZE:
		return ""
	return _rack_tiles[rack_index]


func get_staged_tiles() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for slot: Dictionary in _staged_tiles:
		copy.append({
			"letter": slot["letter"] as String,
			"origin_rack_index": int(slot["origin_rack_index"]),
		})
	return copy


func get_staged_tile(stage_index: int) -> Dictionary:
	if stage_index < 0 or stage_index >= WORD_LENGTH:
		return _make_empty_stage_slot()
	var slot: Dictionary = _staged_tiles[stage_index]
	return {
		"letter": slot["letter"] as String,
		"origin_rack_index": int(slot["origin_rack_index"]),
	}


func get_staged_count() -> int:
	var count: int = 0
	for slot: Dictionary in _staged_tiles:
		if not (slot["letter"] as String).is_empty():
			count += 1
	return count


func get_staged_word() -> String:
	var result: String = ""
	for slot: Dictionary in _staged_tiles:
		result += slot["letter"] as String
	return result


func get_playable_tile_count() -> int:
	var total: int = 0
	for letter: String in _rack_tiles:
		if not letter.is_empty():
			total += 1
	total += get_staged_count()
	return total


func get_word_history() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for entry: Dictionary in _word_history:
		copy.append({
			"word": entry["word"] as String,
			"score": int(entry["score"]),
			"bonus_slot": int(entry["bonus_slot"]),
		})
	return copy


func get_words_built() -> int:
	return _word_history.size()


func get_rng_seed() -> int:
	return int(_letter_bag.to_dict()["rng_seed"])


func get_rng_state() -> int:
	return int(_letter_bag.to_dict()["rng_state"])


func _reset_empty_slots() -> void:
	_rack_tiles.clear()
	for _i: int in range(RACK_SIZE):
		_rack_tiles.append("")

	_staged_tiles.clear()
	for _i: int in range(WORD_LENGTH):
		_staged_tiles.append(_make_empty_stage_slot())


func _find_leftmost_empty_stage_slot() -> int:
	for i: int in range(WORD_LENGTH):
		if (_staged_tiles[i]["letter"] as String).is_empty():
			return i
	return -1


func _refill_empty_rack_slots() -> void:
	for i: int in range(RACK_SIZE):
		if _rack_tiles[i].is_empty() and not _letter_bag.is_empty():
			_rack_tiles[i] = _letter_bag.draw_one()


func _check_auto_complete() -> bool:
	if _status != STATUS_IN_PROGRESS:
		return false

	var bag_remaining: int = _letter_bag.remaining_count()
	var playable_tiles: int = get_playable_tile_count()
	if bag_remaining > 0 or playable_tiles >= WORD_LENGTH:
		return false

	if (
		_word_history.size() == FULL_BAG_CLEAR_WORDS
		and _discards_used == 0
		and bag_remaining == 0
		and playable_tiles == 0
	):
		_full_bag_cleared = true
		_score += FULL_BAG_CLEAR_BONUS

	_status = STATUS_COMPLETED
	print_debug("GameSession: Auto-completed run (score=%d, words=%d, full_clear=%s)." % [_score, _word_history.size(), str(_full_bag_cleared)])
	return true


func _resolve_word_bank() -> Node:
	if _word_bank != null and is_instance_valid(_word_bank) and _word_bank.has_method("is_valid_word"):
		return _word_bank

	var main_loop: MainLoop = Engine.get_main_loop()
	if main_loop is SceneTree:
		var tree: SceneTree = main_loop as SceneTree
		var candidate: Node = tree.root.get_node_or_null("WordBank")
		if candidate != null and candidate.has_method("is_valid_word"):
			return candidate

	return null


static func _make_empty_stage_slot() -> Dictionary:
	return {
		"letter": "",
		"origin_rack_index": -1,
	}


static func _make_stage_slot(letter: String, origin_rack_index: int) -> Dictionary:
	return {
		"letter": letter,
		"origin_rack_index": origin_rack_index,
	}


static func _is_valid_letter(letter: String) -> bool:
	if letter.length() != 1:
		return false
	var code_point: int = letter.unicode_at(0)
	return code_point >= ASCII_UPPER_A and code_point <= ASCII_UPPER_Z


static func _is_valid_five_letter_word(word: String) -> bool:
	if word.length() != WORD_LENGTH:
		return false
	for i: int in range(WORD_LENGTH):
		var code_point: int = word.unicode_at(i)
		if code_point < ASCII_UPPER_A or code_point > ASCII_UPPER_Z:
			return false
	return true


static func _parse_int64_variant(value: Variant, allow_string: bool) -> Dictionary:
	var value_type: int = typeof(value)
	if value_type == TYPE_INT:
		return {"ok": true, "value": value as int}
	if value_type == TYPE_FLOAT:
		var float_value: float = value as float
		if (
			is_finite(float_value)
			and floor(float_value) == float_value
			and float_value >= MIN_INT64_FLOAT
			and float_value < EXCLUSIVE_MAX_INT64_FLOAT
		):
			return {"ok": true, "value": int(float_value)}
		return {"ok": false, "value": 0}
	if allow_string and value_type == TYPE_STRING:
		var text: String = value as String
		if text.is_empty() or not text.is_valid_int():
			return {"ok": false, "value": 0}
		var parsed: int = text.to_int()
		# Reject overflow/clamping and non-canonical forms such as "+1", "007", or "-0".
		if str(parsed) != text:
			return {"ok": false, "value": 0}
		return {"ok": true, "value": parsed}
	return {"ok": false, "value": 0}
