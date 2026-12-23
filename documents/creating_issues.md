# GitHub Issue Creation Standard & Guidelines

This document outlines the standard specifications, structure, and workflow for creating GitHub issues for the **Five Letter Draw** project. Adhering to these standards ensures that any contributor, whether a human developer or an autonomous agent, can pick up an issue, understand the context and requirements without ambiguity, implement the change, and properly verify their work.

---

## 1. Principles & Quality Bar

Every issue created in this repository must meet the following criteria:
1. **Self-Contained & Actionable:** Provide all necessary context, architectural decisions, and acceptance criteria. A contributor should never have to guess design intent or look for unlinked resources.
2. **Clear Boundaries:** Group requirements logically by affected components (e.g., UI, Core Logic, AutoLoads, Tests, Documentation).
3. **Traceability:** Explicitly list any dependencies (`Depends on #<issue_number>`) and note which documentation files need to be synchronized as part of the implementation.
4. **No Duplicates:** Always search open and closed issues (`gh issue list --state all --limit 100 --json number,title,state`) before submitting a new issue.
5. **Writing Style (No Em-Dashes or En-Dashes):** Never use em-dashes or parenthetical en-dashes in issue titles, descriptions, comments, or documentation.
6. **One Issue Per Subagent Invocation:** Each `issue_creator` subagent invocation must create **exactly one** GitHub issue so the subagent focuses 100% of its context window on a single self-contained specification.
7. **Pre-Creation Specification & User Alignment (Gate 0):** Never invoke `issue_creator` immediately on a raw user prompt. First inspect relevant files, validate `<= 30`-minute issue sizing (Item 8 below), present a robust expanded proposal (title, problem & context, affected files, acceptance criteria, and any clarifying questions), and get explicit user agreement before creating the GitHub issue.
8. **`<= 30`-Minute Issue Sizing Standard (Gate 0):** Scope every proposed issue so an `issue_resolver` can complete implementation, headless Godot + Python unit tests, MCP Visual QA (for UI changes), and PR creation within **`<= 30` minutes**:
   - **Core & Data Logic (`Core -`, `Data -`):** Cap at **`1` to `2` tightly coupled scripts/autoloads + their unit test suite** per issue.
   - **UI Screens & Widgets (`UI -` requiring scene tests + live MCP Visual QA):** Cap at **`1` primary screen or `1` to `2` compact modal/widget components** per issue.
   - **Assets, Datasets & CI (`Core -`, `UI -`, `CI -`):** Separate dataset/asset curation or CI workflow configuration from multi-screen UI wiring.
   - **Decomposition:** When a request exceeds these caps, split it at Gate 0 into sequential, dependency-ordered issues (`**Depends on #<issue_number>**`) before invoking `issue_creator`.

---

## 2. Standard Issue Structure

All issues filed in Five Letter Draw must follow this standardized layout. When creating an issue on GitHub, use one of the predefined templates in `.github/ISSUE_TEMPLATE/`:
* **Bug Report (`.github/ISSUE_TEMPLATE/bug_report.md`):** For defects, unexpected behavior, logic bugs, or UI glitches. Pre-labeled with `bug`.
* **Feature Request (`.github/ISSUE_TEMPLATE/feature_request.md`):** For new gameplay mechanics, visual enhancements, or architectural improvements. Pre-labeled with `enhancement`.

Both templates implement the following required markdown structure:

```markdown
**Depends on #<issue_number>** (Include only if this issue has blockers)

### 1. Problem & Context
A concise explanation of the problem, bug, or feature request.
- For bugs: Reproduction steps, observed behavior, and expected behavior.
- For features/enhancements: User story, design motivation, and why the change improves the game.

### 2. Technical Scope & Affected Files
Direct references to the files, scenes, or scripts that need modification or inspection:
- `game/scripts/<script_name>.gd`
- `game/scenes/<scene_name>.tscn`
- `game/autoloads/<autoload_name>.gd`
- `game/tests/<test_name>.gd`

### 3. Acceptance Criteria
Checklist grouped by component or responsibility:

#### [Component / Feature Area 1]
- [ ] Explicit requirement 1
- [ ] Explicit requirement 2

#### [Component / Feature Area 2]
- [ ] Explicit requirement 3

#### Automated Tests (`game/tests/`)
- [ ] Add or update unit test cases verifying the new behavior.
- [ ] Ensure all existing automated test suites pass without regressions.

#### Documentation Coordination (Mandatory)
- [ ] Update `documents/requirements.md` to reflect any new or modified specifications.
- [ ] Update `documents/manual_testing.md` with new/updated manual verification test cases.
- [ ] Update `README.md` if user-facing behavior, controls, or visuals are altered.
```

---

## 3. Title & Labeling Conventions

### Title Format
Titles must be concise and use standard prefixes to indicate the area of the codebase:
- `UI - <Action/Description>` (e.g., `UI - Add Safe-Area Top Margin to Main Menu Header`)
- `Core - <Action/Description>` (e.g., `Core - Implement Deterministic Turn State Machine`)
- `Data - <Action/Description>` (e.g., `Data - Persist Player Settings in user://settings.cfg`)
- `CI - <Action/Description>` (e.g., `CI - Add Google Play Release Workflow`)
- `Docs - <Action/Description>` (e.g., `Docs - Document Scene Hierarchy in Requirements`)

Conventional commits format (`feat:`, `fix:`, `refactor:`, `docs:`) is also acceptable.

### Labels
Apply at least one standard GitHub label when creating the issue:
- `enhancement`: New features, visual improvements, or gameplay enhancements.
- `bug`: Defects, incorrect logic, UI glitches, or broken mechanics.
- `documentation`: Purely documentation-focused tasks.
- `good first issue`: Self-contained, straightforward tasks suitable for beginners.

---

## 4. Pre-Creation Checklist (For Authors & Agents)

Before publishing an issue via GitHub:
1. [ ] **Search Existing Issues:** Run `gh issue list --state all` to confirm the issue does not already exist or duplicate past work.
2. [ ] **Inspect Codebase:** Verify the exact file paths, variable names, and current behavior in the code.
3. [ ] **Clarify Design Choices:** Resolve any open design questions (e.g., color hex codes, UI behaviors, platform fallbacks) before publishing so the issue body contains firm decisions rather than open questions.
4. [ ] **Web/HTML5 Font & Symbol Guardrails:** If the issue introduces custom fonts, themes, or Unicode symbols/icons (`☰`, `✕`, `▸`, `▾`, `★`, `↺`, `↻`, `⌫`, `▶`, `→`) in UI controls, include acceptance criteria requiring `res://assets/fonts/NotoSansSymbols-Regular.ttf` and `res://assets/fonts/DejaVuSans.ttf` in the font's `fallbacks` array and unit tests asserting `font.has_char(ord(ch))` (since Web/HTML5 WASM builds cannot access host OS system fonts).
5. [ ] **Include Documentation Acceptance Criteria:** Ensure the mandatory documentation coordination checklist is included per [`documents/reviewing_and_merging_prs.md`](reviewing_and_merging_prs.md).

---

## 5. Creating Issues via GitHub CLI

Contributors and agents can create issues directly from the command line using the GitHub CLI (`gh`).

### Creating a Single Issue via `--body-file` (Required for Agents)
Write the formatted markdown body to a unique temporary UTF-8 file (`issue_body_<slug>.tmp.md`, matching `*.tmp.md` in `.gitignore` so parallel `issue_creator` subagents never collide on disk) using the agent's native `write_file` tool to avoid PowerShell string-escaping issues, create **one** issue, and immediately clean up the file:
```powershell
gh issue list --state all --limit 100 --json number,title,state
gh issue create --title "UI - Add Pause Overlay Modal" --body-file issue_body_pause.tmp.md --label "enhancement"
Remove-Item -Path issue_body_pause.tmp.md -Force -ErrorAction SilentlyContinue
```
Each `issue_creator` subagent invocation must create **only one issue** (never batch multiple issues into a single subagent run or multi-issue script). When multiple agreed issues need to be logged, the orchestrator may spawn multiple `issue_creator` subagents in parallel (strictly 1 issue per subagent with distinct `issue_body_<slug>.tmp.md` filenames, patching exact `Depends on #<number>` links afterward) or sequentially one at a time.

---

## 6. Reference Example

Below is an example of a well-scoped issue meeting all project standards:

```markdown
**Title:** `UI - Add Safe-Area Top Inset Handling to Main Screen Header`
**Labels:** `enhancement`

### 1. Problem & Context
On Android devices with display cutouts (punch-hole cameras or notches), the top header bar can be partially obscured by the system status bar. We need to query `DisplayServer.get_display_safe_area()` at runtime and add the top inset to the root margin container without adding extra padding on desktop or web builds where the inset is zero.

### 2. Technical Scope & Affected Files
- `game/scenes/main.tscn`
- `game/scripts/main_screen.gd`
- `game/tests/test_main_screen.gd`

### 3. Acceptance Criteria

#### Layout & Safe Area Handling
- [ ] Add a `MarginContainer` (`ContentMargin`) with a base `margin_top` of `16` px.
- [ ] Apply safe-area top inset adjustment in `_ready()` and on `NOTIFICATION_RESIZED`.

#### Automated Tests (`game/tests/`)
- [ ] Add unit tests in `game/tests/test_main_screen.gd` verifying base margin values and safe-area offset math.
- [ ] Ensure all existing automated test suites pass with 0 failures.

#### Documentation Coordination (Mandatory per documents/reviewing_and_merging_prs.md)
- [ ] Update `documents/requirements.md` under Section 2 (Visuals and Layout).
- [ ] Update `documents/manual_testing.md` with cutout/safe-area verification steps.
```
