#!/bin/bash
set -e
REGION="us-east-1"
PROJECT_TAG="Lambda-Optimization"
OWNER_TAG="DuyPhuc"
VPC_NAME="${PROJECT_TAG}-VPC"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
LAB_ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/LabRole"
echo "=== Deploy Node.js & Nhom B (VPC + Heavy 10MB) | UTC: $(date -u) ==="
zip -j /tmp/lambda-node.zip ../lambdas/nodejs/index.mjs >/dev/null
zip -j /tmp/lambda-py.zip   ../lambdas/python/handler.py >/dev/null
rm -rf /tmp/heavy_pkg && mkdir -p /tmp/heavy_pkg
cp ../lambdas/python/handler.py /tmp/heavy_pkg/
dd if=/dev/urandom of=/tmp/heavy_pkg/dummy_payload.bin bs=1M count=10 status=none
(cd /tmp/heavy_pkg && zip -q -r /tmp/lambda-py-heavy.zip .)
VPC_ID=$(aws ec2 describe-vpcs --region "$REGION" --filters "Name=tag:Name,Values=$VPC_NAME" --query "Vpcs[0].VpcId" --output text)
if [ -z "$VPC_ID" ] || [ "$VPC_ID" = "None" ]; then
  echo "[!] Khong tim thay $VPC_NAME. Hay chay ./taovpc.sh truoc!"; exit 1
fi
SUBNETS=$(aws ec2 describe-subnets --region "$REGION" --filters "Name=vpc-id,Values=$VPC_ID" --query "Subnets[*].SubnetId" --output text | tr '\t' ',')
SG_ID=$(aws ec2 describe-security-groups --region "$REGION" --filters "Name=vpc-id,Values=$VPC_ID" "Name=group-name,Values=default" --query "SecurityGroups[0].GroupId" --output text)
echo "[*] VPC=$VPC_ID | Subnets=$SUBNETS | SG=$SG_ID"
upsert_fn() {
  local NAME=$1 RUNTIME=$2 HANDLER=$3 ZIP=$4 VPC_CFG=$5
  if aws lambda get-function --region "$REGION" --function-name "$NAME" >/dev/null 2>&1; then
    aws lambda update-function-code --region "$REGION" --function-name "$NAME" --zip-file "fileb://$ZIP" >/dev/null
    aws lambda wait function-updated-v2 --region "$REGION" --function-name "$NAME"
    [ -n "$VPC_CFG" ] && aws lambda update-function-configuration --region "$REGION" --function-name "$NAME" --vpc-config "$VPC_CFG" --memory-size 512 --timeout 30 >/dev/null
  else
    if [ -n "$VPC_CFG" ]; then
      aws lambda create-function --region "$REGION" --function-name "$NAME" --runtime "$RUNTIME" \
        --role "$LAB_ROLE_ARN" --handler "$HANDLER" --zip-file "fileb://$ZIP" \
        --memory-size 512 --timeout 30 --vpc-config "$VPC_CFG" \
        --tags "Project=${PROJECT_TAG},Owner=${OWNER_TAG}" >/dev/null
    else
      aws lambda create-function --region "$REGION" --function-name "$NAME" --runtime "$RUNTIME" \
        --role "$LAB_ROLE_ARN" --handler "$HANDLER" --zip-file "fileb://$ZIP" \
        --memory-size 512 --timeout 30 \
        --tags "Project=${PROJECT_TAG},Owner=${OWNER_TAG}" >/dev/null
    fi
  fi
  aws lambda wait function-active-v2 --region "$REGION" --function-name "$NAME"
  echo "San sang: $NAME"
}
upsert_fn "lambda-opt-node-x86" "nodejs20.x" "index.handler"         "/tmp/lambda-node.zip"     ""
upsert_fn "lambda-opt-py-heavy" "python3.12" "handler.lambda_handler" "/tmp/lambda-py-heavy.zip" ""
upsert_fn "lambda-opt-py-vpc"   "python3.12" "handler.lambda_handler" "/tmp/lambda-py.zip"       "SubnetIds=${SUBNETS},SecurityGroupIds=${SG_ID}"