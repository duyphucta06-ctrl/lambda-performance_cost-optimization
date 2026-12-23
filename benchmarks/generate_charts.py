import csv
import json
import os
import matplotlib.pyplot as plt
import numpy as np

RESULTS_DIR = "benchmarks/results"
OUT_DIR = "docs/charts"
os.makedirs(OUT_DIR, exist_ok=True)

plt.rcParams["figure.dpi"] = 150
plt.rcParams["axes.grid"] = True
plt.rcParams["grid.alpha"] = 0.3

def load_sfn(filename):
    path = os.path.join(RESULTS_DIR, filename)
    if not os.path.exists(path):
        return None
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)

sfn_files = [
    ("Python 3.12 (x86_64)", "sfn_py_x86.json",   "#1f77b4", "o"),
    ("Python 3.12 (arm64)",  "sfn_py_arm64.json", "#2ca02c", "s"),
    ("Node.js 20.x (x86_64)","sfn_node_x86.json", "#ff7f0e", "^"),
    ("Java 21 (x86_64)",     "sfn_java21.json",   "#d62728", "D"),
]

loaded = []
for label, fname, color, marker in sfn_files:
    data = load_sfn(fname)
    if data and data.get("all_results"):
        loaded.append((label, data, color, marker))

# ==========================================================
# CHART 1: Memory Tuning — Latency vs Cost across Runtimes
# ==========================================================
fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(13, 5.2))
for label, data, color, marker in loaded:
    rows = sorted(data["all_results"], key=lambda r: r["memory_mb"])
    mems = [r["memory_mb"] for r in rows]
    durs = [r["warm_duration_avg_ms"] for r in rows]
    costs = [r["warm_cost_per_1m_usd"] for r in rows]
    ax1.plot(mems, durs, marker=marker, linewidth=2, color=color, label=label)
    ax2.plot(mems, costs, marker=marker, linewidth=2, color=color, label=label)

ax1.set_title("Warm Execution Duration vs. Memory (Log Scale)", fontweight="bold")
ax1.set_xlabel("Memory (MB)")
ax1.set_ylabel("Warm Duration Avg (ms)")
ax1.set_yscale("log")
ax1.set_xticks([128, 256, 512, 1024, 1769, 2048])
ax1.tick_params(axis="x", rotation=30)
ax1.legend()

ax2.set_title("Estimated Compute Cost per 1M Warm Invocations", fontweight="bold")
ax2.set_xlabel("Memory (MB)")
ax2.set_ylabel("Cost per 1M Invocations (USD)")
ax2.set_xticks([128, 256, 512, 1024, 1769, 2048])
ax2.tick_params(axis="x", rotation=30)
ax2.legend()

fig.suptitle("AWS Step Functions Power Tuning: Latency vs. Cost (SHA-256 200k iterations)", fontsize=13, fontweight="bold")
plt.tight_layout()
plt.savefig(os.path.join(OUT_DIR, "chart1_memory_tuning_latency_vs_cost.png"), dpi=300)
plt.close()

# ==========================================================
# CHART 2: 3-Runtime Comparison at 512 MB (Duration & Cost)
# ==========================================================
rt_labels, rt_durs, rt_costs = [], [], []
for label, data, _, _ in loaded:
    r512 = next((r for r in data["all_results"] if r["memory_mb"] == 512), None)
    if r512:
        rt_labels.append(label)
        rt_durs.append(r512["warm_duration_avg_ms"])
        rt_costs.append(r512["warm_cost_per_1m_usd"])

# Neu chua co sfn_java21.json, lay du lieu Java 21 (512MB) tu CSV Nhom C
if not any("Java" in l for l in rt_labels):
    java_csv = os.path.join(RESULTS_DIR, "java_snapstart_pc_results.csv")
    if os.path.exists(java_csv):
        with open(java_csv, encoding="utf-8") as f:
            jrows = [r for r in csv.DictReader(f) if "nosnap" in r.get("variant", r.get("function", "")).lower()]
        if jrows:
            dur_key = next(k for k in jrows[0].keys() if "duration" in k.lower() and "billed" not in k.lower() and "init" not in k.lower() and "restore" not in k.lower())
            j_dur = sum(float(r[dur_key]) for r in jrows) / len(jrows)
            j_cost = ((0.5 * (j_dur / 1000.0) * 0.0000166667) + 0.0000002) * 1_000_000
            rt_labels.append("Java 21 (512MB No-Snap)")
            rt_durs.append(round(j_dur, 2))
            rt_costs.append(round(j_cost, 2))

fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(12.5, 4.8))
colors = ["#1f77b4", "#2ca02c", "#ff7f0e", "#d62728"][:len(rt_labels)]
b1 = ax1.bar(rt_labels, rt_durs, color=colors, width=0.55)
ax1.set_title("Execution Duration at 512 MB (Lower is Faster)", fontweight="bold")
ax1.set_ylabel("Duration (ms)")
ax1.tick_params(axis="x", rotation=15)
for bar in b1:
    ax1.text(bar.get_x() + bar.get_width()/2, bar.get_height() + 25, f"{bar.get_height():.1f} ms", ha="center", fontsize=9, fontweight="bold")

b2 = ax2.bar(rt_labels, rt_costs, color=colors, width=0.55)
ax2.set_title("Compute Cost per 1M Invocations at 512 MB (Lower is Cheaper)", fontweight="bold")
ax2.set_ylabel("Cost / 1M Invocations (USD)")
ax2.tick_params(axis="x", rotation=15)
for bar in b2:
    ax2.text(bar.get_x() + bar.get_width()/2, bar.get_height() + 0.25, f"${bar.get_height():.2f}", ha="center", fontsize=9, fontweight="bold")

fig.suptitle("3-Runtime Performance & Cost Comparison at 512 MB (us-east-1)", fontsize=13, fontweight="bold")
plt.tight_layout()
plt.savefig(os.path.join(OUT_DIR, "chart2_runtime_comparison_512mb.png"), dpi=300)
plt.close()

# ==========================================================
# CHART 3: Group B Cold Starts & Group C Java 21 SnapStart
# ==========================================================
fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(13, 5.0))

# Trai: Group B (tu week2_benchmark_results.csv)
w2_csv = os.path.join(RESULTS_DIR, "week2_benchmark_results.csv")
gb_labels = ["Non-VPC Minimal", "Heavy Pkg (10MB)", "VPC-Attached"]
gb_keys = ["Non-VPC-Minimal", "Non-VPC-Heavy10MB", "VPC-Attached"]
gb_init, gb_dur = [], []
if os.path.exists(w2_csv):
    with open(w2_csv, encoding="utf-8") as f:
        w2_rows = list(csv.DictReader(f))
    for k in gb_keys:
        c_rows = [r for r in w2_rows if r["group"] == "GroupB-ColdStart" and k in r["scenario"] and r["invoke_type"] == "COLD"]
        gb_init.append(sum(float(r["init_ms"]) for r in c_rows) / len(c_rows))
        gb_dur.append(sum(float(r["duration_ms"]) for r in c_rows) / len(c_rows))
    x = np.arange(len(gb_labels))
    ax1.bar(x, gb_init, label="Init Duration (ms)", color="#ff9896", width=0.5)
    ax1.bar(x, gb_dur, bottom=gb_init, label="Execution Duration (ms)", color="#1f77b4", width=0.5)
    for i in range(len(gb_labels)):
        tot = gb_init[i] + gb_dur[i]
        ax1.text(i, tot + 10, f"E2E: {tot:.1f} ms\n(Init: {gb_init[i]:.1f})", ha="center", fontsize=8.5, fontweight="bold")
    ax1.set_xticks(x)
    ax1.set_xticklabels(gb_labels)
    ax1.set_ylim(0, max(i+d for i, d in zip(gb_init, gb_dur)) * 1.2)
    ax1.set_ylabel("Time (ms)")
    ax1.set_title("Group B: Python 512MB Cold Start (Non-VPC vs Heavy vs VPC)", fontweight="bold")
    ax1.legend()

# Phai: Group C Java 21 SnapStart (Billed vs End-to-End chinh xac theo gop y GVHD)
cats = ["Java 21 No-SnapStart\n(SnapStart OFF)", "Java 21 SnapStart\n(SnapStart ON)"]
e2e_vals = [1307.26, 1599.06]
billed_vals = [1307.80, 1047.80]
x2 = np.arange(len(cats))
w = 0.34
r1 = ax2.bar(x2 - w/2, e2e_vals, w, label="End-to-End Cold Start (Init/Restore + Dur)", color="#d62728")
r2 = ax2.bar(x2 + w/2, billed_vals, w, label="Billed Duration (Cost Basis)", color="#2ca02c")
for bar in r1:
    ax2.text(bar.get_x() + bar.get_width()/2, bar.get_height() + 20, f"{bar.get_height():.1f} ms", ha="center", fontsize=9, fontweight="bold")
for bar in r2:
    ax2.text(bar.get_x() + bar.get_width()/2, bar.get_height() + 20, f"{bar.get_height():.1f} ms", ha="center", fontsize=9, fontweight="bold")
ax2.set_xticks(x2)
ax2.set_xticklabels(cats)
ax2.set_ylim(0, 2200)
ax2.set_ylabel("Time (ms)")
ax2.set_title("Group C: Java 21 SnapStart — E2E (+22.3%) vs. Billed (-19.9%)", fontsize=11, fontweight="bold")
ax2.legend()

fig.suptitle("Cold Start & SnapStart Deep-Dive Analysis (512 MB, us-east-1)", fontsize=13, fontweight="bold")
plt.tight_layout()
plt.savefig(os.path.join(OUT_DIR, "chart3_coldstart_and_snapstart.png"), dpi=300)
plt.close()

print("Generated 3 charts in docs/charts/ successfully!")