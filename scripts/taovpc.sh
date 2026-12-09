#!/bin/bash
set -e

REGION="us-east-1"
PROJECT_TAG="Lambda-Optimization"
OWNER_TAG="DuyPhuc"
VPC_NAME="${PROJECT_TAG}-VPC"

echo "=== Trien khai VPC | Region: $REGION | UTC: $(date -u) ==="
aws sts get-caller-identity --output table

# 1. Chong tao trung VPC
EXISTING_VPC=$(aws ec2 describe-vpcs --region "$REGION" \
  --filters "Name=tag:Name,Values=$VPC_NAME" \
  --query "Vpcs[0].VpcId" --output text)

if [ "$EXISTING_VPC" != "None" ] && [ -n "$EXISTING_VPC" ]; then
  echo "[!] VPC '$VPC_NAME' da ton tai ($EXISTING_VPC). Dung script."
  exit 0
fi

# 2. Tao VPC + bat DNS
VPC_ID=$(aws ec2 create-vpc --region "$REGION" --cidr-block 10.0.0.0/16 \
  --tag-specifications "ResourceType=vpc,Tags=[{Key=Name,Value=$VPC_NAME},{Key=Project,Value=$PROJECT_TAG},{Key=Owner,Value=$OWNER_TAG}]" \
  --query 'Vpc.VpcId' --output text)
aws ec2 modify-vpc-attribute --region "$REGION" --vpc-id "$VPC_ID" --enable-dns-support "{\"Value\":true}"
aws ec2 modify-vpc-attribute --region "$REGION" --vpc-id "$VPC_ID" --enable-dns-hostnames "{\"Value\":true}"
echo "[+] VPC: $VPC_ID"

# 3. Tao 2 Public Subnet (AZ1 & AZ2)
SUBNET1_ID=$(aws ec2 create-subnet --region "$REGION" --vpc-id "$VPC_ID" \
  --cidr-block 10.0.1.0/24 --availability-zone "${REGION}a" \
  --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=${PROJECT_TAG}-Public-AZ1},{Key=Project,Value=$PROJECT_TAG},{Key=Owner,Value=$OWNER_TAG}]" \
  --query 'Subnet.SubnetId' --output text)

SUBNET2_ID=$(aws ec2 create-subnet --region "$REGION" --vpc-id "$VPC_ID" \
  --cidr-block 10.0.2.0/24 --availability-zone "${REGION}b" \
  --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=${PROJECT_TAG}-Public-AZ2},{Key=Project,Value=$PROJECT_TAG},{Key=Owner,Value=$OWNER_TAG}]" \
  --query 'Subnet.SubnetId' --output text)

aws ec2 modify-subnet-attribute --region "$REGION" --subnet-id "$SUBNET1_ID" --map-public-ip-on-launch
aws ec2 modify-subnet-attribute --region "$REGION" --subnet-id "$SUBNET2_ID" --map-public-ip-on-launch
echo "[+] Subnets: $SUBNET1_ID, $SUBNET2_ID"

# 4. Tao & gan Internet Gateway
IGW_ID=$(aws ec2 create-internet-gateway --region "$REGION" \
  --tag-specifications "ResourceType=internet-gateway,Tags=[{Key=Name,Value=${PROJECT_TAG}-IGW},{Key=Project,Value=$PROJECT_TAG},{Key=Owner,Value=$OWNER_TAG}]" \
  --query 'InternetGateway.InternetGatewayId' --output text)
aws ec2 attach-internet-gateway --region "$REGION" --vpc-id "$VPC_ID" --internet-gateway-id "$IGW_ID"
echo "[+] IGW: $IGW_ID"

# 5. Tao Public Route Table & gan 2 Subnet
RTB_ID=$(aws ec2 create-route-table --region "$REGION" --vpc-id "$VPC_ID" \
  --tag-specifications "ResourceType=route-table,Tags=[{Key=Name,Value=${PROJECT_TAG}-Public-RT},{Key=Project,Value=$PROJECT_TAG},{Key=Owner,Value=$OWNER_TAG}]" \
  --query 'RouteTable.RouteTableId' --output text)

aws ec2 create-route --region "$REGION" --route-table-id "$RTB_ID" --destination-cidr-block 0.0.0.0/0 --gateway-id "$IGW_ID" > /dev/null
aws ec2 associate-route-table --region "$REGION" --subnet-id "$SUBNET1_ID" --route-table-id "$RTB_ID" > /dev/null
aws ec2 associate-route-table --region "$REGION" --subnet-id "$SUBNET2_ID" --route-table-id "$RTB_ID" > /dev/null
echo "[+] Route Table: $RTB_ID"
echo "Hoan tat trien khai VPC Multi-AZ!"