#!/bin/bash
set -e

REGION="us-east-1"
PROJECT_TAG="Lambda-Optimization"
OWNER_TAG="${1:-DuyPhuc}"
SM_NAME="LambdaPowerTuning-Serverless"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
LAB_ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/LabRole"

echo "=== Deploy Step Functions Power Tuning | Account: $ACCOUNT_ID | Owner: $OWNER_TAG | UTC: $(date -u) ==="

zip -j /tmp/pt-executor.zip  ../lambdas/power-tuning/executor.py  >/dev/null
zip -j /tmp/pt-optimizer.zip ../lambdas/power-tuning/optimizer.py >/dev/null

upsert_pt_fn() {
  local NAME=$1 HANDLER=$2 ZIP=$3 TIMEOUT=$4
  if aws lambda get-function --region "$REGION" --function-name "$NAME" >/dev/null 2>&1; then
    aws lambda update-function-code --region "$REGION" --function-name "$NAME" --zip-file "fileb://$ZIP" >/dev/null
    aws lambda wait function-updated-v2 --region "$REGION" --function-name "$NAME"
    aws lambda update-function-configuration --region "$REGION" --function-name "$NAME" --memory-size 256 --timeout "$TIMEOUT" >/dev/null
  else
    aws lambda create-function --region "$REGION" --function-name "$NAME" \
      --runtime python3.12 --role "$LAB_ROLE_ARN" --handler "$HANDLER" \
      --zip-file "fileb://$ZIP" --memory-size 256 --timeout "$TIMEOUT" \
      --tags "Project=${PROJECT_TAG},Owner=${OWNER_TAG}" >/dev/null
  fi
  aws lambda wait function-active-v2 --region "$REGION" --function-name "$NAME"
  aws lambda get-function --region "$REGION" --function-name "$NAME" --query 'Configuration.FunctionArn' --output text
}

EXECUTOR_ARN=$(upsert_pt_fn "power-tuning-executor"  "executor.lambda_handler"  "/tmp/pt-executor.zip"  120)
OPTIMIZER_ARN=$(upsert_pt_fn "power-tuning-optimizer" "optimizer.lambda_handler" "/tmp/pt-optimizer.zip" 60)
echo "[+] Executor ARN : $EXECUTOR_ARN"
echo "[+] Optimizer ARN: $OPTIMIZER_ARN"

sed -e "s|\${EXECUTOR_ARN}|${EXECUTOR_ARN}|g" \
    -e "s|\${OPTIMIZER_ARN}|${OPTIMIZER_ARN}|g" \
    ../stepfunctions/power_tuning_asl.json > /tmp/power_tuning_rendered.json

EXISTING_SM=$(aws stepfunctions list-state-machines --region "$REGION" \
  --query "stateMachines[?name=='${SM_NAME}'].stateMachineArn | [0]" --output text)

if [ -n "$EXISTING_SM" ] && [ "$EXISTING_SM" != "None" ]; then
  aws stepfunctions update-state-machine --region "$REGION" \
    --state-machine-arn "$EXISTING_SM" \
    --definition file:///tmp/power_tuning_rendered.json \
    --role-arn "$LAB_ROLE_ARN" >/dev/null
  SM_ARN="$EXISTING_SM"
else
  SM_ARN=$(aws stepfunctions create-state-machine --region "$REGION" \
    --name "$SM_NAME" \
    --definition file:///tmp/power_tuning_rendered.json \
    --role-arn "$LAB_ROLE_ARN" \
    --type STANDARD \
    --tags key=Project,value="$PROJECT_TAG" key=Owner,value="$OWNER_TAG" \
    --query 'stateMachineArn' --output text)
fi

echo "Step Functions State Machine san sang: $SM_ARN"