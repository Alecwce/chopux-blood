#!/usr/bin/env bash
set -euo pipefail
export PATH="$HOME/.blood/bin:$PATH"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

mkdir -p target /tmp/chopux-bench-tree
blood check
blood test
blood build chopux_blood.main --release --opt 3 --lto thin -o target/chopux-blood
rustc -C opt-level=3 -C lto=thin -C strip=symbols bench/rust_scanner.rs -o target/chopux-rust-bench

python3 - <<'PY'
import os, shutil
base = "/tmp/chopux-bench-tree"
if os.path.exists(base):
    shutil.rmtree(base)
agents = ["opencode", "claude", "gemini", "codex"]
for a in agents:
    for i in range(125):
        # Intentional cross-agent duplicates for first 35 skills
        skill = f"skill-{i:03d}" if i < 35 else f"{a}-skill-{i:03d}"
        d = os.path.join(base, a, skill)
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "SKILL.md"), "w", encoding="utf-8") as f:
            f.write(f"---\nname: {skill}\ndescription: \"Skill de prueba {i} en {a}\"\n---\n# {skill}\nInstrucciones.\n")
print("Generated 500 SKILL.md files across 4 agent roots.")
PY

echo "=== BINARY SIZES ==="
ls -lh target/chopux-blood target/chopux-rust-bench

echo "=== PARITY CHECK ==="
ROOTS="/tmp/chopux-bench-tree/opencode /tmp/chopux-bench-tree/claude /tmp/chopux-bench-tree/gemini /tmp/chopux-bench-tree/codex"
./target/chopux-blood $ROOTS | head -n 6
echo "---"
./target/chopux-rust-bench $ROOTS | head -n 6

echo "=== 20-RUN INTERLEAVED BENCHMARK (500 SKILL.md) ==="
python3 - <<'PY'
import statistics, subprocess, time
roots = [
    "/tmp/chopux-bench-tree/opencode",
    "/tmp/chopux-bench-tree/claude",
    "/tmp/chopux-bench-tree/gemini",
    "/tmp/chopux-bench-tree/codex",
]
bins = [
    ("chopux-blood (Blood 0.0.25 opt=3 lto=thin)", "./target/chopux-blood"),
    ("chopux-rust-bench (Rust 1.100.1 opt=3 lto=thin stripped)", "./target/chopux-rust-bench"),
]
for _, b in bins:
    for _ in range(3):
        subprocess.run([b, *roots], stdout=subprocess.DEVNULL, check=True)
samples = {n: [] for n, _ in bins}
for _ in range(20):
    for n, b in bins:
        t0 = time.perf_counter_ns()
        subprocess.run([b, *roots], stdout=subprocess.DEVNULL, check=True)
        samples[n].append((time.perf_counter_ns() - t0) / 1e6)
lines = []
for n, _ in bins:
    s = sorted(samples[n])
    lines.append(f"{n}: median={statistics.median(s):.2f} ms | min={s[0]:.2f} ms | max={s[-1]:.2f} ms")
text = "\n".join(lines)
print(text)
with open("/tmp/chopux-blood-vs-rust-500.txt", "w", encoding="utf-8") as f:
    f.write(text + "\n")
PY
