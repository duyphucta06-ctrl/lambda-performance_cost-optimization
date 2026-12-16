#!/usr/bin/env bash
set -euo pipefail

REGION="us-east-1"
FN_NOSNAP="lambda-opt-java-nosnap"
FN_SNAP="lambda-opt-java-snapstart"
RAW_NOSNAP="evidence/week2/cloudwatch-java-nosnap.log"
RAW_SNAP="evidence/week2/cloudwatch-java-snapstart.log"
CSV_OUT="benchmarks/results/java_snapstart_pc_results.csv"

echo "variant,run,request_id,duration_ms,billed_duration_ms,init_duration_ms,restore_duration_ms,max_memory_mb" > "$CSV_OUT"

echo "=== [1/3] Do 5 Cold Starts: ${FN_NOSNAP} (SnapStart OFF) ==="
for i in {1..5}; do
  aws lambda update-function-configuration --region "$REGION" \
    --function-name "$FN_NOSNAP" \
    --environment "Variables={COLD_RUN=$i}" >/dev/null
  aws lambda wait function-updated-v2 --region "$REGION" --function-name "$FN_NOSNAP"

  aws lambda invoke --region "$REGION" \
    --function-name "$FN_NOSNAP" \
    --cli-binary-format raw-in-base64-out \
    --payload '{"iterations":200000}' \
    /tmp/out_nosnap.json >/dev/null
  echo "  [nosnap] Run $i/5 xong"
done

echo "=== [2/3] Do 5 Cold Starts: ${FN_SNAP}:prod (SnapStart ON) ==="
for i in {1..5}; do
  aws lambda update-function-configuration --region "$REGION" \
    --function-name "$FN_SNAP" \
    --environment "Variables={SNAP_RUN=$i}" >/dev/null
  aws lambda wait function-updated-v2 --region "$REGION" --function-name "$FN_SNAP"

  VER=$(aws lambda publish-version --region "$REGION" --function-name "$FN_SNAP" --description "Bench run $i" --query 'Version' --output text)
  aws lambda wait function-active-v2 --region "$REGION" --function-name "$FN_SNAP" --qualifier "$VER"
  aws lambda update-alias --region "$REGION" --function-name "$FN_SNAP" --name prod --function-version "$VER" >/dev/null

  aws lambda invoke --region "$REGION" \
    --function-name "${FN_SNAP}:prod" \
    --cli-binary-format raw-in-base64-out \
    --payload '{"iterations":200000}' \
    /tmp/out_snap.json >/dev/null
  echo "  [snapstart:prod v${VER}] Run $i/5 xong"
done

echo "=== [3/3] Doi 20s dong bo CloudWatch Logs & trich xuat so lieu ==="
sleep 20

aws logs filter-log-events --region "$REGION" \
  --log-group-name "/aws/lambda/${FN_NOSNAP}" \
  --filter-pattern "Init Duration" \
  --query 'events[-5:].message' --output json > /tmp/nosnap_events.json

aws logs filter-log-events --region "$REGION" \
  --log-group-name "/aws/lambda/${FN_SNAP}" \
  --filter-pattern "\"REPORT RequestId\" \"Restore Duration\"" \
  --query 'events[-5:].message' --output json > /tmp/snap_events.json

python3 - << 'PY'
import json, re, csv

def save_and_parse(json_path, log_path, variant, writer):
    with open(json_path) as f:
        messages = [m.strip() for m in json.load(f)]
    with open(log_path, "w") as lf:
        lf.write("\n".join(messages) + "\n")
    for idx, line in enumerate(messages, 1):
        req = re.search(r"RequestId:\s+(\S+)", line)
        dur = re.search(r"(?<!Billed )Duration:\s+([\d.]+)\s+ms", line)
        billed = re.search(r"Billed Duration:\s+([\d.]+)\s+ms", line)
        init = re.search(r"Init Duration:\s+([\d.]+)\s+ms", line)
        restore = re.search(r"Restore Duration:\s+([\d.]+)\s+ms", line)
        mem = re.search(r"Max Memory Used:\s+(\d+)\s+MB", line)
        writer.writerow([
            variant,
            idx,
            req.group(1) if req else "",
            dur.group(1) if dur else "",
            billed.group(1) if billed else "",
            init.group(1) if init else "0",
            restore.group(1) if restore else "0",
            mem.group(1) if mem else "",
        ])

with open("benchmarks/results/java_snapstart_pc_results.csv", "a", newline="") as f:
    w = csv.writer(f)
    save_and_parse("/tmp/nosnap_events.json", "evidence/week2/cloudwatch-java-nosnap.log", "java21-nosnap", w)
    save_and_parse("/tmp/snap_events.json", "evidence/week2/cloudwatch-java-snapstart.log", "java21-snapstart", w)
PY

cat "$CSV_OUT"
