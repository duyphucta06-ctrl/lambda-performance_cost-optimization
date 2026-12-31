#!/bin/bash
set -e

REGION="us-east-1"
VPC_NAME="Lambda-Optimization-VPC"
SM_NAME="LambdaPowerTuning-Serverless"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
LOG_FILE="../evidence/week4/cleanup-phuc.log"
mkdir -p ../evidence/week4

{
  echo "============================================================"
  echo "WEEK 4 RESOURCE CLEANUP (ACCOUNT PHUC)"
  echo "Account ID : $ACCOUNT_ID | Region: $REGION"
  echo "UTC Time   : $(date -u)"
  echo "============================================================"

  echo -e "\n[1/5] Xoa Step Functions State Machine..."
  SM_ARN="arn:aws:states:${REGION}:${ACCOUNT_ID}:stateMachine:${SM_NAME}"
  aws stepfunctions delete-state-machine --region "$REGION" --state-machine-arn "$SM_ARN" 2>/dev/null && echo "  Deleted: $SM_NAME" || echo "  Skip: $SM_NAME khong ton tai"

  echo -e "\n[2/5] Xoa 7 ham Lambda du an (giu nguyen 5 ham he thong AWS Academy)..."
  FUNCS=(lambda-opt-py-vpc lambda-opt-py-x86 lambda-opt-py-arm64 lambda-opt-node-x86 lambda-opt-py-heavy power-tuning-executor power-tuning-optimizer)
  for FN in "${FUNCS[@]}"; do
    aws lambda delete-function --region "$REGION" --function-name "$FN" 2>/dev/null && echo "  Deleted Lambda: $FN" || echo "  Skip Lambda: $FN"
    aws logs delete-log-group --region "$REGION" --log-group-name "/aws/lambda/$FN" 2>/dev/null && echo "  Deleted LogGroup: /aws/lambda/$FN" || true
  done

  echo -e "\n[3/5] Cho AWS giai phong Hyperplane ENI cua lambda-opt-py-vpc (toi da 3 phut)..."
  VPC_ID=$(aws ec2 describe-vpcs --region "$REGION" --filters "Name=tag:Name,Values=$VPC_NAME" --query "Vpcs[0].VpcId" --output text)
  if [ -n "$VPC_ID" ] && [ "$VPC_ID" != "None" ]; then
    for i in $(seq 1 18); do
      ENI_CNT=$(aws ec2 describe-network-interfaces --region "$REGION" --filters "Name=vpc-id,Values=$VPC_ID" --query "length(NetworkInterfaces)" --output text)
      echo "  Check $i/18: ENIs con lai trong $VPC_ID = $ENI_CNT"
      [ "$ENI_CNT" = "0" ] && break
      sleep 10
    done

    echo -e "\n[4/5] Xoa Route Tables, IGW, Subnets va VPC ($VPC_ID)..."
    for RTB in $(aws ec2 describe-route-tables --region "$REGION" --filters "Name=vpc-id,Values=$VPC_ID" --query "RouteTables[?Associations[0].Main!=true].RouteTableId" --output text); do
      for ASSOC in $(aws ec2 describe-route-tables --region "$REGION" --route-table-ids "$RTB" --query "RouteTables[0].Associations[?Main!=true].RouteTableAssociationId" --output text); do
        aws ec2 disassociate-route-table --region "$REGION" --association-id "$ASSOC" || true
      done
      aws ec2 delete-route-table --region "$REGION" --route-table-id "$RTB" && echo "  Deleted RTB: $RTB"
    done

    for IGW in $(aws ec2 describe-internet-gateways --region "$REGION" --filters "Name=attachment.vpc-id,Values=$VPC_ID" --query "InternetGateways[*].InternetGatewayId" --output text); do
      aws ec2 detach-internet-gateway --region "$REGION" --internet-gateway-id "$IGW" --vpc-id "$VPC_ID"
      aws ec2 delete-internet-gateway --region "$REGION" --internet-gateway-id "$IGW" && echo "  Deleted IGW: $IGW"
    done

    for SUB in $(aws ec2 describe-subnets --region "$REGION" --filters "Name=vpc-id,Values=$VPC_ID" --query "Subnets[*].SubnetId" --output text); do
      aws ec2 delete-subnet --region "$REGION" --subnet-id "$SUB" && echo "  Deleted Subnet: $SUB"
    done

    aws ec2 delete-vpc --region "$REGION" --vpc-id "$VPC_ID" && echo "  Deleted VPC: $VPC_ID"
  else
    echo "  Skip: Khong tim thay VPC $VPC_NAME"
  fi

  echo -e "\n[5/5] Xac minh hau don dep (Post-Cleanup Verification)..."
  echo "  Remaining StepFunctions: $(aws stepfunctions list-state-machines --region "$REGION" --query 'stateMachines[*].name' --output text)"
  echo "  Remaining Lambdas      : $(aws lambda list-functions --region "$REGION" --query 'Functions[*].FunctionName' --output text)"
  echo "  Remaining Project VPC  : $(aws ec2 describe-vpcs --region "$REGION" --filters "Name=tag:Project,Values=Lambda-Optimization" --query 'Vpcs[*].VpcId' --output text)"
  echo -e "\n[✓] CLEANUP COMPLETED 100%!"
} | tee "$LOG_FILE"