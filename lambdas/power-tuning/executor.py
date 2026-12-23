import base64, json, re, time, boto3

lam = boto3.client("lambda")
waiter = lam.get_waiter("function_updated_v2")

def lambda_handler(event, context):
    fn = event["targetFunction"]
    mem = int(event["memoryMb"])
    lam.update_function_configuration(FunctionName=fn, MemorySize=mem)
    waiter.wait(FunctionName=fn)
    resp = lam.invoke(FunctionName=fn, LogType="Tail", Payload=json.dumps({"iterations": 200000}).encode())
    log = base64.b64decode(resp["LogResult"]).decode("utf-8", errors="replace")
    m = re.search(r"Duration:\s*([\d.]+)\s*ms", log)
    return {"memory_mb": mem, "duration_ms": float(m.group(1)) if m else 0.0}