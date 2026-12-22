#!/usr/bin/env bash

# chmod 744 launch-ec2.sh     may be needed

set -euo pipefail

SG_NAME="al2023-min-sg"
KEY_NAME="vockey"
INSTANCE_TYPE="t3.micro"

# 1. Look up the latest Amazon Linux 2023 AMI directly via EC2 (avoids SSM IAM blocks in AWS Academy)
AMI_ID=$(aws ec2 describe-images \
  --owners amazon \
  --filters "Name=name,Values=al2023-ami-2023*-x86_64" "Name=state,Values=available" \
  --query 'sort_by(Images, &CreationDate)[-1].ImageId' \
  --output text)

echo "Using AL2023 AMI: $AMI_ID"

# 2. Check if Security Group already exists; create it only if missing
SG_ID=$(aws ec2 describe-security-groups \
  --group-names "$SG_NAME" \
  --query 'SecurityGroups[0].GroupId' \
  --output text 2>/dev/null || true)

if [ -z "$SG_ID" ] || [ "$SG_ID" = "None" ]; then
  SG_ID=$(aws ec2 create-security-group \
    --group-name "$SG_NAME" \
    --description "Allow ports 22, 53 (TCP/UDP), 80, and 443 inbound and outbound" \
    --query 'GroupId' \
    --output text)
  echo "Created Security Group: $SG_ID"

  # Remove the default "allow all outbound" rule
  aws ec2 revoke-security-group-egress \
    --group-id "$SG_ID" \
    --protocol -1 \
    --cidr 0.0.0.0/0 > /dev/null

  # Allow TCP ports 22, 53, 80, and 443 INBOUND and OUTBOUND
  for PORT in 22 53 80 443; do
    aws ec2 authorize-security-group-ingress \
      --group-id "$SG_ID" \
      --protocol tcp \
      --port "$PORT" \
      --cidr 0.0.0.0/0 > /dev/null

    aws ec2 authorize-security-group-egress \
      --group-id "$SG_ID" \
      --protocol tcp \
      --port "$PORT" \
      --cidr 0.0.0.0/0 > /dev/null
  done

  # Allow UDP port 53 INBOUND and OUTBOUND
  aws ec2 authorize-security-group-ingress \
    --group-id "$SG_ID" \
    --protocol udp \
    --port 53 \
    --cidr 0.0.0.0/0 > /dev/null

  aws ec2 authorize-security-group-egress \
    --group-id "$SG_ID" \
    --protocol udp \
    --port 53 \
    --cidr 0.0.0.0/0 > /dev/null

  echo "Configured ingress and egress rules for ports 22, 53 (TCP/UDP), 80, and 443"
else
  echo "Reusing existing Security Group: $SG_ID"
fi

# 6. Launch the minimal Amazon Linux 2023 EC2 instance with vockey
INSTANCE_ID=$(aws ec2 run-instances \
  --image-id "$AMI_ID" \
  --instance-type "$INSTANCE_TYPE" \
  --key-name "$KEY_NAME" \
  --security-group-ids "$SG_ID" \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=al2023-minimal}]' \
  --query 'Instances[0].InstanceId' \
  --output text)

echo "Launched Instance: $INSTANCE_ID"

# 7. Wait until running and print its public IP
aws ec2 wait instance-running --instance-ids "$INSTANCE_ID"
PUBLIC_IP=$(aws ec2 describe-instances \
  --instance-ids "$INSTANCE_ID" \
  --query 'Reservations[0].Instances[0].PublicIpAddress' \
  --output text)

echo "Instance is running! Connect via: ssh -i labsuser.pem ec2-user@${PUBLIC_IP}"
