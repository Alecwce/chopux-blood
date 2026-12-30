#!/usr/bin/env bash
set -euo pipefail
export PATH="$HOME/.blood/bin:$PATH"
cd "$(dirname "$0")/.."
GATE=0
for arg in "$@"; do
    case "$arg" in
        --gate) GATE=1 ;;
        -h|--help)
            echo "Uso: $0 [--gate]"
            echo "  --gate  falla (exit 1) si la calidez de caché o la brecha vs Rust supera los umbrales"
            exit 0
            ;;
        *)
            echo "Argumento desconocido: $arg" >&2
            exit 2
            ;;
    esac
done
TMPD="$(mktemp -d)"
trap 'rm -rf "$TMPD"' EXIT
mkdir -p target

VERSION="$(sed -n 's/.*version: "\([^"]*\)".*/\1/p' package.blood)"
BLOOD_VERSION="$(blood --version)"
RUST_VERSION="$(rustc --version)"
printf '%s\n' "$BLOOD_VERSION" "$RUST_VERSION"
blood build chopux_blood.main --release --opt 3 --lto thin -o target/chopux-blood
flags=(-C opt-level=3 -C lto=thin -C target-cpu=x86-64-v3)
rustc "${flags[@]}" -C overflow-checks=yes bench/rust_scanner.rs -o target/chopux-rust-checked
rustc "${flags[@]}" bench/rust_scanner.rs -o target/chopux-rust-fast
strip target/chopux-{blood,rust-checked,rust-fast}

python3 - "$TMPD" "$VERSION" "$BLOOD_VERSION" "$RUST_VERSION" "$GATE" \
    "${BENCH_MAX_WARM_VS_COLD:-0.85}" "${BENCH_MAX_WARM_VS_RUST:-1.25}" \
    "${BENCH_MAX_COLD_VS_RUST:-1.25}" <<'PY'
import difflib
import json
from pathlib import Path
import statistics
import subprocess
import sys
import time

tmp = Path(sys.argv[1]).resolve()
home = tmp / "home"
roots = [home / family / "skills" for family in
         (".agents", ".codex", ".gemini", ".config/opencode")]


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(text.encode("utf-8"))


# Each root has 100 SKILL.md, 20 rules, 20 commands, 8 policies and 2 docs.
for a, root in enumerate(roots):
    for doc in ("README.md", "AGENTS.md"):
        write(root / doc, "# Local instructions\n")
    for i in range(100):
        folder = f"task-{i:03}"
        base = root / (".system" if i < 8 else f"teams/team-{i % 7}") / folder
        if i < 8:
            write(base / "agents/openai.yaml",
                  f"interface:\n  short_description: 'Team''s helper {i}'\n"
                  f"policy:\n  allow_implicit_invocation: {'false' if a % 2 else 'true'}\n")
        # Four-way identical and divergent groups, plus two-way copies.
        name = folder if i < 40 else f"team-{a}-{folder}"
        if 40 <= i < 50:
            name = f"pair-{a // 2}-{folder}"
        variant = a if 20 <= i < 40 else 0
        style = "|-" if i % 2 else ">"
        desc = "" if i < 8 else (
            f"description: {style}\n  Review module {i}.\n  Check build logs.\n")
        policy = "policy:\n  allow-implicit-invocation: false\n" if i % 11 == 0 else ""
        if 20 <= i < 40 and a == 1:
            policy = "disable-model-invocation: true\n"
        text = (f'---\nname: "{name}" # task\n{desc}{policy}'
                "metadata:\n  name: ignored\n  user_invoked: true\n"
                f"---\n# Review {i}\nRun checks for revision {variant}.\n")
        if i % 9 == 0:
            text = "\ufeff" + text.replace("\n", "\r\n")
        write(base / "SKILL.md", text)
    for i in range(20):
        write(root / "rules" / f"rule-{i}.mdc",
              f"---\nname: 'team-{a}''s rule-{i}'\nglobs: '**/*.rs'\n"
              'description: "Review \\"tests\\" # first"\n'
              f"alwaysApply: {'true' if i % 2 else 'false'}\n...\nCheck tests.\n")
        # Different fallback names with identical bytes exercise content duplicates.
        body = f"# /check-{i}\nRun diagnostics.\n" if i % 2 else f"# Review {i}\nCheck logs.\n"
        if i == 0:
            body = "---\nname: unclosed\nuser_invoked: true\n"
        write(root / "commands" / f"cmd-{a}-{i}.md", body)

for root in roots[1:]:
    (root / "shared").symlink_to(roots[0] / "teams/team-1/task-050", target_is_directory=True)
for root in roots:
    (root / "teams/back").symlink_to(root, target_is_directory=True)
if sum(p.is_file() for p in home.rglob("*")) != 600:
    raise SystemExit("Unexpected corpus size")

blood = "target/chopux-blood"
cache = tmp / "blood-cache.json"
cases = [
    ("Blood (cold)", [blood]),
    ("Blood (warm cache)", [blood, "--cache", cache]),
    ("Rust (overflow-checks=yes)", ["target/chopux-rust-checked"]),
    ("Rust (default release)", ["target/chopux-rust-fast"]),
]
commands = [[*cmd, "--json", *roots] for _, cmd in cases]


def read(index, *extra):
    return json.loads(subprocess.check_output([*commands[index], *extra]))


def normalized(data):
    # Only engine identity and cache telemetry depend on the implementation.
    data = data.copy()
    for field in ("engine", "cache_hits", "cache_misses"):
        del data[field]
    for field in ("skills", "conflicts", "shared", "content_duplicates", "issues"):
        data[field] = sorted(data[field], key=lambda row: json.dumps(row, sort_keys=True))
    return json.dumps(data, sort_keys=True, indent=2, ensure_ascii=False)


def compare(reference, index, *extra):
    actual = read(index, *extra)
    expected, observed = normalized(reference), normalized(actual)
    if expected != observed:
        diff = difflib.unified_diff(expected.splitlines(), observed.splitlines(),
                                    "Blood", cases[index][0], lineterm="")
        raise SystemExit("\n".join(diff))
    if index == 1 and (actual["cache_hits"] != reference["skills_found"]
                       or actual["cache_misses"] != 0):
        raise SystemExit("Incomplete warm cache")


reference = read(0)
expected_engine = f"chopux-blood-{sys.argv[2]}"
if (reference["engine"] != expected_engine or reference["roots_scanned"] != 4
        or reference["skills_found"] != 563 or reference["issues_count"] != 0
        or not all(reference[k] for k in ("shared_count", "diverged_count",
                     "identical_copies_count", "content_duplicates_count",
                     "invocation_mismatches_count"))):
    raise SystemExit(f"Unexpected Blood baseline: {normalized(reference)}")
read(1)  # Populate outside the timed runs.
for extra in ((), ("--skills",)):
    baseline = read(0, *extra) if extra else reference
    for index in (1, 2, 3):
        compare(baseline, index, *extra)
print("Full JSON parity passed, including --skills and warm cache.", flush=True)

samples = [[] for cmd in commands]
for round_no in range(20):
    order = (0, 1, 2, 3) if round_no % 2 == 0 else (3, 2, 1, 0)
    for index in order:
        start = time.perf_counter_ns()
        subprocess.run(commands[index], stdout=subprocess.DEVNULL, check=True)
        samples[index].append((time.perf_counter_ns() - start) / 1e6)

lines = [
    f"# chopux-blood v{sys.argv[2]} vs Rust std", "",
    f"{sys.argv[3]} · {sys.argv[4]}", "",
    "600 regular files · 4 roots · 563 skill entries · full JSON parity verified.", "",
    "20 alternating rounds, including process startup and JSON output. "
    "Cold disables the Blood cache. Warm uses a preloaded cache. "
    "The OS page cache is retained. p95 uses nearest rank.", "",
    "| Scanner | Median (ms) | p95 (ms) | Min (ms) | Max (ms) | Binary (bytes) |",
    "|:---|---:|---:|---:|---:|---:|",
]
for (label, cmd), values in zip(cases, samples):
    s = sorted(values)
    lines.append(f"| {label} | {statistics.median(s):.3f} | {s[18]:.3f} | "
                 f"{s[0]:.3f} | {s[-1]:.3f} | {Path(cmd[0]).stat().st_size} |")
median_by_label = {label: statistics.median(values)
                   for (label, _), values in zip(cases, samples)}
cold = median_by_label["Blood (cold)"]
warm = median_by_label["Blood (warm cache)"]
rust_best = min(median_by_label["Rust (overflow-checks=yes)"],
                median_by_label["Rust (default release)"])
warm_vs_cold = warm / cold
warm_vs_rust = warm / rust_best
cold_vs_rust = cold / rust_best
max_warm_cold = float(sys.argv[6])
max_warm_rust = float(sys.argv[7])
max_cold_rust = float(sys.argv[8])
failures = []
if warm_vs_cold > max_warm_cold:
    failures.append(f"warm/cold {warm_vs_cold:.2f}x > {max_warm_cold:.2f}x")
if warm_vs_rust > max_warm_rust:
    failures.append(f"warm/Rust {warm_vs_rust:.2f}x > {max_warm_rust:.2f}x")
if cold_vs_rust > max_cold_rust:
    failures.append(f"cold/Rust {cold_vs_rust:.2f}x > {max_cold_rust:.2f}x")
lines.extend([
    "",
    f"Ratios (mediana): warm/cold **{warm_vs_cold:.2f}x** (gate ≤ {max_warm_cold:.2f}) · "
    f"warm/Rust-best **{warm_vs_rust:.2f}x** (gate ≤ {max_warm_rust:.2f}) · "
    f"cold/Rust-best **{cold_vs_rust:.2f}x** (gate ≤ {max_cold_rust:.2f}).",
])
if sys.argv[5] == "1":
    lines.append("Performance gate (`--gate`): **PASS**" if not failures
                 else "Performance gate (`--gate`): **FAIL** — " + "; ".join(failures))
else:
    lines.append("Performance gate: no aplicado (usa `--gate` para bloquear regresiones).")
report = "\n".join(lines) + "\n"
Path("target/bench-report.md").write_text(report, encoding="utf-8")
print(report)
if failures and sys.argv[5] == "1":
    raise SystemExit(1)
PY
