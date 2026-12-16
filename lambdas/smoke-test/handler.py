import hashlib
import json
import os
import platform
import time

IS_COLD_START = True
INIT_TIMESTAMP = time.time()


def lambda_handler(event, context):
    global IS_COLD_START
    cold_start = IS_COLD_START
    IS_COLD_START = False

    iterations = int(event.get("iterations", 10000)) if isinstance(event, dict) else 10000
    start = time.perf_counter()
    data = b"lambda-optimization-benchmark"
    for _ in range(iterations):
        data = hashlib.sha256(data).digest()
    compute_ms = round((time.perf_counter() - start) * 1000, 3)

    result = {
        "status": "smoke-test-ok",
        "runtime": f"python-{platform.python_version()}",
        "function_name": getattr(context, "function_name", "local"),
        "memory_mb": int(getattr(context, "memory_limit_in_mb", 0)),
        "request_id": getattr(context, "aws_request_id", "local"),
        "cold_start": cold_start,
        "init_timestamp": INIT_TIMESTAMP,
        "iterations": iterations,
        "compute_ms": compute_ms,
        "hash_prefix": data.hex()[:16],
        "region": os.environ.get("AWS_REGION", "us-east-1"),
    }
    print(json.dumps(result))
    return {"statusCode": 200, "body": result}
