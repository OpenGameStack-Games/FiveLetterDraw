# Five Letter Draw - Project Requirements

This document acts as the definitive source of truth for **Five Letter Draw**'s gameplay rules, UI dimensions, persistence schemas, visual theme, and platform constraints. Every contributor and autonomous agent MUST consult this specification when implementing features, refactoring code, or reviewing Pull Requests.

---

## 1. Project Identity & Heritage

- **REQ-1.1 - Title & Summary:** **Five Letter Draw** is an open-source 1930s-styled Godot `4.7.2-stable` mobile and web word game where players draw from a finite 100-tile bag onto a 12-tile rack to craft high-scoring 5-letter English words.
- **REQ-1.2 - Repository & OGS Alignment:** Hosted at `https://github.com/OpenGameStack-Games/FiveLetterDraw` and aligned with sibling OpenGameStack (OGS) titles (`OpenGameStack-Games/LetterLogic` and `OpenGameStack-Games/Sudoku`) in visual aesthetic, architecture, responsive portrait scaling, and CI/CD automation.
- **REQ-1.3 - Legacy Google Play Package ID Invariant:** Five Letter Draw ships as an in-place **v3.0** Godot remake and upgrade to the legacy Unity Android release *Five Letter Word Game* (`com.AudrainEntertainment.FiveLetter`, currently at `2.1.1` with 1K+ downloads on Google Play).
  - The Android `package/unique_name` in `game/export_presets.cfg` (and any Google Play deployment workflows) **MUST preserve the exact mixed-case string `com.AudrainEntertainment.FiveLetter`**.
  - Semantic versioning begins at `3.0.0` (`config/version="3.0.0"` in `game/project.godot` and `version/name="3.0.0"` in `game/export_presets.cfg`), with `version/code=300` as an initial placeholder to be verified against the highest published Unity `versionCode` in Google Play Console before cutting the first production release.

---

## 2. Core Gameplay Mechanics

### 2.1 Letter Bag, Rack & Word Stage
- **REQ-2.1 - 100-Tile Weighted Letter Bag (No Blank/Wild Tiles):** Each run starts with a finite 100-tile weighted English letter bag (`189` total face points) using a Scrabble-style letter distribution with the 2 traditional blanks replaced by `+1 E` and `+1 A` (`1` to `10` points displayed in the corner of every tile):
  - **1 pt (`70` tiles):** `E x13`, `A x10`, `I x9`, `O x8`, `N x6`, `R x6`, `T x6`, `L x4`, `S x4`, `U x4`
  - **2 pts (`7` tiles):** `D x4`, `G x3`
  - **3 pts (`8` tiles):** `B x2`, `C x2`, `M x2`, `P x2`
  - **4 pts (`10` tiles):** `F x2`, `H x2`, `V x2`, `W x2`, `Y x2`
  - **5 pts (`1` tile):** `K x1`
  - **8 pts (`2` tiles):** `J x1`, `X x1`
  - **10 pts (`2` tiles):** `Q x1`, `Z x1`
  - **Implementation (`LetterBag` in `game/scripts/letter_bag.gd`):** Deterministic `RefCounted` bag using canonical alphabetical pre-shuffle order (`CANONICAL_LETTERS`), seeded `RandomNumberGenerator` Fisher-Yates shuffling (`setup(seed_value: int)`), index `0` as the next draw slot, and strictly typed API (`get_letter_points`, `draw_tiles`, `draw_one`, `swap_tile`, `remaining_count`, `is_empty`, `peek_remaining`, `to_dict`, and atomic `from_dict`). `swap_tile()` preserves `remaining_count()` by returning a valid tile, reshuffling via the internal RNG, and drawing 1 replacement tile.
- **REQ-2.2 - 12-Tile Thumb-Friendly Rack (`3x4`):** At the start of a run, 12 tiles are drawn from the 100-tile bag onto a portrait `3x4` rack (3 rows of 4 chunky 1930s tiles, or 4 columns by 3 rows). Empty rack slots (when the bag is depleted late in a run or while a tile is staged above) remain visible containers (`visible = true` with empty/placeholder styling or `modulate.a = 0.0`) so `GridContainer` never collapses or shifts neighboring rack coordinates.
- **REQ-2.3 - 5-Slot Word Stage:** Positioned directly above the 12-tile rack, the Word Stage holds 5 horizontal letter slots (`Slot 1` through `Slot 5`, indexed `0..4`):
  - **Staging a Tile:** Tapping an available tile on the rack moves it into the leftmost empty slot on the Word Stage (linking it to its origin rack index so returning it restores its exact rack slot).
  - **Unstaging / Returning Tiles:** Tapping any staged tile on the Word Stage returns that specific tile to its rack slot. Pressing **Backspace** returns the rightmost staged tile to the rack, and pressing **Clear** returns all currently staged tiles to the rack.
- **REQ-2.4 - Word Submission & Rack Refill:**
  - Submitting requires all 5 Word Stage slots to be filled with a valid 5-letter English word present in `WordBank`.
  - When a valid 5-letter word is submitted:
    1. The word score is calculated and added to the run's total score.
    2. The completed word and its point breakdown are appended to the run's word history.
    3. The 5 submitted tiles are permanently consumed (scored and removed from play).
    4. The active `2x Letter` multiplier slot advances one position to the right (`Slot 1 -> 2 -> 3 -> 4 -> 5 -> 1`).
    5. The rack automatically draws replacement tiles from the remaining bag up to 12 total active tiles (or draws all remaining bag tiles if fewer than needed remain).
  - If fewer than 5 letters are staged or the 5-letter sequence is not in `WordBank`, submission is rejected non-destructively with visual shake/highlight feedback and a brief toast message (`"Need 5 letters"` or `"Not in word list"`), leaving staged tiles intact for editing.
- **REQ-2.5 - Broad 5-Letter English Dictionary (Repeating Letters & Inflections Allowed):**
  - Curated `8,555`-word lexicon (`>= 8,000` baseline) derived from the public-domain ENABLE1 word list, stored at `res://assets/words/words.txt` (sorted unique uppercase `^[A-Z]{5}$` entries containing at least one vowel `A, E, I, O, U, Y`, UTF-8 without BOM, LF line endings) and loaded at startup by `WordBank` (`WordBankAutoLoad` in `game/autoloads/word_bank.gd`).
  - Exposes `load_words(path: String = DEFAULT_WORDS_PATH) -> bool`, `is_valid_word(word: String) -> bool` (trims whitespace, uppercases, and performs `O(1)` lookup), and `word_count() -> int`.
  - Unlike `LetterLogic` (which restricts words to non-repeating isograms and strips inflections), **Five Letter Draw includes as many valid 5-letter English words as possible**, including repeating letters (`APPLE`, `SLEEP`, `PIZZA`, `EERIE`), standard plurals (`TREES`, `WORDS`), and verb/adjective inflections (`BAKED`, `OLDER`, `PLAYS`), filtering out only profanity/slurs, Roman numerals, vowel-less entries, and non-word abbreviations/acronyms.
  - Every valid 5-letter word in the dictionary is playable, and the same valid word may be formed multiple times in a single run if the player holds the tiles to spell it again.
  - `WordBank.load_words()` clears any previously loaded entries and must fail loudly (`push_error(...)` and return `false`) if the dictionary asset is missing, unreadable, or contains zero valid entries.

### 2.2 Rotating `2x` Bonus & Scoring System
- **REQ-2.6 - Rotating `2x Letter` Slot:**
  - Exactly one of the 5 Word Stage slots carries an active `2x Letter` multiplier badge at any time.
  - At the beginning of every run (Word 1), the `2x` multiplier starts on **Slot 1** (index `0`).
  - After each valid submitted word, the `2x` multiplier rotates one slot to the right (`0 -> 1 -> 2 -> 3 -> 4 -> 0`). Failed submissions, tile swaps, tile discards, and rack shuffles do **not** rotate the `2x` slot.
- **REQ-2.7 - Word Score Formula:**
  - **Base Word Completion Bonus:** `+10` points awarded for every completed 5-letter word. This guarantees that building words consistently outscores fishing for isolated high-value letters.
  - **Tile Sum with `2x` Slot Multiplier:** Sum of the 5 staged tile point values, where the tile placed in the active `2x` slot contributes `2 * tile_points`:
    `word_score = 10 + sum(tile_points[i] for i in 0..4) + tile_points[active_2x_slot]`
- **REQ-2.8 - Full Bag Clear Bonus (`+100` Points):**
  - Clearing all 100 tiles in a single run (completing all 20 possible 5-letter words with `0` tiles left in the bag, `0` tiles left on the rack, and `0` discards used) awards a **`+100` point Full Bag Clear Bonus** added to the final run score and increments the player's lifetime `Full Bag Clears` counter.

### 2.3 Tactical Actions & Run End Conditions
- **REQ-2.9 - Swap Tile (`3` Charges per Run):**
  - Each run grants `3` Swap charges.
  - Activating Swap lets the player select a tile (from the rack or staged slots) when at least `1` tile remains in the bag and `swaps_remaining > 0`:
    1. Decrements `swaps_remaining` by `1`.
    2. Places the selected tile back into the remaining bag, shuffles the bag (using the run's seeded RNG in Daily Bag or session RNG in Free Play), and draws 1 replacement tile into that rack slot.
    3. **Preserves total remaining tile count**, keeping a 20-word (100-tile) Full Bag Clear alive.
  - Swap is disabled when `swaps_remaining == 0` or `bag_remaining == 0`.
- **REQ-2.10 - Discard Tile (Unlimited Emergency Action):**
  - Available at any time while `bag_remaining > 0` (or while playable tiles remain) with unlimited uses.
  - Activating Discard permanently trashes 1 selected tile out of the run (`discards_used += 1`) and draws 1 replacement tile from the bag if `bag_remaining > 0`.
  - Prevents vowel-drought or consonant-lock soft-locks after all 3 Swaps are spent, at the strategic cost of permanently reducing the total playable tiles in the run and forfeiting the 20-word Full Bag Clear Bonus.
- **REQ-2.11 - Shuffle Rack:**
  - Visually permutes the positions of unstaged tiles currently sitting on the `3x4` rack to help players spot anagram patterns. Costs no charges, does not alter bag order, and does not rotate the `2x` slot.
- **REQ-2.12 - Pass / Finish Run & Automatic End Condition:**
  - **Manual Finish (`Pass / Finish Run`):** Players may end the run manually at any point (guarded by a lightweight 1930s confirmation prompt so accidental taps cannot end an active run). Finalizes current score, records statistics, clears active in-progress save (or locks Daily Bag in completed summary mode), and opens the Game Over summary modal.
  - **Automatic Run End:** After any word submission or tile discard, if `bag_remaining == 0` and total remaining player tiles (`rack_tiles + staged_tiles`) is fewer than `5` (including `0` remaining tiles on a 20-word Full Bag Clear), the run ends automatically, awards the Full Bag Clear Bonus if all 100 tiles were scored across 20 words, records statistics, and displays the Game Over summary modal.

### 2.4 Domain State Machine & Coordinator Implementation
- **Run State Machine (`GameSession` in `game/scripts/game_session.gd`):** Pure-domain `RefCounted` state machine managing `"daily"` and `"free_play"` runs on top of `LetterBag` and `WordBank` (injected or resolved dynamically from `/root/WordBank`). Maintains 12 fixed rack slot entries (`Array[String]`, `""` when empty or staged) and 5 Word Stage slots (`{"letter": String, "origin_rack_index": int}`), exposes `stage_rack_tile()`, `unstage_slot()`, `backspace_stage()`, `clear_stage()`, `submit_word()` (emitting `submission_rejected` with `"need_5_letters"`, `"invalid_word"`, `"no_word_bank"`, or `"not_in_progress"` without mutating staged tiles or `active_2x_slot`), `swap_rack_tile()` / `swap_stage_tile()`, `discard_rack_tile()` / `discard_stage_tile()`, `shuffle_rack()` (using an isolated `_shuffle_rng` so `LetterBag` RNG and order remain untouched), `finish_run()`, `build_run_summary()`, and typed lifecycle signals (`state_changed`, `word_submitted`, `submission_rejected`, `run_completed`).
- **Runtime Autoload Coordinator (`GameManagerAutoLoad` in `game/autoloads/game_manager.gd`):** Registered as `GameManager` under `[autoload]` in `game/project.godot` (using `GameManagerAutoLoad` as `class_name` so headless unit tests can instantiate it without singleton identifier collisions). Manages the active `GameSession` lifecycle via `start_daily_run()`, `start_free_play_run()`, `start_run()`, atomic `restore_session()`, `serialize_active_session()`, and `clear_session()`, resolves `WordBank` dynamically via the 3-step headless-safe `_lookup_autoload("WordBank", "is_valid_word")` lookup (matching `SaveManagerAutoLoad` and `DailyManagerAutoLoad`, covering `is_inside_tree()`, `Engine.get_main_loop()`, and unparented root `Window` sibling lookup while honoring explicit `set_word_bank()` overrides), and forwards all four `GameSession` signals while detaching replaced or cleared sessions.

---

## 3. Game Modes, Time Tracking & Result Sharing

- **REQ-3.1 - Daily Bag Mode (`DailyManagerAutoLoad` in `game/autoloads/daily_manager.gd`):**
  - Registered as `DailyManager` under `[autoload]` in `game/project.godot` (using `DailyManagerAutoLoad` as `class_name` so headless unit tests can instantiate it without singleton identifier collisions).
  - Uses the system UTC date (`YYYY-MM-DD` via `get_current_utc_date_string()` / `Time.get_datetime_dict_from_system(true)`, validated by `is_valid_utc_date_string()` including leap years) to derive a deterministic positive 64-bit integer seed (`1..2^63-1`) via `get_date_seed(date_str: String = "")` using namespaced SHA-256 (`HashingContext.HASH_SHA256` over `"FiveLetterDraw:DailyBag:" + date_str`, with an FNV-1a 64-bit fallback).
  - Generates the exact same initial 100-tile bag sequence for every player worldwide on that UTC day.
  - **UTC Midnight Countdown:** Provides `get_seconds_until_next_utc_midnight()` (clamped `1..86400`), `compute_seconds_until_midnight()`, `get_formatted_countdown_to_next_utc()`, and `format_countdown()` (`HH:MM:SS`).
  - **Daily Lockout & Summary Review:** Once a player completes today's Daily Bag (via automatic completion or manual Finish Run), Daily Bag locks for the remainder of that UTC day via `DailyManager.mark_daily_completed(utc_date, summary)` and clears `save_daily.json` via `SaveManager.clear_save("daily")` (completed Daily summaries remain backed by `DailyManager`'s `user://daily_records.json` ledger so tomorrow's UTC rollover cleanly starts a fresh Daily Bag). The Main Menu Daily Bag button displays `Daily Bag - Completed\n[Next in: HH:MM:SS]` updating live every second until UTC midnight (`00:00:00 UTC`). Tapping the completed button calls `TimeManager.reset()`, emits `daily_requested(true)`, queues `GameplayScreen.request_completed_daily_review(review_summary)` from `DailyManager.get_daily_record(utc_date)` (with fallback to a completed `save_daily.json`), and opens `GameplayScreen` directly in read-only `GameOverModal` summary review mode (`TimeManager` frozen, gameplay tile/action inputs disabled, **Share Results** active, and zero duplicate `StatsManager.record_run()` calls).
  - **UTC Midnight Rollover:** `purge_stale_daily_save(current_utc_date: String = "")` resolves injected or `/root/SaveManager` and clears any `"IN_PROGRESS"` Daily Bag save belonging to a previous UTC date (`saved_utc_date != current_utc_date`) on launch/entry while preserving current-day and `"COMPLETED"` saves.
- **REQ-3.2 - Free Play Mode:**
  - Unlimited sandbox runs using a fresh random seed per run.
  - Completing a Free Play run clears `user://saves/save_freeplay.json` and allows immediate **Play Again** into a brand-new 100-tile bag.
- **REQ-3.3 - Daily Result Sharing (`ShareManagerAutoLoad` in `game/autoloads/share_manager.gd`):**
  - Registered as `ShareManager` under `[autoload]` in `game/project.godot` (using `ShareManagerAutoLoad` as `class_name` so headless unit tests can instantiate it without singleton identifier collisions).
  - Isolates `const GAME_SHARE_URL: String = "https://example.com/five-letter-draw"` at the top of the script so the live store/landing URL can be swapped in before launch.
  - Exposes `generate_daily_share_text(summary: Dictionary, share_url: String = GAME_SHARE_URL) -> String` to produce a spoiler-free plain-text summary (never reading or emitting spelled 5-letter words):
    - **UTC Date Resolution:** Uses non-empty `summary["utc_date"]` when present, falling back for `DailyManager.get_daily_record()` payloads that omit `utc_date` via injected `set_daily_manager()`, 3-step headless-safe `_lookup_autoload("DailyManager", "get_current_utc_date_string")`, or system UTC date (`YYYY-MM-DD`).
    - **Header:** `Five Letter Draw <YYYY-MM-DD>` with `" ★ FULL BAG CLEAR!"` appended on the header line when `bool(summary.get("full_bag_cleared", false)) == true`.
    - **Score & Time:** `Score: <score>` and `Time: <MM:SS or HH:MM:SS>` formatted via `TimeManagerAutoLoad.format_time(elapsed_seconds)`.
    - **Words & Best Word:** `Words: <words_built>/20` (falling back to `word_history.size()` only when `words_built` is omitted), followed by `Best Word: +<best_word_score> pts` strictly when `words_built > 0` and `best_word_score > 0`. Accepts both nested `GameSession.build_run_summary()` `best_word` dictionaries (`{"word": String, "score": int}`) and flat `DailyManager.get_daily_record()` `best_word_score` integers, coercing JSON numbers to whole non-negative integers.
    - **Footer:** `Play now: <share_url>` (defaulting to `GAME_SHARE_URL` when omitted or blank).
  - Exposes `share_daily_results(summary: Dictionary, share_url: String = GAME_SHARE_URL) -> Dictionary`, emitting `results_shared(share_text: String, method: String)` (`"web_share"`, `"android_share"`, `"clipboard"`, or `"none"`) and returning `{"text": share_text, "clipboard_copied": bool, "native_triggered": bool}`:
    - **Web:** Escapes backslashes, quotes, backticks, `U+2028`/`U+2029`, and ASCII control characters via `static escape_js_string()`, invokes `navigator.share({title: 'Five Letter Draw', text: ...})` via `JavaScriptBridge.eval` (guarded by `Engine.has_singleton("JavaScriptBridge")`), and falls back to clipboard when unavailable or rejected.
    - **Android:** Dynamically checks `ResourceLoader.exists("res://addons/SharePlugin/Share.gd")` and invokes `share_text(...)` without compile-time plugin dependencies, falling back to clipboard when absent or declined.
    - **Clipboard Fallback:** Calls `DisplayServer.clipboard_set(share_text)` while guarding `DisplayServer.get_name() == "headless"` and `DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)`.
  - Provides deterministic test injection setters (`set_clipboard_handler()`, `set_js_eval_handler()`, `set_android_share_handler()`, `set_platform_override()`, and `set_daily_manager()`).
- **REQ-3.4 - Focus-Aware Active Timer & Wake Lock (`TimeManagerAutoLoad` in `game/autoloads/time_manager.gd`):**
  - Registered as `TimeManager` under `[autoload]` in `game/project.godot` with `process_mode = Node.PROCESS_MODE_ALWAYS` (using `TimeManagerAutoLoad` as `class_name` so headless unit tests can instantiate it without singleton identifier collisions).
  - Accumulates whole active gameplay seconds while started, focused, and not manually paused; emits `time_updated(seconds: int, formatted_str: String)` immediately on `start()`, on each whole-second tick, and on `reset()`.
  - Formats elapsed durations as `MM:SS` below `3600` seconds and `HH:MM:SS` at `3600+` seconds via `get_formatted_time()` and `static format_time(total_seconds: int)`, and exposes state query helpers (`is_active()`, `is_counting()`, `is_manually_paused()`, `is_focus_lost()`, `is_wake_lock_active()`).
  - Automatically pauses counting on focus loss or background notifications (`NOTIFICATION_APPLICATION_FOCUS_OUT`, `NOTIFICATION_WM_WINDOW_FOCUS_OUT`, `NOTIFICATION_APPLICATION_PAUSED`) and resumes on `NOTIFICATION_APPLICATION_FOCUS_IN`, `NOTIFICATION_WM_WINDOW_FOCUS_IN`, and `NOTIFICATION_APPLICATION_RESUMED` only when not manually paused (preserving modal pauses such as Pause, Statistics, How to Play, or Game Over across focus round-trips).
  - Updates `DisplayServer.screen_set_keep_on(true/false)` to match active counting state and clears it on `NOTIFICATION_EXIT_TREE` (guarded with `if DisplayServer.get_name() != "headless":` for headless test compatibility).

---

## 4. Visuals, 1930s Rubber-Hose Aesthetic & UI Layout

### 4.1 Theme Palette & Typography
- **REQ-4.1 - 1930s Rubber-Hose Monochrome Palette (`theme_1930s.tres` & `theme_constants.gd`):**
  - Assigned globally via `gui/theme/custom="res://resources/theme_1930s.tres"` in `game/project.godot` (alongside `gui/theme/custom_font="res://resources/default_font.tres"`), backed by `ThemeConstants` (`game/scripts/theme_constants.gd`, `class_name ThemeConstants`, `extends RefCounted`):
  - **Primary Monochrome Palette:**
    - `COLOR_BG_DARK = Color("#121212")`: OLED-friendly dark charcoal primary background (prevents OLED smearing and eye strain while matching boot splash and clear color).
    - `COLOR_PANEL_BG = Color("#0e0e10")`: Deep ink panel fill and `Button` pressed surface.
    - `COLOR_SURFACE_NORMAL = Color("#1c1c1e")`: Normal interactive button and tile surface.
    - `COLOR_SURFACE_HOVER = Color("#2c2c30")`: Hover and focus interactive button surface.
    - `COLOR_SURFACE_DISABLED = Color("#141416")`: Disabled button surface.
    - `COLOR_FOREGROUND = Color("#ffffff")`: Solid white borders and primary typography.
    - `COLOR_MUTED_TEXT = Color("#b3b3b3")`: Secondary and disabled button label ink (`font_disabled_color`).
  - **Borders & Geometry (`ThemeConstants` & `theme_1930s.tres`):**
    - `Button` (`normal`, `hover`, `focus`, `pressed`, `disabled`): `StyleBoxFlat` with `BORDER_WIDTH_BUTTON = 2` (`2px` `#ffffff` border) and `CORNER_RADIUS_BUTTON = 8` (`8px` corner radius).
    - `Panel` & `PanelContainer`: `StyleBoxFlat` with `#0e0e10` fill, `BORDER_WIDTH_PANEL = 3` (`3px` `#ffffff` border), and `CORNER_RADIUS_PANEL = 12` (`12px` corner radius).
    - `HSeparator`: `StyleBoxLine` with `#ffffff` color and `SEPARATOR_THICKNESS = 2` (`2px` thickness).
  - **Strictly Reserved Functional Chromatic Accents:** Chromatic color is prohibited in general chrome and menus, and reserved strictly for gameplay feedback:
    - **Active `2x Letter` Slot Highlight (`COLOR_BONUS_2X = Color("#d4a017")`):** Warm vintage gold/amber border and `2x` badge.
    - **Valid Word / Full Clear Feedback (`COLOR_VALID_WORD = Color("#538d4e")`):** Flat vintage green.
    - **Invalid Word / Discard Warning Feedback (`COLOR_INVALID_ERROR = Color("#b53b3b")`):** Flat vintage red.
    - **Swap Selection Highlight (`COLOR_SWAP_HIGHLIGHT = Color("#f57c00")`):** Flat orange.
- **REQ-4.2 - Bundled Font Stack & Web/HTML5 Symbol Fallbacks:**
  - Browser WASM exports cannot access OS system fonts. Both `res://resources/default_font.tres` and `res://resources/theme_1930s.tres` (`default_font`, `Button/fonts/font`, and `Label/fonts/font`) explicitly set `base_font = res://assets/fonts/DejaVuSans.ttf` alongside `res://assets/fonts/NotoSansSymbols-Regular.ttf` and `res://assets/fonts/DejaVuSans.ttf` in their `FontVariation` `fallbacks` array (never `SystemFont`). Explicitly binding `base_font` prevents Godot `4.7.2` headless `FontVariation.has_char()` crashes when `gui/theme/custom` overrides the default theme and locks glyph metrics across Windows, Android, and Web/WASM.
  - When styling faux-bold headings using a `FontVariation` over `DejaVuSans.ttf` (such as `TitleLabel` on `MainMenu`), keep `variation_embolden` in the `0.35` to `0.5` range (configured at `0.45`) and retain the same `NotoSansSymbols-Regular.ttf` and `DejaVuSans.ttf` `fallbacks` array so adjacent uppercase crossbars (for example, `TT` in `LETTER`) remain cleanly separated without touching.
  - Every Unicode symbol used across buttons and badges (`☰`, `✕`, `▸`, `▾`, `★`, `↺`, `↻`, `⌫`, `▶`, `→`, `<`, `|`, plus `||` composed from `|`) is verified via `font.has_char(ord(ch))` in automated unit tests (`game/tests/test_theme_and_helpers.gd`).

### 4.2 Mascot & Iconography
- **REQ-4.3 - 1930s Mascot Integration:**
  - Custom 1930s rubber-hose monochrome **Five Letter Draw** mascot artwork (3D-beveled `"F"` letter tile with corner `"4"` point value, pie-cut eyes, white cartoon gloves with 3 knuckle dashes, `"5"` drawstring tile bag, crossed walking legs with vintage shoes, and crisp white die-cut sticker contour; zero chromatic pixels) appears across:
    1. **Boot Splash (`game/project.godot`):** `#121212` background showing only `res://assets/icons/icon.png` (no text or version overlays).
    2. **Application & Adaptive Launcher Icons:** `res://assets/icons/icon.png` (`512x512` RGBA), `res://assets/icons/icon_foreground.png` (`432x432` RGBA transparent foreground with artwork centered inside Android's inner 66% / `284x284` safe mask zone), and `res://assets/icons/icon_background.png` (`432x432` solid `#121212` background), all tracked directly in Git (`filter: unset`, zero LFS pointers).
    3. **Studio Attribution Badge (`res://assets/icons/AudrainEntertainment.png`):** Official `1024x1024` circular monochrome Audrain Entertainment badge committed directly in Git for Credits attribution.
    4. **Main Menu Centerpiece:** Static, crisp `TextureRect` above the game title.
    5. **Pause Overlay & Game Over Modal:** Mascot vignette illustration inside the modal cards.

### 4.3 Portrait Layout & Screen Specifications
- **REQ-4.4 - Responsive Portrait Layout & Safe Areas (`SafeAreaLayout` in `game/scripts/safe_area_layout.gd`):**
  - Logical viewport: `720x1280` portrait (`window/handheld/orientation=1`, `window/stretch/mode="canvas_items"`, `window/stretch/aspect="expand"`), with `screen/immersive_mode=false` in `game/export_presets.cfg`.
  - Top-level screens use `SafeAreaLayout` (`class_name SafeAreaLayout`, `extends MarginContainer`), exposing configurable `base_margin_left`, `base_margin_top`, `base_margin_right`, and `base_margin_bottom`.
  - Updates `margin_left`, `margin_top`, `margin_right`, and `margin_bottom` theme constant overrides on `_ready()` and `NOTIFICATION_RESIZED` via `apply_safe_area_margins()` and `apply_insets()`, scaling physical cutout/gesture-bar insets from `DisplayServer.get_display_safe_area()` into logical viewport coordinates via `calculate_safe_insets(safe_area, window_size, viewport_size, window_origin)` (supporting desktop `window_origin` translation and adding zero extra offset in headless mode or when insets are zero).
- **REQ-4.5 - Main Menu Screen (`res://scenes/main_menu.tscn` & `MainMenu` in `game/scripts/main_menu.gd`):**
  - Entry scene `res://scenes/main.tscn` instances `res://scenes/main_menu.tscn` as its root `Control` (`MainMenu`, full-rect anchors, `theme_1930s.tres`, `#121212` full-rect `Background` `ColorRect`, and `SafeAreaLayout` with `32px` left/right and `48px` top/bottom base margins).
  - Centered `ContentVBox` (`separation = 22`) orders vertically:
    1. `MascotRect` (`TextureRect`, `res://assets/icons/icon.png`, `expand_mode = 1`, `stretch_mode = 5`, `custom_minimum_size = Vector2(0, 260)`, static with zero rotation/animation).
    2. `TitleBox` containing `TitleLabel` (`"FIVE LETTER DRAW"`, centered `64px` `FontVariation` with `variation_embolden = 0.45` and bundled fallbacks) and `SubtitleLabel` (`"100 Tiles. Five Letters."`, `#b3b3b3`, `30px`).
    3. `DailyButton` and `FreePlayButton` (`custom_minimum_size = Vector2(0, 112)`, `36px`).
    4. `MenuSeparator` (`HSeparator`, `2px` solid white `StyleBoxLine` from `theme_1930s.tres`) strictly between `FreePlayButton` and `StatsButton`.
    5. `StatsButton` (`"Statistics"`), `HowToPlayButton` (`"How to Play"`), and `CreditsButton` (`"Credits"`) (`custom_minimum_size = Vector2(0, 76)`, `32px`).
  - **Dynamic Mode Refresh & UTC Countdown:** On `_ready()`, `NOTIFICATION_APPLICATION_FOCUS_IN`, and each 1-second `CountdownTimer` tick, `MainMenu` calls `DailyManager.purge_stale_daily_save()` and updates `DailyButton` (`"Daily Bag - Completed\n[Next in: HH:MM:SS]"`, `"Resume Daily Bag\n[YYYY-MM-DD]"`, or `"Daily Bag\n[YYYY-MM-DD]"`) and `FreePlayButton` (`"Resume Free Play"` or `"Free Play"`). Supports `set_managers()` test injection alongside dynamic `/root/` and unparented sibling lookup.
  - **Navigation & Overlay Contract:** Emits typed signals (`daily_requested(is_completed_review: bool)`, `free_play_requested()`, `statistics_requested()`, `how_to_play_requested()`, `credits_requested()`). Uses `ResourceLoader.exists(...)` (never `FileAccess.file_exists(...)`) to transition to `res://scenes/gameplay_screen.tscn` via `change_scene_to_file()` on primary runs: when `is_completed == true`, `MainMenu` preserves `TimeManager.reset()` and `daily_requested.emit(true)` and queues `GameplayScreen.request_completed_daily_review()` from `DailyManager.get_daily_record(utc_date)` before transitioning to `gameplay_screen.tscn`; when launching normal Daily Bag or Free Play runs, it clears any stale pending review flag. Pre-instances `HowToPlayModal` (`res://scenes/how_to_play_modal.tscn`) and `CreditsModal` (`res://scenes/credits_modal.tscn`) as hidden child overlays in `main_menu.tscn`, reopening existing overlays via `open_modal()` with `move_child()` front-ordering and closing sibling menu modals via `_close_other_menu_modals()` (and opening `res://scenes/statistics_screen.tscn` as a non-duplicate child overlay when present).
- **REQ-4.6 - Gameplay Screen (`res://scenes/gameplay_screen.tscn` & `GameplayScreen` in `game/scripts/gameplay_screen.gd`):**
  - Full-rect `Control` (`GameplayScreen`) using `res://resources/theme_1930s.tres`, `#121212` full-rect `Background` `ColorRect`, and a single vertical `SafeAreaLayout` (`24px` base margins) -> `ContentVBox` (`separation = 12`) hierarchy preventing overlap across `16:9` through `21:9` phones and `4:3` tablets.
  - Vertical sections inside `ContentVBox`:
    1. **`HeaderRow` (`64px` min height):** `BackButton` (`"<"`, `64x64`, syncs elapsed time, calls `SaveManager.flush_save()`, pauses `TimeManager`, emits `back_requested`, and returns to `res://scenes/main_menu.tscn`), `HeaderCenter` (`ModeTitleLabel` displaying `"DAILY BAG • YYYY-MM-DD"` using `•` `U+2022` or `"FREE PLAY"`, plus live `TimerLabel` bound to `TimeManager.time_updated`), `StatsButton` (`"Stats"`, `96x64`), and `PauseButton` (`"||"`, `64x64`).
    2. **`HudPanel` (`#0e0e10` fill, `3px` `#ffffff` border, `12px` corners):** `HudMetricsRow` (`ScoreLabel` `"SCORE: N"`, `BagLabel` `"BAG: NN"`, `WordsLabel` `"WORDS: W/20"`), `HudDivider` (`HSeparator`), and `LastWordLabel` (`"STAGE A 5-LETTER WORD"` at run start or `"LAST: WORD (+NN)"` from the latest `word_history` entry).
    3. **`TopBoardSpacer`:** Expanding vertical spacer (`size_flags_vertical = 3`, `mouse_filter = IGNORE`) for responsive aspect scaling.
    4. **`ToastOverlay`:** Persistent fixed-height `56px` `PanelContainer` (`visible = true`, `modulate.a = 0.0` when idle, `mouse_filter = IGNORE`, single-line clipped `ToastLabel` at `20px`) displaying alpha-tweened or tactical-mode persistent feedback (`"+<score> PTS!"`, `"Full Bag Clear! +100"`, `"Need 5 letters"`, `"Not in word list"`, `"Tap a tile to Swap (<N> left)"`, `"Swapped tile"`, `"Tap a tile to Discard (forfeits Full Bag Clear)"`, `"Tile discarded"`) with functional accent borders/tints (`COLOR_VALID_WORD`, `COLOR_INVALID_ERROR`, `COLOR_SWAP_HIGHLIGHT`) and zero vertical layout jitter on `WordStage` or `TileRack`.
    5. **`WordStage` & `TileRack`:** `res://scenes/word_stage.tscn` and `res://scenes/tile_rack.tscn` separated by `MidBoardSpacer` (`stretch_ratio = 0.4`) and followed by `BottomBoardSpacer` (`stretch_ratio = 0.8`).
    6. **`PrimaryActionsRow` (`76px` height):** `BackspaceButton` (`"⌫"`, `96x76`), `ClearButton` (`"Clear"`, `140x76`), and expanding inverted monochrome `SubmitButton` (`"SUBMIT WORD"`, `#ffffff` normal fill with `#121212` text and `variation_embolden = 0.45`).
    7. **`TacticalActionsRow` (`68px` height):** `ShuffleButton` (`"Shuffle"`), `SwapButton` (`"Swap (N)"`, disabled when `not session.can_swap()`), `DiscardButton` (`"Discard"`, disabled when `not session.can_discard()`), and `FinishButton` (`"Finish"`, disabled when `not session.is_in_progress()`).
  - **Tactical Targeting & Stylebox Restoration:** Activating `"swap"` or `"discard"` mode highlights occupied `TileRack` and `WordStage` tiles (`SWAP_TARGET` / `DISCARD_TARGET`) and applies a tinted `3px` functional accent border to the armed tactical button while caching and restoring original button stylebox overrides (`_original_button_styles`) when cancelled (re-tap, `Escape`, or another board action) or executed.
  - **Inline Finish Confirmation (`FinishConfirmModal`):** Full-rect `MOUSE_FILTER_STOP` overlay (`0.9`-alpha `#121212` `Backdrop`, `SafeAreaLayout` `32px`/`48px`, centered `580px`-min-width `#0e0e10` `CardPanel` with `3px` `#ffffff` border and `12px` corners) showing `"FINISH RUN?"`, warning copy, `"Keep Playing"` (`KeepPlayingButton`), and vintage-red-accented `"Finish Run"` (`ConfirmFinishButton` calling `session.finish_run()`).
  - **Keyboard Shortcuts (`_unhandled_input`):** When `session` is in progress and no blocking modal is open (guarding modifier chords), `A-Z` stages the first matching unstaged rack tile, `Backspace` calls `session.backspace_stage()`, `Enter` / `KP_Enter` submits the current word, and `Escape` (`ui_cancel`) cancels active tactical mode or dismisses `FinishConfirmModal`.
  - **Session Binding, Run Completion & Overlay Hooks:** Binds `GameManager.get_active_session()` or starts a standalone Free Play fallback (`TimeManager.start(0)`) when launched directly; exposes `set_managers()` (with optional `daily_manager`, `stats_manager`, and `share_manager` parameters), `bind_session()`, `request_completed_daily_review()`, `clear_pending_completed_daily_review()`, `enter_completed_daily_review()`, `is_completed_daily_review()`, `get_session()`, `get_tactical_mode()`, `is_manual_pause_active()`, `is_finish_confirm_open()`, `resume_from_pause()`, `return_to_main_menu()`, `get_toast_text()`, `get_toast_accent_color()`, and signals (`back_requested`, `statistics_requested`, `pause_requested`, `run_finished(summary)`). Pre-instances `PauseOverlay` (`res://scenes/pause_overlay.tscn`) and `GameOverModal` (`res://scenes/game_over_modal.tscn`) as hidden child overlays (and opens optional `res://scenes/statistics_screen.tscn` via `ResourceLoader.exists(...)`). On `run_completed` (with duplicate-completion guard), `GameplayScreen` pauses `TimeManager` and injects final `elapsed_seconds`, calls `StatsManager.record_run(mode, summary)`, locks Daily Bag via `DailyManager.mark_daily_completed()` and clears `save_daily.json` (or clears `save_freeplay.json` in Free Play), and opens `GameOverModal`. `BackButton` guards `SaveManager.flush_save()` so completed or review runs never resurrect cleared saves. All inline `FontVariation` resources bind `base_font = DejaVuSans.ttf` with `[NotoSansSymbols-Regular.ttf, DejaVuSans.ttf]` fallbacks, and `<`, `|`, `⌫`, and `•` pass `has_char()`.
  - **Reusable Gameplay Tile Widgets (`REQ-4.6` Components):**
    - **`LetterTile` (`res://scenes/letter_tile.tscn` & `LetterTile` in `game/scripts/letter_tile.gd`, `extends Button`):** Default `custom_minimum_size = Vector2(96, 96)` with `mouse_filter = IGNORE` on `LetterLabel` (`font_size = 52`, `FontVariation` over `DejaVuSans.ttf` with `variation_embolden = 0.45` and bundled `NotoSansSymbols-Regular.ttf` / `DejaVuSans.ttf` fallbacks) and bottom-right `PointsLabel` (`font_size = 20`, `FontVariation` over `DejaVuSans.ttf` with `variation_embolden = 0.4` and the same bundled fallbacks). Resolves point values (`1..10`) dynamically via `LetterBag.get_letter_points()` after trimming and uppercasing. Enforces non-collapsing empty slots (`visible = true`, `disabled = true`, `focus_mode = FOCUS_NONE`, blank labels): empty slots retain `BONUS_2X` gold border feedback when assigned to an active `WordStage` slot, while `SWAP_TARGET` and `DISCARD_TARGET` coerce to `EMPTY` when unoccupied. Supports `LetterTile.VisualState` (`NORMAL`, `EMPTY`, `BONUS_2X`, `VALID_FLASH`, `INVALID_FLASH`, `SWAP_TARGET`, `DISCARD_TARGET`) styled via `ThemeConstants` (`2px` white/dimmed borders for `NORMAL`/`EMPTY`, `3px` functional chromatic borders for active states, `8px` corner radius). Exports `slot_index: int`, `letter_font_size: int`, and `points_font_size: int`; emits `tile_pressed(slot_index: int)` only when occupied and enabled; exposes `set_tile()`, `set_visual_state()`, `clear_tile()`, `get_letter()`, `get_points()`, `get_visual_state()`, `is_empty()`, `get_letter_label()`, and `get_points_label()`.
    - **`WordStage` (`res://scenes/word_stage.tscn` & `WordStage` in `game/scripts/word_stage.gd`, `extends VBoxContainer`):** Pairs `BadgeRow` (`HBoxContainer`, `separation = 10`, `5` persistent `CenterContainer -> PanelContainer (BadgePill) -> Label ("2x")` slots using `COLOR_BONUS_2X` fill, `#121212` text, and `FontVariation` with `variation_embolden = 0.45` and bundled fallbacks; inactive pills keep `visible = true` with `modulate.a = 0.0` so column alignment stays locked) with `SlotsRow` (`HBoxContainer`, `separation = 10`, `5` persistent `LetterTile` instances `Slot0`..`Slot4` sized `96x108` with `letter_font_size = 50` and `points_font_size = 20`). Consumes `GameSession` staged slot dictionaries (`{"letter": String, "origin_rack_index": int}`) via `set_stage_state(staged_tiles: Array, active_2x_slot: int)` (clamping `0..4`) and `set_active_2x_slot(active_2x_slot: int)`, emits `stage_slot_pressed(stage_index: int)`, exposes `get_active_2x_slot()`, `get_slot_tile()`, `get_slot_count()`, `get_badge_pill()`, `get_badge_label()`, and `is_badge_active()`, and provides tree-guarded feedback helpers `play_valid_pop()` (green `VALID_FLASH` + centered `pivot_offset` scale pulse) and `play_invalid_shake()` (red `INVALID_FLASH` + local `SlotsRow.position.x` shake without shifting `WordStage` bounds or `get_combined_minimum_size()`).
    - **`TileRack` (`res://scenes/tile_rack.tscn` & `TileRack` in `game/scripts/tile_rack.gd`, `extends GridContainer`):** Configured with `columns = 4` (`h_separation = 14`, `v_separation = 14`) holding `12` persistent `LetterTile` slots (`Tile0`..`Tile11`, `custom_minimum_size = Vector2(116, 128)`, `letter_font_size = 56`, `points_font_size = 22`). Maintains fixed `3x4` grid positions when entries are `""` (`visible = true`, `EMPTY` state), defines `RACK_SIZE = 12`, `GRID_COLUMNS = 4`, `MODE_NORMAL = "normal"`, `MODE_SWAP = "swap"`, and `MODE_DISCARD = "discard"`, emits `rack_tile_pressed(rack_index: int)`, and exposes `set_rack_tiles(rack_tiles: Array[String])`, `set_tactical_mode(mode: String)` (switching occupied tiles between `NORMAL`, `SWAP_TARGET`, and `DISCARD_TARGET` while keeping empty slots `EMPTY`), `get_tactical_mode()`, `get_rack_tiles()`, `get_tile()`, and `get_tile_count()`.
- **REQ-4.7 - Pause Overlay (`res://scenes/pause_overlay.tscn` & `PauseOverlay` in `game/scripts/pause_overlay.gd`):**
  - Full-rect `Control` (`class_name PauseOverlay`, `MOUSE_FILTER_STOP`) layered over `GameplayScreen` with a 100% opaque `#121212` (`ThemeConstants.COLOR_BG_DARK`, alpha `1.0`) `Backdrop` `ColorRect` concealing all `WordStage` and `TileRack` tiles while paused so the timer cannot be exploited.
  - Wraps centered contents inside `SafeAreaLayout` (`32px` left/right, `48px` top/bottom base margins) and a `580px`-min-width 1930s `CardPanel` (`#0e0e10` fill, `3px` `#ffffff` border, `12px` radius) displaying the static monochrome mascot (`res://assets/icons/icon.png`, `220px` height), faux-bold `PAUSED` header (`DejaVuSans.ttf` `FontVariation` with `variation_embolden = 0.45` and bundled `NotoSansSymbols-Regular.ttf` + `DejaVuSans.ttf` fallbacks), active mode subtitle (`"Daily Bag [YYYY-MM-DD]"` or `"Free Play"`), `HSeparator`, inverted `▶ Resume` button (`TimeManager.resume()`, hides overlay, emits `resumed`), and `Main Menu` button (`SaveManager.flush_save()`, keeps `TimeManager` paused, emits `main_menu_requested`, transitions to `res://scenes/main_menu.tscn`).
  - Supports `ui_cancel` (`Escape`) and Android hardware Back (`NOTIFICATION_WM_GO_BACK_REQUEST`) resume while visible, `set_managers()` test injection, and 3-step `/root/` and unparented root `Window` sibling lookup.
- **REQ-4.8 - Game Over / Run Summary Modal (`res://scenes/game_over_modal.tscn` & `GameOverModal` in `game/scripts/game_over_modal.gd`):**
  - Full-rect `Control` (`class_name GameOverModal`, `MOUSE_FILTER_STOP`) with a 100% opaque `#121212` `Backdrop`, `SafeAreaLayout` (`24px` left/right, `36px` top/bottom base margins), and a `620px`-min-width 1930s `CardPanel` (`#0e0e10` fill, `3px` `#ffffff` border, `12px` radius).
  - Displays the monochrome mascot vignette (`156px` height), `"FULL BAG CLEAR!"` (`ThemeConstants.COLOR_VALID_WORD` `#538d4e`) + `"★ +100 Bonus"` callout when `full_bag_cleared == true` (or `"RUN COMPLETE"` otherwise), mode subtitle (`"DAILY BAG • YYYY-MM-DD"` or `"FREE PLAY"`), `HSeparator`, and a compact 2x2 metrics grid (`Final Score` whole integer, `Words Built` `"X/20"`, `Best Word` `"WORD (+NN)"` or `"---"`, and `Active Time` `MM:SS` / `HH:MM:SS` via `TimeManagerAutoLoad.format_time`, normalizing both nested `GameSession` dicts and flat `DailyManager` records with strict integer coercion). The optional Top Words scroll list is omitted from the compact card so all metrics and controls fit cleanly at `720x1280`.
  - **Daily Bag Mode (`mode == "daily"`):** Displays a live 1-second `"Next Daily Bag in HH:MM:SS"` countdown (`CountdownTimer` calling `DailyManager.get_formatted_countdown_to_next_utc()`), a fixed-height `28px` status label (`"Copied to clipboard!"`, `"Results shared!"`, or `"Share unavailable"` avoiding vertical jitter), an inverted `Share Results` button (`ShareManager.share_daily_results(summary)`), `Statistics` (opening `res://scenes/statistics_screen.tscn`), and `Main Menu` (without calling `flush_save()`); hides `PlayAgainButton`.
  - **Free Play Mode (`mode == "free_play"`):** Displays an inverted `Play Again` button (starts a fresh randomly seeded run via `GameManager.start_free_play_run()`, starts `TimeManager` at `0`, closes modal, emits `play_again_requested`), `Statistics`, and `Main Menu`; hides `ShareButton`, status label, and countdown label.
  - Consumes `ui_cancel` while visible so the dead board underneath cannot react, supports `setup()` / `set_summary()`, `set_managers()` injection, and 3-step dynamic autoload lookup.
- **REQ-4.9 - Full-Screen Opaque Statistics Screen (`res://scenes/statistics_screen.tscn`):**
  - 100% opaque `#121212` full-viewport backdrop (`MOUSE_FILTER_STOP`) completely concealing underlying menu or gameplay screens.
  - Connected 1930s `TabContainer` switching cleanly between **Daily Bag** and **Free Play** tabs, backed by segregated mode buckets from `StatsManager` (`StatsManagerAutoLoad`).
  - Displays 6 core whole-number metrics per mode in a clean multi-row card grid (while `StatsManager` also tracks `total_score` and `best_word_score` internally):
    1. **Games Played** (integer)
    2. **Best Score** (integer)
    3. **Average Score** (rounded integer; `0` when 0 games played)
    4. **Best Single Word** (`WORD (NN)` or `"---"` when none recorded)
    5. **Total Words Built** (integer)
    6. **Full Bag Clears** (integer count of 100-tile / 20-word clears)
- **REQ-4.10 - How to Play Modal (`res://scenes/how_to_play_modal.tscn` & `HowToPlayModal` in `game/scripts/how_to_play_modal.gd`):**
  - Full-viewport `MOUSE_FILTER_STOP` overlay (`0.94`-alpha `#121212` `Backdrop`) wrapped in `SafeAreaLayout` (`24px` left/right, `48px` top/bottom base margins) and a 1930s `CardPanel` (`#0e0e10` fill, `3px` `#FFFFFF` border, `12px` rounded corners, `24px` content inset).
  - Displays a centered `64px` faux-bold `HOW TO PLAY` title (`variation_embolden = 0.45` with bundled `NotoSansSymbols-Regular.ttf` and `DejaVuSans.ttf` fallbacks), `HSeparator`, BBCode `RulesText` backed by `RulesTextScaler` (`game/scripts/rules_text_scaler.gd`, `class_name RulesTextScaler`, `extends RichTextLabel`, `scroll_active = false`, `max_font_size = 30`, `min_font_size = 14`, explicit fallback-equipped `normal_font` and `bold_font` at `variation_embolden = 0.45`), and an `80px`-tall `36px` `"Got It!"` `CloseButton`.
  - `RulesTextScaler.scale_text_to_fit() -> int` updates `normal_font_size` and `bold_font_size` on `_ready()`, `resized`, `visibility_changed`, and deferred layout inside `open_modal()` / `refresh_layout()` so rules copy covering the 100-tile bag (`1 to 10` pts, no blanks) & `3x4` 12-tile rack, standard 5-letter words (repeating letters, plurals, inflections, and held-tile word reuse allowed), `+10` word bonus + rotating `2x Letter` slot (`Slot 1 → 2 → 3 → 4 → 5 → 1`), `+100` Full Bag Clear bonus (20 words, zero discards), Swap (`3` charges, keeps Full Bag Clear alive) vs. Discard (unlimited, forfeits Full Bag Clear), free Shuffle, and Daily Bag (UTC seed with countdown lockout) vs. Free Play (unlimited random seeds) fits cleanly without scrolling or clipping.
  - Exposes `open_modal()`, `close_modal()`, `refresh_layout()`, and `closed` signal; dismisses cleanly via `"Got It!"`, `ui_cancel` (`Escape`), and `NOTIFICATION_WM_GO_BACK_REQUEST`.
- **REQ-4.11 - Credits Modal (`res://scenes/credits_modal.tscn` & `CreditsModal` in `game/scripts/credits_modal.gd`):**
  - Full-viewport `MOUSE_FILTER_STOP` overlay matching the 1930s card framing (`0.94`-alpha `#121212` `Backdrop`, `SafeAreaLayout` `24px`/`48px`, `CardPanel` `#0e0e10` fill / `3px` `#FFFFFF` border / `12px` radius / `24px` inset), centered `64px` faux-bold `CREDITS` header (`variation_embolden = 0.45` with bundled fallbacks), `HSeparator`, and `80px`-tall `36px` `"Got It!"` `CloseButton`.
  - Presents 3 horizontal attribution rows (`HBoxContainer`) with `144x144` circular monochrome badges, word-wrapped `24px` attribution copy, and `48x48` high-contrast white link buttons (`#FFFFFF` normal fill so the black-line-art `res://assets/icons/web_icon.png` globe remains legible on the dark `#0e0e10` card), with zero raw URL strings in visible labels, buttons, or tooltips:
    1. **Open Game Stack:** `res://assets/icons/OpenGameStackMonoChrome.png`, `"Developed by Open Game Stack"`, `https://opengamestack.org/`
    2. **Audrain Entertainment:** `res://assets/icons/AudrainEntertainment.png`, `"Published by Audrain Entertainment"`, `https://audrain.games/`
    3. **GitHub Open Source:** `res://assets/icons/github_icon.png`, `"Five Letter Draw is an open-source game hosted on GitHub"`, `https://github.com/OpenGameStack-Games/FiveLetterDraw`
  - Stores URLs strictly in script constants, dispatches links through an injectable `Callable` (`set_url_opener(opener: Callable)`) defaulting to `OS.shell_open()`, emits `closed` and `link_opened(url: String)`, and dismisses cleanly via `"Got It!"`, `ui_cancel` (`Escape`), and `NOTIFICATION_WM_GO_BACK_REQUEST`.

---

## 5. Data & Persistence (`user://`)

- **REQ-5.1 - Atomic Mid-Run Session Auto-Save (`SaveManagerAutoLoad` in `game/autoloads/save_manager.gd`):**
  - Registered as `SaveManager` under `[autoload]` in `game/project.godot` (using `SaveManagerAutoLoad` as `class_name` so headless unit tests can instantiate it cleanly).
  - Manages independent save slots inside a configurable save directory (`DEFAULT_SAVE_DIR = "user://saves"`, overridable via `set_save_dir()`) for Daily Bag (`save_daily.json`) and Free Play (`save_freeplay.json`).
  - Uses atomic write-flush-close-verify-rename (`<target>.tmp` written, flushed, closed, and verified non-empty before replacing `<target>`: single-step `DirAccess.rename_absolute` on POSIX platforms, or removing existing `<target>` only after temp verification on Windows where rename fails on existing destinations) so crashes or OS process termination never corrupt save files.
  - Validates all 16 schema keys from `GameSession.REQUIRED_SERIALIZATION_KEYS` (including `full_bag_cleared`) and enforces `mode` match in both `save_session()` and `load_session()`, logging `push_warning(...)` and returning `{}` on missing or corrupted files without leaving valid saves overwritten.
  - Resolves `/root/GameManager` and `/root/TimeManager` dynamically (with `set_game_manager()` and `set_time_manager()` test injection), syncs `elapsed_seconds` from active `TimeManager` during `flush_save()`, and wires `flush_save()` to `GameManager.state_changed` (leaving saved files intact on `GameManager.clear_session()` until explicit `clear_save(mode)`) as well as focus/background/close notifications.
  - Serializes complete deterministic session state:
    - `schema_version` (`int`)
    - `mode` (`"daily"` or `"free_play"`)
    - `utc_date` (`"YYYY-MM-DD"`, used to validate Daily Bag rollover)
    - `rng_seed` / `rng_state` (`int`, encoded as canonical decimal strings in `GameSession.to_dict()` and parsed back to `int` in `GameSession.from_dict()` before restoring `LetterBag.from_dict()`, because `JSON.parse_string()` parses JSON numbers as IEEE 754 float64 with 53-bit integer precision and would otherwise round large 64-bit RNG state values; `LetterBag` itself continues to use integer `rng_seed`/`rng_state` fields)
    - `bag_tiles` (`Array` of remaining tile entries in exact draw order)
    - `rack_tiles` (`Array` of 12 rack slot states)
    - `staged_tiles` (`Array` of 5 Word Stage slot states and origin rack indices)
    - `score` (`int`)
    - `word_history` (`Array` of `{ "word": String, "score": int, "bonus_slot": int }`)
    - `active_2x_slot` (`int`, `0..4`)
    - `swaps_remaining` (`int`, `0..3`)
    - `discards_used` (`int`)
    - `elapsed_seconds` (`int`)
    - `status` (`"IN_PROGRESS"` or `"COMPLETED"`)
    - `full_bag_cleared` (`bool`)
  - Automatically flushes on every gameplay mutation (stage/unstage, submit word, swap, discard, shuffle, finish) and on `NOTIFICATION_APPLICATION_FOCUS_OUT`, `NOTIFICATION_APPLICATION_PAUSED`, `NOTIFICATION_WM_WINDOW_FOCUS_OUT`, and `NOTIFICATION_WM_CLOSE_REQUEST`.
- **REQ-5.2 - Lifetime Mode Statistics (`StatsManagerAutoLoad` in `game/autoloads/stats_manager.gd`):**
  - Registered as `StatsManager` under `[autoload]` in `game/project.godot` (using `StatsManagerAutoLoad` as `class_name` for clean test instantiation), with configurable storage path via `set_stats_path()` defaulting to `user://stats.json`.
  - Uses Windows-safe atomic write-flush-close-verify-rename persistence (`<target>.tmp`) and recovers cleanly from missing or corrupted JSON files.
  - Persists segregated `"daily"` and `"free_play"` buckets tracking 8 keys per mode (`games_played`, `total_score`, `best_score`, `average_score` as rounded whole integer or `0` when `games_played == 0`, `best_word`, `best_word_score` cleared to `0` when `best_word` is empty, `total_words_built`, and `full_bag_clears`) plus a persisted `recorded_daily_dates` array (`has_recorded_daily()`, `get_recorded_daily_dates()`) preventing duplicate Daily Bag stats recording across summary reviews and restarts.
  - Exposes `record_run()`, `get_mode_stats()`, `get_all_stats()`, `load_stats()`, and `stats_updated(mode, mode_stats)`, normalizing both nested `GameSession.build_run_summary()` `best_word` dictionaries (`{"word": String, "score": int, ...}`) and flat `best_word` / `best_word_score` summary dictionaries.
  - Enforces strict `int()` conversion when loading JSON numbers so floating-point formatting (`12.0`) never leaks into runtime state or UI labels.
- **REQ-5.3 - Daily Completion Ledger (`DailyManagerAutoLoad` in `game/autoloads/daily_manager.gd`):**
  - Configurable ledger path via `set_ledger_path()` defaulting to `user://daily_records.json` and `SaveManager` injection via `set_save_manager()` (falling back to `/root/SaveManager`).
  - Uses Windows-safe atomic write-flush-close-verify-rename persistence (`<target>.tmp`) keyed by validated UTC date (`YYYY-MM-DD`).
  - Exposes `load_records()`, `is_daily_completed()`, `get_daily_record()` (deep copy), `mark_daily_completed()` (immutable once recorded for a UTC date, emitting `daily_completed(date_str, record)`), normalizing both nested `GameSession.build_run_summary()` `best_word` dictionaries (`{"word": String, "score": int, ...}`) and flat `best_word` / `best_word_score` records into `score`, `words_built` (representing `X/20`), `best_word`, `best_word_score`, `full_bag_cleared`, and `elapsed_seconds`.
  - Enforces strict `int()` conversion when loading JSON numbers and safely skips invalid date keys or malformed entries on reload.

---

## 6. Platform Specifics, Export & CI/CD

- **REQ-6.1 - Renderer & Mobile Power Efficiency:**
  - `renderer/rendering_method="gl_compatibility"` and `renderer/rendering_method.mobile="gl_compatibility"` for broad Android OpenGL ES 3.0 and WebGL 2.0 compatibility.
  - `window/vsync/vsync_mode=1` enabled to cap mobile frame pacing and prevent battery drain/thermal throttling.
  - `window/touchscreen/emulate_touch_from_mouse=true` for unified desktop, web, and mobile pointer testing.
- **REQ-6.2 - Export Resource Packaging (`game/export_presets.cfg`):**
  - Both `Android` (`preset.0`) and `Web` (`preset.1`) must include `*.ttf, *.txt, *.json` in `include_filter` so bundled fallback fonts and `res://assets/words/words.txt` are packaged reliably under `export_filter="all_resources"`.
- **REQ-6.3 - Android 16 KiB Page Alignment, Symbols & Google Play Release CI:**
  - Exported as `FiveLetterDraw.aab` (`export_path="FiveLetterDraw.aab"` in `game/export_presets.cfg`) with `min_sdk=24`, `target_sdk=36`, and `gradle_build/export_debug_symbols=true`. Both `.github/workflows/android_release.yml` and `.github/workflows/play_release.yml` standardize on `FiveLetterDraw.aab` and upload workflow artifact `FiveLetterDraw-Android` (containing `.aab`, `*-native-debug-symbols.zip`, and R8/ProGuard `mapping.txt`).
  - Validated in CI via `scripts/validate_android_16kb.py` (release AARs, `.aab`, and `--strict-zip` `.apks`), `bundletool`, and `zipalign -c -P 16 -v 4`.
  - Dedicated Google Play deployment workflow (`.github/workflows/play_release.yml`) triggers on `push: tags: ['v*']` and `workflow_dispatch` (with a required `track` `choice` input: `internal`, `alpha`, `beta`, or `production`, defaulting to `production`). It uses least-privilege `permissions: contents: read` and omits `softprops/action-gh-release` so `.github/workflows/android_release.yml` remains the sole owner of GitHub Release asset uploads.
  - **Zero Keystores in Git & Safe Secret Guards:** Production signing keys and service account credentials are NEVER stored in the repository; they are injected exclusively via GitHub Actions Secrets (`KEYSTORE_BASE64`, `KEYSTORE_ALIAS` / `KEY_ALIAS`, `KEYSTORE_PASSWORD`, `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`). `play_release.yml` binds `KEYSTORE_BASE64` and `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` to workflow `env:` variables and guards `r0adkll/sign-android-release@v1` (`if: env.KEYSTORE_BASE64 != ''`) and `r0adkll/upload-google-play@v1` (`if: env.GOOGLE_PLAY_SERVICE_ACCOUNT_JSON != '' && env.KEYSTORE_BASE64 != ''`, targeting `packageName: com.AudrainEntertainment.FiveLetter`, `releaseFiles: game/*.aab`, `mappingFile: game/android/build/outputs/mapping/release/mapping.txt`, and `status: completed`) without referencing `secrets.*` directly in `if:` expressions.
- **REQ-6.4 - Web Export & Itch.io Deployment:**
  - Tag pushes (`v*`) build `game/export/web/index.html`, upload `Web-Export.zip` to GitHub Releases, and deploy via Butler to Itch.io when `BUTLER_API_KEY`, `ITCH_USERNAME`, and `ITCH_GAME` secrets are configured.

---

## 7. Asset Management and Git Storage

- **Template & Core Runtime Assets in Git:** Starter fonts (`game/assets/fonts/DejaVuSans.ttf`, `game/assets/fonts/NotoSansSymbols-Regular.ttf`), core icons (`game/assets/icons/`), and the plain-text word dictionary (`game/assets/words/words.txt`, enforced to LF line endings via `.gitattributes` rule `game/assets/words/*.txt text eol=lf`) are tracked directly in standard Git history so clones and headless CI runs work without LFS pointer failures.
- **Large Binary Media via Git LFS:** Large user-added binary media (audio, high-res source archives, video, 3D assets) use Git LFS per `.gitattributes` (`git lfs install`).
