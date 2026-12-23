class_name LetterTile
extends Button

## Reusable chunky 1930s letter tile widget for Five Letter Draw.
##
## Displays a centered bold uppercase glyph (`A..Z`) and bottom-right corner point
## value (1..10) resolved via `LetterBag.get_letter_points()`. Empty slots always
## remain visible (`visible = true`) in a recessed state so `GridContainer` and
## `HBoxContainer` positions never collapse or shift neighboring tiles.

const LetterBagScript: GDScript = preload("res://scripts/letter_bag.gd")

enum VisualState {
	NORMAL,
	EMPTY,
	BONUS_2X,
	VALID_FLASH,
	INVALID_FLASH,
	SWAP_TARGET,
	DISCARD_TARGET,
}

const BORDER_WIDTH_ACTIVE: int = 3
const EMPTY_BORDER_COLOR: Color = Color(0.32, 0.32, 0.35, 1.0)
const BONUS_2X_BG_TINT: float = 0.14
const VALID_BG_TINT: float = 0.25
const INVALID_BG_TINT: float = 0.25
const SWAP_BG_TINT: float = 0.18
const DISCARD_BG_TINT: float = 0.18
const HOVER_BRIGHTEN: float = 0.10
const PRESSED_DARKEN: float = 0.28

signal tile_pressed(slot_index: int)

@export var slot_index: int = -1

@export var letter_font_size: int = 52:
	set(value):
		letter_font_size = maxi(12, value)
		_apply_font_sizes()

@export var points_font_size: int = 20:
	set(value):
		points_font_size = maxi(8, value)
		_apply_font_sizes()

var _letter_label: Label = null
var _points_label: Label = null
var _letter: String = ""
var _points: int = 0
var _visual_state: VisualState = VisualState.EMPTY
var _initialized: bool = false


func _ready() -> void:
	_ensure_initialized()
	if not pressed.is_connected(_on_button_pressed):
		pressed.connect(_on_button_pressed)
	if not resized.is_connected(_update_pivot_offset):
		resized.connect(_update_pivot_offset)
	_apply_font_sizes()
	_update_pivot_offset()
	_apply_visual_state()


## Assigns a letter (`A..Z` or `""` for empty) and visual state to the tile.
## Empty tiles stay `visible = true` and disable interaction to preserve layout slots.
func set_tile(letter: String, state: VisualState = VisualState.NORMAL) -> void:
	_ensure_initialized()
	var clean_letter: String = letter.strip_edges().to_upper()
	if clean_letter.is_empty():
		_letter = ""
		_points = 0
		_visual_state = VisualState.BONUS_2X if state == VisualState.BONUS_2X else VisualState.EMPTY
	else:
		var resolved_points: int = LetterBagScript.get_letter_points(clean_letter)
		if resolved_points <= 0:
			_letter = ""
			_points = 0
			_visual_state = VisualState.BONUS_2X if state == VisualState.BONUS_2X else VisualState.EMPTY
		elif state == VisualState.EMPTY:
			_letter = ""
			_points = 0
			_visual_state = VisualState.EMPTY
		else:
			_letter = clean_letter
			_points = resolved_points
			_visual_state = state

	_sync_labels()
	_apply_visual_state()


## Updates only the visual state while enforcing non-collapsing empty semantics.
## Empty tiles retain `BONUS_2X` border feedback on active Word Stage slots; all
## other states coerce back to `EMPTY` when no letter is present.
func set_visual_state(state: VisualState) -> void:
	_ensure_initialized()
	if _letter.is_empty():
		_visual_state = VisualState.BONUS_2X if state == VisualState.BONUS_2X else VisualState.EMPTY
	else:
		_visual_state = state
		if state == VisualState.EMPTY:
			_letter = ""
			_points = 0
			_sync_labels()
	_apply_visual_state()


## Clears the tile to the recessed non-interactive `EMPTY` slot state.
func clear_tile() -> void:
	set_tile("", VisualState.EMPTY)


func get_letter() -> String:
	return _letter


func get_points() -> int:
	return _points


func get_visual_state() -> VisualState:
	return _visual_state


func is_empty() -> bool:
	return _letter.is_empty()


func get_letter_label() -> Label:
	_ensure_initialized()
	return _letter_label


func get_points_label() -> Label:
	_ensure_initialized()
	return _points_label


func _ensure_initialized() -> void:
	if _initialized and _letter_label != null and _points_label != null:
		return
	_letter_label = get_node_or_null("LetterLabel") as Label
	_points_label = get_node_or_null("PointsLabel") as Label
	_initialized = true


func _apply_font_sizes() -> void:
	_ensure_initialized()
	if _letter_label != null:
		_letter_label.add_theme_font_size_override("font_size", letter_font_size)
	if _points_label != null:
		_points_label.add_theme_font_size_override("font_size", points_font_size)


func _sync_labels() -> void:
	if _letter_label != null:
		_letter_label.text = _letter
	if _points_label != null:
		_points_label.text = str(_points) if _points > 0 else ""


func _update_pivot_offset() -> void:
	pivot_offset = size * 0.5


func _apply_visual_state() -> void:
	# Keep empty slots visible at all times so GridContainer cells never collapse.
	visible = true

	var occupied: bool = not _letter.is_empty()
	disabled = not occupied
	focus_mode = Control.FOCUS_ALL if occupied else Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if occupied else Control.CURSOR_ARROW

	var bg_color: Color = ThemeConstants.COLOR_SURFACE_NORMAL
	var border_color: Color = ThemeConstants.COLOR_FOREGROUND
	var border_width: int = ThemeConstants.BORDER_WIDTH_BUTTON
	var letter_color: Color = ThemeConstants.COLOR_FOREGROUND
	var points_color: Color = ThemeConstants.COLOR_MUTED_TEXT

	match _visual_state:
		VisualState.EMPTY:
			bg_color = ThemeConstants.COLOR_PANEL_BG
			border_color = EMPTY_BORDER_COLOR
			border_width = ThemeConstants.BORDER_WIDTH_BUTTON
		VisualState.NORMAL:
			bg_color = ThemeConstants.COLOR_SURFACE_NORMAL
			border_color = ThemeConstants.COLOR_FOREGROUND
			border_width = ThemeConstants.BORDER_WIDTH_BUTTON
		VisualState.BONUS_2X:
			var base_bg: Color = ThemeConstants.COLOR_SURFACE_NORMAL if occupied else ThemeConstants.COLOR_PANEL_BG
			bg_color = base_bg.lerp(ThemeConstants.COLOR_BONUS_2X, BONUS_2X_BG_TINT)
			border_color = ThemeConstants.COLOR_BONUS_2X
			border_width = BORDER_WIDTH_ACTIVE
			points_color = ThemeConstants.COLOR_BONUS_2X
		VisualState.VALID_FLASH:
			bg_color = ThemeConstants.COLOR_SURFACE_NORMAL.lerp(ThemeConstants.COLOR_VALID_WORD, VALID_BG_TINT)
			border_color = ThemeConstants.COLOR_VALID_WORD
			border_width = BORDER_WIDTH_ACTIVE
		VisualState.INVALID_FLASH:
			bg_color = ThemeConstants.COLOR_SURFACE_NORMAL.lerp(ThemeConstants.COLOR_INVALID_ERROR, INVALID_BG_TINT)
			border_color = ThemeConstants.COLOR_INVALID_ERROR
			border_width = BORDER_WIDTH_ACTIVE
		VisualState.SWAP_TARGET:
			bg_color = ThemeConstants.COLOR_SURFACE_NORMAL.lerp(ThemeConstants.COLOR_SWAP_HIGHLIGHT, SWAP_BG_TINT)
			border_color = ThemeConstants.COLOR_SWAP_HIGHLIGHT
			border_width = BORDER_WIDTH_ACTIVE
		VisualState.DISCARD_TARGET:
			bg_color = ThemeConstants.COLOR_SURFACE_NORMAL.lerp(ThemeConstants.COLOR_INVALID_ERROR, DISCARD_BG_TINT)
			border_color = ThemeConstants.COLOR_INVALID_ERROR
			border_width = BORDER_WIDTH_ACTIVE

	var normal_style: StyleBoxFlat = _make_stylebox(bg_color, border_color, border_width)
	var hover_bg: Color = bg_color.lightened(HOVER_BRIGHTEN) if occupied else bg_color
	var pressed_bg: Color = bg_color.darkened(PRESSED_DARKEN) if occupied else bg_color
	var hover_style: StyleBoxFlat = _make_stylebox(hover_bg, border_color, border_width)
	var pressed_style: StyleBoxFlat = _make_stylebox(pressed_bg, border_color, border_width)

	add_theme_stylebox_override("normal", normal_style)
	add_theme_stylebox_override("hover", hover_style)
	add_theme_stylebox_override("focus", hover_style)
	add_theme_stylebox_override("pressed", pressed_style)
	add_theme_stylebox_override("disabled", normal_style)

	if _letter_label != null:
		_letter_label.add_theme_color_override("font_color", letter_color)
	if _points_label != null:
		_points_label.add_theme_color_override("font_color", points_color)


func _make_stylebox(bg_color: Color, border_color: Color, border_width: int) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = border_color
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	style.corner_radius_top_left = ThemeConstants.CORNER_RADIUS_BUTTON
	style.corner_radius_top_right = ThemeConstants.CORNER_RADIUS_BUTTON
	style.corner_radius_bottom_right = ThemeConstants.CORNER_RADIUS_BUTTON
	style.corner_radius_bottom_left = ThemeConstants.CORNER_RADIUS_BUTTON
	style.content_margin_left = 0.0
	style.content_margin_top = 0.0
	style.content_margin_right = 0.0
	style.content_margin_bottom = 0.0
	return style


func _on_button_pressed() -> void:
	if _letter.is_empty() or disabled:
		return
	tile_pressed.emit(slot_index)
