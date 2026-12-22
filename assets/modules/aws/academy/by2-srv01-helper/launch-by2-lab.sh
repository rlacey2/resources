#!/usr/bin/env bash

# Launches srv01 and helper for the System Start-up and Recovery lab.
# chmod 744 launch-startup-lab.sh     may be needed

set -euo pipefail

REGION="us-east-1"
SG_NAME="al2023-min-sg"
KEY_NAME="vockey"
INSTANCE_TYPE="t3.micro"
LAB_TAG="startup-recovery"          # marks everything this script creates, for the teardown script
NAMES=("srv01" "helper")

export AWS_DEFAULT_REGION="$REGION"

# Find a running or stopped lab instance by name; prints its ID, or nothing
find_instance() {
  aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=$1" "Name=tag:Lab,Values=$LAB_TAG" \
              "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[].Instances[].InstanceId' \
    --output text
}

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
    --tag-specifications "ResourceType=security-group,Tags=[{Key=Lab,Value=$LAB_TAG}]" \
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

# 3. Choose ONE subnet for both instances, so they share an Availability Zone
#    (Task 6 moves srv01's disk to helper, which only works within one zone).
EXISTING_SRV01=$(find_instance srv01)

if [ -n "${SUBNET_ID:-}" ]; then
  echo "Using subnet from SUBNET_ID: $SUBNET_ID"
elif [ -n "$EXISTING_SRV01" ]; then
  # srv01 already exists (script run again): put helper beside it
  SUBNET_ID=$(aws ec2 describe-instances \
    --instance-ids "$EXISTING_SRV01" \
    --query 'Reservations[0].Instances[0].SubnetId' \
    --output text)
  echo "Using srv01's existing subnet: $SUBNET_ID"
else
  # The first zone (alphabetically) that offers the instance type, then the default VPC's subnet there
  AZ=$(aws ec2 describe-instance-type-offerings \
    --location-type availability-zone \
    --filters "Name=instance-type,Values=$INSTANCE_TYPE" \
    --query 'sort(InstanceTypeOfferings[].Location)[0]' \
    --output text)

  SUBNET_ID=$(aws ec2 describe-subnets \
    --filters "Name=availability-zone,Values=$AZ" "Name=default-for-az,Values=true" \
    --query 'Subnets[0].SubnetId' \
    --output text)

  if [ -z "$SUBNET_ID" ] || [ "$SUBNET_ID" = "None" ]; then
    echo "No default subnet found in $AZ. Set SUBNET_ID and run again, for example:" >&2
    echo "  SUBNET_ID=subnet-0123456789abcdef0 ./launch-startup-lab.sh" >&2
    exit 1
  fi
  echo "Using subnet $SUBNET_ID in $AZ"
fi

# 4. Launch srv01 and helper (skipping any that already exist), naming each instance and its root volume
for NAME in "${NAMES[@]}"; do
  if [ -n "$(find_instance "$NAME")" ]; then
    echo "Reusing existing instance: $NAME"
    continue
  fi

  # User data sets the hostname at first boot, so the prompt shows srv01 or helper
  INSTANCE_ID=$(aws ec2 run-instances \
    --image-id "$AMI_ID" \
    --instance-type "$INSTANCE_TYPE" \
    --key-name "$KEY_NAME" \
    --subnet-id "$SUBNET_ID" \
    --security-group-ids "$SG_ID" \
    --associate-public-ip-address \
    --user-data "#!/bin/bash
hostnamectl set-hostname $NAME" \
    --tag-specifications \
      "ResourceType=instance,Tags=[{Key=Name,Value=$NAME},{Key=Lab,Value=$LAB_TAG}]" \
      "ResourceType=volume,Tags=[{Key=Name,Value=$NAME-root},{Key=Lab,Value=$LAB_TAG}]" \
    --query 'Instances[0].InstanceId' \
    --output text)

  echo "Launched $NAME: $INSTANCE_ID"
done

# 5. Wait until both are running, then print how to connect
IDS=$(aws ec2 describe-instances \
  --filters "Name=tag:Lab,Values=$LAB_TAG" "Name=instance-state-name,Values=pending,running" \
  --query 'Reservations[].Instances[].InstanceId' \
  --output text)

if [ -n "$IDS" ]; then
  # shellcheck disable=SC2086   # IDS is a space-separated list on purpose
  aws ec2 wait instance-running --instance-ids $IDS
fi

echo
echo "Instances are running:"
# shellcheck disable=SC2016   # backticks are JMESPath literals, not shell
aws ec2 describe-instances \
  --filters "Name=tag:Lab,Values=$LAB_TAG" "Name=instance-state-name,Values=running,stopped" \
  --query 'Reservations[].Instances[].[Tags[?Key==`Name`]|[0].Value, InstanceId, Placement.AvailabilityZone, PublicIpAddress]' \
  --output table

for NAME in "${NAMES[@]}"; do
  IP=$(aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=$NAME" "Name=tag:Lab,Values=$LAB_TAG" "Name=instance-state-name,Values=running" \
    --query 'Reservations[0].Instances[0].PublicIpAddress' \
    --output text)
  echo "Connect to $NAME via: ssh -i labsuser.pem ec2-user@${IP}"
done
