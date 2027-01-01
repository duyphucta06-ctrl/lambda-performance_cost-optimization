#!/bin/bash
set -eo pipefail

REGION="us-east-1"
EXPECTED_ACCOUNT="986113798155"
STACK_NAME="lambda-tuning-week3-thuan"
DASHBOARD_NAME="Lambda-Optimization-Dashboard"
ALARMS=(
  "Lambda-Java21-Errors-GE-1"
  "Lambda-Java21-Duration-P95-GT-2000ms"
)
SM_NAME="LambdaPowerTuning-Serverless"
BUCKET="lambda-opt-duyphuc-2026"
# 5 ham Lambda doc lap (ham thu 6 la lambda-iac-tuning-thuan se xoa cung CloudFormation stack)
# KHONG cham 5 ham he thong AWS Academy
FUNCS=(
  "lambda-opt-java-nosnap"
  "lambda-opt-java-snapstart"
  "lambda-smoke-test-thuan"
  "power-tuning-executor"
  "power-tuning-optimizer"
)

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
if [ "$ACCOUNT_ID" != "$EXPECTED_ACCOUNT" ]; then
  echo "ERROR: Sai tai khoan AWS! Dang o $ACCOUNT_ID, can $EXPECTED_ACCOUNT. Da huy."
  exit 1
fi

read -r -p "Chac chan DA QUAY XONG video va gui Phuc xac nhan? Go YES de xoa tai nguyen Account Thuan: " CONFIRM
if [ "$CONFIRM" != "YES" ]; then
  echo "Da huy thao tac don dep."
  exit 0
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="${SCRIPT_DIR}/../evidence/week4/cleanup-thuan.log"
mkdir -p "$(dirname "$LOG_FILE")"

{
  echo "============================================================"
  echo "WEEK 4 RESOURCE CLEANUP (ACCOUNT THUAN)"
  echo "Account ID : $ACCOUNT_ID | Region: $REGION"
  echo "UTC Time   : $(date -u)"
  echo "============================================================"

  echo -e "\n[1/6] Xoa CloudFormation stack $STACK_NAME..."
  if aws cloudformation describe-stacks --region "$REGION" --stack-name "$STACK_NAME" >/dev/null 2>&1; then
    aws cloudformation delete-stack --region "$REGION" --stack-name "$STACK_NAME"
    echo "  Dang cho stack xoa hoan tat..."
    aws cloudformation wait stack-delete-complete --region "$REGION" --stack-name "$STACK_NAME"
    echo "  Deleted Stack: $STACK_NAME"
  else
    echo "  Skip: Stack $STACK_NAME khong ton tai"
  fi

  echo -e "\n[2/6] Xoa CloudWatch Dashboard & 2 Alarms..."
  aws cloudwatch delete-dashboards --region "$REGION" --dashboard-names "$DASHBOARD_NAME" 2>/dev/null \
    && echo "  Deleted Dashboard: $DASHBOARD_NAME" \
    || echo "  Skip Dashboard: $DASHBOARD_NAME"
  aws cloudwatch delete-alarms --region "$REGION" --alarm-names "${ALARMS[@]}" 2>/dev/null \
    && echo "  Deleted Alarms: ${ALARMS[*]}" \
    || echo "  Skip Alarms"

  echo -e "\n[3/6] Xoa Step Functions State Machine..."
  SM_ARN="arn:aws:states:${REGION}:${ACCOUNT_ID}:stateMachine:${SM_NAME}"
  aws stepfunctions delete-state-machine --region "$REGION" --state-machine-arn "$SM_ARN" 2>/dev/null \
    && echo "  Deleted: $SM_NAME" \
    || echo "  Skip: $SM_NAME khong ton tai"

  echo -e "\n[4/6] Xoa 5 ham Lambda du an (giu nguyen 5 ham he thong AWS Academy)..."
  for FN in "${FUNCS[@]}"; do
    aws lambda delete-function --region "$REGION" --function-name "$FN" 2>/dev/null \
      && echo "  Deleted Lambda: $FN" \
      || echo "  Skip Lambda: $FN"
    aws logs delete-log-group --region "$REGION" --log-group-name "/aws/lambda/$FN" 2>/dev/null \
      && echo "  Deleted LogGroup: /aws/lambda/$FN" \
      || true
  done

  echo -e "\n[5/6] Xoa sach object (ke ca versions) va xoa S3 bucket $BUCKET..."
  if aws s3api head-bucket --bucket "$BUCKET" --region "$REGION" 2>/dev/null; then
    aws s3 rm "s3://${BUCKET}" --recursive --region "$REGION" || true
    aws s3api list-object-versions --bucket "$BUCKET" --region "$REGION" --output json 2>/dev/null | python3 -c '
import json, subprocess, sys
bucket, region = sys.argv[1], sys.argv[2]
raw = sys.stdin.read().strip()
if not raw:
    sys.exit(0)
data = json.loads(raw)
items = [{"Key": o["Key"], "VersionId": o["VersionId"]} for k in ("Versions", "DeleteMarkers") for o in data.get(k, [])]
for i in range(0, len(items), 1000):
    batch = json.dumps({"Objects": items[i:i+1000], "Quiet": True})
    subprocess.run(["aws", "s3api", "delete-objects", "--bucket", bucket, "--region", region, "--delete", batch], check=True)
if items:
    print(f"  Deleted {len(items)} object version(s)/delete marker(s).")
' "$BUCKET" "$REGION" || true
    aws s3api delete-bucket --bucket "$BUCKET" --region "$REGION" \
      && echo "  Deleted Bucket: $BUCKET"
  else
    echo "  Skip: Bucket $BUCKET khong ton tai"
  fi

  echo -e "\n[6/6] Xac minh hau don dep (Post-Cleanup Verification)..."
  echo "  Remaining CFN Stacks   : $(aws cloudformation list-stacks --region "$REGION" --stack-status-filter CREATE_COMPLETE UPDATE_COMPLETE DELETE_FAILED --query 'StackSummaries[*].StackName' --output text)"
  echo "  Remaining Dashboards   : $(aws cloudwatch list-dashboards --region "$REGION" --query 'DashboardEntries[*].DashboardName' --output text)"
  echo "  Remaining Alarms       : $(aws cloudwatch describe-alarms --region "$REGION" --query 'MetricAlarms[*].AlarmName' --output text)"
  echo "  Remaining StepFunctions: $(aws stepfunctions list-state-machines --region "$REGION" --query 'stateMachines[*].name' --output text)"
  echo "  Remaining Lambdas      : $(aws lambda list-functions --region "$REGION" --query 'Functions[*].FunctionName' --output text)"
  echo "  Remaining S3 Buckets   : $(aws s3 ls | awk '{print $3}' | tr '\n' ' ')"
  echo -e "\n[✓] CLEANUP COMPLETED 100%!"
} | tee "$LOG_FILE"
