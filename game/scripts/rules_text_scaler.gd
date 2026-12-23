class_name RulesTextScaler
extends RichTextLabel

## Dynamically shrinks RichTextLabel normal and bold font sizes within
## [min_font_size, max_font_size] so rules copy fits without scrolling or clipping.

@export var max_font_size: int = 32
@export var min_font_size: int = 14

func _init() -> void:
	scroll_active = false

func _ready() -> void:
	scroll_active = false
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)
	if is_visible_in_tree():
		scale_text_to_fit()

func _on_resized() -> void:
	if is_visible_in_tree():
		scale_text_to_fit()

func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		scale_text_to_fit()

## Decrements normal and bold font sizes from max_font_size down to min_font_size
## until the laid-out content fits within the label's current vertical height.
func scale_text_to_fit() -> int:
	scroll_active = false
	var effective_min: int = maxi(min_font_size, 1)
	var effective_max: int = maxi(max_font_size, effective_min)

	var current_size: int = effective_max
	_set_font_sizes(current_size)

	if size.y <= 0.0:
		return current_size

	# Decrement one pixel step at a time until content fits without vertical clipping.
	while current_size > effective_min and _get_current_content_height() > int(floor(size.y)):
		current_size -= 1
		_set_font_sizes(current_size)

	return current_size

func _get_current_content_height() -> int:
	return get_content_height()

func _set_font_sizes(new_size: int) -> void:
	add_theme_font_size_override("normal_font_size", new_size)
	add_theme_font_size_override("bold_font_size", new_size)
