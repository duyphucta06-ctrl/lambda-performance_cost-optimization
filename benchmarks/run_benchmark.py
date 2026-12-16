import base64, csv, datetime, json, os, re, time, boto3

REGION = "us-east-1"
S3_BUCKET = "lambda-opt-duyphuc-2026"
ITERATIONS = 200000
PRICE_PER_GB_SEC = {"x86_64": 0.0000166667, "arm64": 0.0000133334}
PRICE_PER_REQ = 0.0000002
lam = boto3.client("lambda", region_name=REGION)
s3 = boto3.client("s3", region_name=REGION)
waiter = lam.get_waiter("function_updated_v2")
os.makedirs("results", exist_ok=True)
CSV_PATH = "results/week2_benchmark_results.csv"
LOG_PATH = "results/week2_cloudwatch_reports.log"

def parse_report(log_text):
    m_dur = re.search(r"Duration:\s*([\d.]+)\s*ms", log_text)
    m_bil = re.search(r"Billed Duration:\s*(\d+)\s*ms", log_text)
    m_mem = re.search(r"Memory Size:\s*(\d+)\s*MB", log_text)
    m_max = re.search(r"Max Memory Used:\s*(\d+)\s*MB", log_text)
    m_ini = re.search(r"Init Duration:\s*([\d.]+)\s*ms", log_text)
    rep = next((l for l in log_text.splitlines() if l.startswith("REPORT")), "")
    return {
        "duration_ms": float(m_dur.group(1)) if m_dur else 0.0,
        "billed_ms": int(m_bil.group(1)) if m_bil else 0,
        "memory_mb": int(m_mem.group(1)) if m_mem else 0,
        "max_mem_mb": int(m_max.group(1)) if m_max else 0,
        "init_ms": float(m_ini.group(1)) if m_ini else 0.0,
        "report_line": rep,
    }
def force_config(fn, mem_mb):
    lam.update_function_configuration(
        FunctionName=fn, MemorySize=mem_mb,
        Environment={"Variables": {"BENCH_NONCE": str(time.time())}},
    )
    waiter.wait(FunctionName=fn)
def invoke_once(fn, arch, group, label, run_type, raw_log_fh):
    resp = lam.invoke(
        FunctionName=fn, InvocationType="RequestResponse", LogType="Tail",
        Payload=json.dumps({"iterations": ITERATIONS}).encode(),
    )
    log_text = base64.b64decode(resp["LogResult"]).decode("utf-8", errors="replace")
    r = parse_report(log_text)
    ts = datetime.datetime.utcnow().isoformat() + "Z"
    raw_log_fh.write(f"[{ts}] {group} | {fn} ({label}, {run_type})\n{r['report_line']}\n")
    cost_1m = (((r["memory_mb"] / 1024.0) * (r["billed_ms"] / 1000.0) * PRICE_PER_GB_SEC[arch]) + PRICE_PER_REQ) * 1_000_000
    return {
        "timestamp_utc": ts, "group": group, "function": fn, "arch": arch,
        "scenario": label, "invoke_type": run_type,
        "memory_mb": r["memory_mb"], "max_mem_used_mb": r["max_mem_mb"],
        "init_ms": r["init_ms"], "duration_ms": r["duration_ms"], "billed_ms": r["billed_ms"],
        "est_cost_per_1m_usd": round(cost_1m, 4),
    }
rows = []
with open(LOG_PATH, "w", encoding="utf-8") as log_fh:
    print("=== [NHOM A] Memory Tuning (Python x86/arm64 & Node.js) ===")
    for fn, arch, mems in [
        ("lambda-opt-py-x86",   "x86_64", [128, 256, 512, 1024, 1769, 2048]),
        ("lambda-opt-py-arm64", "arm64",  [128, 256, 512, 1024, 1769, 2048]),
        ("lambda-opt-node-x86", "x86_64", [128, 256, 512, 1024, 1769]),
    ]:
        for mem in mems:
            force_config(fn, mem)
            for rtype in ["COLD", "WARM", "WARM", "WARM"]:
                row = invoke_once(fn, arch, "GroupA-MemoryTuning", f"{mem}MB", rtype, log_fh)
                rows.append(row)
                print(f"  {fn:20s} | {mem:4d}MB | {rtype:4s} | Init={row['init_ms']:6.1f}ms | Dur={row['duration_ms']:7.1f}ms | Cost/1M=${row['est_cost_per_1m_usd']:.3f}")
    print("\n=== [NHOM B] Cold Start Comparison (512MB) ===")
    for fn, label in [
        ("lambda-opt-py-x86",   "Non-VPC-Minimal"),
        ("lambda-opt-py-heavy", "Non-VPC-Heavy10MB"),
        ("lambda-opt-py-vpc",   "VPC-Attached"),
    ]:
        for t in range(1, 4):
            force_config(fn, 512)
            rc = invoke_once(fn, "x86_64", "GroupB-ColdStart", f"{label}-T{t}", "COLD", log_fh)
            rw = invoke_once(fn, "x86_64", "GroupB-ColdStart", f"{label}-T{t}", "WARM", log_fh)
            rows.extend([rc, rw])
            print(f"  {fn:20s} | {label:18s} | T{t} | ColdInit={rc['init_ms']:6.1f}ms | ColdDur={rc['duration_ms']:6.1f}ms | WarmDur={rw['duration_ms']:6.1f}ms")
with open(CSV_PATH, "w", newline="", encoding="utf-8") as f:
    w = csv.DictWriter(f, fieldnames=rows[0].keys())
    w.writeheader()
    w.writerows(rows)
try:
    s3.upload_file(CSV_PATH, S3_BUCKET, "results/week2_benchmark_results.csv")
    s3.upload_file(LOG_PATH, S3_BUCKET, "results/week2_cloudwatch_reports.log")
    print(f"\n Da luu & upload len s3://{S3_BUCKET}/results/")
except Exception as e:
    print(f"\n[!] Da luu file local (bo qua upload S3 neu bucket o account khac: {e})")