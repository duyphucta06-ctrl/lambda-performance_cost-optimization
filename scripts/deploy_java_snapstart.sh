#!/usr/bin/env bash
# Verified by Pham Nhu Thuan: LabRole, S3 /artifacts, PublishedVersions + Alias prod
set -euo pipefail

REGION="us-east-1"
PROJECT_TAG="Lambda-Optimization"
OWNER_TAG="PhamNhuThuan"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
LAB_ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/LabRole"

BUCKET_NAME="${1:-lambda-opt-duyphuc-2026}"
S3_KEY="artifacts/java21-sha256-handler.zip"
FN_NOSNAP="lambda-opt-java-nosnap"
FN_SNAP="lambda-opt-java-snapstart"

echo "=== [1/6] Kiem tra & cai dat Amazon Corretto 21 ==="
if ! javac -version 2>&1 | grep -q "21"; then
  sudo dnf install -y -q java-21-amazon-corretto-devel
fi
java -version

echo "=== [2/6] Tai aws-lambda-java-core & bien dich Java 21 ==="
rm -rf /tmp/java-build && mkdir -p /tmp/java-build/lib
curl -fsSL "https://repo1.maven.org/maven2/com/amazonaws/aws-lambda-java-core/1.2.3/aws-lambda-java-core-1.2.3.jar" \
  -o /tmp/java-build/lib/aws-lambda-java-core-1.2.3.jar

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
JAVA_SRC="${SCRIPT_DIR}/../lambdas/java/Handler.java"

javac --release 21 \
  -cp /tmp/java-build/lib/aws-lambda-java-core-1.2.3.jar \
  -d /tmp/java-build \
  "$JAVA_SRC"

(cd /tmp/java-build && zip -qr /tmp/java21-sha256-handler.zip Handler.class lib/)

echo "=== [3/6] Upload artifact len S3 /artifacts ==="
if ! aws s3api head-bucket --bucket "$BUCKET_NAME" --region "$REGION" 2>/dev/null; then
  if ! aws s3api create-bucket --bucket "$BUCKET_NAME" --region "$REGION" 2>/dev/null; then
    BUCKET_NAME="lambda-opt-thuan-${ACCOUNT_ID}"
    aws s3api create-bucket --bucket "$BUCKET_NAME" --region "$REGION" 2>/dev/null || true
    aws s3api put-bucket-tagging --bucket "$BUCKET_NAME" --region "$REGION" \
      --tagging "TagSet=[{Key=Project,Value=${PROJECT_TAG}},{Key=Owner,Value=${OWNER_TAG}}]"
  fi
fi
aws s3 cp /tmp/java21-sha256-handler.zip "s3://${BUCKET_NAME}/${S3_KEY}" --region "$REGION"
echo "Da upload: s3://${BUCKET_NAME}/${S3_KEY}"

echo "=== [4/6] Trien khai ${FN_NOSNAP} (SnapStart = None) ==="
if aws lambda get-function --region "$REGION" --function-name "$FN_NOSNAP" >/dev/null 2>&1; then
  aws lambda update-function-code --region "$REGION" --function-name "$FN_NOSNAP" \
    --s3-bucket "$BUCKET_NAME" --s3-key "$S3_KEY" >/dev/null
  aws lambda wait function-updated-v2 --region "$REGION" --function-name "$FN_NOSNAP"
  aws lambda update-function-configuration --region "$REGION" --function-name "$FN_NOSNAP" \
    --snap-start ApplyOn=None --memory-size 512 --timeout 30 >/dev/null
else
  aws lambda create-function --region "$REGION" --function-name "$FN_NOSNAP" \
    --runtime java21 --role "$LAB_ROLE_ARN" \
    --handler Handler::handleRequest \
    --code "S3Bucket=${BUCKET_NAME},S3Key=${S3_KEY}" \
    --memory-size 512 --timeout 30 \
    --snap-start ApplyOn=None \
    --tags "Project=${PROJECT_TAG},Owner=${OWNER_TAG}" >/dev/null
fi
aws lambda wait function-active-v2 --region "$REGION" --function-name "$FN_NOSNAP"
aws lambda wait function-updated-v2 --region "$REGION" --function-name "$FN_NOSNAP"

echo "=== [5/6] Trien khai ${FN_SNAP} (SnapStart = PublishedVersions) ==="
if aws lambda get-function --region "$REGION" --function-name "$FN_SNAP" >/dev/null 2>&1; then
  aws lambda update-function-code --region "$REGION" --function-name "$FN_SNAP" \
    --s3-bucket "$BUCKET_NAME" --s3-key "$S3_KEY" >/dev/null
  aws lambda wait function-updated-v2 --region "$REGION" --function-name "$FN_SNAP"
  aws lambda update-function-configuration --region "$REGION" --function-name "$FN_SNAP" \
    --snap-start ApplyOn=PublishedVersions --memory-size 512 --timeout 30 >/dev/null
else
  aws lambda create-function --region "$REGION" --function-name "$FN_SNAP" \
    --runtime java21 --role "$LAB_ROLE_ARN" \
    --handler Handler::handleRequest \
    --code "S3Bucket=${BUCKET_NAME},S3Key=${S3_KEY}" \
    --memory-size 512 --timeout 30 \
    --snap-start ApplyOn=PublishedVersions \
    --tags "Project=${PROJECT_TAG},Owner=${OWNER_TAG}" >/dev/null
fi
aws lambda wait function-active-v2 --region "$REGION" --function-name "$FN_SNAP"
aws lambda wait function-updated-v2 --region "$REGION" --function-name "$FN_SNAP"

echo "=== [6/6] Publish Version & Tao Alias prod cho ${FN_SNAP} ==="
VERSION=$(aws lambda publish-version --region "$REGION" \
  --function-name "$FN_SNAP" \
  --description "SnapStart Published Version" \
  --query 'Version' --output text)

aws lambda wait function-active-v2 --region "$REGION" --function-name "$FN_SNAP" --qualifier "$VERSION"

if aws lambda get-alias --region "$REGION" --function-name "$FN_SNAP" --name prod >/dev/null 2>&1; then
  aws lambda update-alias --region "$REGION" --function-name "$FN_SNAP" --name prod --function-version "$VERSION" >/dev/null
else
  aws lambda create-alias --region "$REGION" --function-name "$FN_SNAP" --name prod --function-version "$VERSION" >/dev/null
fi

echo "HOAN TAT! ${FN_SNAP}:prod -> Version ${VERSION}"
