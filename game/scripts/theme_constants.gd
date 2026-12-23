class_name ThemeConstants
extends RefCounted

## Defines the 1930s rubber-hose monochrome palette, reserved gameplay accents,
## and shared border/corner geometry constants for Five Letter Draw.

# Primary 1930s monochrome palette.
const COLOR_BG_DARK: Color = Color("#121212")
const COLOR_PANEL_BG: Color = Color("#0e0e10")
const COLOR_SURFACE_NORMAL: Color = Color("#1c1c1e")
const COLOR_SURFACE_HOVER: Color = Color("#2c2c30")
const COLOR_SURFACE_DISABLED: Color = Color("#141416")
const COLOR_FOREGROUND: Color = Color("#ffffff")
const COLOR_MUTED_TEXT: Color = Color("#b3b3b3")

# Strictly reserved functional gameplay feedback accents.
const COLOR_BONUS_2X: Color = Color("#d4a017")
const COLOR_VALID_WORD: Color = Color("#538d4e")
const COLOR_INVALID_ERROR: Color = Color("#b53b3b")
const COLOR_SWAP_HIGHLIGHT: Color = Color("#f57c00")

# Shared 1930s border and corner metrics matching theme_1930s.tres.
const BORDER_WIDTH_BUTTON: int = 2
const BORDER_WIDTH_PANEL: int = 3
const CORNER_RADIUS_BUTTON: int = 8
const CORNER_RADIUS_PANEL: int = 12
const SEPARATOR_THICKNESS: int = 2
