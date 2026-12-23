class_name TileRack
extends GridContainer

## Thumb-friendly portrait 3x4 letter rack widget (4 columns by 3 rows = 12 slots).
##
## Keeps all 12 `LetterTile` instances persistently visible (`visible = true`) so
## staging tiles or depleting the bag never collapses `GridContainer` cell positions.
## Supports `"normal"`, `"swap"`, and `"discard"` tactical highlight modes.

const RACK_SIZE: int = 12
const GRID_COLUMNS: int = 4
const MODE_NORMAL: String = "normal"
const MODE_SWAP: String = "swap"
const MODE_DISCARD: String = "discard"

signal rack_tile_pressed(rack_index: int)

var _tiles: Array[LetterTile] = []
var _rack_letters: Array[String] = []
var _tactical_mode: String = MODE_NORMAL
var _initialized: bool = false


func _ready() -> void:
	columns = GRID_COLUMNS
	_ensure_initialized()
	_refresh_tiles()


## Updates all 12 rack slots in place while keeping empty slots visible and fixed.
func set_rack_tiles(rack_tiles: Array[String]) -> void:
	_ensure_initialized()
	if rack_tiles.size() > RACK_SIZE:
		push_warning("TileRack: Received %d tiles; truncating to %d." % [rack_tiles.size(), RACK_SIZE])

	for i: int in range(RACK_SIZE):
		if i < rack_tiles.size():
			_rack_letters[i] = rack_tiles[i]
		else:
			_rack_letters[i] = ""

	_refresh_tiles()


## Sets tactical highlight mode (`"normal"`, `"swap"`, or `"discard"`) across
## occupied rack tiles while keeping empty slots in the recessed `EMPTY` state.
func set_tactical_mode(mode: String) -> void:
	_ensure_initialized()
	var normalized: String = mode.strip_edges().to_lower()
	if normalized != MODE_NORMAL and normalized != MODE_SWAP and normalized != MODE_DISCARD:
		push_warning("TileRack: Unknown tactical mode '%s'; defaulting to '%s'." % [mode, MODE_NORMAL])
		normalized = MODE_NORMAL
	_tactical_mode = normalized
	_refresh_tiles()


func get_tactical_mode() -> String:
	return _tactical_mode


func get_rack_tiles() -> Array[String]:
	_ensure_initialized()
	var copy: Array[String] = _rack_letters.duplicate()
	return copy


func get_tile(rack_index: int) -> LetterTile:
	_ensure_initialized()
	if rack_index < 0 or rack_index >= _tiles.size():
		return null
	return _tiles[rack_index]


func get_tile_count() -> int:
	_ensure_initialized()
	return _tiles.size()


func _ensure_initialized() -> void:
	if _initialized and _tiles.size() == RACK_SIZE and _rack_letters.size() == RACK_SIZE:
		return

	_rack_letters.clear()
	for _i: int in range(RACK_SIZE):
		_rack_letters.append("")

	_tiles.clear()
	for i: int in range(RACK_SIZE):
		var tile: LetterTile = get_node_or_null("Tile%d" % i) as LetterTile
		if tile != null:
			tile.slot_index = i
			if not tile.tile_pressed.is_connected(_on_tile_pressed):
				tile.tile_pressed.connect(_on_tile_pressed)
			_tiles.append(tile)

	_initialized = true


func _refresh_tiles() -> void:
	var occupied_state: LetterTile.VisualState = _resolve_occupied_state()
	for i: int in range(_tiles.size()):
		var letter: String = _rack_letters[i]
		if letter.strip_edges().is_empty():
			_tiles[i].clear_tile()
		else:
			_tiles[i].set_tile(letter, occupied_state)


func _resolve_occupied_state() -> LetterTile.VisualState:
	match _tactical_mode:
		MODE_SWAP:
			return LetterTile.VisualState.SWAP_TARGET
		MODE_DISCARD:
			return LetterTile.VisualState.DISCARD_TARGET
		_:
			return LetterTile.VisualState.NORMAL


func _on_tile_pressed(rack_index: int) -> void:
	rack_tile_pressed.emit(rack_index)
