#!/usr/bin/env bash
set -euo pipefail

REGION="us-east-1"
DASHBOARD_NAME="Lambda-Optimization-Dashboard"
FN_NOSNAP="lambda-opt-java-nosnap"
FN_SNAP="lambda-opt-java-snapstart"

echo "1) Deploy CloudWatch Dashboard: ${DASHBOARD_NAME}"
aws cloudwatch put-dashboard \
  --region "$REGION" \
  --dashboard-name "$DASHBOARD_NAME" \
  --dashboard-body file://monitoring/dashboard.json

echo "2) Create Alarm 1: Errors >= 1"
aws cloudwatch put-metric-alarm \
  --region "$REGION" \
  --alarm-name "Lambda-Java21-Errors-GE-1" \
  --alarm-description "Canh bao khi ham lambda-opt-java-nosnap co Errors >= 1 trong 1 phut" \
  --namespace "AWS/Lambda" \
  --metric-name "Errors" \
  --dimensions Name=FunctionName,Value="$FN_NOSNAP" \
  --statistic Sum \
  --period 60 \
  --evaluation-periods 1 \
  --threshold 1 \
  --comparison-operator GreaterThanOrEqualToThreshold \
  --treat-missing-data notBreaching \
  --tags Key=Project,Value=Lambda-Optimization Key=Owner,Value=PhamNhuThuan

echo "3) Create Alarm 2: Duration p95 > 2000ms"
aws cloudwatch put-metric-alarm \
  --region "$REGION" \
  --alarm-name "Lambda-Java21-Duration-P95-GT-2000ms" \
  --alarm-description "Canh bao khi Duration p95 cua lambda-opt-java-nosnap vuot 2000ms" \
  --namespace "AWS/Lambda" \
  --metric-name "Duration" \
  --dimensions Name=FunctionName,Value="$FN_NOSNAP" \
  --extended-statistic p95 \
  --period 60 \
  --evaluation-periods 1 \
  --threshold 2000 \
  --comparison-operator GreaterThanThreshold \
  --treat-missing-data notBreaching \
  --tags Key=Project,Value=Lambda-Optimization Key=Owner,Value=PhamNhuThuan

echo "4) Tao traffic that (10 luot moi ham, gian cach 6s de ve duong trend)"
for i in $(seq 1 10); do
  aws lambda invoke --region "$REGION" \
    --function-name "$FN_NOSNAP" \
    --cli-binary-format raw-in-base64-out \
    --payload '{"iterations":200000}' \
    /tmp/inv_nosnap.json > /dev/null
  aws lambda invoke --region "$REGION" \
    --function-name "${FN_SNAP}:prod" \
    --cli-binary-format raw-in-base64-out \
    --payload '{"iterations":200000}' \
    /tmp/inv_snap.json > /dev/null
  echo "  -> Invoke luot ${i}/10 xong"
  sleep 6
done

echo "5) Xac nhan trang thai 2 Alarms"
aws cloudwatch describe-alarms \
  --region "$REGION" \
  --alarm-names "Lambda-Java21-Errors-GE-1" "Lambda-Java21-Duration-P95-GT-2000ms" \
  --query 'MetricAlarms[].[AlarmName,StateValue,ComparisonOperator,Threshold]' \
  --output table
