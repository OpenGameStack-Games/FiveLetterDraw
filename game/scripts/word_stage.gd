class_name WordStage
extends VBoxContainer

## Five-slot horizontal Word Stage widget with a rotating gold `2x` multiplier badge.
##
## Consumes `GameSession` staged slot dictionaries (`{"letter": String,
## "origin_rack_index": int}`) and renders 5 persistent non-collapsing `LetterTile`
## slots alongside a fixed-height badge row whose active indicator tracks
## `active_2x_slot` across indices 0..4.

const WORD_LENGTH: int = 5
const POP_SCALE: Vector2 = Vector2(1.10, 1.10)
const POP_UP_DURATION: float = 0.10
const POP_DOWN_DURATION: float = 0.14
const SHAKE_OFFSET_LARGE: float = 10.0
const SHAKE_OFFSET_MEDIUM: float = 7.0
const SHAKE_OFFSET_SMALL: float = 3.0
const SHAKE_STEP_DURATION: float = 0.04

signal stage_slot_pressed(stage_index: int)

var _badge_row: HBoxContainer = null
var _slots_row: HBoxContainer = null
var _badge_pills: Array[Control] = []
var _badge_labels: Array[Label] = []
var _slot_tiles: Array[LetterTile] = []
var _active_2x_slot: int = 0
var _feedback_tween: Tween = null
var _slots_row_base_x: float = 0.0
var _initialized: bool = false


func _ready() -> void:
	_ensure_initialized()
	if _slots_row != null and not _slots_row.resized.is_connected(_update_pivots):
		_slots_row.resized.connect(_update_pivots)
	_update_pivots()
	_sync_badges()


## Syncs all 5 Word Stage slots from `GameSession`'s staged slot structure and
## moves the gold `2x` badge and `BONUS_2X` border highlight to `active_2x_slot`.
func set_stage_state(staged_tiles: Array, active_2x_slot: int) -> void:
	_ensure_initialized()
	var clamped_slot: int = clampi(active_2x_slot, 0, WORD_LENGTH - 1)
	if clamped_slot != active_2x_slot:
		push_warning("WordStage: active_2x_slot %d out of range; clamped to %d." % [active_2x_slot, clamped_slot])
	_active_2x_slot = clamped_slot

	for i: int in range(_slot_tiles.size()):
		var letter: String = ""
		if i < staged_tiles.size():
			var raw_entry: Variant = staged_tiles[i]
			if raw_entry is Dictionary:
				var entry: Dictionary = raw_entry as Dictionary
				if entry.has("letter") and typeof(entry["letter"]) == TYPE_STRING:
					letter = entry["letter"] as String
			elif typeof(raw_entry) == TYPE_STRING:
				letter = raw_entry as String

		var state: LetterTile.VisualState = LetterTile.VisualState.NORMAL
		if i == _active_2x_slot:
			state = LetterTile.VisualState.BONUS_2X
		elif letter.strip_edges().is_empty():
			state = LetterTile.VisualState.EMPTY

		_slot_tiles[i].set_tile(letter, state)

	_sync_badges()


## Updates only the active `2x` multiplier slot (0..4) without altering letters.
func set_active_2x_slot(active_2x_slot: int) -> void:
	_ensure_initialized()
	var clamped_slot: int = clampi(active_2x_slot, 0, WORD_LENGTH - 1)
	if clamped_slot != active_2x_slot:
		push_warning("WordStage: active_2x_slot %d out of range; clamped to %d." % [active_2x_slot, clamped_slot])
	_active_2x_slot = clamped_slot
	_restore_slot_visual_states()
	_sync_badges()


## Plays a brief centered scale pulse and vintage green flash on occupied slots
## without altering container bounds. Safe to call in headless tests outside the tree.
func play_valid_pop() -> void:
	_ensure_initialized()
	_stop_active_tween()
	_update_pivots()

	var occupied_tiles: Array[LetterTile] = []
	for tile: LetterTile in _slot_tiles:
		if not tile.is_empty():
			tile.set_visual_state(LetterTile.VisualState.VALID_FLASH)
			occupied_tiles.append(tile)

	if not is_inside_tree() or occupied_tiles.is_empty():
		return

	_feedback_tween = create_tween()
	_feedback_tween.set_parallel(true)
	for tile: LetterTile in occupied_tiles:
		_feedback_tween.tween_property(tile, "scale", POP_SCALE, POP_UP_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_feedback_tween.chain().set_parallel(true)
	for tile: LetterTile in occupied_tiles:
		_feedback_tween.tween_property(tile, "scale", Vector2.ONE, POP_DOWN_DURATION).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_feedback_tween.finished.connect(_on_feedback_finished)


## Plays a brief horizontal shake inside `SlotsRow` and vintage red flash on occupied
## slots without shifting parent layout bounds. Safe to call outside the tree.
func play_invalid_shake() -> void:
	_ensure_initialized()
	_stop_active_tween()
	_update_pivots()

	for tile: LetterTile in _slot_tiles:
		if not tile.is_empty():
			tile.set_visual_state(LetterTile.VisualState.INVALID_FLASH)

	if not is_inside_tree() or _slots_row == null:
		return

	_slots_row_base_x = _slots_row.position.x
	_feedback_tween = create_tween()
	_feedback_tween.tween_property(_slots_row, "position:x", _slots_row_base_x + SHAKE_OFFSET_LARGE, SHAKE_STEP_DURATION)
	_feedback_tween.tween_property(_slots_row, "position:x", _slots_row_base_x - SHAKE_OFFSET_LARGE, SHAKE_STEP_DURATION)
	_feedback_tween.tween_property(_slots_row, "position:x", _slots_row_base_x + SHAKE_OFFSET_MEDIUM, SHAKE_STEP_DURATION)
	_feedback_tween.tween_property(_slots_row, "position:x", _slots_row_base_x - SHAKE_OFFSET_MEDIUM, SHAKE_STEP_DURATION)
	_feedback_tween.tween_property(_slots_row, "position:x", _slots_row_base_x + SHAKE_OFFSET_SMALL, SHAKE_STEP_DURATION)
	_feedback_tween.tween_property(_slots_row, "position:x", _slots_row_base_x - SHAKE_OFFSET_SMALL, SHAKE_STEP_DURATION)
	_feedback_tween.tween_property(_slots_row, "position:x", _slots_row_base_x, SHAKE_STEP_DURATION)
	_feedback_tween.finished.connect(_on_feedback_finished)


func get_active_2x_slot() -> int:
	return _active_2x_slot


func get_slot_tile(stage_index: int) -> LetterTile:
	_ensure_initialized()
	if stage_index < 0 or stage_index >= _slot_tiles.size():
		return null
	return _slot_tiles[stage_index]


func get_slot_count() -> int:
	_ensure_initialized()
	return _slot_tiles.size()


func get_badge_pill(stage_index: int) -> Control:
	_ensure_initialized()
	if stage_index < 0 or stage_index >= _badge_pills.size():
		return null
	return _badge_pills[stage_index]


func get_badge_label(stage_index: int) -> Label:
	_ensure_initialized()
	if stage_index < 0 or stage_index >= _badge_labels.size():
		return null
	return _badge_labels[stage_index]


func is_badge_active(stage_index: int) -> bool:
	_ensure_initialized()
	if stage_index < 0 or stage_index >= _badge_pills.size():
		return false
	return _badge_pills[stage_index].modulate.a > 0.5


func _ensure_initialized() -> void:
	if _initialized and _slot_tiles.size() == WORD_LENGTH and _badge_pills.size() == WORD_LENGTH:
		return

	_badge_row = get_node_or_null("BadgeRow") as HBoxContainer
	_slots_row = get_node_or_null("SlotsRow") as HBoxContainer
	_badge_pills.clear()
	_badge_labels.clear()
	_slot_tiles.clear()

	if _badge_row != null:
		for i: int in range(WORD_LENGTH):
			var pill: Control = _badge_row.get_node_or_null("BadgeSlot%d/BadgePill" % i) as Control
			var label: Label = _badge_row.get_node_or_null("BadgeSlot%d/BadgePill/BadgeLabel" % i) as Label
			if pill != null:
				_badge_pills.append(pill)
			if label != null:
				_badge_labels.append(label)

	if _slots_row != null:
		for i: int in range(WORD_LENGTH):
			var tile: LetterTile = _slots_row.get_node_or_null("Slot%d" % i) as LetterTile
			if tile != null:
				tile.slot_index = i
				if not tile.tile_pressed.is_connected(_on_slot_tile_pressed):
					tile.tile_pressed.connect(_on_slot_tile_pressed)
				_slot_tiles.append(tile)

	_initialized = true


func _sync_badges() -> void:
	for i: int in range(_badge_pills.size()):
		var pill: Control = _badge_pills[i]
		# Keep every badge container visible so BadgeRow spacing stays fixed.
		pill.visible = true
		pill.modulate.a = 1.0 if i == _active_2x_slot else 0.0


func _restore_slot_visual_states() -> void:
	for i: int in range(_slot_tiles.size()):
		var tile: LetterTile = _slot_tiles[i]
		if i == _active_2x_slot:
			tile.set_visual_state(LetterTile.VisualState.BONUS_2X)
		elif tile.is_empty():
			tile.set_visual_state(LetterTile.VisualState.EMPTY)
		else:
			tile.set_visual_state(LetterTile.VisualState.NORMAL)


func _update_pivots() -> void:
	if _slots_row != null:
		_slots_row.pivot_offset = _slots_row.size * 0.5
	for tile: LetterTile in _slot_tiles:
		tile.pivot_offset = tile.size * 0.5


func _stop_active_tween() -> void:
	if _feedback_tween != null and _feedback_tween.is_valid():
		_feedback_tween.kill()
	_feedback_tween = null
	if _slots_row != null:
		_slots_row.position.x = _slots_row_base_x
	for tile: LetterTile in _slot_tiles:
		tile.scale = Vector2.ONE


func _on_feedback_finished() -> void:
	_feedback_tween = null
	if not is_instance_valid(self):
		return
	if _slots_row != null:
		_slots_row.position.x = _slots_row_base_x
	for tile: LetterTile in _slot_tiles:
		tile.scale = Vector2.ONE
	_restore_slot_visual_states()


func _on_slot_tile_pressed(stage_index: int) -> void:
	stage_slot_pressed.emit(stage_index)
