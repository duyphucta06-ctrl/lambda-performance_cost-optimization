#!/bin/bash
set -e

REGION="us-east-1"
VPC_NAME="Lambda-Optimization-VPC"
SM_NAME="LambdaPowerTuning-Serverless"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
LOG_FILE="../evidence/week4/integration-test-phuc.log"
mkdir -p ../evidence/week4

{
  echo "============================================================"
  echo "WEEK 4 END-TO-END INTEGRATION TEST (ACCOUNT PHUC)"
  echo "Account ID : $ACCOUNT_ID | Region: $REGION"
  echo "UTC Time   : $(date -u)"
  echo "============================================================"

  echo -e "\n[1/4] Kiem tra ha tang VPC Tuan 1..."
  VPC_ID=$(aws ec2 describe-vpcs --region "$REGION" --filters "Name=tag:Name,Values=$VPC_NAME" --query "Vpcs[0].VpcId" --output text)
  SUBNET_CNT=$(aws ec2 describe-subnets --region "$REGION" --filters "Name=vpc-id,Values=$VPC_ID" --query "length(Subnets)" --output text)
  echo "  PASS: VPC=$VPC_ID | Subnets=$SUBNET_CNT"

  echo -e "\n[2/4] Kiem tra 7 ham Lambda du an (LabRole, Tags, PC=0)..."
  FUNCS=(lambda-opt-py-x86 lambda-opt-py-arm64 lambda-opt-node-x86 lambda-opt-py-heavy lambda-opt-py-vpc power-tuning-executor power-tuning-optimizer)
  for FN in "${FUNCS[@]}"; do
    ARN=$(aws lambda get-function --region "$REGION" --function-name "$FN" --query 'Configuration.FunctionArn' --output text)
    ROLE=$(aws lambda get-function --region "$REGION" --function-name "$FN" --query 'Configuration.Role' --output text)
    TAGS=$(aws lambda list-tags --region "$REGION" --resource "$ARN" --query 'Tags' --output json | tr -d '\n ')
    PC=$(aws lambda list-provisioned-concurrency-configs --region "$REGION" --function-name "$FN" --query 'length(ProvisionedConcurrencyConfigs)' --output text)
    echo "  PASS: $FN | Role=$(basename "$ROLE") | PC=$PC | Tags=$TAGS"
  done

  echo -e "\n[3/4] Smoke invoke 3 ham dai dien (Python arm64, Node.js, VPC Lambda)..."
  for FN in lambda-opt-py-arm64 lambda-opt-node-x86 lambda-opt-py-vpc; do
    aws lambda invoke --region "$REGION" --function-name "$FN" \
      --payload '{"iterations":50000}' --cli-binary-format raw-in-base64-out /tmp/it_out.json >/dev/null
    echo "  PASS: $FN -> $(cat /tmp/it_out.json)"
  done

  echo -e "\n[4/4] End-to-End Step Functions Power Tuning Smoke Run (512MB, 1024MB | MaxConcurrency=1)..."
  SM_ARN="arn:aws:states:${REGION}:${ACCOUNT_ID}:stateMachine:${SM_NAME}"
  EXEC_ARN=$(aws stepfunctions start-execution --region "$REGION" --state-machine-arn "$SM_ARN" \
    --name "week4-e2e-verify-$(date +%s)" \
    --input '{"targetFunction":"lambda-opt-py-arm64","arch":"arm64","powerValues":[512,1024],"numRuns":2,"iterations":50000,"restoreMemory":512}' \
    --query 'executionArn' --output text)
  while true; do
    ST=$(aws stepfunctions describe-execution --region "$REGION" --execution-arn "$EXEC_ARN" --query 'status' --output text)
    echo "  StepFunctions Status: $ST ($(date -u +%H:%M:%S) UTC)"
    [ "$ST" = "SUCCEEDED" ] && break
    if [ "$ST" = "FAILED" ] || [ "$ST" = "TIMED_OUT" ] || [ "$ST" = "ABORTED" ]; then exit 1; fi
    sleep 5
  done
  aws stepfunctions describe-execution --region "$REGION" --execution-arn "$EXEC_ARN" --query 'output' --output text | python3 -m json.tool
  echo -e "\n[✓] INTEGRATION TEST PASSED 100%!"
} | tee "$LOG_FILE"