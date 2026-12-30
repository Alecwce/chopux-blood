# chopux-blood

[English](README.en.md) · [Español](README.md) · [MCP Integration](docs/mcp-integration.md)

Ultra-fast AI agent *skill*, rule, and subagent auditor, diagnostics tool (`doctor`), safe synchronizer, and interactive TUI (`SKILL.md`, `.mdc`, `.md`, `agents/openai.yaml`) written from scratch in pure **Blood `0.0.25`**.

- **14 native Blood modules**, zero external runtime dependencies (`ldd` links only `libc.so.6`).
- **~1.1 MB** stripped ELF binary vs. **76 MB** desktop Tauri/WebKit clients.
- **Automated Blood test suite** (`MemFs`, real `TempDir`, symlinks, YAML, SHA-256, incremental cache v2, snapshot diff, TUI, plan-bound `dedupe`/`sync` with rollback and verified backup cleanup, `doctor`, MCP, shell completions) and **0 `blood lint` / `--dead` findings**.
- **Scanner JSON parity verified**: `./bench/compare.sh` verifies 100% JSON parity **solely for `ScanReport`** against the Rust reference scanner (`bench/rust_scanner.rs`); it does not imply parity for the entire product (TUI, `sync`, `doctor`, MCP).

Author: **Alex II Lazo** (`@Alecwce`) · **Ryukami Labs** · **MIT** License.

> **Branch notice:** the official package version in `package.blood` remains **`0.7.0`**. Branch `feat/v0.8.0-doctor` introduces plan-bound sync integrity, `chopux-blood doctor`, shell completions, CI workflow, and bilingual documentation.

---

## Key Features

- **Multi-agent auto-discovery (`--auto`)**: 8 global families (`global`, `claude-code`, `cursor`, `codex`, `windsurf`, `amp`, `antigravity`, `opencode`) plus local roots (`skills`, `.skills`). Preserves Codex `.system/` and filters documentation noise (`README.md`, `CHANGELOG.md`, `AGENTS.md`, etc.).
- **Physical identity & symlinks**: canonicalizes paths and uses `dev`/`inode` (`stat.file_id()`) to separate **properly shared installations** from **real conflicts**.
- **Real YAML & `.mdc` parser**: UTF-8 BOM, CRLF, required closing delimiters (`---`/`...`), root + `policy:` keys, literal/folded blocks (`|`/`>`), escapes, `#` comments, `globs`, `alwaysApply`, `agents/openai.yaml`, and `invocation_mode` (`user-invoked` / `model-invoked` + `invocation_mismatch`).
- **SHA-256 drift detection**: distinguishes **`identical_copy`** (safe to deduplicate) from **`diverged`** (unsynchronized content).
- **Plan-bound safe deduplication & sync (`--dedupe`, `--sync`)**:
  - **Dry-run by default**; emits a deterministic **`plan_id` SHA-256** bound to mode, hub, `keep_backups`, `max_files`, target filter and destinations, canonicalized roots, inventory, directory trees, symlink targets, and backup slots.
  - With `--targets`, all writes (links, backups, renames, and deduplication) are strictly restricted to selected, installed destination roots via exact canonical ancestry checks (never substring matching). Empty filters after trimming (e.g. `","`) are rejected.
  - `--apply` requires **`--plan-id <ID>`** or **`--plan-file <FILE>`**; any file mutation or effective option change after the dry-run invalidates the plan (`plan_stale`) with **zero writes**.
  - Protects existing files, directories, and dangling symlinks; never overwrites silently.
  - Defers `.chopux-bak` cleanup until the whole batch succeeds (or preserves them with `--keep-backups`). Before removing any backup, re-verifies the symlink target, source directory digest, and backup identity/digest; on uncertainty it retains the backup in `backups_kept` and reports pending cleanup.
  - Performs **in-memory journal reverse rollback** if an I/O failure occurs mid-batch. *Limitations:* an in-memory journal does **not** recover from `SIGKILL` or power loss (deferred `.chopux-bak` backups remain on disk and `doctor` flags them as `DR-CFG-002`); additionally, Blood `0.0.25` `std.sys.Fs` lacks `RENAME_NOREPLACE`, leaving a narrow TOCTOU window between `lstat` and `rename` under concurrent external writes.
- **Chopux Doctor (`doctor`, `doctor --json`)**: strictly **read-only** diagnostics (never even writes `--cache`). Detects:
  - Duplicate skills (`DR-DUP-001` identical copies, `DR-DUP-002` same content under different names).
  - Diverged content (`DR-DIV-001`).
  - Broken symbolic links (`DR-LNK-001`).
  - Invalid metadata & UTF-8 (`DR-META-001`..`DR-META-004`).
  - `invocation_mode` mismatches (`DR-INV-001` cross-agent, `DR-INV-002` frontmatter vs `openai.yaml`).
  - Configuration inconsistencies (`DR-CFG-001`..`DR-CFG-006`: missing `HOME`, leftover `.chopux-bak`, invalid `--hub`, unknown `--targets`, corrupt cache, partial coverage from `max_files`/`max_depth`).
  - Inaccessible directories/files (`DR-ACC-001`).
  - Properly shared skills (`DR-SHR-001`, severity `ok`).
- **Andean Cyber-Loom TUI (`--tui`)**: interactive terminal explorer with animated cover, chip tabs, live search, agent filter, sorting, textual diff, and dry-run sync preview.
- **Incremental cache v2, snapshots, diff & CI gates**: `--cache FILE`, `--save-snapshot FILE`, `--diff FILE`, `--max-files N`, `--fail-on-conflict`, `--fail-on-drift`, `--fail-on-diff`, `--strict` (exit `0` clean, `1` finding/gate/runtime error, `2` invalid CLI usage).
- **MCP stdio server (`--mcp`)**: JSON-RPC 2.0 (`2024-11-05`) with `scan_skills`, `doctor`, `diff_snapshot`, `plan_sync`, and plan-bound `apply_sync`. See [docs/mcp-integration.md](docs/mcp-integration.md).
- **Shell completions**: `--completions bash|zsh|fish`.

---

## Installation (Linux `x86_64`)

### Build from source (`blood 0.0.25` + Clang/LLD)

```bash
export PATH="$HOME/.blood/bin:$PATH"
blood check && blood lint && blood test
blood build chopux_blood.main --release --opt 3 --lto thin -o target/chopux-blood
strip target/chopux-blood

# Package .deb + .tar.gz + SHA256SUMS.txt into dist/
./packaging/build-deb.sh
```

### Portable tarball (no `sudo`)

```bash
curl -fsSL https://raw.githubusercontent.com/Alecwce/chopux-blood/main/packaging/install.sh | bash
# Skip desktop launcher:
CHOPUX_BLOOD_NO_DESKTOP=1 ./packaging/install.sh
```

### Debian / Ubuntu / Linux Mint (`.deb`)

```bash
sudo dpkg -i chopux-blood_0.7.0_amd64.deb
```

Declares `Depends: libc6 (>= 2.34)` (auto-detected from the ELF via `objdump -T`). Installs the binary, `.desktop` launcher, SVG icon, JSON schemas, documentation, and bash/zsh/fish completions.

---

## Usage Examples

```bash
# Version, help, and shell completions
chopux-blood --version
chopux-blood --help
chopux-blood --completions bash > ~/.local/share/bash-completion/completions/chopux-blood

# Read-only health check
chopux-blood doctor --auto
chopux-blood doctor --auto --json
chopux-blood doctor --auto --strict

# Audit with JSON v1 output
chopux-blood --auto --json
chopux-blood --auto --max-files 20000 --cache ~/.cache/chopux-blood.json

# Safe plan-bound deduplication / synchronization
chopux-blood --dedupe --json > plan.json
chopux-blood --dedupe --apply --plan-file plan.json
chopux-blood --sync --targets global,antigravity,opencode,codex --keep-backups
chopux-blood --sync --targets global,antigravity,opencode,codex --keep-backups --apply --plan-id <PLAN_ID_SHA256>

# Snapshots, diff, and CI gates
chopux-blood --auto --save-snapshot baseline.json
chopux-blood --auto --diff baseline.json --fail-on-diff
chopux-blood --auto --fail-on-drift

# Interactive TUI and MCP server
chopux-blood --tui --auto
chopux-blood --mcp
```

---

## Migrating from Legacy `--apply`

Previously, `--dedupe --apply` and `--sync --apply` (and MCP `apply_sync` with only `confirm: true`) recalculated and applied in a single step. Now `--apply` without `--plan-id` or `--plan-file` fails with `plan_required` (exit `1`, 0 writes).

```bash
# Option A: plan file (recommended for scripts)
chopux-blood --dedupe --json > plan.json
# inspect plan.json first
chopux-blood --dedupe --apply --plan-file plan.json

# Option B: explicit plan_id
PID="$(chopux-blood --sync --targets codex,antigravity --json | jq -r '.plan_id')"
chopux-blood --sync --targets codex,antigravity --apply --plan-id "$PID"
```

For MCP, always call `plan_sync` first, inspect `structuredContent.plan_id`, and pass `"plan_id"` alongside `"confirm": true` (matching `"mode"`, `"hub"`, `"targets"`, `"roots"`, and `"keep_backups"`) to `apply_sync`.

## Exit Codes by Command

| Command | `0` | `1` | `2` |
| :--- | :--- | :--- | :--- |
| Scan (`chopux-blood ...`) | Clean scan (no gate fired) | `--fail-on-conflict`, `--fail-on-drift`, `--fail-on-diff` fired or encoding error | Invalid CLI usage, unreadable `--diff` snapshot, or `--save-snapshot` write error |
| `doctor` | `healthy` or `warn` (without `--strict` / `--fail-on-*`) | `critical_count > 0`, or `warn` with `--strict`, or `--fail-on-conflict`/`--fail-on-drift` | Invalid CLI usage or incompatible flags |
| `--dedupe` / `--sync` | Valid plan (dry-run or applied cleanly) | `plan_required`, `plan_stale`, `plan_valid: false`, or `errors_count > 0` | Invalid CLI usage or invalid/mismatched `--plan-file` |
| `--mcp` | Clean EOF on stdin | Stdio I/O error | Incompatible flags with `--mcp` |
| `--tui` | Normal exit (no gate fired) | Terminal error or exit gate fired | `--tui` without TTY or incompatible flags |

---

## JSON Schemas v1

Published under `schema/`:

- `scan-report.v1.schema.json` — `ScanReport` (unchanged v1 contract)
- `diff-report.v1.schema.json` — `DiffReport` (unchanged v1 contract)
- `sync-report.v1.schema.json` — `SyncReport` (v1 backward-compatible, with optional `plan_id`, `expected_plan_id`, `plan_valid`, `backups_kept`, `rolled_back_count`)
- `doctor-report.v1.schema.json` — `DoctorReport` (new v1 schema for `doctor --json`)

---

## Pre-alpha Notice

`chopux-blood` is built and verified against **Blood `v0.0.25`** (`store vintage #e480e909`). Because Blood is early pre-alpha, future compiler versions may require syntax or stdlib updates.
