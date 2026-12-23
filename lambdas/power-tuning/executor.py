import base64, json, re, time, boto3
PRICE_PER_GB_SEC = {"x86_64": 0.0000166667, "arm64": 0.0000133334}
PRICE_PER_REQ = 0.0000002
lam = boto3.client("lambda")
waiter = lam.get_waiter("function_updated_v2")

def parse_report(log_text):
    def get_f(pat):
        m = re.search(pat, log_text)
        return float(m.group(1)) if m else 0.0
    return {
        "duration_ms": get_f(r"Duration:\s*([\d.]+)\s*ms"),
        "billed_ms": get_f(r"Billed Duration:\s*(\d+)\s*ms"),
        "memory_mb": int(get_f(r"Memory Size:\s*(\d+)\s*MB")),
        "max_mem_mb": int(get_f(r"Max Memory Used:\s*(\d+)\s*MB")),
        "init_ms": get_f(r"Init Duration:\s*([\d.]+)\s*ms"),
        "restore_ms": get_f(r"Restore Duration:\s*([\d.]+)\s*ms"),
    }
def lambda_handler(event, context):
    fn = event["targetFunction"]
    arch = event.get("arch", "x86_64")
    mem = int(event["memoryMb"])
    num_runs = max(2, min(int(event.get("numRuns", 4)), 6))
    iterations = int(event.get("iterations", 200000))
    lam.update_function_configuration(
        FunctionName=fn,
        MemorySize=mem,
        Environment={"Variables": {"SFN_TUNING_NONCE": str(time.time())}},
    )
    waiter.wait(FunctionName=fn)
    runs = []
    payload = json.dumps({"iterations": iterations}).encode()
    for i in range(num_runs):
        resp = lam.invoke(FunctionName=fn, InvocationType="RequestResponse", LogType="Tail", Payload=payload)
        log_text = base64.b64decode(resp["LogResult"]).decode("utf-8", errors="replace")
        runs.append(parse_report(log_text))
    cold = runs[0]
    warms = runs[1:]
    warm_dur_avg = round(sum(r["duration_ms"] for r in warms) / len(warms), 2)
    warm_bil_avg = round(sum(r["billed_ms"] for r in warms) / len(warms), 2)
    unit_price = PRICE_PER_GB_SEC.get(arch, PRICE_PER_GB_SEC["x86_64"])
    warm_cost_1m = round((((mem / 1024.0) * (warm_bil_avg / 1000.0) * unit_price) + PRICE_PER_REQ) * 1_000_000, 4)
    cold_e2e_ms = round(cold["init_ms"] + cold["restore_ms"] + cold["duration_ms"], 2)
    return {
        "memory_mb": mem,
        "arch": arch,
        "cold_init_ms": round(cold["init_ms"], 2),
        "cold_restore_ms": round(cold["restore_ms"], 2),
        "cold_duration_ms": round(cold["duration_ms"], 2),
        "cold_end_to_end_ms": cold_e2e_ms,
        "warm_duration_avg_ms": warm_dur_avg,
        "warm_billed_avg_ms": warm_bil_avg,
        "max_mem_used_mb": max(r["max_mem_mb"] for r in runs),
        "warm_cost_per_1m_usd": warm_cost_1m,
    }