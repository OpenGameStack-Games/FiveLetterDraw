class_name SafeAreaLayout
extends MarginContainer

## Applies runtime display-cutout and system gesture-bar safe area insets
## on top of configurable base design margins in logical viewport coordinates.

@export var base_margin_left: int = 0
@export var base_margin_top: int = 0
@export var base_margin_right: int = 0
@export var base_margin_bottom: int = 0

func _ready() -> void:
	apply_safe_area_margins()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_inside_tree():
		apply_safe_area_margins()

## Calculates safe-area insets scaled from physical window pixels to logical viewport coordinates.
## When window_origin is non-zero (desktop windowed mode), safe_area is translated into
## window-local coordinates before computing clamped positive insets.
static func calculate_safe_insets(
	safe_area: Rect2i,
	window_size: Vector2i,
	viewport_size: Vector2,
	window_origin: Vector2i = Vector2i.ZERO
) -> Dictionary:
	var zero_insets: Dictionary = {
		"left": 0,
		"top": 0,
		"right": 0,
		"bottom": 0,
	}
	if window_size.x <= 0 or window_size.y <= 0:
		return zero_insets
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return zero_insets
	if safe_area.size.x <= 0 or safe_area.size.y <= 0:
		return zero_insets

	var local_x: int = safe_area.position.x - window_origin.x
	var local_y: int = safe_area.position.y - window_origin.y
	var raw_left: int = maxi(local_x, 0)
	var raw_top: int = maxi(local_y, 0)
	var raw_right: int = maxi(window_size.x - (local_x + safe_area.size.x), 0)
	var raw_bottom: int = maxi(window_size.y - (local_y + safe_area.size.y), 0)

	var scale_x: float = viewport_size.x / float(window_size.x)
	var scale_y: float = viewport_size.y / float(window_size.y)

	return {
		"left": int(round(float(raw_left) * scale_x)),
		"top": int(round(float(raw_top) * scale_y)),
		"right": int(round(float(raw_right) * scale_x)),
		"bottom": int(round(float(raw_bottom) * scale_y)),
	}

## Applies base margins plus runtime safe-area insets.
## Adds zero extra offset in headless mode or when DisplayServer reports no cutout insets.
func apply_safe_area_margins() -> void:
	var insets: Dictionary = {
		"left": 0,
		"top": 0,
		"right": 0,
		"bottom": 0,
	}
	if DisplayServer.get_name() != "headless" and is_inside_tree():
		var viewport: Viewport = get_viewport()
		if viewport != null:
			var safe_area: Rect2i = DisplayServer.get_display_safe_area()
			var window_size: Vector2i = DisplayServer.window_get_size()
			var window_origin: Vector2i = DisplayServer.window_get_position()
			var viewport_size: Vector2 = viewport.get_visible_rect().size
			insets = calculate_safe_insets(safe_area, window_size, viewport_size, window_origin)

	apply_insets(insets)

## Applies explicit pre-computed inset values on top of configured base margins.
func apply_insets(insets: Dictionary) -> void:
	var left_inset: int = maxi(int(insets.get("left", 0)), 0)
	var top_inset: int = maxi(int(insets.get("top", 0)), 0)
	var right_inset: int = maxi(int(insets.get("right", 0)), 0)
	var bottom_inset: int = maxi(int(insets.get("bottom", 0)), 0)

	add_theme_constant_override("margin_left", base_margin_left + left_inset)
	add_theme_constant_override("margin_top", base_margin_top + top_inset)
	add_theme_constant_override("margin_right", base_margin_right + right_inset)
	add_theme_constant_override("margin_bottom", base_margin_bottom + bottom_inset)
