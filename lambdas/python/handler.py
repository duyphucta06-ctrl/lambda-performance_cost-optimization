import hashlib, json, os, platform, time
IS_COLD_START = True
MAX_ITERATIONS = 2_000_000

def lambda_handler(event, context):
    global IS_COLD_START
    cold_start = IS_COLD_START
    IS_COLD_START = False
    raw_iter = event.get("iterations", 200000) if isinstance(event, dict) else 200000
    iterations = max(1, min(int(raw_iter), MAX_ITERATIONS))
    start = time.perf_counter()
    data = b"lambda-optimization-benchmark"
    for _ in range(iterations):
        data = hashlib.sha256(data).digest()
    compute_ms = round((time.perf_counter() - start) * 1000, 3)
    result = {
        "runtime": f"python-{platform.python_version()}",
        "arch": platform.machine(),
        "function_name": getattr(context, "function_name", "local"),
        "memory_mb": int(getattr(context, "memory_limit_in_mb", 0)),
        "request_id": getattr(context, "aws_request_id", "local"),
        "cold_start": cold_start,
        "iterations": iterations,
        "compute_ms": compute_ms,
        "hash_prefix": data.hex()[:16],
        "region": os.environ.get("AWS_REGION", "us-east-1"),
    }
    print(json.dumps(result))
    return {"statusCode": 200, "body": result}