# Manual Testing Guide

This document outlines the strict manual testing procedures required before any release candidate can be deployed.

## Test 0.1: OpenGameStack Tool Manifest Verification
- **Step 1:** Verify `ogs_stack.json` exists in the repository root.
- **Step 2:** Validate that `ogs_stack.json` contains valid JSON declaring Godot engine version `4.7.2`.
- **Expected:** Manifest is present, valid JSON, and compatible with the OGS Launcher.

## Test 0.2: Starter Assets and Git LFS Verification
- **Step 1:** In the repository root, run `git lfs ls-files`.
- **Expected:** Verify that zero starter assets in `game/assets/fonts/` or `game/assets/icons/` appear in the output. Starter fonts and icons must be tracked directly in Git rather than via Git LFS pointers.
- **Step 2:** Inspect the size and headers of starter assets (for example, `game/assets/icons/icon.png` and `game/assets/fonts/DejaVuSans.ttf`).
- **Expected:** Files are full binaries (icon has PNG magic header `\x89PNG\r\n\x1a\n` and size > 1 KB; font has TrueType binary structure and size > 1 KB), not 130-byte LFS pointer stubs starting with `version https://git-lfs.github.com/spec/v1`.
- **Step 3:** (Template Instantiation Verification) Instantiate a fresh test repository from this template on GitHub using "Use this template" or clone without LFS endpoints.
- **Expected:** Godot headless editor import (`godot --headless --editor --quit --path game`) succeeds without 404 asset download failures or missing font/icon resource errors.


## Test 1.0: Launch & Boot
- **Step 1:** Open the app.
- **Expected:** The app boots to the main menu without crashing.

## Test 1.1: WordBank Dictionary Integrity & Automated Validation
- **Step 1:** Verify `game/assets/words/words.txt` is tracked directly in Git (not listed in `git lfs ls-files`), uses UTF-8 without BOM and LF line endings, and contains `>= 8,000` sorted unique uppercase 5-letter words (`8,555` entries).
- **Step 2:** Run the Python dataset validation tests: `python -m unittest discover -s scripts -p "test_*.py" -v`.
- **Expected:** `test_word_list.py` passes (`OK`), confirming format (`^[A-Z]{5}$`), vowel presence (`A/E/I/O/U/Y`), strict sorting, repeating-letter/inflected word inclusions, and exclusion of profanity, abbreviations, and Roman numerals.
- **Step 3:** Run the headless Godot import and unit test suite:
  `godot --headless --editor --quit --path game`
  `godot --headless --path game -s res://tests/test_runner.gd`
- **Expected:** Test runner exits with code `0` and reports `0 Failed`, with all `test_word_bank.gd` cases passing and startup logs confirming `WordBank: Loaded 8555 valid 5-letter words from 'res://assets/words/words.txt'.`.

## Test 1.2: LetterBag Distribution & Seeded Draw Verification
- **Step 1:** Run the headless Godot import pass and automated test suite:
  `godot --headless --editor --quit --path game`
  `godot --headless --path game -s res://tests/test_runner.gd`
- **Expected:** Test runner exits with code `0` and reports `0 Failed`, with all `test_letter_bag.gd` test cases passing (`[OK]`), verifying the Option A 100-tile distribution (`189` total face points, zero blank tiles), `1..10` point values via `get_letter_points()`, identical draw sequences for matching 64-bit seeds, `swap_tile()` remaining count invariance, and `to_dict()` / `from_dict()` state and RNG restoration.

## Test 1.3: GameSession Run State Machine & Rotating 2x Scoring Verification
- **Step 1:** Run the headless Godot import pass and automated test suite:
  `godot --headless --editor --quit --path game`
  `godot --headless --path game -s res://tests/test_runner.gd`
- **Expected:** Test runner exits with code `0` and reports `0 Failed` with zero `SCRIPT ERROR` lines in output, and all 14 `test_game_session.gd` test cases pass (`[OK]`), verifying:
  - `GameManager` autoload registration in `game/project.godot` and dynamic 3-step `WordBank` resolution (including unparented root `Window` sibling lookup in headless tests, explicit `set_word_bank()` overrides, and sub-`Window` isolation).
  - Initial 12-tile rack, 5 empty Word Stage slots, `active_2x_slot == 0`, `swaps_remaining == 3`, `discards_used == 0`, and `status == "IN_PROGRESS"`.
  - Origin-preserving `stage_rack_tile()`, `unstage_slot()`, `backspace_stage()`, and `clear_stage()`.
  - `+10` base bonus plus rotating `2x` slot scoring across all 5 slots (`0 -> 1 -> 2 -> 3 -> 4 -> 0`) and wrap.
  - Non-destructive rejections (`"need_5_letters"`, `"invalid_word"`, `"no_word_bank"`, `"not_in_progress"`) without rotating `active_2x_slot`, and allowing valid repeat words in the same run.
  - `swap_rack_tile()` / `swap_stage_tile()` (3-charge limit, empty-bag guard, preserves Full Bag Clear eligibility) vs `discard_rack_tile()` / `discard_stage_tile()` (unlimited uses, forfeits Full Bag Clear).
  - `shuffle_rack()` isolating `_shuffle_rng` from `LetterBag` state, leaving staged origin rack slots empty.
  - Automatic run completion (`bag_remaining == 0` and playable tiles `< 5`), idempotent `finish_run()`, and 20-word `+100` Full Bag Clear Bonus (`full_bag_cleared == true`).
  - Lossless `JSON.stringify()` / `JSON.parse_string()` round-trip for 64-bit `rng_seed`/`rng_state` and atomic rejection of malformed payloads.
- **Step 2 (Once Gameplay UI Is Wired):** In an active run, verify manually that:
  1. Tapping rack tiles moves them into the leftmost Word Stage slot while keeping their original rack slots empty, and tapping a staged tile, Backspace, or Clear returns tiles to their exact origin rack slots.
  2. Submitting an invalid or short word leaves staged tiles intact and does not advance the `2x` slot highlight, while valid words (including repeating a valid word) add `10 + sum(tiles) + 2x_slot_tile` and advance the `2x` slot (`1 -> 2 -> 3 -> 4 -> 5 -> 1`).
  3. Shuffle rearranges only unstaged rack tiles without changing bag count or `2x` slot; Swap spends 1 of 3 charges (preserving 20-word Full Bag Clear eligibility); Discard spends no charge but forfeits the `+100` Full Bag Clear Bonus; clearing all 100 tiles across 20 words with 0 discards awards `+100`.

## Test 1.4: TimeManager & Atomic SaveManager Verification
- **Step 1:** Run the headless Godot import pass and automated test suite:
  `godot --headless --editor --quit --path game`
  `godot --headless --path game -s res://tests/test_runner.gd`
- **Expected:** Test runner exits with code `0` and reports `0 Failed`, with all 9 `test_time_manager.gd` cases and all 10 `test_save_manager.gd` cases passing (`[OK]`), verifying:
  - `TimeManager` (`TimeManagerAutoLoad`) and `SaveManager` (`SaveManagerAutoLoad`) autoload registration in `game/project.godot` and `PROCESS_MODE_ALWAYS` on `TimeManager`.
  - `MM:SS` formatting below `3600` seconds, `HH:MM:SS` formatting at `3600+` seconds, `time_updated` signal emissions on `start()`, whole-second ticks, and `reset()`, manual pause persistence across focus round-trips, and headless-safe `DisplayServer.screen_set_keep_on` state tracking.
  - Atomic save/load round-trips for independent `"daily"` (`save_daily.json`) and `"free_play"` (`save_freeplay.json`) files using all 16 `REQ-5.1` keys, zero leftover `.tmp` files, `clear_save()` cleanup, recovery from missing/corrupt/mismatched JSON, `GameManager.state_changed` auto-flushing, active `TimeManager` `elapsed_seconds` syncing, and notification-triggered `flush_save()`.
- **Step 2 (Once Gameplay & Pause UI Are Wired):** In an active run, verify manually that:
  1. Switching focus away from the app or backgrounding it pauses the active timer and flushes mid-run progress; returning focus resumes counting only if no manual Pause modal is open (if manually paused, the timer remains paused until the player taps Resume).
  2. Runs exceeding 60 minutes display `HH:MM:SS` cleanly without truncation.
  3. Making moves in both Daily Bag and Free Play, force-closing the app, and relaunching preserves each mode's exact rack, staged tiles, score, word history, `2x` slot, swaps, discards, bag RNG state, and elapsed seconds inside `user://saves/` with no leftover `.tmp` files.

## Test 1.5: UTC DailyManager & Segregated StatsManager Verification
- **Step 1:** Run the headless Godot import pass and automated test suite:
  `godot --headless --editor --quit --path game`
  `godot --headless --path game -s res://tests/test_runner.gd`
- **Expected:** Test runner exits with code `0` and reports `0 Failed`, with all 9 `test_daily_manager.gd` cases and all 6 `test_stats_manager.gd` cases passing (`[OK]`), verifying:
  - `DailyManager` (`DailyManagerAutoLoad`) and `StatsManager` (`StatsManagerAutoLoad`) autoload registration in `game/project.godot`.
  - UTC `YYYY-MM-DD` validation (including leap years), deterministic positive 64-bit seeding via `get_date_seed()`, identical `LetterBag` 100-tile sequences for matching UTC dates, and `HH:MM:SS` countdown bounds (`1..86400`).
  - Atomic `user://daily_records.json` persistence with zero leftover `.tmp` files, immutable completion records per UTC date, normalization of both nested `GameSession.build_run_summary()` `best_word` dictionaries and flat `best_word` / `best_word_score` records, strict `int(...)` coercion on float JSON reloads, and `purge_stale_daily_save()` clearing prior-UTC-date `"IN_PROGRESS"` Daily Bag saves while keeping current-day and `"COMPLETED"` saves.
  - Segregated `"daily"` and `"free_play"` buckets in `user://stats.json` with rounded whole-integer `average_score` (`0` when `games_played == 0`), persistent `recorded_daily_dates` duplicate-recording guard across restarts, strict `int(...)` coercion (no `.0` decimals), and corruption recovery.
- **Step 2 (Once Menu, Gameplay & Statistics UI Are Wired):** Verify manually that:
  1. Starting today's Daily Bag on two separate devices or fresh installs produces the exact same initial 100-tile bag sequence and rack.
  2. Completing today's Daily Bag locks the Daily Bag mode with a live `HH:MM:SS` countdown to `00:00:00 UTC`, and opening the completed Daily Bag summary review does not increment Daily Bag `games_played` or `total_score`.
  3. Advancing the system clock past `00:00:00 UTC` while an uncompleted `"IN_PROGRESS"` Daily Bag save exists from the prior UTC date cleanly discards the stale save and starts the new UTC day's bag, while keeping prior completed records in `user://daily_records.json`.
  4. Playing both Daily Bag and Free Play, restarting the app, and opening the Statistics screen confirms segregated totals per tab with whole-integer formatting (zero `.0` decimals).

## Test 2.1: 1930s Theme, Mascot Adaptive Icons & Layout Helpers Verification
- **Step 1:** Run the Python asset/LFS validator tests and headless Godot editor import + unit test suite:
  `python -m unittest discover -s scripts -p "test_*.py" -v`
  `godot --headless --editor --quit --path game`
  `godot --headless --path game -s res://tests/test_runner.gd`
- **Expected:** Python tests (`test_gitattributes.py`) and Godot tests (`test_platform_config.gd` and `test_theme_and_helpers.gd`) pass with `0 Failed`, verifying:
  - `ThemeConstants` monochrome palette (`#121212`, `#0e0e10`, `#1c1c1e`, `#2c2c30`, `#141416`, `#ffffff`, `#b3b3b3`), reserved gameplay accents (`#d4a017`, `#538d4e`, `#b53b3b`, `#f57c00`), and border/corner metrics.
  - `game/resources/theme_1930s.tres` assignment in `game/project.godot` (`gui/theme/custom`), explicit `base_font = DejaVuSans.ttf` + bundled fallbacks (`NotoSansSymbols-Regular.ttf`, `DejaVuSans.ttf`) with zero `SystemFont` references, all 12 required Unicode symbols (`☰`, `✕`, `▸`, `▾`, `★`, `↺`, `↻`, `⌫`, `▶`, `→`, `<`, `|`) supported via `has_char()`, and `StyleBoxFlat` / `StyleBoxLine` definitions for `Button`, `Panel`, `PanelContainer`, and `HSeparator`.
  - `SafeAreaLayout` base margin preservation, zero-inset/headless behavior, desktop `window_origin` translation, and physical-to-logical cutout scaling math.
  - `RulesTextScaler` `scroll_active == false` enforcement and `[min_font_size, max_font_size]` font-size clamping.
  - `icon.png` (`512x512` transparent RGBA with all 4 corners transparent and full-pixel `r == g == b` monochrome check), `icon_foreground.png` (`432x432` transparent RGBA with all 4 corners transparent, full-pixel `r == g == b` monochrome check, and `r = 142.0` circular safe-zone clearance inside Android's inner 66% safe mask zone), `icon_background.png` (`432x432` solid `#121212`), and `AudrainEntertainment.png` (`1024x1024`) committed as valid PNG binaries (`filter: unset`, zero LFS pointers).
- **Step 2 (Boot Splash & Android Adaptive Launcher Verification):** Launch the app on desktop/mobile and inspect the Android adaptive launcher icon across circular, squircle, and rounded-square device masks.
- **Expected:** The `#121212` boot splash displays the monochrome 1930s gloved-hands tile-bag emblem cleanly without distortion or clipping, and the Android adaptive launcher icon keeps the entire emblem centered cleanly inside all mask shapes over the `#121212` background.
- **Step 3 (Once UI Screens Are Wired):** Open `MainMenu`, `GameplayScreen`, and `HowToPlayModal` across Windows, Android (notched/cutout portrait devices), and Web/HTML5 builds.
- **Expected:** All buttons, panels, and separators render with `theme_1930s.tres` monochrome styling and crisp Unicode glyphs (zero missing-glyph boxes), `SafeAreaLayout` prevents overlap with display cutouts and gesture bars, and `RulesTextScaler` fits all rules text inside `HowToPlayModal` without scrolling or clipping.

## Test 2.2: Main Menu Layout, Dynamic Resume & Daily UTC Countdown Verification
- **Step 1:** Run the headless Godot import pass and unit test suite (`godot --headless --editor --quit --path game` and `godot --headless --path game -s res://tests/test_runner.gd`) and inspect the live Main Menu at `720x1280`.
- **Expected:** All `test_main_menu.gd` cases pass with `0 Failed`, and launching the game boots directly into `MainMenu` showing the static 1930s mascot centerpiece (`260px` height), crisp non-touching `FIVE LETTER DRAW` title glyphs (`variation_embolden = 0.45`), `"100 Tiles. Five Letters."` subtitle, `Daily Bag\n[YYYY-MM-DD]`, `Free Play`, a `2px` white `HSeparator`, and `Statistics` / `How to Play` / `Credits` buttons with zero clipping or overlap.
- **Step 2:** Create in-progress saves for Daily Bag (today's UTC date) and Free Play, then relaunch or return focus to the Main Menu and tap each primary button.
- **Expected:** Button labels switch to `Resume Daily Bag\n[YYYY-MM-DD]` and `Resume Free Play`, tapping restores the saved session and passes saved `elapsed_seconds` to `TimeManager.start()`, and corrupted saves fall back cleanly to a fresh run.
- **Step 3:** Complete today's Daily Bag and return to the Main Menu, then observe the Daily Bag button over several seconds and tap it.
- **Expected:** `DailyButton` displays `Daily Bag - Completed\n[Next in: HH:MM:SS]`, ticks down live every second toward `00:00:00 UTC`, and tapping opens completed summary review mode (`daily_requested(true)`) without overwriting completion state or resetting the daily record.
- **Step 4:** Place an in-progress Daily Bag save from a prior UTC date (`utc_date != today`), then launch or trigger `NOTIFICATION_APPLICATION_FOCUS_IN` on the Main Menu.
- **Expected:** `DailyManager.purge_stale_daily_save()` clears the stale save and `DailyButton` immediately resets to `Daily Bag\n[YYYY-MM-DD]` for the current UTC day.
- **Step 5:** Tap `Statistics`, `How to Play`, and `Credits`.
- **Expected:** Each button emits its typed request signal (`statistics_requested`, `how_to_play_requested`, `credits_requested`) and opens `statistics_screen.tscn`, `how_to_play_modal.tscn`, or `credits_modal.tscn` as a non-duplicate child overlay when present.

## Test 2.3: How to Play & Credits Modals Verification
- **Step 1:** Run the headless Godot import pass and unit test suite (`godot --headless --editor --quit --path game` and `godot --headless --path game -s res://tests/test_runner.gd`).
- **Expected:** All `test_menu_modals.gd` cases pass with `0 Failed`, verifying modal hierarchy, 1930s card styling, faux-bold bundled fonts (`has_char()` coverage), `RulesTextScaler` non-scrolling fit, all 3 studio badges, injected URL-opener dispatch with zero raw URL strings in labels/buttons/tooltips, `MOUSE_FILTER_STOP` backdrops, and clean open/dismiss/reopen/switch flows.
- **Step 2:** On the Main Menu (`720x1280` and a shorter portrait viewport), tap `How to Play`, inspect the card, tap outside the card on the dimmed backdrop, dismiss via `"Got It!"`, reopen and dismiss via `Escape` (`ui_cancel`) and Android hardware Back, and reopen once more.
- **Expected:** `HOW TO PLAY` renders cleanly inside a `3px` white-bordered card, all 6 bold-headed rules sections (100-tile bag, 3x4 12-tile rack, repeating-letter 5-letter words, `+10` + rotating `2x Letter` slot with crisp `→` glyphs, `+100` Full Bag Clear, Swap vs. Discard, Daily Bag vs. Free Play) fit without scrolling or clipping, off-card backdrop taps do not dismiss or trigger buttons underneath, and repeated open/dismiss cycles work without duplicate overlays.
- **Step 3:** On the Main Menu, tap `Credits`, inspect all 3 studio rows, tap outside the card on the backdrop, click each `48x48` white globe (`web_icon.png`) button, and dismiss via `"Got It!"`, `Escape`, and Android Back (plus verify switching directly between `How to Play` and `Credits`).
- **Expected:** All 3 `144x144` circular monochrome badges (`OpenGameStackMonoChrome.png`, `AudrainEntertainment.png`, `github_icon.png`), wrapped attribution labels, and high-contrast white `48x48` globe buttons render crisply with zero raw `https://` URL strings visible; each globe button opens its target URL (`https://opengamestack.org/`, `https://audrain.games/`, `https://github.com/OpenGameStack-Games/FiveLetterDraw`) in the system browser; off-card clicks remain blocked; and dismissal/reopening works cleanly.

## Test 3.1: ShareManager Daily Result Formatting & Platform Dispatch Verification
- **Step 1:** Run the headless Godot import pass and unit test suite:
  `godot --headless --editor --quit --path game`
  `godot --headless --path game -s res://tests/test_runner.gd`
- **Expected:** Test runner exits with code `0` and reports `0 Failed`, with all 10 `test_share_manager.gd` test cases passing (`[OK]`), verifying:
  - `ShareManager` (`ShareManagerAutoLoad`) autoload registration in `game/project.godot` and isolated `GAME_SHARE_URL` constant (`https://example.com/five-letter-draw`).
  - Bundled font support for `★` (`U+2605`) in `theme_1930s.tres`.
  - Spoiler-free share text formatting across nested `GameSession.build_run_summary()` `best_word` dictionaries, flat `DailyManager.get_daily_record()` payloads, omitted `words_built` (`word_history.size()` fallback), `words_built == 0` (`Best Word:` suppressed), `full_bag_cleared` header badge (` ★ FULL BAG CLEAR!`), `MM:SS` / `HH:MM:SS` time formatting, and `DailyManager` / system UTC date fallbacks when `utc_date` is omitted.
  - `escape_js_string()` escaping and injectable desktop clipboard, Web Share (`navigator.share` + clipboard fallback), and Android `SharePlugin` (native trigger, declined fallback, and absent plugin fallback) dispatch with `results_shared(share_text, method)` signal emission.
- **Step 2 (Once Game Over Modal & Daily Completed Summary Review Are Wired):** Complete a Daily Bag run (or open a completed Daily Bag summary review) and tap **Share Results**:
  1. **Desktop:** Verify the formatted text is copied to the OS clipboard, contains zero spelled 5-letter words, shows ` ★ FULL BAG CLEAR!` on 20/20 clears, and displays the expected `Play now:` link.
  2. **Web (HTML5):** On browsers supporting `navigator.share`, verify the native Web Share sheet opens with the spoiler-free summary; on desktop browsers without `navigator.share` or if dismissed, verify clean fallback to clipboard copy.
  3. **Android:** When `SharePlugin` is absent, verify graceful fallback to clipboard copy without errors; when installed, verify the native Android share sheet opens with the spoiler-free summary.

## Test 3.2: LetterTile, WordStage & TileRack Widgets Verification
- **Step 1:** Run the headless Godot import pass and automated unit test suite:
  `godot --headless --editor --quit --path game`
  `godot --headless --path game -s res://tests/test_runner.gd`
- **Expected:** Test runner exits with code `0` and reports `0 Failed`, with all 5 `test_tile_widgets.gd` test cases passing (`[OK]`), verifying `LetterTile` point resolution and all 7 `VisualState` styles, empty-slot non-collapsing behavior, `WordStage` 5-slot `2x` badge rotation and tween safety, `TileRack` `3x4` (`columns = 4`) tactical mode transitions, bundled `FontVariation` fallbacks + glyph coverage (`A..Z`, `0..9`, `x`, `×`), and `GameSession` payload compatibility.
- **Step 2 (Visual Layout & Non-Collapsing Verification at `720x1280`):** Inspect `WordStage` and `TileRack` in a portrait `720x1280` viewport with representative tiles (`Q=10`, `Z=10`, `W=4`, `M=3`, `A=1`) and empty slots (`""`):
  1. Verify crisp `2px` white / `8px` radius tile borders, centered bold uppercase glyphs, open `0` counters in two-digit `10` corner labels, and zero overlap or crowding between letter glyphs (including `Q` and `W`) and bottom-right corner point values.
  2. Clear tiles in both `WordStage` (such as middle slot `2`) and `TileRack` (such as slots `2` and `6`): verify empty slots remain visible in recessed `#0e0e10` fill, disable pointer interaction, and hold exact row/column coordinates without collapsing or shifting neighboring tiles.
  3. Rotate `active_2x_slot` across all 5 `WordStage` positions (`0..4`) on both occupied and empty slots: verify the gold `2x` pill (`#d4a017`) remains centered directly over the active slot and the active slot displays its `3px` gold `BONUS_2X` outline even when empty.
  4. Trigger `play_valid_pop()` and `play_invalid_shake()` on `WordStage`: verify green `VALID_FLASH` / red `INVALID_FLASH` highlights and centered scale pulse / local horizontal shake complete cleanly without shifting `WordStage` or `TileRack` bounds, restoring `BONUS_2X` on the active slot afterward.
  5. Switch `TileRack` across `"normal"`, `"swap"`, and `"discard"` tactical modes: verify occupied tiles highlight with orange `SWAP_TARGET` (`#f57c00`) or red `DISCARD_TARGET` (`#b53b3b`) borders while empty slots remain in recessed `EMPTY` state.

## Test 3.3: Portrait Gameplay Screen, Tactical Controls & Finish Confirmation Verification
- **Step 1:** Run the headless Godot import pass and automated unit test suite:
  `godot --headless --editor --quit --path game`
  `godot --headless --path game -s res://tests/test_runner.gd`
- **Expected:** Test runner exits with code `0` and reports `0 Failed`, with all `test_gameplay_screen.gd` cases passing (`[OK]`), verifying `720x1280` layout bounds with zero overlap/overflow, ergonomic button heights (`>= 64px` header, `>= 56px` action rows), bundled `has_char()` coverage (`<`, `|`, `⌫`, `•`), direct launch fallback, HUD updates, zero-jitter `ToastOverlay`, `swap`/`discard`/`shuffle` tactical modes, `FinishConfirmModal`, `BackButton` save flush, and `_unhandled_input` keyboard shortcuts.
- **Step 2 (Navigation, Direct Launch & HUD):** Launch the game from `MainMenu` into Daily Bag and Free Play (and optionally launch `res://scenes/gameplay_screen.tscn` directly without an active session).
- **Expected:** Daily Bag header displays `DAILY BAG • YYYY-MM-DD`, Free Play (and direct launch fallback) displays `FREE PLAY`, the timer ticks live in `MM:SS`, `HudPanel` displays `SCORE: N`, `BAG: NN`, `WORDS: W/20`, and `STAGE A 5-LETTER WORD` (updating to `LAST: WORD (+NN)` after the first word), and all sections fit inside `720x1280` with crisp monochrome styling and zero clipping.
- **Step 3 (Staging, Rejections & Zero-Jitter Toast):** Stage fewer than 5 letters and tap `SUBMIT WORD`, stage an invalid 5-letter sequence and tap `SUBMIT WORD`, test `⌫` (Backspace) and `Clear`, then stage a valid 5-letter word and submit it.
- **Expected:** Short or invalid submissions keep staged tiles and the `2x` slot intact, play a local shake on `WordStage`, and show `"Need 5 letters"` or `"Not in word list"` in `ToastOverlay` with zero vertical shift of `WordStage` or `TileRack`; valid submission pops `WordStage`, shows `"+<N> PTS!"` (or `"Full Bag Clear! +100"` on a 20-word clear with 0 discards), updates `SCORE` / `BAG` / `WORDS` / `LAST`, refills the rack, and advances the `2x` badge.
- **Step 4 (Tactical Controls & Finish Confirmation):** Test `Shuffle`, `Swap (3)` (including tapping again or pressing `Escape` to cancel without spending a charge, swapping a rack tile and a staged tile, and verifying `Swap (0)` disables when charges or bag reach `0`), `Discard` (warning toast, stage/rack discard), and `Finish`.
- **Expected:** `Swap` and `Discard` highlight playable rack and stage tiles plus the active tactical button border and cleanly restore styles on cancel; `Finish` opens `FINISH RUN?` (`FinishConfirmModal`), where `"Keep Playing"` or `Escape` resumes play and `"Finish Run"` finalizes the run (`session.finish_run()`).
- **Step 5 (Header Controls & Keyboard Shortcuts):** Test `<` (`BackButton`), `Stats`, `||` (`PauseButton` toggle fallback), and keyboard shortcuts (`A-Z` to stage matching rack letters, `Backspace` to unstage, `Enter` / `KP_Enter` to submit, `Escape` to cancel tactical mode or dismiss `FinishConfirmModal`).
- **Expected:** `<` flushes the active save, pauses `TimeManager`, and returns to `MainMenu`; `||` toggles pause state cleanly; and keyboard shortcuts work during active play while remaining blocked whenever `FinishConfirmModal` or another modal overlay is open.

## Test 3.4: Tile-Concealing Pause Overlay & Game Over Run Summary Modal Verification
- **Step 1 (Automated Suite):** Run the headless Godot import pass and automated test suite:
  `godot --headless --editor --quit --path game`
  `godot --headless --path game -s res://tests/test_runner.gd`
- **Expected:** Test runner exits with code `0` and reports `0 Failed`, with all `test_gameplay_overlays.gd` cases passing (`[OK]`), verifying `PauseOverlay` 100% opaque `#121212` concealment and `MOUSE_FILTER_STOP`, mode subtitle formatting, `ResumeButton` / `Escape` / Android Back resume, `MainMenuButton` save flush with timer paused, `GameOverModal` Free Play vs. Daily Bag layouts, `FULL BAG CLEAR!` + `★ +100 Bonus` vs. `RUN COMPLETE`, 2x2 metric formatting and nested/flat payload normalization, live UTC countdown tick, `ShareButton` feedback (`Copied to clipboard!`), `PlayAgainButton` fresh run reset, live run completion orchestration, completed Daily Bag summary review routing, `font.has_char(ord(ch))` glyph checks (`▶`, `★`, `•`), and `720x1280` layout bounds.
- **Step 2 (Tile-Concealing Pause Overlay):** Start a Daily Bag run and a Free Play run, tap `||` (`PauseButton`), and inspect the screen at `720x1280`.
- **Expected:** `PauseOverlay` covers the entire viewport with a 100% opaque `#121212` backdrop completely hiding all `WordStage` and `TileRack` tiles; `TimeManager` stops counting; the card displays the static monochrome mascot, bold `PAUSED` header, active mode subtitle (`Daily Bag [YYYY-MM-DD]` or `Free Play`), inverted `▶ Resume` button (crisp `▶` glyph), and `Main Menu` button; tapping `▶ Resume`, pressing `Escape`, or pressing Android hardware Back hides the overlay and resumes `TimeManager`; tapping `Main Menu` flushes the in-progress save while keeping `TimeManager` paused and returns to `MainMenu` showing `"Resume Daily Bag"` or `"Resume Free Play"`.
- **Step 3 (Free Play Run Completion & Play Again):** In Free Play, end a run via `Finish` -> `Finish Run` (or by exhausting the bag with `< 5` tiles remaining).
- **Expected:** `TimeManager` freezes, `RUN COMPLETE` and `FREE PLAY` appear on `GameOverModal` with accurate `Final Score`, `Words Built` (`X/20`), `Best Word` (`WORD (+NN)` or `---`), and `Active Time` (`MM:SS` or `HH:MM:SS`); `Share Results` and the UTC countdown are hidden; tapping `Play Again` starts a fresh randomly seeded run with `TimeManager` reset to `00:00` and dismisses `GameOverModal`; tapping `Main Menu` returns to `MainMenu` showing `"Free Play"` (no stale `"Resume Free Play"`).
- **Step 4 (Daily Bag Completion, Full Bag Clear & Share Results):** Complete a Daily Bag run (and simulate or play a 20/20 Full Bag Clear if testing the `+100` bonus banner).
- **Expected:** Full Bag Clear displays green `#538d4e` `FULL BAG CLEAR!` and `★ +100 Bonus` (regular finishes display `RUN COMPLETE`); `Play Again` is hidden; `Next Daily Bag in HH:MM:SS` ticks down every second; tapping `Share Results` invokes `ShareManager.share_daily_results()` and displays green `Copied to clipboard!` (or `Results shared!` on native share) without shifting vertical button positions; and the copied share text contains zero spelled 5-letter words while including `★ FULL BAG CLEAR!` on 20/20 clears.
- **Step 5 (Completed Daily Bag Review Across Restart):** Return to `MainMenu` after completing today's Daily Bag, restart the app, note the current Daily Bag `Games Played` count in `Statistics`, and tap `Daily Bag - Completed\n[Next in: HH:MM:SS]`.
- **Expected:** The app opens `GameplayScreen` directly in read-only `GameOverModal` review mode populated from `DailyManager.get_daily_record(utc_date)` with `TimeManager` frozen, board/action controls disabled, `Share Results` active, and zero duplicate increments to Daily Bag `Games Played` or `Total Score` in `Statistics`.

## Test 3.5: Full-Screen Opaque Statistics Screen Verification
- **Step 1 (Automated Suite):** Run the headless Godot import pass and automated test suite:
  `godot --headless --editor --quit --path game`
  `godot --headless --path game -s res://tests/test_runner.gd`
- **Expected:** Test runner exits with code `0` and reports `0 Failed`, with all `test_statistics_screen.gd` and `test_gameplay_screen.gd` cases passing (`[OK]`), verifying `720x1280` layout bounds, `SafeAreaLayout` margins, opaque `#121212` concealment, zero-state (`0` / `---`) and populated (`WORD (+NN)`) formatting, live `StatsManager.stats_updated` updates, tab switching (`select_mode`, `open_modal(initial_mode)`), `FontVariation` fallback + `has_char()` checks (including `✕`), `Escape` / Android Back dismissal and input consumption, and `MainMenu` / `GameplayScreen` / `GameOverModal` integration (including ancestor-aware lookup).
- **Step 2 (Main Menu Access, Tabs & Mutual Exclusion):** Launch the game on `MainMenu`, tap `Statistics` with a fresh profile, inspect both **Daily Bag** and **Free Play** tabs, then complete runs in both modes and re-open `Statistics`.
- **Expected:** Before any completed runs, both tabs show `0` for numeric metrics and `---` for `BEST SINGLE WORD`; after completing runs, each tab displays segregated whole-number stats (`Games Played`, `Best Score`, `Average Score`, `Best Single Word` as `WORD (+NN)`, `Total Words Built`, `Full Bag Clears`) with horizontally aligned row captions, zero clipping, sharp `✕` glyph, and zero leakage of `MainMenu` underneath. Opening sibling modals closes any previously active menu modal cleanly.
- **Step 3 (Mid-Run Gameplay Concealment & Timer Pause/Resume):** Start a Daily Bag run and a Free Play run, tap `Stats` in `HeaderRow`, verify the screen, switch tabs, and dismiss via `✕`, `Close`, or `Escape`.
- **Expected:** `StatisticsScreen` opens directly on the active session's tab (`Daily Bag` during Daily Bag, `Free Play` during Free Play), completely conceals all `WordStage`, `TileRack`, and `HUD` elements under the 100% opaque `#121212` backdrop, pauses `TimeManager` while open, and resumes `TimeManager` on close without creating duplicate overlay instances or passing `Escape` through to the board.
- **Step 4 (Game Over Modal & Completed Daily Review Integration):** Tap `Statistics` from `GameOverModal` after completing a Free Play run and after completing (or reviewing) a Daily Bag run, then dismiss via `✕`, `Close`, `Escape`, or Android hardware Back.
- **Expected:** `StatisticsScreen` opens on the matching mode tab with up-to-date lifetime totals (reflecting the just-completed run), leaves `TimeManager` paused/frozen upon dismissal so `GameOverModal` remains cleanly visible underneath, and does not trigger any underlying board actions.

## Test 4.1: CI Workflows, FiveLetterDraw.aab Alignment & Google Play Release Verification
- **Step 1 (Local Workflow & Export Preset Validation):** Run the Python and Godot automated validation suites:
  `python -m unittest discover -s scripts -p "test_*.py" -v`
  `godot --headless --editor --quit --path game`
  `godot --headless --path game -s res://tests/test_runner.gd`
- **Expected:** All Python tests pass (including all 5 `test_workflows.py` checks verifying `ci.yml`, `android_release.yml`, `web_release.yml`, `play_release.yml`, `GODOT_VERSION: 4.7.2-stable`, `FiveLetterDraw.aab` / `FiveLetterDraw-Android`, and `env:` secret guards) and all `test_platform_config.gd` checks pass (verifying `com.AudrainEntertainment.FiveLetter`, `export_path="FiveLetterDraw.aab"`, `*.txt` in Android and Web `include_filter`, `import_etc2_astc=true`, and `vsync_mode=1`).
- **Step 2 (`play_release.yml` Manual Dispatch Without Play Secrets):** Trigger `.github/workflows/play_release.yml` via `workflow_dispatch` (selecting `internal` or default `production`) before Play Console or keystore secrets are configured.
- **Expected:** GitHub Actions parses the workflow cleanly with zero YAML errors; Python tests, headless Godot tests, Android export of `FiveLetterDraw.aab`, and 16 KiB checks (`validate_android_16kb.py`, `bundletool`, `zipalign`) all pass; signing and Google Play upload steps skip cleanly; the uploaded `FiveLetterDraw-Android` artifact contains `FiveLetterDraw.aab`, `*-native-debug-symbols.zip`, and `mapping.txt`; and no GitHub Release asset step runs.
- **Step 3 (`android_release.yml` Artifact Alignment Check):** Trigger `.github/workflows/android_release.yml` via `workflow_dispatch`.
- **Expected:** The exported bundle is `FiveLetterDraw.aab` and the workflow artifact name is `FiveLetterDraw-Android` (with zero `Game.aab` or `Game-Android` artifacts).
- **Step 4 (Tagged `v*` Full Release Verification With Secrets):** Push a release tag `v*` once `KEYSTORE_*` and `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` secrets are configured.
- **Expected:** `android_release.yml` attaches `FiveLetterDraw.aab`, `*-native-debug-symbols.zip`, and `mapping.txt` to the GitHub Release; `play_release.yml` signs and uploads `com.AudrainEntertainment.FiveLetter` with `mapping.txt` (`status: completed`) to the `production` Google Play track; and `web_release.yml` publishes `Web-Export.zip`.
- **Step 5 (Exported Android/Web Dictionary Smoke Test):** Launch the exported Android AAB (via Bundletool/Play internal test) and Web HTML5 build.
- **Expected:** Both exported builds include `res://assets/words/words.txt` via the `*.txt` export filter, load all `8,555` valid 5-letter words cleanly, and recognize valid words on submission.
