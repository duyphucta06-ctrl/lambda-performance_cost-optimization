#!/usr/bin/env bash
set -euo pipefail

BUCKET_NAME="${1:-lambda-opt-duyphuc-2026}"
REGION="${2:-us-east-1}"
PROJECT_TAG="${3:-Lambda-Optimization}"
OWNER_TAG="${4:-DuyPhuc}"
ENABLE_BLOCK_PUBLIC="${5:-true}"

echo "=== [1/4] Kiem tra hoac tao S3 Bucket: ${BUCKET_NAME} (${REGION}) ==="
if aws s3api head-bucket --bucket "${BUCKET_NAME}" --region "${REGION}" 2>/dev/null; then
  echo "Bucket '${BUCKET_NAME}' da ton tai."
else
  if [ "${REGION}" = "us-east-1" ]; then
    aws s3api create-bucket --bucket "${BUCKET_NAME}" --region "${REGION}"
  else
    aws s3api create-bucket \
      --bucket "${BUCKET_NAME}" \
      --region "${REGION}" \
      --create-bucket-configuration LocationConstraint="${REGION}"
  fi
  echo "Da tao bucket '${BUCKET_NAME}'."
fi

echo "=== [2/4] Gan quy chuan Tag (Project=${PROJECT_TAG}, Owner=${OWNER_TAG}) ==="
aws s3api put-bucket-tagging \
  --bucket "${BUCKET_NAME}" \
  --region "${REGION}" \
  --tagging "TagSet=[{Key=Project,Value=${PROJECT_TAG}},{Key=Owner,Value=${OWNER_TAG}}]"

echo "=== [3/4] Khoi tao thu muc /artifacts va /results ==="
tmp_keep="$(mktemp)"
printf "placeholder\n" > "${tmp_keep}"
aws s3 cp "${tmp_keep}" "s3://${BUCKET_NAME}/artifacts/.keep" --region "${REGION}"
aws s3 cp "${tmp_keep}" "s3://${BUCKET_NAME}/results/.keep" --region "${REGION}"
rm -f "${tmp_keep}"

echo "=== [4/4] Cau hinh Block Public Access (${ENABLE_BLOCK_PUBLIC}) ==="
if [ "${ENABLE_BLOCK_PUBLIC}" = "true" ]; then
  aws s3api put-public-access-block \
    --bucket "${BUCKET_NAME}" \
    --region "${REGION}" \
    --public-access-block-configuration '{
      "BlockPublicAcls": true,
      "IgnorePublicAcls": true,
      "BlockPublicPolicy": true,
      "RestrictPublicBuckets": true
    }'
  echo "Da bat Block All Public Access cho bucket '${BUCKET_NAME}'."
else
  echo "Giu nguyen cau hinh Public Access hien tai."
fi

echo "Hoan tat thiet lap S3!"