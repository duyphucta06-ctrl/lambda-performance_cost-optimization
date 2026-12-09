#!/usr/bin/env bash
set -euo pipefail

BUCKET_NAME="${1:-lambda-opt-duyphuc-2026}"
REGION="${2:-us-east-1}"
ROLE_NAME="${3:-LabRole}"

echo "=== 1. Danh tinh AWS (STS Caller Identity) ==="
aws sts get-caller-identity --region "${REGION}"

echo ""
echo "=== 2. Kiem tra VPC trong region ${REGION} ==="
aws ec2 describe-vpcs \
  --region "${REGION}" \
  --query "Vpcs[].{VpcId:VpcId,CidrBlock:CidrBlock,IsDefault:IsDefault,Tags:Tags}" \
  --output table

echo ""
echo "=== 3. Kiem tra S3 Bucket & Noi dung ==="
aws s3api head-bucket --bucket "${BUCKET_NAME}" --region "${REGION}"
echo "Bucket '${BUCKET_NAME}' truy cap duoc."
aws s3 ls "s3://${BUCKET_NAME}/" --recursive --region "${REGION}"

echo ""
echo "=== 4. Kiem tra Tag cua S3 Bucket ==="
aws s3api get-bucket-tagging --bucket "${BUCKET_NAME}" --region "${REGION}" || echo "Khong doc duoc tag qua CLI (kiem tra tren Console neu bi han che quyen)."

echo ""
echo "=== 5. Kiem tra IAM Role: ${ROLE_NAME} ==="
aws iam get-role --role-name "${ROLE_NAME}" --query "Role.{RoleName:RoleName,Arn:Arn,CreateDate:CreateDate}" --output table

echo ""
echo "Hoan tat kiem tra ha tang nen tang!"