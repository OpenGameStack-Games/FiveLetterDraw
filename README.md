# Five Letter Draw

An open-source 1930s-styled Godot 4.7.2 word game where you draw from a 100-tile bag to craft high-scoring 5-letter words. Built as an **OpenGameStack (OGS)** project and v3.0 remake of *Five Letter Word Game* (`com.AudrainEntertainment.FiveLetter`), featuring Daily Bag and Free Play modes, strict static typing, and automated CI/CD pipelines.

## Gameplay, Modes & Controls
- **100-Tile Weighted Bag & `3x4` Rack:** Every run draws from a 100-tile Scrabble-style English bag (`1` to `10` points per tile, zero blanks, with the 2 traditional blanks replaced by `+1 E` and `+1 A`) onto a 12-tile `3x4` portrait rack above a 5-slot Word Stage.
- **Broad 5-Letter Dictionary:** Uses a curated `8,555`-word English dictionary (`game/assets/words/words.txt`) allowing repeating letters, plurals, inflections, and reusing valid words within a run when you hold the tiles.
- **Scoring & Rotating `2x` Bonus:** Each valid 5-letter word awards a `+10` word completion bonus plus the 5 tile values, with one rotating `2x Letter` slot (`Slot 1 -> 2 -> 3 -> 4 -> 5 -> 1`). Clearing all 100 tiles across 20 words with zero discards awards a `+100` Full Bag Clear bonus.
- **Tactical Actions:**
  - **Swap (`3` charges):** Returns a chosen tile to the bag, reshuffles, and draws a replacement while preserving the 100-tile count and Full Bag Clear eligibility.
  - **Discard (unlimited):** Permanently trashes a chosen tile and draws a replacement, forfeiting the `+100` Full Bag Clear bonus.
  - **Shuffle & Finish:** Shuffle rearranges unstaged rack tiles for free; Finish ends the run via a confirmation prompt.
- **Daily Bag, Free Play & Auto-Save:** **Daily Bag** uses a shared UTC date seed (`YYYY-MM-DD`), locks after completion with a live `HH:MM:SS` UTC midnight countdown and spoiler-free sharing, and **Free Play** offers unlimited randomly seeded runs. Both modes atomically auto-save mid-run progress to `user://saves/`.
- **Lifetime Statistics:** Full-screen opaque **Statistics** screen (accessible from Main Menu, active gameplay, and Game Over) tracks segregated **Daily Bag** and **Free Play** lifetime metrics (`Games Played`, `Best Score`, `Average Score`, `Best Single Word`, `Total Words Built`, and `Full Bag Clears`) while concealing active boards.
- **Touch & Keyboard Controls:** Tap tiles to stage/unstage, or use `A-Z` to stage matching rack letters, `Backspace` to return the last staged tile, `Enter` to submit, and `Escape` to cancel Swap/Discard targeting or close modals.

## Getting Started
1. Clone this repository (`https://github.com/OpenGameStack-Games/FiveLetterDraw`).
2. Ensure you have Godot 4.7.2 installed and add the directory containing the executable to your system's `PATH` environment variable. Make sure the executable is named `godot` (or `godot.exe` / `godot.bat` on Windows) so the command line can find it.
3. Run the headless asset import and automated test suite:
   ```powershell
   godot --headless --editor --quit --path game
   godot --headless --path game -s res://tests/test_runner.gd
   ```

## AI Agent Architecture (`AGENTS.md` & `.agents/`)
This repository is structured for autonomous and pair-programming AI agents:
- **[`AGENTS.md`](AGENTS.md) & [`game/AGENTS.md`](game/AGENTS.md):** Hierarchical instruction manuals automatically loaded by AI coding agents (such as Google Antigravity, Claude Code, Cursor, and Codex), defining environment constraints, GDScript static typing rules, testing requirements, and workflow guardrails.
- **Agent Rules ([`.agents/rules/`](.agents/rules/)):** Always-on security and secret management policies ([`security_secrets.md`](.agents/rules/security_secrets.md)).
- **Agent Skills ([`.agents/skills/`](.agents/skills/)):**
  - **[`issue-orchestration`](.agents/skills/issue-orchestration/SKILL.md):** Multi-agent pipeline orchestrating `issue_creator`, `issue_resolver`, and `pr_reviewer` subagents across isolated Git worktrees.
  - **[`release-management`](.agents/skills/release-management/SKILL.md):** Automated version bumping, draft release creation, CI monitoring, and release publication.
  - **[`mcp-visual-qa`](.agents/skills/mcp-visual-qa/SKILL.md):** Runbook for interactive visual inspection and UI verification via the MCP TCP bridge.
  - **[`project-bootstrap`](.agents/skills/project-bootstrap/SKILL.md):** Runbook for initializing a new game project from this template.

## OpenGameStack Integration
This project is configured as an **OpenGameStack (OGS)** project. It includes `ogs_stack.json` and `ogs_config.json` files which define the exact environment (like Godot 4.7.2) required to run and build this game.

To get started with OGS:
1. Download the [OGS Launcher](https://github.com/OpenGameStack-Launcher/ogs-launcher).
2. Open the OGS Launcher and click **Add Project** to register this repository.
3. The launcher will read `ogs_stack.json` and automatically download the correct Godot version and any other required tools for your team.

## AI Agent Integration (MCP)
Five Letter Draw integrates the Model Context Protocol (MCP) to allow AI assistants (like Antigravity, Claude Desktop, or Cursor) to inspect and interact with the running game.

The `McpInteractionServer` is pre-registered as an AutoLoad (`res://autoloads/mcp_interaction_server.gd`). When running Five Letter Draw in debug mode (`godot --path game`), it exposes a local TCP bridge on `127.0.0.1:9090` (automatically disabled in non-debug release exports and Web builds).

### Option A: Zero-Dependency Python Client (Recommended for Agents)
A lightweight CLI script [`mcp_client.py`](mcp_client.py) is included in the project root. While the game is running, execute:
```powershell
python mcp_client.py ping                        # Verifies McpInteractionServer is reachable
python mcp_client.py screenshot                  # Saves high-res visual snapshot to screenshot.png
python mcp_client.py click 360 640               # Sends click input at coordinates (x, y)
python mcp_client.py key_press ENTER             # Sends key or action press
python mcp_client.py get_scene_tree              # Returns full SceneTree hierarchy as JSON
python mcp_client.py get_ui_elements             # Lists visible UI controls with rects and text
python mcp_client.py get_node_info /root/Node    # Inspects properties, signals, and methods of a node
python mcp_client.py get_property /root/Node name
python mcp_client.py set_property /root/Node visible true
python mcp_client.py get_performance             # Returns FPS, frame times, and orphan node counts
python mcp_client.py eval "return 2 + 2"         # Evaluates runtime GDScript expression
python mcp_client.py raw --file payload.json     # Sends custom MCP JSON payload
```

### Option B: Full Node.js MCP Server Bridge
For assistant integration in Claude Desktop or IDEs:
1. Clone or download the [godot-mcp](https://github.com/tugcantopaloglu/godot-mcp) repository locally.
2. In the `godot-mcp` directory, run `npm install` and `npm run build`.
3. Configure your AI agent configuration (e.g. `claude_desktop_config.json`):
   ```json
   "mcpServers": {
     "godot": {
       "command": "node",
       "args": ["/path/to/godot-mcp/build/index.js", "/path/to/FiveLetterDraw/game"]
     }
   }
   ```
4. Launch the game. Your AI agent can now capture high-res screenshots, inspect UI nodes, simulate clicks and key presses, and evaluate runtime GDScript.

## Cross-Platform Builds & CI/CD
Five Letter Draw includes four GitHub Actions workflows:
- **Continuous Integration (`ci.yml`):** Automatically runs on every Pull Request and push to `main`. Executes Python unit tests, runs a headless Godot asset import pass, and runs the GDScript unit test suite (`res://tests/test_runner.gd`).
- **Android Release (`android_release.yml`):** Triggers on tag push (`v*`) and `workflow_dispatch`. Runs headless tests, validates 16 KiB page alignment, builds `FiveLetterDraw.aab` with ProGuard mappings and native debug symbols, signs the bundle when `KEYSTORE_BASE64` is configured, uploads the `FiveLetterDraw-Android` workflow artifact, and publishes GitHub Release assets on `v*` tags.
- **Google Play Release (`play_release.yml`):** Triggers on tag push (`v*`) and `workflow_dispatch` (with a `track` choice of `internal`, `alpha`, `beta`, or `production`, defaulting to `production`). Runs with least-privilege `contents: read` permissions, validates 16 KiB alignment, and when `KEYSTORE_BASE64` and `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` secrets are configured, signs and uploads `FiveLetterDraw.aab` with `mapping.txt` to Google Play (`com.AudrainEntertainment.FiveLetter`). Omits GitHub Release asset uploads so `android_release.yml` remains the single owner.
- **Web Release (`web_release.yml`):** Automatically builds an HTML5 Web export, attaches `Web-Export.zip` to GitHub Releases, and supports automated deployment to Itch.io via Butler when `BUTLER_API_KEY`, `ITCH_USERNAME`, and `ITCH_GAME` secrets are configured.
- **GL Compatibility Renderer:** Configured with `gl_compatibility` (OpenGL ES 3.0 / WebGL 2.0), ensuring consistent rendering across Web/HTML5 exports and Android devices.

## Git LFS and Starter Assets
Five Letter Draw uses a hybrid approach for binary and runtime asset management so clones and headless CI runs succeed without special setup:
- **Core Assets (Committed Directly to Git):** Starter fonts in `game/assets/fonts/`, icons in `game/assets/icons/`, and the runtime word list `game/assets/words/words.txt` (enforced to LF line endings in `.gitattributes`) are committed directly to standard Git history. Keeping these assets in Git prevents HTTP 404 pointer errors and allows contributors to clone, import, and test immediately without LFS storage downloads.
- **Large Binary Media (Tracked via Git LFS):** Additional large binary media (audio files, 3D models, videos, texture archives, and compiled libraries) are tracked via [Git Large File Storage (LFS)](https://git-lfs.com/) using wildcard rules in `.gitattributes`.

To ensure any newly added binary media is tracked correctly:
1. Ensure Git LFS is installed on your machine (`git lfs install`).
2. The `.gitattributes` file handles LFS tracking for large media extensions while preserving direct Git tracking for fonts, icons, and word lists.


## License & Acknowledgments
This project uses a split license:
- **Source Code:** Licensed under the [GNU General Public License v3.0 (GPLv3)](LICENSE).
- **Game Assets:** Unless otherwise specified, art, audio, and models in `game/assets/` are licensed under [Creative Commons Attribution-ShareAlike 4.0 (CC BY-SA 4.0)](LICENSE-ASSETS).
- **Word List:** The curated 5-letter dictionary in `game/assets/words/words.txt` is derived from the public-domain **ENABLE1** (Enhanced North American Benchmark Lexicon) word list compiled by Alan Beale and Mendel Cooper.
