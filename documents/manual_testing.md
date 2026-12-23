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
