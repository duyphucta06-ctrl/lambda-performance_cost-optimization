#!/bin/bash
set -e

REGION="us-east-1"
PROJECT_TAG="Lambda-Optimization"
OWNER_TAG="DuyPhuc"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
LAB_ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/LabRole"
ZIP_FILE="/tmp/lambda-py.zip"
echo "=== Deploy Lambda Python | Account: $ACCOUNT_ID | Region: $REGION | UTC: $(date -u) ==="
zip -j "$ZIP_FILE" ../lambdas/python/handler.py >/dev/null
deploy_fn() {
  local FN_NAME=$1 ARCH=$2 MEM=$3
  if aws lambda get-function --region "$REGION" --function-name "$FN_NAME" >/dev/null 2>&1; then
    aws lambda update-function-code --region "$REGION" --function-name "$FN_NAME" --zip-file "fileb://$ZIP_FILE" --architectures "$ARCH" >/dev/null
    aws lambda wait function-updated-v2 --region "$REGION" --function-name "$FN_NAME"
    aws lambda update-function-configuration --region "$REGION" --function-name "$FN_NAME" --memory-size "$MEM" --timeout 30 >/dev/null
  else
    aws lambda create-function --region "$REGION" --function-name "$FN_NAME" \
      --runtime python3.12 --architectures "$ARCH" --role "$LAB_ROLE_ARN" \
      --handler handler.lambda_handler --zip-file "fileb://$ZIP_FILE" \
      --memory-size "$MEM" --timeout 30 \
      --tags "Project=${PROJECT_TAG},Owner=${OWNER_TAG}" >/dev/null
  fi
  aws lambda wait function-active-v2 --region "$REGION" --function-name "$FN_NAME"
  echo "San sang: $FN_NAME ($ARCH, ${MEM}MB)"
}
deploy_fn "lambda-opt-py-x86"   "x86_64" 512
deploy_fn "lambda-opt-py-arm64" "arm64"  512