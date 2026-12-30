#!/usr/bin/env python3
"""Serial scale benchmark for chopux-blood (100 / 500 / 1,000 / 5,000 skills).

Runs strictly in /tmp without touching $HOME or user skills.
Measures wall time (ms), peak RSS (MiB), binary size, cold vs warm cache,
and read-only `doctor --json` across 7 repetitions per workload.
"""

from __future__ import annotations

import json
import os
from pathlib import Path
import resource
import shutil
import statistics
import subprocess
import sys
import tempfile
import time


SCALES = (100, 500, 1000, 5000)
REPEATS = 7
MAX_FILES_FLAG = "20000"
AGENTS = (
    ".agents/skills",
    ".codex/skills",
    ".gemini/skills",
    ".config/opencode/skills",
)


def p95_nearest_rank(values: list[float]) -> float:
    s = sorted(values)
    idx = max(0, min(len(s) - 1, int((0.95 * len(s)) + 0.999999) - 1))
    return s[idx]


def build_corpus(home: Path, count: int) -> int:
    roots = [home / rel for rel in AGENTS]
    for root in roots:
        root.mkdir(parents=True, exist_ok=True)
    # Create `count` SKILL.md entries total across 4 agent roots.
    # Include a small reproducible share of symlinks, identical copies, and diverged skills.
    created_files = 0
    for i in range(count):
        agent_idx = i % len(roots)
        root = roots[agent_idx]
        group = i % 25
        if group == 0 and i >= 25:
            # Diverged copy of an earlier skill
            name = f"skill-{i - 25:05d}"
            folder = root / f"div-{i:05d}"
            revision = f"diverged-{agent_idx}"
        elif group == 1 and i >= 25:
            # Identical duplicate copy of an earlier skill
            name = f"skill-{i - 25:05d}"
            folder = root / f"dup-{i:05d}"
            revision = "base-0"
        else:
            name = f"skill-{i:05d}"
            folder = root / name
            revision = "base-0"
        folder.mkdir(parents=True, exist_ok=True)
        desc = f"Synthetic benchmark skill {i} for scale testing ({revision})."
        body = (
            f"---\n"
            f"name: \"{name}\"\n"
            f"description: \"{desc}\"\n"
            f"---\n"
            f"# {name}\n\n"
            f"Revision: {revision}\n"
            f"Run validation checks for synthetic module {i % 97}.\n"
        )
        (folder / "SKILL.md").write_text(body, encoding="utf-8")
        created_files += 1
    # Add a few shared symlinks pointing to real existing skills (same physical_id)
    shared_links = min(5, count // 20)
    for j in range(shared_links):
        src = roots[0] / f"skill-{j * len(roots):05d}"
        if src.exists():
            dst = roots[(j % (len(roots) - 1)) + 1] / f"shared-link-{j:02d}"
            if not dst.exists():
                dst.symlink_to(src, target_is_directory=True)
    return created_files


def run_measured(
    cmd: list[str],
    env: dict[str, str],
    use_gnu_time: bool,
    allowed_codes: tuple[int, ...] = (0,),
) -> tuple[float, float, bytes]:
    if use_gnu_time:
        with tempfile.NamedTemporaryFile(mode="r+", delete=False) as tf:
            time_file = Path(tf.name)
        try:
            full_cmd = ["/usr/bin/time", "-f", "%M", "-o", str(time_file), *cmd]
            start = time.perf_counter_ns()
            proc = subprocess.run(full_cmd, env=env, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
            elapsed_ms = (time.perf_counter_ns() - start) / 1e6
            if proc.returncode not in allowed_codes:
                raise SystemExit(f"Command failed ({proc.returncode}): {' '.join(cmd)}")
            rss_kb = float(time_file.read_text(encoding="utf-8").strip().splitlines()[-1])
            return elapsed_ms, rss_kb / 1024.0, proc.stdout
        finally:
            time_file.unlink(missing_ok=True)
    start = time.perf_counter_ns()
    proc = subprocess.run(cmd, env=env, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    elapsed_ms = (time.perf_counter_ns() - start) / 1e6
    if proc.returncode not in allowed_codes:
        raise SystemExit(f"Command failed ({proc.returncode}): {' '.join(cmd)}")
    rss_kb = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
    return elapsed_ms, rss_kb / 1024.0, proc.stdout


def measure_mode(
    label: str,
    cmd: list[str],
    env: dict[str, str],
    use_gnu_time: bool,
    repeats: int,
    expected_skills: int | None = None,
    check_cache_hits: bool = False,
    allowed_codes: tuple[int, ...] = (0,),
) -> dict:
    times_ms: list[float] = []
    rss_mib: list[float] = []
    observed_skills = -1
    observed_hits = 0
    observed_misses = 0
    observed_issues = 0
    for _ in range(repeats):
        ms, rss, raw = run_measured(cmd, env, use_gnu_time, allowed_codes=allowed_codes)
        data = json.loads(raw)
        observed_skills = data["skills_found"]
        observed_hits = data.get("cache_hits", 0)
        observed_misses = data.get("cache_misses", 0)
        observed_issues = data.get("issues_count", data.get("findings_count", 0))
        if expected_skills is not None and observed_skills != expected_skills:
            raise SystemExit(
                f"{label}: expected skills_found={expected_skills}, got {observed_skills}"
            )
        if check_cache_hits and (observed_hits != observed_skills or observed_misses != 0):
            raise SystemExit(
                f"{label}: incomplete warm cache hits={observed_hits} misses={observed_misses} skills={observed_skills}"
            )
        times_ms.append(ms)
        rss_mib.append(rss)
    return {
        "label": label,
        "skills_found": observed_skills,
        "median_ms": statistics.median(times_ms),
        "p95_ms": p95_nearest_rank(times_ms),
        "min_ms": min(times_ms),
        "max_ms": max(times_ms),
        "max_rss_mib": max(rss_mib),
        "median_rss_mib": statistics.median(rss_mib),
        "cache_hits": observed_hits,
        "cache_misses": observed_misses,
        "issues_or_findings": observed_issues,
    }


def main() -> None:
    repo = Path(__file__).resolve().parent.parent
    binary = Path(sys.argv[1]) if len(sys.argv) > 1 else repo / "target/chopux-blood"
    if not binary.exists():
        raise SystemExit(f"Binary not found: {binary}")

    raw_bytes = binary.stat().st_size
    with tempfile.TemporaryDirectory(prefix="chopux-scale-bench-") as tmp_str:
        tmp = Path(tmp_str)
        stripped_copy = tmp / "chopux-blood-stripped"
        shutil.copy2(binary, stripped_copy)
        subprocess.run(["strip", str(stripped_copy)], check=True)
        stripped_bytes = stripped_copy.stat().st_size

        use_gnu_time = Path("/usr/bin/time").exists()
        xdg_base = tmp / "xdg"
        (xdg_base / "config").mkdir(parents=True, exist_ok=True)
        (xdg_base / "cache").mkdir(parents=True, exist_ok=True)
        (xdg_base / "data").mkdir(parents=True, exist_ok=True)
        env = os.environ.copy()
        env["HOME"] = str(tmp / "isolated-home")
        env["XDG_CONFIG_HOME"] = str(xdg_base / "config")
        env["XDG_CACHE_HOME"] = str(xdg_base / "cache")
        env["XDG_DATA_HOME"] = str(xdg_base / "data")
        Path(env["HOME"]).mkdir(parents=True, exist_ok=True)
        rss_source = "/usr/bin/time -f %M" if use_gnu_time else "resource.getrusage(RUSAGE_CHILDREN)"

        print(f"Binary: {binary} | raw={raw_bytes} B ({raw_bytes/1048576:.2f} MiB) | "
              f"stripped={stripped_bytes} B ({stripped_bytes/1048576:.2f} MiB)")
        print(f"Repeats: {REPEATS} | RSS source: {rss_source}")
        print()

        rows: list[dict] = []
        control_row: dict | None = None

        for scale in SCALES:
            scale_dir = tmp / f"scale-{scale}"
            home = scale_dir / "home"
            cache_file = scale_dir / "cache.json"
            created = build_corpus(home, scale)
            roots = [str(home / rel) for rel in AGENTS]

            # Discover exact skills_found (includes shared symlinks) once before repeating
            cold_cmd = [str(binary), "--no-local", "--max-files", MAX_FILES_FLAG, "--json", *roots]
            probe_data = json.loads(subprocess.check_output(cold_cmd, env=env, stderr=subprocess.DEVNULL))
            expected_skills = probe_data["skills_found"]
            unique_names = probe_data["unique_names"]
            entries_created = sum(1 for _ in home.rglob("*") if any(str(_.parent).startswith(str(home / rel)) for rel in AGENTS))
            if probe_data["issues_count"] != 0:
                raise SystemExit(f"Unexpected issues at scale {scale}: {probe_data['issues'][:3]}")

            # Control run at 5000 with default MAX_FILES=5000
            if scale == 5000:
                ctrl_cmd = [str(binary), "--no-local", "--json", *roots]
                _, ctrl_rss, ctrl_raw = run_measured(ctrl_cmd, env, use_gnu_time)
                ctrl_data = json.loads(ctrl_raw)
                control_row = {
                    "scale": scale,
                    "created_files": created,
                    "entries_created": entries_created,
                    "skills_found": ctrl_data["skills_found"],
                    "unique_names": ctrl_data["unique_names"],
                    "full_skills_found": expected_skills,
                    "full_unique_names": unique_names,
                    "issues_count": ctrl_data["issues_count"],
                    "max_files_issues": sum(1 for i in ctrl_data["issues"] if i["kind"] == "max_files"),
                    "max_rss_mib": ctrl_rss,
                }

            cold = measure_mode("scan cold", cold_cmd, env, use_gnu_time, REPEATS, expected_skills)
            cold["scale"] = scale
            cold["created_files"] = created
            rows.append(cold)

            # Warm cache (populate once outside timed runs)
            warm_cmd = [
                str(binary), "--no-local", "--max-files", MAX_FILES_FLAG,
                "--cache", str(cache_file), "--json", *roots,
            ]
            subprocess.check_output(warm_cmd, env=env, stderr=subprocess.DEVNULL)
            warm = measure_mode(
                "scan warm cache", warm_cmd, env, use_gnu_time, REPEATS,
                expected_skills, check_cache_hits=True,
            )
            warm["scale"] = scale
            warm["created_files"] = created
            rows.append(warm)

            # Doctor read-only cold (exit 1 expected when diverged skills are present)
            doc_cmd = [
                str(binary), "doctor", "--no-local", "--max-files", MAX_FILES_FLAG,
                "--json", *roots,
            ]
            doc = measure_mode(
                "doctor (ro)", doc_cmd, env, use_gnu_time, REPEATS,
                expected_skills, allowed_codes=(0, 1),
            )
            doc["scale"] = scale
            doc["created_files"] = created
            rows.append(doc)

            # Clean scale directory promptly to save /tmp space
            shutil.rmtree(scale_dir)

            print(f"[scale={scale}] files={created} entries={entries_created} skills_found={expected_skills} unique={unique_names} | "
                  f"cold={cold['median_ms']:.2f}ms (rss={cold['max_rss_mib']:.2f} MiB) | "
                  f"warm={warm['median_ms']:.2f}ms ({warm['median_ms']/cold['median_ms']:.2f}x, rss={warm['max_rss_mib']:.2f} MiB) | "
                  f"doctor={doc['median_ms']:.2f}ms (rss={doc['max_rss_mib']:.2f} MiB)",
                  flush=True)

        if control_row is not None:
            print()
            print(f"Control default MAX_FILES=5000 at scale=5000: "
                  f"entries_created={control_row['entries_created']}, "
                  f"skills_found={control_row['skills_found']}/{control_row['full_skills_found']}, "
                  f"unique_names={control_row['unique_names']}/{control_row['full_unique_names']}, "
                  f"issues_count={control_row['issues_count']}, "
                  f"max_files_issues={control_row['max_files_issues']}")

        report_lines = [
            "# chopux-blood Scale Benchmark (100 / 500 / 1,000 / 5,000 skills)",
            "",
            f"- Binary: `{binary}`",
            f"- Unstripped size: `{raw_bytes}` bytes (`{raw_bytes/1048576:.2f}` MiB)",
            f"- Stripped size: `{stripped_bytes}` bytes (`{stripped_bytes/1048576:.2f}` MiB)",
            f"- Repeats per mode: `{REPEATS}` (serial, `/tmp` only, OS page cache retained)",
            f"- RSS measurement: `{rss_source}`",
            f"- Limit override for full scan: `--max-files {MAX_FILES_FLAG}`",
            "",
            "| Scale | Mode | Skills found | Median (ms) | p95 (ms) | Min (ms) | Max (ms) | Peak RSS (MiB) |",
            "|---:|:---|---:|---:|---:|---:|---:|---:|",
        ]
        for r in rows:
            report_lines.append(
                f"| {r['scale']} | {r['label']} | {r['skills_found']} | "
                f"{r['median_ms']:.2f} | {r['p95_ms']:.2f} | {r['min_ms']:.2f} | "
                f"{r['max_ms']:.2f} | {r['max_rss_mib']:.2f} |"
            )
        if control_row is not None:
            report_lines.extend([
                "",
                f"> Default `MAX_FILES=5000` control on 5,000 nested `SKILL.md` directories "
                f"(`entries_created={control_row['entries_created']}`): scanned **{control_row['skills_found']}** "
                f"of `{control_row['full_skills_found']}` skills (`unique_names={control_row['unique_names']}` "
                f"of `{control_row['full_unique_names']}`) before emitting `max_files` "
                f"(`max_files_issues={control_row['max_files_issues']}`, `issues_count={control_row['issues_count']}`). "
                f"Use `--max-files 20000` for full 5,000-skill trees.",
            ])
        report = "\n".join(report_lines) + "\n"
        out_path = repo / "target/scale-bench-report.md"
        out_path.write_text(report, encoding="utf-8")
        print()
        print(f"Saved report to {out_path}")


if __name__ == "__main__":
    main()
