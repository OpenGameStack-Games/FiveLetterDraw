extends "res://tests/test_base.gd"

## Unit tests for GameSession run state machine, scoring, tactical actions,
## lossless JSON serialization, and GameManagerAutoLoad signal coordination.

const GameSessionScript: GDScript = preload("res://scripts/game_session.gd")
const GameManagerScript: GDScript = preload("res://autoloads/game_manager.gd")
const LetterBagScript: GDScript = preload("res://scripts/letter_bag.gd")
const WordBankScript: GDScript = preload("res://autoloads/word_bank.gd")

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


class TrackingWordBank extends Node:
	var queried_words: Array[String] = []
	var accept_all: bool = false

	func is_valid_word(word: String) -> bool:
		var normalized: String = word.strip_edges().to_upper()
		queried_words.append(normalized)
		return accept_all or normalized == "APPLE"


var _accept_all_bank: AcceptAllWordBank = null
var _real_word_bank: WordBankAutoLoad = null
var _game_manager: GameManagerAutoLoad = null
var _session: GameSession = null


func before_each() -> void:
	_accept_all_bank = AcceptAllWordBank.new()
	_real_word_bank = WordBankScript.new() as WordBankAutoLoad
	_game_manager = GameManagerScript.new() as GameManagerAutoLoad
	_session = GameSessionScript.new(_accept_all_bank) as GameSession


func after_each() -> void:
	_session = null

	if _game_manager != null:
		if _game_manager.get_parent() != null:
			_game_manager.get_parent().remove_child(_game_manager)
		_game_manager.free()
		_game_manager = null

	if _real_word_bank != null:
		if _real_word_bank.get_parent() != null:
			_real_word_bank.get_parent().remove_child(_real_word_bank)
		_real_word_bank.free()
		_real_word_bank = null

	if _accept_all_bank != null:
		if _accept_all_bank.get_parent() != null:
			_accept_all_bank.get_parent().remove_child(_accept_all_bank)
		_accept_all_bank.free()
		_accept_all_bank = null


func test_autoload_registration_and_file_existence() -> void:
	assert_file_exists("res://scripts/game_session.gd", "GameSession script must exist.")
	assert_file_exists("res://autoloads/game_manager.gd", "GameManager autoload script must exist.")

	var project_file: FileAccess = FileAccess.open("res://project.godot", FileAccess.READ)
	assert_not_null(project_file, "project.godot should be readable.")
	if project_file != null:
		var project_text: String = project_file.get_as_text()
		project_file.close()
		assert_contains(
			project_text,
			"GameManager=\"*res://autoloads/game_manager.gd\"",
			"project.godot must register GameManager autoload pointing to res://autoloads/game_manager.gd."
		)


func test_initial_run_state_daily_and_free_play() -> void:
	var state_changes: Array[int] = [0]
	_session.state_changed.connect(func() -> void: state_changes[0] += 1)

	_session.start_new_run(GameSessionScript.MODE_DAILY, 20261223, "2026-12-23")
	assert_eq(state_changes[0], 1, "start_new_run() must emit state_changed once.")
	assert_eq(_session.get_mode(), GameSessionScript.MODE_DAILY, "Mode must match daily.")
	assert_eq(_session.get_utc_date(), "2026-12-23", "UTC date must match.")
	assert_eq(_session.get_status(), GameSessionScript.STATUS_IN_PROGRESS, "Initial status must be IN_PROGRESS.")
	assert_true(_session.is_in_progress(), "is_in_progress() must return true.")
	assert_eq(_session.get_bag_remaining(), 88, "88 tiles must remain after opening 12-tile draw.")
	assert_eq(_session.get_rack_tiles().size(), 12, "Rack must contain exactly 12 slots.")
	for letter: String in _session.get_rack_tiles():
		assert_eq(letter.length(), 1, "Every initial rack slot must hold a single letter.")
	assert_eq(_session.get_staged_tiles().size(), 5, "Word Stage must have exactly 5 slots.")
	assert_eq(_session.get_staged_count(), 0, "Word Stage must start empty.")
	assert_eq(_session.get_score(), 0, "Initial score must be 0.")
	assert_eq(_session.get_active_2x_slot(), 0, "Initial active_2x_slot must be Slot 1 (index 0).")
	assert_eq(_session.get_swaps_remaining(), 3, "Initial swaps_remaining must be 3.")
	assert_eq(_session.get_discards_used(), 0, "Initial discards_used must be 0.")
	assert_eq(_session.get_elapsed_seconds(), 0, "Initial elapsed_seconds must be 0.")
	assert_eq(_session.get_words_built(), 0, "Initial word_history must be empty.")
	assert_false(_session.is_full_bag_cleared(), "Initial full_bag_cleared must be false.")
	assert_true(_session.can_swap(), "Swap must be available at run start.")
	assert_true(_session.can_discard(), "Discard must be available at run start.")

	var free_play_copy: GameSession = GameSessionScript.new(_accept_all_bank) as GameSession
	free_play_copy.start_new_run(GameSessionScript.MODE_FREE_PLAY, 20261223)
	assert_eq(free_play_copy.get_mode(), GameSessionScript.MODE_FREE_PLAY, "Mode must match free_play.")
	assert_eq(free_play_copy.get_utc_date(), "", "Free Play default utc_date must be empty.")
	assert_eq(free_play_copy.get_rack_tiles(), _session.get_rack_tiles(), "Identical seeds must yield identical opening racks.")
	assert_eq(free_play_copy.get_bag_tiles(), _session.get_bag_tiles(), "Identical seeds must yield identical remaining bags.")


func test_stage_unstage_origin_preservation_backspace_and_clear() -> void:
	_session.start_new_run(GameSessionScript.MODE_FREE_PLAY, 10001)
	var opening_rack: Array[String] = _session.get_rack_tiles()

	assert_true(_session.stage_rack_tile(2), "Staging rack index 2 should succeed.")
	assert_true(_session.stage_rack_tile(7), "Staging rack index 7 should succeed.")
	assert_true(_session.stage_rack_tile(0), "Staging rack index 0 should succeed.")
	assert_true(_session.stage_rack_tile(11), "Staging rack index 11 should succeed.")
	assert_false(_session.stage_rack_tile(2), "Staging an already-empty rack slot must fail.")
	assert_false(_session.stage_rack_tile(-1), "Staging negative index must fail.")
	assert_false(_session.stage_rack_tile(12), "Staging out-of-range index must fail.")

	assert_eq(_session.get_rack_tile(2), "", "Staged rack slot 2 must remain empty.")
	assert_eq(_session.get_rack_tile(7), "", "Staged rack slot 7 must remain empty.")
	assert_eq(_session.get_rack_tile(0), "", "Staged rack slot 0 must remain empty.")
	assert_eq(_session.get_rack_tile(11), "", "Staged rack slot 11 must remain empty.")
	assert_eq(_session.get_rack_tile(3), opening_rack[3], "Neighboring rack slots must not shift.")
	assert_eq(_session.get_staged_count(), 4, "4 tiles should be staged.")
	assert_eq(int(_session.get_staged_tile(1)["origin_rack_index"]), 7, "Stage slot 1 must track origin index 7.")

	# Unstage middle slot (1) and confirm next staged tile fills the leftmost empty slot (1).
	assert_true(_session.unstage_slot(1), "Unstaging slot 1 should succeed.")
	assert_eq(_session.get_rack_tile(7), opening_rack[7], "Unstaged tile must return to exact origin slot 7.")
	assert_eq(_session.get_staged_tile(1)["letter"] as String, "", "Stage slot 1 should be empty.")
	assert_false(_session.unstage_slot(1), "Unstaging an empty slot must fail.")

	assert_true(_session.stage_rack_tile(5), "Staging rack index 5 should succeed.")
	assert_eq(_session.get_staged_tile(1)["letter"] as String, opening_rack[5], "New tile must fill leftmost empty stage slot 1.")
	assert_eq(int(_session.get_staged_tile(1)["origin_rack_index"]), 5, "Refilled stage slot 1 must record origin index 5.")

	# Backspace removes rightmost filled slot (3 -> origin 11).
	assert_true(_session.backspace_stage(), "backspace_stage() should succeed.")
	assert_eq(_session.get_rack_tile(11), opening_rack[11], "Backspace must return rightmost staged tile to origin 11.")
	assert_eq(_session.get_staged_count(), 3, "3 tiles should remain staged after backspace.")

	# Fill all 5 slots and verify a 6th tile is rejected.
	assert_true(_session.stage_rack_tile(4), "Should fill stage slot 3.")
	assert_true(_session.stage_rack_tile(8), "Should fill stage slot 4.")
	assert_eq(_session.get_staged_count(), 5, "All 5 stage slots should be filled.")
	assert_false(_session.stage_rack_tile(1), "Cannot stage a 6th tile when stage is full.")

	# Clear stage returns every tile to its exact origin rack slot.
	_session.clear_stage()
	assert_eq(_session.get_staged_count(), 0, "Stage must be empty after clear_stage().")
	assert_eq(_session.get_rack_tiles(), opening_rack, "Rack must exactly match opening draw after clear_stage().")
	assert_false(_session.backspace_stage(), "backspace_stage() on empty stage must return false.")


func test_rotating_2x_scoring_across_all_five_slots_and_wrap() -> void:
	_session.start_new_run(GameSessionScript.MODE_FREE_PLAY, 202601)

	var submitted_entries: Array[Dictionary] = []
	_session.word_submitted.connect(func(entry: Dictionary) -> void: submitted_entries.append(entry))

	var expected_slots: Array[int] = [0, 1, 2, 3, 4, 0]
	var expected_total_score: int = 0

	for turn: int in range(expected_slots.size()):
		var slot: int = expected_slots[turn]
		assert_eq(_session.get_active_2x_slot(), slot, "active_2x_slot mismatch on turn %d." % turn)

		var letters: Array[String] = []
		for rack_idx: int in range(5):
			letters.append(_session.get_rack_tile(rack_idx))
			assert_true(_session.stage_rack_tile(rack_idx), "Should stage rack slot %d." % rack_idx)

		var expected_word: String = ""
		var tile_sum: int = 0
		for i: int in range(5):
			expected_word += letters[i]
			tile_sum += LetterBagScript.get_letter_points(letters[i])
		var expected_word_score: int = 10 + tile_sum + LetterBagScript.get_letter_points(letters[slot])
		expected_total_score += expected_word_score

		var entry: Dictionary = _session.submit_word()
		assert_eq(entry["word"] as String, expected_word, "Submitted word text mismatch.")
		assert_eq(int(entry["score"]), expected_word_score, "Word score formula mismatch on slot %d." % slot)
		assert_eq(int(entry["bonus_slot"]), slot, "Recorded bonus_slot mismatch.")
		assert_eq(_session.get_score(), expected_total_score, "Cumulative run score mismatch.")
		assert_eq(_session.get_playable_tile_count(), 12, "Rack must refill back to 12 tiles while bag has tiles.")

	assert_eq(submitted_entries.size(), 6, "word_submitted signal should fire 6 times.")
	assert_eq(_session.get_active_2x_slot(), 1, "After 6 words (0..4, 0), active_2x_slot must be 1.")
	assert_eq(_session.get_bag_remaining(), 58, "88 - (6 * 5) = 58 tiles must remain in bag.")


func test_real_wordbank_rejections_and_repeat_words_allowed() -> void:
	assert_true(_real_word_bank.load_words(), "Real WordBank must load res://assets/words/words.txt.")
	_session.set_word_bank(_real_word_bank)

	# Craft deterministic state containing two copies of "APPLE" plus "QXJWK" letters.
	var synthetic: Dictionary = {
		"schema_version": 1,
		"mode": "free_play",
		"utc_date": "",
		"rng_seed": "42",
		"rng_state": "42",
		"bag_tiles": ["E", "A", "I", "O", "U", "T", "R", "S", "N", "L"],
		"rack_tiles": ["A", "P", "P", "L", "E", "A", "P", "P", "L", "E", "Q", "X"],
		"staged_tiles": [
			{"letter": "", "origin_rack_index": -1},
			{"letter": "", "origin_rack_index": -1},
			{"letter": "", "origin_rack_index": -1},
			{"letter": "", "origin_rack_index": -1},
			{"letter": "", "origin_rack_index": -1},
		],
		"score": 0,
		"word_history": [],
		"active_2x_slot": 0,
		"swaps_remaining": 3,
		"discards_used": 0,
		"elapsed_seconds": 0,
		"status": "IN_PROGRESS",
		"full_bag_cleared": false,
	}
	assert_true(_session.from_dict(synthetic), "Synthetic state should restore cleanly.")

	var rejections: Array[String] = []
	var state_changes: Array[int] = [0]
	_session.submission_rejected.connect(func(reason: String) -> void: rejections.append(reason))
	_session.state_changed.connect(func() -> void: state_changes[0] += 1)

	# < 5 letters rejection.
	_session.stage_rack_tile(0)
	_session.stage_rack_tile(1)
	state_changes[0] = 0
	var short_result: Dictionary = _session.submit_word()
	assert_true(short_result.is_empty(), "Short word submission must return empty dict.")
	assert_eq(rejections.size(), 1, "submission_rejected should fire for short word.")
	assert_eq(rejections[0], "need_5_letters", "Rejection reason must be need_5_letters.")
	assert_eq(_session.get_staged_count(), 2, "Staged tiles must remain intact after short rejection.")
	assert_eq(_session.get_active_2x_slot(), 0, "active_2x_slot must not rotate after rejection.")
	assert_eq(state_changes[0], 0, "Rejected submission must not emit state_changed.")

	# Invalid 5-letter word rejection ("QXPPE").
	_session.clear_stage()
	_session.stage_rack_tile(10) # Q
	_session.stage_rack_tile(11) # X
	_session.stage_rack_tile(1)  # P
	_session.stage_rack_tile(2)  # P
	_session.stage_rack_tile(4)  # E
	state_changes[0] = 0
	var invalid_result: Dictionary = _session.submit_word()
	assert_true(invalid_result.is_empty(), "Invalid word submission must return empty dict.")
	assert_eq(rejections[1], "invalid_word", "Rejection reason must be invalid_word.")
	assert_eq(_session.get_staged_word(), "QXPPE", "Staged invalid word must remain intact.")
	assert_eq(_session.get_active_2x_slot(), 0, "active_2x_slot must not rotate after invalid word.")
	assert_eq(state_changes[0], 0, "Invalid submission must not emit state_changed.")

	# First "APPLE": A(1)+P(3)+P(3)+L(1)+E(1) = 9; bonus slot 0 (A=1) => 10 + 9 + 1 = 20.
	_session.clear_stage()
	for idx: int in range(5):
		_session.stage_rack_tile(idx)
	var first_apple: Dictionary = _session.submit_word()
	assert_eq(first_apple["word"] as String, "APPLE", "First APPLE should be accepted.")
	assert_eq(int(first_apple["score"]), 20, "First APPLE with 2x slot 0 (A) must score 20.")
	assert_eq(_session.get_active_2x_slot(), 1, "2x slot must advance to slot 1.")

	# Second "APPLE" in the same run: bonus slot 1 (P=3) => 10 + 9 + 3 = 22.
	for idx: int in range(5, 10):
		_session.stage_rack_tile(idx)
	var second_apple: Dictionary = _session.submit_word()
	assert_eq(second_apple["word"] as String, "APPLE", "Repeating valid word APPLE must be accepted.")
	assert_eq(int(second_apple["score"]), 22, "Second APPLE with 2x slot 1 (P) must score 22.")
	assert_eq(_session.get_score(), 42, "Combined score must equal 42.")
	assert_eq(_session.get_words_built(), 2, "word_history must hold both APPLE entries.")

	# Missing WordBank rejects loudly with no_word_bank without rotating 2x slot.
	_session.set_word_bank(null)
	for idx: int in range(5):
		_session.stage_rack_tile(idx)
	var no_bank_result: Dictionary = _session.submit_word()
	assert_true(no_bank_result.is_empty(), "Missing WordBank must reject submission.")
	assert_eq(rejections[2], "no_word_bank", "Rejection reason must be no_word_bank.")
	assert_eq(_session.get_active_2x_slot(), 2, "active_2x_slot must not rotate when WordBank is missing.")


func test_swap_rack_and_stage_tile_charges_guards_and_determinism() -> void:
	var session_b: GameSession = GameSessionScript.new(_accept_all_bank) as GameSession
	_session.start_new_run(GameSessionScript.MODE_DAILY, 888888, "2026-12-23")
	session_b.start_new_run(GameSessionScript.MODE_DAILY, 888888, "2026-12-23")

	assert_false(_session.swap_rack_tile(-1), "Out-of-range swap must fail.")
	assert_false(_session.swap_rack_tile(12), "Out-of-range swap must fail.")

	# Swap 1: rack slot.
	assert_true(_session.swap_rack_tile(0), "First swap should succeed.")
	assert_true(session_b.swap_rack_tile(0), "Mirror swap should succeed.")
	assert_eq(_session.get_rack_tile(0), session_b.get_rack_tile(0), "Swaps must be deterministic.")
	assert_eq(_session.get_bag_remaining(), 88, "Swap must preserve bag_remaining at 88.")
	assert_eq(_session.get_swaps_remaining(), 2, "Swaps remaining must decrement to 2.")
	assert_eq(_session.get_discards_used(), 0, "Swap must not increment discards_used.")
	assert_eq(_session.get_active_2x_slot(), 0, "Swap must not rotate active_2x_slot.")

	# Swap 2: staged slot auto-unstages replacement back into origin rack slot.
	var staged_origin: int = 4
	assert_true(_session.stage_rack_tile(staged_origin), "Stage rack slot 4.")
	assert_true(_session.swap_stage_tile(0), "Swapping staged slot 0 should succeed.")
	assert_eq(_session.get_staged_count(), 0, "Swapped stage slot must clear.")
	assert_eq(_session.get_rack_tile(staged_origin).length(), 1, "Replacement tile must return to origin rack slot 4.")
	assert_eq(_session.get_bag_remaining(), 88, "Staged swap must preserve bag_remaining at 88.")
	assert_eq(_session.get_swaps_remaining(), 1, "Swaps remaining must decrement to 1.")

	# Swap 3: last charge.
	assert_true(_session.swap_rack_tile(11), "Third swap should succeed.")
	assert_eq(_session.get_swaps_remaining(), 0, "Swaps remaining must reach 0.")
	assert_false(_session.can_swap(), "can_swap() must be false at 0 charges.")

	# Swap 4: rejected because no charges remain.
	var tile_before: String = _session.get_rack_tile(1)
	var bag_before: Array[String] = _session.get_bag_tiles()
	assert_false(_session.swap_rack_tile(1), "Fourth swap must be rejected.")
	assert_eq(_session.get_rack_tile(1), tile_before, "Failed swap must not alter rack.")
	assert_eq(_session.get_bag_tiles(), bag_before, "Failed swap must not alter bag.")

	# Empty-bag swap guard.
	var empty_bag_state: Dictionary = _session.to_dict()
	empty_bag_state["bag_tiles"] = []
	empty_bag_state["swaps_remaining"] = 3
	assert_true(_session.from_dict(empty_bag_state), "Should restore empty-bag state.")
	assert_false(_session.can_swap(), "can_swap() must be false when bag is empty.")
	assert_false(_session.swap_rack_tile(0), "Swap must fail when bag is empty.")


func test_discard_rack_and_stage_unlimited_and_auto_complete() -> void:
	_session.start_new_run(GameSessionScript.MODE_FREE_PLAY, 54321)

	# Burn all swaps first to prove discard still works unlimited times.
	assert_true(_session.swap_rack_tile(0), "Burn swap 1.")
	assert_true(_session.swap_rack_tile(1), "Burn swap 2.")
	assert_true(_session.swap_rack_tile(2), "Burn swap 3.")
	assert_eq(_session.get_swaps_remaining(), 0, "Swaps exhausted.")

	for d: int in range(4):
		assert_true(_session.discard_rack_tile(d), "Discard %d should succeed even with 0 swaps." % (d + 1))
	assert_eq(_session.get_discards_used(), 4, "Unlimited discards must increment past 3.")
	assert_eq(_session.get_bag_remaining(), 84, "Each discard while bag non-empty refills from bag.")
	assert_eq(_session.get_playable_tile_count(), 12, "Rack remains at 12 tiles after refill.")

	# Discard a staged tile.
	assert_true(_session.stage_rack_tile(5), "Stage rack slot 5.")
	assert_true(_session.discard_stage_tile(0), "Discard staged tile should succeed.")
	assert_eq(_session.get_discards_used(), 5, "discards_used must increment to 5.")
	assert_eq(_session.get_staged_count(), 0, "Stage must clear after staged discard.")
	assert_eq(_session.get_rack_tile(5).length(), 1, "Origin rack slot 5 must refill from bag.")
	assert_eq(_session.get_bag_remaining(), 83, "Bag decrements by 1 after refill.")

	# Set up end-of-run with bag empty and 5 playable tiles, then discard 1 -> auto-complete.
	var completed_summaries: Array[Dictionary] = []
	_session.run_completed.connect(func(summary: Dictionary) -> void: completed_summaries.append(summary))

	var endgame_state: Dictionary = _session.to_dict()
	endgame_state["bag_tiles"] = []
	endgame_state["rack_tiles"] = ["A", "E", "I", "O", "U", "", "", "", "", "", "", ""]
	endgame_state["discards_used"] = 1
	assert_true(_session.from_dict(endgame_state), "Endgame state should restore.")

	assert_true(_session.discard_rack_tile(0), "Discarding with 0 bag and 5 tiles should succeed.")
	assert_eq(_session.get_playable_tile_count(), 4, "4 tiles should remain.")
	assert_eq(_session.get_status(), GameSessionScript.STATUS_COMPLETED, "Run must auto-complete when bag=0 and playable<5.")
	assert_false(_session.is_full_bag_cleared(), "Discard forfeits Full Bag Clear bonus.")
	assert_eq(completed_summaries.size(), 1, "run_completed must emit once on auto-completion.")
	assert_eq(int(completed_summaries[0]["full_bag_clear_bonus"]), 0, "Full Bag Clear bonus must be 0.")
	assert_false(_session.can_discard(), "Discard must be disabled after completion.")


func test_shuffle_rack_preserves_staged_origins_bag_and_charges() -> void:
	_session.start_new_run(GameSessionScript.MODE_FREE_PLAY, 777123)
	assert_true(_session.stage_rack_tile(1), "Stage slot 1.")
	assert_true(_session.stage_rack_tile(9), "Stage slot 9.")

	var rack_before: Array[String] = _session.get_rack_tiles()
	var bag_before: Array[String] = _session.get_bag_tiles()
	var seed_before: int = _session.get_rng_seed()
	var state_before: int = _session.get_rng_state()
	var multiset_before: Dictionary = _count_non_empty_letters(rack_before)

	_session.shuffle_rack()

	var rack_after: Array[String] = _session.get_rack_tiles()
	assert_eq(rack_after[1], "", "Origin slot 1 for staged tile must remain empty after shuffle.")
	assert_eq(rack_after[9], "", "Origin slot 9 for staged tile must remain empty after shuffle.")
	assert_eq(_count_non_empty_letters(rack_after), multiset_before, "Shuffle must conserve exact unstaged tile multiset.")
	assert_ne(rack_after, rack_before, "Shuffle must visibly change unstaged rack order when distinct letters exist.")
	assert_eq(_session.get_bag_tiles(), bag_before, "Shuffle must not alter LetterBag order.")
	assert_eq(_session.get_rng_seed(), seed_before, "Shuffle must not alter LetterBag RNG seed.")
	assert_eq(_session.get_rng_state(), state_before, "Shuffle must not alter LetterBag RNG state.")
	assert_eq(_session.get_swaps_remaining(), 3, "Shuffle must not spend Swap charges.")
	assert_eq(_session.get_discards_used(), 0, "Shuffle must not increment discards_used.")
	assert_eq(_session.get_active_2x_slot(), 0, "Shuffle must not rotate active_2x_slot.")

	_session.clear_stage()
	assert_eq(_session.get_playable_tile_count(), 12, "Unstaging after shuffle must restore all 12 tiles cleanly.")


func test_full_bag_clear_20_words_awards_100_bonus_and_discard_forfeits() -> void:
	_session.start_new_run(GameSessionScript.MODE_FREE_PLAY, 99999)

	# Perform 1 swap to prove Swap keeps Full Bag Clear eligibility alive.
	assert_true(_session.swap_rack_tile(0), "Swap must preserve Full Bag Clear eligibility.")

	var completed_summaries: Array[Dictionary] = []
	_session.run_completed.connect(func(summary: Dictionary) -> void: completed_summaries.append(summary))

	var sum_of_word_scores: int = 0
	for word_num: int in range(19):
		sum_of_word_scores += _play_next_five_rack_tiles(_session)
		assert_eq(_session.get_status(), GameSessionScript.STATUS_IN_PROGRESS, "Run must stay IN_PROGRESS after word %d." % (word_num + 1))

	assert_eq(_session.get_bag_remaining(), 0, "Bag must be empty after 19 words (95 tiles used + 5 left).")
	assert_eq(_session.get_playable_tile_count(), 5, "Exactly 5 playable tiles must remain before word 20.")
	assert_false(_session.is_full_bag_cleared(), "Full Bag Clear must not trigger before word 20.")

	sum_of_word_scores += _play_next_five_rack_tiles(_session)
	assert_eq(_session.get_bag_remaining(), 0, "Bag must be empty after word 20.")
	assert_eq(_session.get_playable_tile_count(), 0, "0 playable tiles must remain after word 20.")
	assert_eq(_session.get_words_built(), 20, "20 words must be recorded.")
	assert_eq(_session.get_discards_used(), 0, "discards_used must be 0.")
	assert_true(_session.is_full_bag_cleared(), "full_bag_cleared must be true after 20-word clean sweep.")
	assert_eq(_session.get_status(), GameSessionScript.STATUS_COMPLETED, "Run must auto-complete after word 20.")
	assert_eq(_session.get_score(), sum_of_word_scores + 100, "Full Bag Clear must add +100 bonus to score.")
	assert_eq(completed_summaries.size(), 1, "run_completed must fire once.")
	assert_eq(int(completed_summaries[0]["full_bag_clear_bonus"]), 100, "Summary must report +100 bonus.")
	assert_true(bool(completed_summaries[0]["full_bag_cleared"]), "Summary must report full_bag_cleared=true.")

	# Second run with 1 discard + 19 words must auto-complete WITHOUT +100 bonus.
	var discard_session: GameSession = GameSessionScript.new(_accept_all_bank) as GameSession
	discard_session.start_new_run(GameSessionScript.MODE_FREE_PLAY, 99999)
	assert_true(discard_session.discard_rack_tile(0), "Discard 1 tile.")
	var discard_score_sum: int = 0
	for _i: int in range(19):
		discard_score_sum += _play_next_five_rack_tiles(discard_session)
	assert_eq(discard_session.get_bag_remaining(), 0, "Bag must be empty after 1 discard + 19 words.")
	assert_eq(discard_session.get_playable_tile_count(), 4, "4 tiles must remain after 1 discard + 19 words.")
	assert_eq(discard_session.get_status(), GameSessionScript.STATUS_COMPLETED, "Run must auto-complete at 4 remaining tiles.")
	assert_false(discard_session.is_full_bag_cleared(), "Discard must forfeit Full Bag Clear bonus.")
	assert_eq(discard_session.get_score(), discard_score_sum, "Score must exclude +100 Full Bag Clear bonus.")


func test_manual_finish_run_is_idempotent_and_blocks_mutations() -> void:
	_session.start_new_run(GameSessionScript.MODE_FREE_PLAY, 123123)
	var word_score: int = _play_next_five_rack_tiles(_session)
	_session.set_elapsed_seconds(95)

	var summaries: Array[Dictionary] = []
	_session.run_completed.connect(func(summary: Dictionary) -> void: summaries.append(summary))

	_session.finish_run()
	assert_eq(_session.get_status(), GameSessionScript.STATUS_COMPLETED, "finish_run() must mark COMPLETED.")
	assert_false(_session.is_full_bag_cleared(), "Manual finish must not award Full Bag Clear.")
	assert_eq(summaries.size(), 1, "run_completed must emit once.")
	assert_eq(int(summaries[0]["score"]), word_score, "Summary score must match.")
	assert_eq(int(summaries[0]["words_built"]), 1, "Summary words_built must match.")
	assert_eq(int(summaries[0]["elapsed_seconds"]), 95, "Summary elapsed_seconds must match.")
	assert_eq(int((summaries[0]["best_word"] as Dictionary)["score"]), word_score, "Summary best_word must match.")

	# Second finish_run() must be a no-op.
	_session.finish_run()
	assert_eq(summaries.size(), 1, "Repeated finish_run() must not double-emit run_completed.")

	# Post-completion mutations must be blocked.
	var rack_snapshot: Array[String] = _session.get_rack_tiles()
	assert_false(_session.stage_rack_tile(0), "Cannot stage after completion.")
	assert_false(_session.swap_rack_tile(0), "Cannot swap after completion.")
	assert_false(_session.discard_rack_tile(0), "Cannot discard after completion.")
	assert_true(_session.submit_word().is_empty(), "Cannot submit after completion.")
	_session.shuffle_rack()
	assert_eq(_session.get_rack_tiles(), rack_snapshot, "Shuffle must be a no-op after completion.")


func test_serialization_round_trip_including_64bit_json_precision() -> void:
	# 2^53 + 1 cannot be represented accurately in IEEE 754 float64.
	var high_seed: int = 9007199254740993
	_session.start_new_run(GameSessionScript.MODE_DAILY, high_seed, "2026-12-23")
	_play_next_five_rack_tiles(_session)
	assert_true(_session.swap_rack_tile(3), "Swap tile to advance RNG state.")
	assert_true(_session.discard_rack_tile(4), "Discard tile to record discards_used.")
	assert_true(_session.stage_rack_tile(2), "Stage rack slot 2.")
	assert_true(_session.stage_rack_tile(8), "Stage rack slot 8.")
	_session.set_elapsed_seconds(142)

	var saved: Dictionary = _session.to_dict()
	for key: String in REQUIRED_KEYS:
		assert_true(saved.has(key), "Serialized dict must include key '%s'." % key)
	assert_eq(typeof(saved["rng_seed"]), TYPE_STRING, "rng_seed must serialize as decimal String for JSON precision.")
	assert_eq(typeof(saved["rng_state"]), TYPE_STRING, "rng_state must serialize as decimal String for JSON precision.")
	assert_eq(saved["rng_seed"] as String, "9007199254740993", "High 64-bit seed string must be exact.")

	var json_text: String = JSON.stringify(saved)
	var parsed_variant: Variant = JSON.parse_string(json_text)
	assert_true(parsed_variant is Dictionary, "JSON round-trip must parse back to a Dictionary.")
	var parsed: Dictionary = parsed_variant as Dictionary

	var restored: GameSession = GameSessionScript.new(_accept_all_bank) as GameSession
	assert_true(restored.from_dict(parsed), "from_dict() must succeed on JSON-parsed payload.")
	assert_eq(restored.get_mode(), _session.get_mode(), "Restored mode must match.")
	assert_eq(restored.get_utc_date(), _session.get_utc_date(), "Restored utc_date must match.")
	assert_eq(restored.get_rng_seed(), high_seed, "Restored 64-bit rng_seed must preserve full precision.")
	assert_eq(restored.get_rng_state(), _session.get_rng_state(), "Restored 64-bit rng_state must preserve full precision.")
	assert_eq(restored.get_bag_tiles(), _session.get_bag_tiles(), "Restored bag_tiles must match.")
	assert_eq(restored.get_rack_tiles(), _session.get_rack_tiles(), "Restored rack_tiles must match.")
	assert_eq(restored.get_staged_tiles(), _session.get_staged_tiles(), "Restored staged_tiles with origins must match.")
	assert_eq(restored.get_score(), _session.get_score(), "Restored score must match.")
	assert_eq(restored.get_word_history(), _session.get_word_history(), "Restored word_history must match.")
	assert_eq(restored.get_active_2x_slot(), _session.get_active_2x_slot(), "Restored active_2x_slot must match.")
	assert_eq(restored.get_swaps_remaining(), _session.get_swaps_remaining(), "Restored swaps_remaining must match.")
	assert_eq(restored.get_discards_used(), _session.get_discards_used(), "Restored discards_used must match.")
	assert_eq(restored.get_elapsed_seconds(), 142, "Restored elapsed_seconds must match.")
	assert_eq(restored.get_status(), _session.get_status(), "Restored status must match.")
	assert_eq(restored.is_full_bag_cleared(), _session.is_full_bag_cleared(), "Restored full_bag_cleared must match.")

	# Subsequent deterministic swap must match identically.
	assert_true(_session.swap_rack_tile(0), "Original swap should succeed.")
	assert_true(restored.swap_rack_tile(0), "Restored swap should succeed.")
	assert_eq(restored.get_rack_tile(0), _session.get_rack_tile(0), "Post-restore swap tile must match.")
	assert_eq(restored.get_bag_tiles(), _session.get_bag_tiles(), "Post-restore bag order must match.")

	# Verify signed int64 minimum string and raw int/float variants also restore cleanly.
	var int64_min_payload: Dictionary = saved.duplicate(true)
	int64_min_payload["rng_seed"] = "-9223372036854775808"
	int64_min_payload["rng_state"] = 12345.0
	assert_true(restored.from_dict(int64_min_payload), "from_dict() must accept int64 min string and integral float.")
	assert_eq(restored.get_rng_seed(), -9223372036854775807 - 1, "Exact int64 min must restore.")
	assert_eq(restored.get_rng_state(), 12345, "Integral float rng_state must restore.")


func test_from_dict_rejects_malformed_payloads_atomically() -> void:
	_session.start_new_run(GameSessionScript.MODE_FREE_PLAY, 4242)
	_play_next_five_rack_tiles(_session)
	var snapshot: Dictionary = _session.to_dict()

	var invalid_mutations: Array[Dictionary] = []

	var missing_key: Dictionary = snapshot.duplicate(true)
	missing_key.erase("active_2x_slot")
	invalid_mutations.append(missing_key)

	var bad_schema: Dictionary = snapshot.duplicate(true)
	bad_schema["schema_version"] = 99
	invalid_mutations.append(bad_schema)

	var bad_mode: Dictionary = snapshot.duplicate(true)
	bad_mode["mode"] = "blitz"
	invalid_mutations.append(bad_mode)

	var overflow_seed: Dictionary = snapshot.duplicate(true)
	overflow_seed["rng_seed"] = "9223372036854775808"
	invalid_mutations.append(overflow_seed)

	var non_canonical_seed: Dictionary = snapshot.duplicate(true)
	non_canonical_seed["rng_seed"] = "+1"
	invalid_mutations.append(non_canonical_seed)

	var bad_rack_len: Dictionary = snapshot.duplicate(true)
	bad_rack_len["rack_tiles"] = ["A", "B"]
	invalid_mutations.append(bad_rack_len)

	var bad_origin_empty: Dictionary = snapshot.duplicate(true)
	(bad_origin_empty["staged_tiles"] as Array)[0] = {"letter": "", "origin_rack_index": 0}
	invalid_mutations.append(bad_origin_empty)

	var occupied_origin: Dictionary = snapshot.duplicate(true)
	(occupied_origin["staged_tiles"] as Array)[0] = {"letter": "A", "origin_rack_index": 0}
	invalid_mutations.append(occupied_origin)

	var dup_origin: Dictionary = snapshot.duplicate(true)
	(dup_origin["rack_tiles"] as Array)[0] = ""
	(dup_origin["staged_tiles"] as Array)[0] = {"letter": "A", "origin_rack_index": 0}
	(dup_origin["staged_tiles"] as Array)[1] = {"letter": "E", "origin_rack_index": 0}
	invalid_mutations.append(dup_origin)

	var bad_slot: Dictionary = snapshot.duplicate(true)
	bad_slot["active_2x_slot"] = 5
	invalid_mutations.append(bad_slot)

	var bad_swaps: Dictionary = snapshot.duplicate(true)
	bad_swaps["swaps_remaining"] = 4
	invalid_mutations.append(bad_swaps)

	var bad_status: Dictionary = snapshot.duplicate(true)
	bad_status["status"] = "PAUSED"
	invalid_mutations.append(bad_status)

	var bad_clear_type: Dictionary = snapshot.duplicate(true)
	bad_clear_type["full_bag_cleared"] = 1
	invalid_mutations.append(bad_clear_type)

	var bad_history: Dictionary = snapshot.duplicate(true)
	bad_history["word_history"] = [{"word": "BAD", "score": 10, "bonus_slot": 0}]
	invalid_mutations.append(bad_history)

	var too_many_tiles: Dictionary = snapshot.duplicate(true)
	var extra_bag: Array[String] = []
	for _i: int in range(95):
		extra_bag.append("E")
	too_many_tiles["bag_tiles"] = extra_bag
	invalid_mutations.append(too_many_tiles)

	for bad_payload: Dictionary in invalid_mutations:
		assert_false(_session.from_dict(bad_payload), "from_dict() must reject malformed payload.")
		assert_eq(_session.to_dict(), snapshot, "Failed from_dict() must leave session state untouched.")


func test_game_manager_autoload_lifecycle_signals_and_root_wordbank_lookup() -> void:
	# Mount a real WordBank named "WordBank" at /root/WordBank for dynamic lookup.
	_real_word_bank.name = "WordBank"
	test_root_window.add_child(_real_word_bank)
	_real_word_bank._ready()

	test_root_window.add_child(_game_manager)
	_game_manager._ready()

	var state_changes: Array[int] = [0]
	var submitted: Array[Dictionary] = []
	var rejected: Array[String] = []
	var completed: Array[Dictionary] = []

	_game_manager.state_changed.connect(func() -> void: state_changes[0] += 1)
	_game_manager.word_submitted.connect(func(entry: Dictionary) -> void: submitted.append(entry))
	_game_manager.submission_rejected.connect(func(reason: String) -> void: rejected.append(reason))
	_game_manager.run_completed.connect(func(summary: Dictionary) -> void: completed.append(summary))

	assert_false(_game_manager.has_active_session(), "No session active initially.")
	assert_true(_game_manager.serialize_active_session().is_empty(), "Serialize with no session returns empty dict.")

	var daily_session: GameSession = _game_manager.start_daily_run(111222, "2026-12-23")
	assert_true(_game_manager.has_active_session(), "Daily session should be active.")
	assert_eq(daily_session.get_mode(), GameSessionScript.MODE_DAILY, "Mode should be daily.")
	assert_eq(state_changes[0], 1, "start_daily_run() must forward state_changed.")

	# Restore synthetic APPLE state via GameManager and submit against dynamic /root/WordBank.
	var apple_state: Dictionary = {
		"schema_version": 1,
		"mode": "free_play",
		"utc_date": "",
		"rng_seed": "101",
		"rng_state": "101",
		"bag_tiles": ["E", "A", "I", "O", "U"],
		"rack_tiles": ["A", "P", "P", "L", "E", "Q", "X", "Z", "J", "K", "T", "R"],
		"staged_tiles": [
			{"letter": "", "origin_rack_index": -1},
			{"letter": "", "origin_rack_index": -1},
			{"letter": "", "origin_rack_index": -1},
			{"letter": "", "origin_rack_index": -1},
			{"letter": "", "origin_rack_index": -1},
		],
		"score": 0,
		"word_history": [],
		"active_2x_slot": 0,
		"swaps_remaining": 3,
		"discards_used": 0,
		"elapsed_seconds": 0,
		"status": "IN_PROGRESS",
		"full_bag_cleared": false,
	}

	# Failed restore leaves daily_session untouched.
	var changes_before_bad_restore: int = state_changes[0]
	assert_false(_game_manager.restore_session({"bad": true}), "Invalid restore must return false.")
	assert_eq(_game_manager.get_active_session(), daily_session, "Failed restore must keep previous active session.")
	assert_eq(state_changes[0], changes_before_bad_restore, "Failed restore must not emit state_changed.")

	# Valid restore swaps session and disconnects old session signals.
	assert_true(_game_manager.restore_session(apple_state), "Valid restore must succeed.")
	var restored_session: GameSession = _game_manager.get_active_session()
	assert_ne(restored_session, daily_session, "Restored session should replace previous session.")
	var changes_after_restore: int = state_changes[0]
	daily_session.shuffle_rack()
	assert_eq(state_changes[0], changes_after_restore, "Detached old session must not forward signals.")

	# Submit invalid short word -> rejection forwarded.
	restored_session.stage_rack_tile(0)
	restored_session.submit_word()
	assert_eq(rejected.size(), 1, "submission_rejected should forward from active session.")
	assert_eq(rejected[0], "need_5_letters", "Forwarded rejection reason mismatch.")

	# Submit valid "APPLE" using dynamically discovered /root/WordBank.
	restored_session.clear_stage()
	for idx: int in range(5):
		restored_session.stage_rack_tile(idx)
	var entry: Dictionary = restored_session.submit_word()
	assert_false(entry.is_empty(), "Dynamic /root/WordBank lookup must return a non-empty entry for APPLE.")
	assert_true(entry.has("word"), "Submitted entry must contain 'word' key.")
	assert_eq(entry.get("word", "") as String, "APPLE", "Dynamic /root/WordBank lookup must validate APPLE.")
	assert_eq(submitted.size(), 1, "word_submitted should forward from active session.")
	assert_eq(int(submitted[0].get("score", 0)), 20, "Forwarded APPLE score must be 20.")

	var serialized: Dictionary = _game_manager.serialize_active_session()
	assert_eq(int(serialized["score"]), 20, "serialize_active_session() must match active score.")

	restored_session.finish_run()
	assert_eq(completed.size(), 1, "run_completed should forward from active session.")

	var old_changes: int = state_changes[0]
	_game_manager.clear_session()
	assert_false(_game_manager.has_active_session(), "Session should be cleared.")
	assert_eq(state_changes[0], old_changes + 1, "clear_session() must emit state_changed.")
	restored_session.set_elapsed_seconds(10)
	assert_eq(state_changes[0], old_changes + 1, "Cleared session must remain detached.")


func test_game_manager_sibling_wordbank_start_restore_override_and_subwindow_guard() -> void:
	var sibling_bank: TrackingWordBank = TrackingWordBank.new()
	sibling_bank.name = "WordBank"
	sibling_bank.accept_all = true
	test_root_window.add_child(sibling_bank)
	test_root_window.add_child(_game_manager)
	_game_manager._ready()

	# start_daily_run() resolves sibling WordBank without set_word_bank().
	var daily_session: GameSession = _game_manager.start_daily_run(333444, "2026-12-23")
	var daily_entry: Dictionary = _submit_first_five_tiles(daily_session)
	assert_false(daily_entry.is_empty(), "start_daily_run() must resolve sibling WordBank.")
	assert_eq(sibling_bank.queried_words.size(), 1, "Sibling WordBank must validate start_daily_run() submission.")

	# start_free_play_run() resolves sibling WordBank without set_word_bank().
	var free_session: GameSession = _game_manager.start_free_play_run(555666)
	var free_entry: Dictionary = _submit_first_five_tiles(free_session)
	assert_false(free_entry.is_empty(), "start_free_play_run() must resolve sibling WordBank.")
	assert_eq(sibling_bank.queried_words.size(), 2, "Sibling WordBank must validate start_free_play_run() submission.")

	# Explicit set_word_bank() override takes precedence over sibling WordBank on active and new sessions.
	var override_bank: TrackingWordBank = TrackingWordBank.new()
	override_bank.accept_all = false
	_game_manager.set_word_bank(override_bank)

	var rejected: Array[String] = []
	_game_manager.submission_rejected.connect(func(reason: String) -> void: rejected.append(reason))

	var overridden_active_entry: Dictionary = _submit_first_five_tiles(free_session)
	assert_true(overridden_active_entry.is_empty(), "Override WordBank must take precedence on active session.")
	assert_eq(override_bank.queried_words.size(), 1, "Override WordBank must receive active session validation call.")
	assert_eq(sibling_bank.queried_words.size(), 2, "Sibling WordBank must not be queried while overridden.")
	assert_eq(rejected.size(), 1, "Rejected submission should emit submission_rejected.")
	assert_eq(rejected[0], GameSessionScript.REJECT_REASON_INVALID_WORD, "Override rejection reason must be invalid_word.")

	var apple_state: Dictionary = {
		"schema_version": 1,
		"mode": "free_play",
		"utc_date": "",
		"rng_seed": "202",
		"rng_state": "202",
		"bag_tiles": ["E", "A", "I", "O", "U"],
		"rack_tiles": ["A", "P", "P", "L", "E", "Q", "X", "Z", "J", "K", "T", "R"],
		"staged_tiles": [
			{"letter": "", "origin_rack_index": -1},
			{"letter": "", "origin_rack_index": -1},
			{"letter": "", "origin_rack_index": -1},
			{"letter": "", "origin_rack_index": -1},
			{"letter": "", "origin_rack_index": -1},
		],
		"score": 0,
		"word_history": [],
		"active_2x_slot": 0,
		"swaps_remaining": 3,
		"discards_used": 0,
		"elapsed_seconds": 0,
		"status": "IN_PROGRESS",
		"full_bag_cleared": false,
	}
	assert_true(_game_manager.restore_session(apple_state), "restore_session() must succeed with override active.")
	var overridden_restored: GameSession = _game_manager.get_active_session()
	var override_apple: Dictionary = _submit_first_five_tiles(overridden_restored)
	assert_false(override_apple.is_empty(), "Override WordBank should accept APPLE on restored session.")
	assert_eq(override_bank.queried_words.size(), 2, "Override WordBank must validate restored session submission.")
	assert_eq(sibling_bank.queried_words.size(), 2, "Sibling WordBank must remain bypassed while overridden.")

	# Clearing override reverts active session back to sibling WordBank dynamically.
	_game_manager.set_word_bank(null)
	var reverted_entry: Dictionary = _submit_first_five_tiles(overridden_restored)
	assert_false(reverted_entry.is_empty(), "Clearing override must fall back to sibling WordBank.")
	assert_eq(sibling_bank.queried_words.size(), 3, "Sibling WordBank must receive validation after clearing override.")
	assert_eq(override_bank.queried_words.size(), 2, "Cleared override must no longer receive validation calls.")

	# Sibling lookup must not leak across a parented sub-Window.
	var sub_window: Window = Window.new()
	var sub_bank: TrackingWordBank = TrackingWordBank.new()
	sub_bank.name = "WordBank"
	sub_bank.accept_all = true
	var sub_gm: GameManagerAutoLoad = GameManagerScript.new() as GameManagerAutoLoad
	sub_window.add_child(sub_bank)
	sub_window.add_child(sub_gm)
	test_root_window.add_child(sub_window)
	assert_null(sub_gm._lookup_autoload("WordBank", "is_valid_word"), "Parented sub-Window must not match sibling WordBank.")
	test_root_window.remove_child(sibling_bank)
	sibling_bank.free()
	sub_window.remove_child(sub_gm)
	sub_gm.free()
	sub_window.remove_child(sub_bank)
	sub_bank.free()
	test_root_window.remove_child(sub_window)
	sub_window.free()
	override_bank.free()


func _submit_first_five_tiles(session: GameSession) -> Dictionary:
	var staged: int = 0
	for rack_idx: int in range(12):
		if not session.get_rack_tile(rack_idx).is_empty():
			session.stage_rack_tile(rack_idx)
			staged += 1
			if staged == 5:
				break
	assert_eq(staged, 5, "Expected at least 5 available rack tiles to stage a word.")
	return session.submit_word()


func _play_next_five_rack_tiles(session: GameSession) -> int:
	var staged: int = 0
	for rack_idx: int in range(12):
		if not session.get_rack_tile(rack_idx).is_empty():
			session.stage_rack_tile(rack_idx)
			staged += 1
			if staged == 5:
				break
	assert_eq(staged, 5, "Expected at least 5 available rack tiles to play a word.")
	var entry: Dictionary = session.submit_word()
	assert_false(entry.is_empty(), "AcceptAllWordBank should accept every 5-letter word.")
	return int(entry["score"])


func _count_non_empty_letters(tiles: Array[String]) -> Dictionary:
	var counts: Dictionary = {}
	for tile: String in tiles:
		if not tile.is_empty():
			counts[tile] = int(counts.get(tile, 0)) + 1
	return counts
