#!/usr/bin/env python3
"""Unit tests validating GitHub Actions workflow files for common parser pitfalls."""

from __future__ import annotations

import re
import unittest
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parent.parent
WORKFLOWS_DIR = REPO_ROOT / ".github" / "workflows"


EXPECTED_WORKFLOWS = (
    "ci.yml",
    "android_release.yml",
    "web_release.yml",
    "play_release.yml",
)
EXPECTED_GODOT_VERSION = "4.7.2-stable"


class WorkflowValidationTests(unittest.TestCase):
    def _read_workflow(self, name: str) -> str:
        path = WORKFLOWS_DIR / name
        self.assertTrue(path.is_file(), f"Expected workflow file {name} to exist.")
        return path.read_text(encoding="utf-8")

    def test_workflows_exist_and_have_no_utf8_bom(self) -> None:
        workflow_names = {wf.name for wf in WORKFLOWS_DIR.glob("*.yml")}
        for expected_name in EXPECTED_WORKFLOWS:
            self.assertIn(
                expected_name,
                workflow_names,
                f"Expected workflow {expected_name} in .github/workflows/",
            )
            raw = (WORKFLOWS_DIR / expected_name).read_bytes()
            self.assertFalse(
                raw.startswith(b"\xef\xbb\xbf"),
                f"{expected_name} must not contain a UTF-8 BOM",
            )
        for wf in sorted(WORKFLOWS_DIR.glob("*.yml")):
            raw = wf.read_bytes()
            self.assertFalse(
                raw.startswith(b"\xef\xbb\xbf"),
                f"{wf.name} must not contain a UTF-8 BOM",
            )

    def test_workflows_do_not_reference_secrets_context_in_if_conditionals(self) -> None:
        # GitHub Actions rejects workflows that reference `secrets.*` directly in `if:` expressions.
        if_secrets_pattern = re.compile(r"^\s*(?:-\s*)?if\s*:.*\bsecrets\.", re.MULTILINE)
        for wf in sorted(WORKFLOWS_DIR.glob("*.yml")):
            text = wf.read_text(encoding="utf-8")
            match = if_secrets_pattern.search(text)
            self.assertIsNone(
                match,
                f"{wf.name} references `secrets.` inside an `if:` expression "
                "(bind to `env:` first and check `env.<VAR> != ''`).",
            )

    def test_all_workflows_pin_godot_version(self) -> None:
        version_pattern = re.compile(
            rf"^\s*GODOT_VERSION:\s*['\"]?{re.escape(EXPECTED_GODOT_VERSION)}['\"]?\s*$",
            re.MULTILINE,
        )
        for name in EXPECTED_WORKFLOWS:
            text = self._read_workflow(name)
            self.assertRegex(
                text,
                version_pattern,
                f"{name} must pin GODOT_VERSION: {EXPECTED_GODOT_VERSION}",
            )

    def test_android_workflows_use_five_letter_draw_artifact_names(self) -> None:
        for name in ("android_release.yml", "play_release.yml"):
            text = self._read_workflow(name)
            self.assertIn(
                '--export-release "Android" FiveLetterDraw.aab',
                text,
                f"{name} must export FiveLetterDraw.aab",
            )
            self.assertIn(
                "name: FiveLetterDraw-Android",
                text,
                f"{name} must upload artifact named FiveLetterDraw-Android",
            )
            self.assertNotIn(
                "Game.aab",
                text,
                f"{name} must not contain legacy Game.aab references",
            )
            self.assertNotIn(
                "Game-Android",
                text,
                f"{name} must not contain legacy Game-Android references",
            )

    def test_play_release_workflow_hardened_configuration(self) -> None:
        text = self._read_workflow("play_release.yml")
        self.assertIn("tags:\n      - 'v*'", text)
        self.assertIn("workflow_dispatch:", text)
        for track in ("internal", "alpha", "beta", "production"):
            self.assertIn(f"- {track}", text, f"play_release.yml must allow track '{track}'")
        self.assertIn("default: production", text)
        self.assertIn(
            "packageName: com.AudrainEntertainment.FiveLetter",
            text,
            "play_release.yml must preserve exact mixed-case legacy package ID",
        )
        self.assertIn("game/android/.build_version", text)
        self.assertIn("chmod +x game/android/build/gradlew", text)
        self.assertIn("validate_android_16kb.py", text)
        self.assertIn("zipalign -c -P 16 -v 4", text)
        self.assertIn("KEYSTORE_BASE64: ${{ secrets.KEYSTORE_BASE64 }}", text)
        self.assertIn(
            "GOOGLE_PLAY_SERVICE_ACCOUNT_JSON: ${{ secrets.GOOGLE_PLAY_SERVICE_ACCOUNT_JSON }}",
            text,
        )
        self.assertIn("if: env.KEYSTORE_BASE64 != ''", text)
        self.assertIn(
            "if: env.GOOGLE_PLAY_SERVICE_ACCOUNT_JSON != '' && env.KEYSTORE_BASE64 != ''",
            text,
        )
        self.assertIn("r0adkll/sign-android-release@v1", text)
        self.assertIn("r0adkll/upload-google-play@v1", text)
        self.assertIn("releaseFiles: game/*.aab", text)
        self.assertIn(
            "mappingFile: game/android/build/outputs/mapping/release/mapping.txt",
            text,
        )
        self.assertIn("track: ${{ inputs.track || 'production' }}", text)
        self.assertIn("status: completed", text)
        self.assertIn(
            '[gd_resource type="EditorSettings" format=3]\n\n          [resource]',
            text,
            "play_release.yml must keep a blank line before [resource] in editor_settings.tres",
        )
        self.assertLess(
            text.index("Run Headless Tests"),
            text.index("Configure Editor Settings"),
            "play_release.yml must generate editor_settings.tres after headless import and tests",
        )
        self.assertNotIn(
            "softprops/action-gh-release",
            text,
            "play_release.yml must not upload GitHub Release assets (owned by android_release.yml)",
        )


if __name__ == "__main__":
    unittest.main()
