import datetime, boto3
lam = boto3.client("lambda")
waiter = lam.get_waiter("function_updated_v2")

def lambda_handler(event, context):
    fn = event["targetFunction"]
    arch = event.get("arch", "x86_64")
    restore_mem = int(event.get("restoreMemory", 512))
    results = event.get("results", [])
    # Khoi phuc RAM goc cua ham target sau khi tuning xong
    lam.update_function_configuration(FunctionName=fn, MemorySize=restore_mem)
    waiter.wait(FunctionName=fn)
    best_cost = min(results, key=lambda r: r["warm_cost_per_1m_usd"])
    best_speed = min(results, key=lambda r: r["warm_duration_avg_ms"])
    min_c, max_c = min(r["warm_cost_per_1m_usd"] for r in results), max(r["warm_cost_per_1m_usd"] for r in results)
    min_d, max_d = min(r["warm_duration_avg_ms"] for r in results), max(r["warm_duration_avg_ms"] for r in results)
    def balanced_score(r):
        nc = (r["warm_cost_per_1m_usd"] - min_c) / (max_c - min_c) if max_c > min_c else 0.0
        nd = (r["warm_duration_avg_ms"] - min_d) / (max_d - min_d) if max_d > min_d else 0.0
        return 0.5 * nc + 0.5 * nd
    best_balanced = min(results, key=balanced_score)
    return {
        "target_function": fn,
        "arch": arch,
        "timestamp_utc": datetime.datetime.utcnow().isoformat() + "Z",
        "restored_memory_mb": restore_mem,
        "recommendations": {
            "cost_optimized": {"memory_mb": best_cost["memory_mb"], "warm_duration_ms": best_cost["warm_duration_avg_ms"], "cost_per_1m_usd": best_cost["warm_cost_per_1m_usd"]},
            "speed_optimized": {"memory_mb": best_speed["memory_mb"], "warm_duration_ms": best_speed["warm_duration_avg_ms"], "cost_per_1m_usd": best_speed["warm_cost_per_1m_usd"]},
            "balanced": {"memory_mb": best_balanced["memory_mb"], "warm_duration_ms": best_balanced["warm_duration_avg_ms"], "cost_per_1m_usd": best_balanced["warm_cost_per_1m_usd"]},
        },
        "all_results": results,
    }