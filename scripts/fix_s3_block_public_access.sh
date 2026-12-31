#!/usr/bin/env bash
set -euo pipefail

REGION="us-east-1"
EXPECTED_ACCOUNT="986113798155"
BUCKET="lambda-opt-duyphuc-2026"
OUT_JSON="evidence/week4/s3-bpa-enabled.json"

mkdir -p evidence/week4

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
if [[ "$ACCOUNT_ID" != "$EXPECTED_ACCOUNT" ]]; then
  echo "ERROR: Sai tài khoản AWS! Đang ở $ACCOUNT_ID, cần $EXPECTED_ACCOUNT"
  exit 1
fi

echo "==> Bật đủ 4 cờ Block Public Access cho bucket: $BUCKET"
aws s3api put-public-access-block \
  --bucket "$BUCKET" \
  --public-access-block-configuration \
  "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true" \
  --region "$REGION"

echo "==> Xác nhận lại bằng get-public-access-block"
aws s3api get-public-access-block \
  --bucket "$BUCKET" \
  --region "$REGION" | tee "$OUT_JSON"
