#!/bin/bash
set -eo pipefail

REGION="us-east-1"
EXPECTED_ACCOUNT="986113798155"
STACK_NAME="lambda-tuning-week3-thuan"
SM_NAME="LambdaPowerTuning-Serverless"
JAVA_SNAP_FN="lambda-opt-java-snapstart"
ALIAS_NAME="prod"
DASHBOARD_NAME="Lambda-Optimization-Dashboard"
ALARMS=(
  "Lambda-Java21-Errors-GE-1"
  "Lambda-Java21-Duration-P95-GT-2000ms"
)
BUCKET="lambda-opt-duyphuc-2026"
PROJECT_FUNCS=(
  "lambda-opt-java-nosnap"
  "lambda-opt-java-snapstart"
  "lambda-smoke-test-thuan"
  "power-tuning-executor"
  "power-tuning-optimizer"
  "lambda-iac-tuning-thuan"
)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="${SCRIPT_DIR}/../evidence/week4/integration-test-thuan.log"
mkdir -p "$(dirname "$LOG_FILE")"

run_checks() {
  local ACCOUNT_ID
  local PASS_CNT=0
  local FAIL_CNT=0

  pass() { echo "  PASS: $1"; PASS_CNT=$((PASS_CNT + 1)); }
  fail() { echo "  FAIL: $1"; FAIL_CNT=$((FAIL_CNT + 1)); }

  ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text 2>/dev/null || echo "UNKNOWN")

  echo "============================================================"
  echo "WEEK 4 END-TO-END INTEGRATION TEST (ACCOUNT THUAN)"
  echo "Account ID : $ACCOUNT_ID | Region: $REGION"
  echo "UTC Time   : $(date -u)"
  echo "============================================================"

  if [ "$ACCOUNT_ID" = "$EXPECTED_ACCOUNT" ]; then
    pass "Account ID dung: $ACCOUNT_ID"
  else
    fail "Sai tai khoan AWS! Dang o $ACCOUNT_ID (ky vong: $EXPECTED_ACCOUNT)"
  fi

  echo -e "\n[1/5] Kiem tra CloudFormation Stack & Step Functions..."
  if STACK_ST=$(aws cloudformation describe-stacks --region "$REGION" --stack-name "$STACK_NAME" \
      --query 'Stacks[0].StackStatus' --output text 2>&1); then
    if [ "$STACK_ST" = "CREATE_COMPLETE" ]; then
      pass "Stack $STACK_NAME = $STACK_ST"
    else
      fail "Stack $STACK_NAME = $STACK_ST (ky vong: CREATE_COMPLETE)"
    fi
  else
    fail "Khong tim thay stack $STACK_NAME: $STACK_ST"
  fi

  SM_ARN="arn:aws:states:${REGION}:${ACCOUNT_ID}:stateMachine:${SM_NAME}"
  if SM_ST=$(aws stepfunctions describe-state-machine --region "$REGION" --state-machine-arn "$SM_ARN" \
      --query 'status' --output text 2>&1); then
    if [ "$SM_ST" = "ACTIVE" ]; then
      pass "StateMachine $SM_NAME = $SM_ST"
    else
      fail "StateMachine $SM_NAME = $SM_ST (ky vong: ACTIVE)"
    fi
  else
    fail "Khong tim thay StateMachine $SM_NAME: $SM_ST"
  fi

  echo -e "\n[2/5] Kiem tra 6 ham Lambda du an (LabRole, Tags, PC=0)..."
  for FN in "${PROJECT_FUNCS[@]}"; do
    if ARN=$(aws lambda get-function --region "$REGION" --function-name "$FN" \
        --query 'Configuration.FunctionArn' --output text 2>&1); then
      ROLE=$(aws lambda get-function --region "$REGION" --function-name "$FN" \
        --query 'Configuration.Role' --output text)
      ROLE_NAME=$(basename "$ROLE")
      TAGS=$(aws lambda list-tags --region "$REGION" --resource "$ARN" \
        --query 'Tags' --output json | tr -d '\n ')
      PC=$(aws lambda list-provisioned-concurrency-configs --region "$REGION" \
        --function-name "$FN" --query 'length(ProvisionedConcurrencyConfigs)' --output text)

      if [ "$ROLE_NAME" = "LabRole" ] && [ "$PC" = "0" ] \
         && [[ "$TAGS" == *'"Project":"Lambda-Optimization"'* ]] \
         && [[ "$TAGS" == *'"Owner":"PhamNhuThuan"'* ]]; then
        pass "$FN | Role=$ROLE_NAME | PC=$PC | Tags=$TAGS"
      else
        fail "$FN | Role=$ROLE_NAME | PC=$PC | Tags=$TAGS"
      fi
    else
      fail "Khong lay duoc thong tin ham $FN: $ARN"
    fi
  done

  echo -e "\n[3/5] Kiem tra Java 21 SnapStart ($JAVA_SNAP_FN | Alias: $ALIAS_NAME)..."
  if ALIAS_VER=$(aws lambda get-alias --region "$REGION" \
      --function-name "$JAVA_SNAP_FN" --name "$ALIAS_NAME" \
      --query 'FunctionVersion' --output text 2>&1); then
    pass "Alias '$ALIAS_NAME' tro toi version: $ALIAS_VER"
  else
    fail "Khong tim thay Alias '$ALIAS_NAME' tren $JAVA_SNAP_FN: $ALIAS_VER"
  fi

  if CFG=$(aws lambda get-function-configuration --region "$REGION" \
      --function-name "$JAVA_SNAP_FN" --qualifier "$ALIAS_NAME" \
      --query '[Runtime,MemorySize,SnapStart.ApplyOn,SnapStart.OptimizationStatus,State]' \
      --output text 2>&1); then
    read -r RUNTIME MEM SNAP_APPLY SNAP_OPT FN_STATE <<< "$CFG"
    if [ "$RUNTIME" = "java21" ] && [ "$SNAP_APPLY" = "PublishedVersions" ] \
       && [ "$SNAP_OPT" = "On" ] && [ "$FN_STATE" = "Active" ]; then
      pass "Runtime=$RUNTIME | Memory=${MEM}MB | ApplyOn=$SNAP_APPLY | OptimizationStatus=$SNAP_OPT | State=$FN_STATE"
    else
      fail "Cau hinh khong khop: Runtime=$RUNTIME | Memory=${MEM}MB | ApplyOn=$SNAP_APPLY | OptimizationStatus=$SNAP_OPT | State=$FN_STATE"
    fi
  else
    fail "Khong doc duoc cau hinh ${JAVA_SNAP_FN}:${ALIAS_NAME}: $CFG"
  fi

  echo -e "\n[4/5] Kiem tra CloudWatch Dashboard & 2 Alarms (OK)..."
  if DASH_BODY=$(aws cloudwatch get-dashboard --region "$REGION" \
      --dashboard-name "$DASHBOARD_NAME" --query 'DashboardBody' --output text 2>&1); then
    WIDGET_CNT=$(printf '%s' "$DASH_BODY" | python3 -c 'import sys,json; print(len(json.load(sys.stdin).get("widgets", [])))' 2>/dev/null || echo "N/A")
    if [ "$WIDGET_CNT" = "4" ]; then
      pass "Dashboard $DASHBOARD_NAME | Widgets=$WIDGET_CNT"
    else
      fail "Dashboard $DASHBOARD_NAME | Widgets=$WIDGET_CNT (ky vong: 4)"
    fi
  else
    fail "Khong tim thay Dashboard $DASHBOARD_NAME: $DASH_BODY"
  fi

  for ALARM in "${ALARMS[@]}"; do
    STATE=$(aws cloudwatch describe-alarms --region "$REGION" --alarm-names "$ALARM" \
      --query 'MetricAlarms[0].StateValue' --output text 2>/dev/null || echo "ERROR")
    if [ "$STATE" = "OK" ]; then
      pass "Alarm $ALARM = $STATE"
    else
      fail "Alarm $ALARM = $STATE (ky vong: OK)"
    fi
  done
  echo "  (Danh sach tat ca Alarms hien co trong $REGION):"
  aws cloudwatch describe-alarms --region "$REGION" \
    --query 'MetricAlarms[*].[AlarmName,StateValue]' --output table || true

  echo -e "\n[5/5] Kiem tra S3 Block Public Access cap bucket ($BUCKET)..."
  if BPA_NORM=$(aws s3api get-public-access-block --region "$REGION" --bucket "$BUCKET" \
      --query '[PublicAccessBlockConfiguration.BlockPublicAcls,PublicAccessBlockConfiguration.IgnorePublicAcls,PublicAccessBlockConfiguration.BlockPublicPolicy,PublicAccessBlockConfiguration.RestrictPublicBuckets]' \
      --output text 2>&1 | tr '[:upper:]' '[:lower:]' | xargs); then
    if [ "$BPA_NORM" = "true true true true" ]; then
      pass "Bucket $BUCKET bat du 4 co BPA = true"
    else
      fail "Bucket $BUCKET chua bat du 4 co ($BPA_NORM)"
    fi
  else
    fail "Khong doc duoc BPA cua bucket $BUCKET: $BPA_NORM"
  fi

  echo -e "\n============================================================"
  echo "TONG KET: PASS=$PASS_CNT | FAIL=$FAIL_CNT"
  if [ "$FAIL_CNT" -eq 0 ]; then
    echo "[✓] INTEGRATION TEST PASSED 100%!"
    echo "============================================================"
    return 0
  else
    echo "[!] INTEGRATION TEST CO MUC FAIL - KIEM TRA LAI LOG O TREN"
    echo "============================================================"
    return 1
  fi
}

run_checks 2>&1 | tee "$LOG_FILE"
