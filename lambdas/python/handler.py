import hashlib
import json

def lambda_handler(event, context):
    iterations = int(event.get("iterations", 200000))
    data = b"lambda-optimization-benchmark"
    for _ in range(iterations):
        data = hashlib.sha256(data).digest()
    return {"statusCode": 200, "body": json.dumps({"iterations": iterations, "hash": data.hex()[:16]})}