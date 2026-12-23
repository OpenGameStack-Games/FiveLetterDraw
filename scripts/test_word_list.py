#!/usr/bin/env python3
"""Unit tests validating game/assets/words/words.txt integrity and curation rules."""

from __future__ import annotations

import re
import unittest
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parent.parent
WORDS_PATH = REPO_ROOT / "game" / "assets" / "words" / "words.txt"
MIN_WORD_COUNT = 8000
WORD_PATTERN = re.compile(r"^[A-Z]{5}$")
VOWEL_PATTERN = re.compile(r"[AEIOUY]")
ROMAN_PATTERN = re.compile(
    r"^M{0,4}(CM|CD|D?C{0,3})(XC|XL|L?X{0,3})(IX|IV|V?I{0,3})$"
)


class WordListDatasetTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.raw_bytes = WORDS_PATH.read_bytes() if WORDS_PATH.is_file() else b""
        cls.text = cls.raw_bytes.decode("utf-8") if cls.raw_bytes else ""
        cls.lines = cls.text.split("\n") if cls.text else []
        cls.words = [line for line in cls.lines if line != ""]
        cls.word_set = set(cls.words)

    def test_file_exists_without_bom_crlf_or_lfs_pointer(self) -> None:
        self.assertTrue(WORDS_PATH.is_file(), f"Missing dictionary file: {WORDS_PATH}")
        self.assertFalse(
            self.raw_bytes.startswith(b"version https://git-lfs.github.com/spec/v1"),
            "words.txt must be tracked directly in Git, not as a Git LFS pointer.",
        )
        self.assertFalse(
            self.raw_bytes.startswith(b"\xef\xbb\xbf"),
            "words.txt must be UTF-8 without BOM.",
        )
        self.assertNotIn(
            b"\r",
            self.raw_bytes,
            "words.txt must use LF line endings only (no CR/CRLF bytes).",
        )
        self.assertTrue(
            self.raw_bytes.endswith(b"\n"),
            "words.txt should end with a trailing LF newline.",
        )
        self.assertNotIn(
            "",
            self.lines[:-1],
            "words.txt must not contain internal blank lines.",
        )

    def test_format_uniqueness_sorting_and_minimum_size(self) -> None:
        self.assertGreaterEqual(
            len(self.words),
            MIN_WORD_COUNT,
            f"Expected at least {MIN_WORD_COUNT} words, found {len(self.words)}.",
        )

        invalid_format = [w for w in self.words if not WORD_PATTERN.fullmatch(w)]
        self.assertEqual(
            invalid_format,
            [],
            f"All entries must match ^[A-Z]{{5}}$, invalid sample: {invalid_format[:10]}",
        )

        no_vowel = [w for w in self.words if not VOWEL_PATTERN.search(w)]
        self.assertEqual(
            no_vowel,
            [],
            f"All entries must contain at least one vowel (A/E/I/O/U/Y), found: {no_vowel[:10]}",
        )

        roman_numerals = [w for w in self.words if ROMAN_PATTERN.fullmatch(w)]
        self.assertEqual(
            roman_numerals,
            [],
            f"Dictionary must exclude Roman numerals, found: {roman_numerals[:10]}",
        )

        self.assertEqual(
            len(self.words),
            len(self.word_set),
            "All words in words.txt must be unique.",
        )
        self.assertEqual(
            self.words,
            sorted(self.word_set),
            "Words in words.txt must be strictly sorted lexicographically.",
        )

    def test_required_repeating_letter_and_inflected_words_present(self) -> None:
        expected_words = [
            "APPLE",
            "SLEEP",
            "PIZZA",
            "EERIE",
            "TREES",
            "WORDS",
            "BAKED",
            "PLAYS",
            "OLDER",
        ]
        missing = [w for w in expected_words if w not in self.word_set]
        self.assertEqual(
            missing,
            [],
            f"Expected repeating-letter/inflected words missing from words.txt: {missing}",
        )

    def test_blocked_profanity_abbreviations_and_no_vowel_entries_excluded(self) -> None:
        blocked_sample = [
            # Representative profanity and slurs
            "BITCH",
            "CUNTS",
            "FUCKS",
            "SHITS",
            "SLUTS",
            "TWATS",
            "WHORE",
            # Non-word abbreviations, acronyms, and vowel-less entries
            "ASAP",
            "CRWTH",
            "HTMLS",
            "JPEGS",
            "NASAS",
            "NATOS",
            "PHPHT",
            "RSVPS",
            "XVIII",
        ]
        present = [w for w in blocked_sample if w in self.word_set]
        self.assertEqual(
            present,
            [],
            f"Blocked profanity/abbreviations/invalid entries found in words.txt: {present}",
        )


if __name__ == "__main__":
    unittest.main()
