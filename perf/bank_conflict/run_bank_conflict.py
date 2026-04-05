#!/usr/bin/env python3

import argparse
import csv
import datetime as dt
import os
from pathlib import Path
import re
import statistics
import subprocess
import sys
from dataclasses import dataclass


REPO_ROOT = Path(__file__).resolve().parents[2]
BUILD_ROOT = REPO_ROOT / "build"
BLACKBOX = BUILD_ROOT / "ci" / "blackbox.sh"
DEFAULT_OUTPUT_ROOT = Path(__file__).resolve().parent / "results"

BANKPROF_RE = re.compile(r"^BANKPROF:\s+(.*)$", re.MULTILINE)
PERF_FINAL_RE = re.compile(r"^PERF:\s+instrs=(\d+), cycles=(\d+), IPC=([0-9.]+)$", re.MULTILINE)
ELAPSED_RE = re.compile(r"^Elapsed time:\s+([0-9.]+)\s+ms$", re.MULTILINE)
SENTINEL_RE = re.compile(r"0x?baadf00d", re.IGNORECASE)


@dataclass(frozen=True)
class Workload:
    label: str
    app: str
    args: str
    domain: str


LMEM_VARIANTS = {
    "baseline": "",
    "feature_off": "",
    "ablation": "-DLMEM_BANK_MODE=1",
    "feature_on": "-DLMEM_BANK_MODE=1 -DLMEM_READ_BCAST_ENABLE",
}

DCACHE_VARIANTS = {
    "baseline": "",
    "feature_off": "",
    "ablation": "-DDCACHE_BANK_MODE=1",
    "feature_on": "-DDCACHE_BANK_MODE=1 -DDCACHE_STREAM_BYPASS_ENABLE",
}

CONTROL_VARIANTS = {
    "baseline": "",
    "feature_off": "",
    "ablation": "-DLMEM_BANK_MODE=1 -DDCACHE_BANK_MODE=1",
    "feature_on": "-DLMEM_BANK_MODE=1 -DLMEM_READ_BCAST_ENABLE -DDCACHE_BANK_MODE=1 -DDCACHE_STREAM_BYPASS_ENABLE",
}

OFFICIAL_WORKLOADS = [
    Workload("sgemm2_n64_t4", "sgemm2", "-n64 -t4", "lmem"),
    Workload("conv3_n64_lmem", "conv3", "-n64 -l", "lmem"),
    Workload("sgemm_tcu_64", "sgemm_tcu", "-m64 -n64 -k64", "control"),
    Workload("lmem_linear", "lmem_bank_sweep", "-n64 -b4 -t64 -s1 -i128 -m0", "lmem"),
    Workload("lmem_conflict", "lmem_bank_sweep", "-n64 -b4 -t64 -s4 -i128 -m1", "lmem"),
    Workload("lmem_broadcast", "lmem_bank_sweep", "-n64 -b4 -t64 -s4 -i128 -m2", "lmem"),
    Workload("dcache_linear", "dcache_bank_sweep", "-n64 -b4 -t64 -s1 -l64 -i128 -m0", "dcache"),
    Workload("dcache_conflict", "dcache_bank_sweep", "-n64 -b4 -t64 -s4 -l64 -i128 -m1", "dcache"),
    Workload("dcache_transpose", "dcache_bank_sweep", "-n64 -b4 -t64 -s4 -l64 -i128 -m2", "dcache"),
]

QUICK_WORKLOADS = [
    Workload("sgemm2_n64_t4", "sgemm2", "-n64 -t4", "lmem"),
    Workload("conv3_n64_lmem", "conv3", "-n64 -l", "lmem"),
    Workload("sgemm_tcu_64", "sgemm_tcu", "-m64 -n64 -k64", "control"),
    Workload("lmem_linear_quick", "lmem_bank_sweep", "-n8 -b4 -t16 -s1 -i16 -m0", "lmem"),
    Workload("lmem_conflict_quick", "lmem_bank_sweep", "-n8 -b4 -t16 -s4 -i16 -m1", "lmem"),
    Workload("lmem_broadcast_quick", "lmem_bank_sweep", "-n8 -b4 -t16 -s4 -i16 -m2", "lmem"),
    Workload("dcache_linear_quick", "dcache_bank_sweep", "-n8 -b4 -t16 -s1 -l16 -i16 -m0", "dcache"),
    Workload("dcache_conflict_quick", "dcache_bank_sweep", "-n8 -b4 -t16 -s4 -l16 -i16 -m1", "dcache"),
    Workload("dcache_transpose_quick", "dcache_bank_sweep", "-n8 -b4 -t16 -s4 -l16 -i16 -m2", "dcache"),
]


def parse_args():
    parser = argparse.ArgumentParser(description="Run reproducible Vortex bank-conflict experiments.")
    parser.add_argument("--driver", default="simx", choices=["simx", "rtlsim"])
    parser.add_argument("--repeats", type=int, default=3)
    parser.add_argument("--quick", action="store_true", help="Use smaller microbenchmark workloads for smoke testing.")
    parser.add_argument("--variants", default="baseline,feature_off,ablation,feature_on")
    parser.add_argument("--apps", default="", help="Optional comma-separated app filter.")
    parser.add_argument("--output-dir", default="")
    return parser.parse_args()


def sanitize_name(value: str) -> str:
    return re.sub(r"[^A-Za-z0-9_.-]+", "_", value).strip("_")


def parse_key_values(payload: str):
    result = {}
    for token in payload.split():
        if "=" not in token:
            continue
        key, value = token.split("=", 1)
        result[key] = value
    return result


def select_variants(domain: str):
    if domain == "lmem":
        return LMEM_VARIANTS
    if domain == "dcache":
        return DCACHE_VARIANTS
    return CONTROL_VARIANTS


def metric_requests(row, domain: str):
    if domain == "lmem":
        return row["lmem_reads"] + row["lmem_writes"]
    if domain == "dcache":
        return row["dcache_reads"] + row["dcache_writes"]
    lmem_reqs = row["lmem_reads"] + row["lmem_writes"]
    if lmem_reqs != 0:
        return lmem_reqs
    return row["dcache_reads"] + row["dcache_writes"]


def metric_stalls(row, domain: str):
    if domain == "lmem":
        return row["lmem_bank_stalls"]
    if domain == "dcache":
        return row["dcache_bank_stalls"]
    lmem_reqs = row["lmem_reads"] + row["lmem_writes"]
    if lmem_reqs != 0:
        return row["lmem_bank_stalls"]
    return row["dcache_bank_stalls"]


def safe_mean(values):
    return statistics.mean(values) if values else 0.0


def safe_stdev(values):
    return statistics.pstdev(values) if len(values) > 1 else 0.0


def cv(values):
    mean = safe_mean(values)
    if mean == 0:
        return 0.0
    return safe_stdev(values) / mean


def screening_label(mean_ratio: float, ratio_cv: float):
    if mean_ratio >= 0.10 and ratio_cv < 0.05:
        return "keep_opt"
    if mean_ratio < 0.10:
        return "negative_control"
    return "unstable"


def run_blackbox(driver: str, workload: Workload, variant: str, config_flags: str, repeat_idx: int, logs_dir: Path):
    command = [
        str(BLACKBOX),
        f"--driver={driver}",
        f"--app={workload.app}",
        f"--args={workload.args}",
        "--perf=2",
    ]

    env = os.environ.copy()
    env.pop("DEBUG", None)
    base_configs = env.get("CONFIGS", "").strip()
    parts = [part for part in [base_configs, config_flags] if part]
    if parts:
        env["CONFIGS"] = " ".join(parts)
    else:
        env.pop("CONFIGS", None)

    started_at = dt.datetime.now().isoformat(timespec="seconds")
    completed = subprocess.run(
        command,
        cwd=str(BUILD_ROOT),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        errors="replace",
    )
    finished_at = dt.datetime.now().isoformat(timespec="seconds")

    log_name = f"{sanitize_name(workload.label)}__{variant}__r{repeat_idx + 1}.log"
    (logs_dir / log_name).write_text(completed.stdout, encoding="utf-8")

    row = {
        "started_at": started_at,
        "finished_at": finished_at,
        "driver": driver,
        "variant": variant,
        "domain": workload.domain,
        "label": workload.label,
        "app": workload.app,
        "args": workload.args,
        "config_flags": config_flags,
        "repeat": repeat_idx + 1,
        "returncode": completed.returncode,
        "valid": 0,
        "error": "",
        "elapsed_ms": 0.0,
        "lmem_reads": 0,
        "lmem_writes": 0,
        "lmem_bank_stalls": 0,
        "dcache_reads": 0,
        "dcache_writes": 0,
        "dcache_bank_stalls": 0,
        "coalescer_misses": 0,
        "cycles": 0,
        "ipc": 0.0,
        "instrs": 0,
        "screening_ratio": 0.0,
    }

    output = completed.stdout
    if completed.returncode != 0:
        row["error"] = f"nonzero_exit:{completed.returncode}"
        return row

    if SENTINEL_RE.search(output):
        row["error"] = "sentinel_counter"
        return row

    bankprof_match = BANKPROF_RE.search(output)
    perf_match = PERF_FINAL_RE.search(output)
    elapsed_match = ELAPSED_RE.search(output)

    if bankprof_match is None:
        row["error"] = "missing_bankprof"
        return row
    if perf_match is None:
        row["error"] = "missing_perf"
        return row
    if elapsed_match is None:
        row["error"] = "missing_elapsed"
        return row

    kv = parse_key_values(bankprof_match.group(1))
    for key in [
        "lmem_reads",
        "lmem_writes",
        "lmem_bank_stalls",
        "dcache_reads",
        "dcache_writes",
        "dcache_bank_stalls",
        "coalescer_misses",
    ]:
        row[key] = int(kv.get(key, "0"))

    row["instrs"] = int(perf_match.group(1))
    row["cycles"] = int(perf_match.group(2))
    row["ipc"] = float(perf_match.group(3))
    row["elapsed_ms"] = float(elapsed_match.group(1))
    row["valid"] = 1

    reqs = metric_requests(row, workload.domain)
    stalls = metric_stalls(row, workload.domain)
    row["screening_ratio"] = (stalls / reqs) if reqs else 0.0
    return row


def summarize(rows):
    grouped = {}
    for row in rows:
        key = (row["domain"], row["variant"], row["label"], row["app"], row["args"])
        grouped.setdefault(key, []).append(row)

    summary_rows = []
    for key, bucket in sorted(grouped.items()):
        valid_rows = [row for row in bucket if row["valid"] == 1]
        domain, variant, label, app, args = key
        summary = {
            "domain": domain,
            "variant": variant,
            "label": label,
            "app": app,
            "args": args,
            "runs": len(bucket),
            "valid_runs": len(valid_rows),
            "config_flags": bucket[0]["config_flags"],
            "lmem_reads_mean": safe_mean([row["lmem_reads"] for row in valid_rows]),
            "lmem_writes_mean": safe_mean([row["lmem_writes"] for row in valid_rows]),
            "lmem_bank_stalls_mean": safe_mean([row["lmem_bank_stalls"] for row in valid_rows]),
            "dcache_reads_mean": safe_mean([row["dcache_reads"] for row in valid_rows]),
            "dcache_writes_mean": safe_mean([row["dcache_writes"] for row in valid_rows]),
            "dcache_bank_stalls_mean": safe_mean([row["dcache_bank_stalls"] for row in valid_rows]),
            "coalescer_misses_mean": safe_mean([row["coalescer_misses"] for row in valid_rows]),
            "cycles_mean": safe_mean([row["cycles"] for row in valid_rows]),
            "cycles_cv": cv([row["cycles"] for row in valid_rows]),
            "ipc_mean": safe_mean([row["ipc"] for row in valid_rows]),
            "elapsed_ms_mean": safe_mean([row["elapsed_ms"] for row in valid_rows]),
            "error": "" if len(valid_rows) == len(bucket) else ";".join(sorted({row["error"] for row in bucket if row["error"]})),
        }

        if valid_rows:
            reqs = [metric_requests(row, domain) for row in valid_rows]
            stalls = [metric_stalls(row, domain) for row in valid_rows]
            ratios = [row["screening_ratio"] for row in valid_rows]
            summary["bank_reqs_mean"] = safe_mean(reqs)
            summary["bank_stalls_mean"] = safe_mean(stalls)
            summary["bank_ratio_mean"] = safe_mean(ratios)
            summary["bank_ratio_cv"] = cv(ratios)
            summary["screening"] = screening_label(summary["bank_ratio_mean"], summary["bank_ratio_cv"])
        else:
            summary["bank_reqs_mean"] = 0.0
            summary["bank_stalls_mean"] = 0.0
            summary["bank_ratio_mean"] = 0.0
            summary["bank_ratio_cv"] = 0.0
            summary["screening"] = "invalid"

        summary_rows.append(summary)

    return summary_rows


def build_comparison(summary_rows):
    by_key = {}
    for row in summary_rows:
        key = (row["domain"], row["label"])
        by_key.setdefault(key, {})[row["variant"]] = row

    comparison_rows = []
    for key, variants in sorted(by_key.items()):
        baseline = variants.get("baseline")
        feature_on = variants.get("feature_on")
        ablation = variants.get("ablation")
        if baseline is None:
            continue

        row = {
            "domain": key[0],
            "label": key[1],
            "baseline_cycles": baseline["cycles_mean"],
            "baseline_bank_stalls": baseline["bank_stalls_mean"],
            "baseline_bank_ratio": baseline["bank_ratio_mean"],
            "screening": baseline["screening"],
            "feature_on_cycles": feature_on["cycles_mean"] if feature_on else 0.0,
            "feature_on_bank_stalls": feature_on["bank_stalls_mean"] if feature_on else 0.0,
            "feature_on_bank_ratio": feature_on["bank_ratio_mean"] if feature_on else 0.0,
            "ablation_cycles": ablation["cycles_mean"] if ablation else 0.0,
            "ablation_bank_stalls": ablation["bank_stalls_mean"] if ablation else 0.0,
            "ablation_bank_ratio": ablation["bank_ratio_mean"] if ablation else 0.0,
        }

        if feature_on and baseline["cycles_mean"]:
            row["feature_on_cycle_delta_pct"] = (feature_on["cycles_mean"] - baseline["cycles_mean"]) / baseline["cycles_mean"] * 100.0
        else:
            row["feature_on_cycle_delta_pct"] = 0.0

        if feature_on and baseline["bank_stalls_mean"]:
            row["feature_on_bank_delta_pct"] = (feature_on["bank_stalls_mean"] - baseline["bank_stalls_mean"]) / baseline["bank_stalls_mean"] * 100.0
        else:
            row["feature_on_bank_delta_pct"] = 0.0

        if ablation and baseline["cycles_mean"]:
            row["ablation_cycle_delta_pct"] = (ablation["cycles_mean"] - baseline["cycles_mean"]) / baseline["cycles_mean"] * 100.0
        else:
            row["ablation_cycle_delta_pct"] = 0.0

        if ablation and baseline["bank_stalls_mean"]:
            row["ablation_bank_delta_pct"] = (ablation["bank_stalls_mean"] - baseline["bank_stalls_mean"]) / baseline["bank_stalls_mean"] * 100.0
        else:
            row["ablation_bank_delta_pct"] = 0.0

        comparison_rows.append(row)

    return comparison_rows


def write_csv(path: Path, rows):
    path.parent.mkdir(parents=True, exist_ok=True)
    if not rows:
        path.write_text("", encoding="utf-8")
        return

    fieldnames = list(rows[0].keys())
    with path.open("w", newline="", encoding="utf-8") as fp:
        writer = csv.DictWriter(fp, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


def render_report(output_dir: Path, args, rows, summary_rows, comparison_rows):
    valid_rows = [row for row in rows if row["valid"] == 1]
    invalid_rows = [row for row in rows if row["valid"] == 0]
    dcache_zero = [
        row for row in summary_rows
        if row["domain"] == "dcache" and row["variant"] == "baseline" and row["bank_stalls_mean"] == 0.0
    ]

    lines = []
    lines.append("# Bank Conflict Experiment Report")
    lines.append("")
    lines.append(f"- Generated: {dt.datetime.now().isoformat(timespec='seconds')}")
    lines.append(f"- Driver: `{args.driver}`")
    lines.append(f"- Repeats: `{args.repeats}`")
    lines.append(f"- Quick mode: `{args.quick}`")
    lines.append(f"- Valid runs: `{len(valid_rows)}` / `{len(rows)}`")
    lines.append("")
    lines.append("## Screening")
    lines.append("")
    lines.append("| Label | Domain | Variant | Req Mean | Stall Mean | Ratio Mean | Ratio CV | Screening |")
    lines.append("|---|---|---:|---:|---:|---:|---:|---|")
    for row in summary_rows:
        lines.append(
            f"| {row['label']} | {row['domain']} | {row['variant']} | "
            f"{row['bank_reqs_mean']:.1f} | {row['bank_stalls_mean']:.1f} | "
            f"{row['bank_ratio_mean']:.4f} | {row['bank_ratio_cv']:.4f} | {row['screening']} |"
        )

    lines.append("")
    lines.append("## Variant Comparison")
    lines.append("")
    lines.append("| Label | Domain | Baseline Cycles | Feature-On Cycles | Feature-On Cycle Δ% | Baseline Bank | Feature-On Bank | Feature-On Bank Δ% |")
    lines.append("|---|---|---:|---:|---:|---:|---:|---:|")
    for row in comparison_rows:
        lines.append(
            f"| {row['label']} | {row['domain']} | {row['baseline_cycles']:.1f} | "
            f"{row['feature_on_cycles']:.1f} | {row['feature_on_cycle_delta_pct']:.2f} | "
            f"{row['baseline_bank_stalls']:.1f} | {row['feature_on_bank_stalls']:.1f} | "
            f"{row['feature_on_bank_delta_pct']:.2f} |"
        )

    if invalid_rows:
        lines.append("")
        lines.append("## Invalid Runs")
        lines.append("")
        for row in invalid_rows:
            lines.append(f"- `{row['label']}` `{row['variant']}` repeat `{row['repeat']}`: `{row['error']}`")

    if dcache_zero and all(row["bank_stalls_mean"] == 0.0 for row in dcache_zero):
        lines.append("")
        lines.append("## Note")
        lines.append("")
        lines.append("- All baseline D-cache sweep workloads reported zero `DCACHE_BANK_ST` in this configuration. This usually means the current build exposes only one effective D-cache request bank, so hash experiments become structural no-ops until the cache request parallelism changes.")

    if args.driver == "simx":
        lines.append("")
        lines.append("## SimX Scope")
        lines.append("")
        lines.append("- `simx` is used here to screen workloads and validate reproducibility. The LMEM/cache optimizations in this project live in the RTL path, so feature-on deltas must be confirmed with `rtlsim` once a Verilator-based RTL environment is available.")

    (output_dir / "report.md").write_text("\n".join(lines) + "\n", encoding="utf-8")


def main():
    args = parse_args()

    if not BLACKBOX.exists():
        print(f"error: blackbox driver not found at {BLACKBOX}", file=sys.stderr)
        return 1

    variant_names = [name.strip() for name in args.variants.split(",") if name.strip()]
    if not variant_names:
        print("error: no variants selected", file=sys.stderr)
        return 1

    selected_apps = {name.strip() for name in args.apps.split(",") if name.strip()}
    workloads = QUICK_WORKLOADS if args.quick else OFFICIAL_WORKLOADS
    if selected_apps:
        workloads = [workload for workload in workloads if workload.app in selected_apps or workload.label in selected_apps]

    if not workloads:
        print("error: no workloads selected", file=sys.stderr)
        return 1

    if args.output_dir:
        output_dir = Path(args.output_dir)
    else:
        stamp = dt.datetime.now().strftime("%Y%m%d-%H%M%S")
        suffix = "quick" if args.quick else "official"
        output_dir = DEFAULT_OUTPUT_ROOT / f"{stamp}-{args.driver}-{suffix}"
    output_dir.mkdir(parents=True, exist_ok=True)
    logs_dir = output_dir / "logs"
    logs_dir.mkdir(parents=True, exist_ok=True)

    rows = []
    total_runs = sum(len(variant_names) for _ in workloads) * args.repeats
    current_run = 0

    for workload in workloads:
        variant_map = select_variants(workload.domain)
        for variant in variant_names:
            if variant not in variant_map:
                print(f"warning: skipping unsupported variant `{variant}` for domain `{workload.domain}`", file=sys.stderr)
                continue
            config_flags = variant_map[variant]
            for repeat_idx in range(args.repeats):
                current_run += 1
                print(
                    f"[{current_run}/{total_runs}] {workload.label} :: {variant} :: repeat {repeat_idx + 1}/{args.repeats}",
                    flush=True,
                )
                row = run_blackbox(args.driver, workload, variant, config_flags, repeat_idx, logs_dir)
                rows.append(row)

    summary_rows = summarize(rows)
    comparison_rows = build_comparison(summary_rows)

    write_csv(output_dir / "runs.csv", rows)
    write_csv(output_dir / "summary.csv", summary_rows)
    write_csv(output_dir / "comparison.csv", comparison_rows)
    render_report(output_dir, args, rows, summary_rows, comparison_rows)

    print(f"results written to {output_dir}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
