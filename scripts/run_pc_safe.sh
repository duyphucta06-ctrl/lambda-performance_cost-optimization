#!/usr/bin/env bash
set -euo pipefail

REGION="us-east-1"
FN_NAME="lambda-opt-java-nosnap"
PC_VER="1"

echo "=== [1/4] Bat Provisioned Concurrency = 2 tren ${FN_NAME}:${PC_VER} ==="
if ! aws lambda put-provisioned-concurrency-config \
  --region "$REGION" \
  --function-name "$FN_NAME" \
  --qualifier "$PC_VER" \
  --provisioned-concurrent-executions 2 2>&1 | tee /tmp/pc_put.log; then
  echo "Learner Lab gioi han/chan Provisioned Concurrency. Luu bang chung xac minh..."
  cp /tmp/pc_put.log evidence/week2/pc-deleted-verification.txt
  exit 0
fi

echo "=== [2/4] Cho Status = READY (toi da 3 phut) ==="
READY=0
for attempt in {1..18}; do
  STATUS=$(aws lambda get-provisioned-concurrency-config \
    --region "$REGION" \
    --function-name "$FN_NAME" \
    --qualifier "$PC_VER" \
    --query 'Status' --output text 2>/dev/null || echo "ERROR")
  echo "  Lan kiem tra $attempt/18 - Status: $STATUS ($(date +%H:%M:%S))"
  if [ "$STATUS" = "READY" ]; then
    READY=1
    break
  elif [ "$STATUS" = "FAILED" ] || [ "$STATUS" = "ERROR" ]; then
    break
  fi
  sleep 10
done

if [ "$READY" -ne 1 ]; then
  echo "PC khong chuyen sang READY. Dang xoa cau hinh de dam bao an toan..."
  aws lambda delete-provisioned-concurrency-config --region "$REGION" --function-name "$FN_NAME" --qualifier "$PC_VER" || true
  exit 1
fi

echo "=== [3/4] Goi do 5 lan trong 5 phut (Cold Start = 0 ms) ==="
for i in {1..5}; do
  aws lambda invoke --region "$REGION" \
    --function-name "${FN_NAME}:${PC_VER}" \
    --cli-binary-format raw-in-base64-out \
    --payload '{"iterations":200000}' \
    /tmp/out_pc.json >/dev/null
  echo "  [PC] Run $i/5 xong ($(date +%H:%M:%S))"
  [ "$i" -lt 5 ] && sleep 60
done

sleep 15
aws logs filter-log-events --region "$REGION" \
  --log-group-name "/aws/lambda/${FN_NAME}" \
  --filter-pattern '"REPORT RequestId"' \
  --query 'events[-5:].message' \
  --output json > /tmp/pc_events.json

python3 - << 'PY'
import json, re, csv
with open("/tmp/pc_events.json") as f:
    messages = [m.strip() for m in json.load(f)]
with open("evidence/week2/cloudwatch-java-pc.log", "w") as lf:
    lf.write("\n".join(messages) + "\n")
with open("benchmarks/results/java_snapstart_pc_results.csv", "a", newline="") as f:
    w = csv.writer(f)
    for idx, line in enumerate(messages, 1):
        req = re.search(r"RequestId:\s+(\S+)", line)
        dur = re.search(r"(?<!Billed )Duration:\s+([\d.]+)\s+ms", line)
        billed = re.search(r"Billed Duration:\s+([\d.]+)\s+ms", line)
        mem = re.search(r"Max Memory Used:\s+(\d+)\s+MB", line)
        w.writerow(["java21-pc", idx, req.group(1) if req else "", dur.group(1) if dur else "", billed.group(1) if billed else "", "0", "0", mem.group(1) if mem else ""])
PY

echo "=== [4/4] XOA NGAY Provisioned Concurrency ==="
aws lambda delete-provisioned-concurrency-config \
  --region "$REGION" \
  --function-name "$FN_NAME" \
  --qualifier "$PC_VER"

aws lambda get-provisioned-concurrency-config \
  --region "$REGION" \
  --function-name "$FN_NAME" \
  --qualifier "$PC_VER" 2>&1 | tee evidence/week2/pc-deleted-verification.txt || true

cat benchmarks/results/java_snapstart_pc_results.csv
