#!/usr/bin/env bash

# Launches srv01 and helper for the System Start-up and Recovery lab.
# Safe to run again: it reuses what exists and starts any instance that is stopped.
# chmod 744 launch-by2-lab.sh     may be needed

set -euo pipefail

REGION="us-east-1"
SG_NAME="al2023-min-sg"
KEY_NAME="vockey"
INSTANCE_TYPE="t3.micro"
LAB_TAG="startup-recovery"          # marks everything this script creates, for the cleanup script
NAMES=("srv01" "helper")

export AWS_DEFAULT_REGION="$REGION"
export AWS_PAGER=""                 # print results directly instead of opening a pager

# Find a lab instance by name; prints its ID, or nothing
find_instance() {
  aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=$1" "Name=tag:Lab,Values=$LAB_TAG" \
              "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[].Instances[].InstanceId' \
    --output text
}

# Change a security group rule; "already there" and "already removed" are not errors
change_rule() {
  local ACTION="$1" MESSAGE
  shift
  if ! MESSAGE=$(aws ec2 "$ACTION" --group-id "$SG_ID" "$@" 2>&1); then
    if [[ "$MESSAGE" != *InvalidPermission.Duplicate* && "$MESSAGE" != *InvalidPermission.NotFound* ]]; then
      echo "$MESSAGE" >&2
      exit 1
    fi
  fi
}

# 1. Look up the latest Amazon Linux 2023 AMI directly via EC2 (avoids SSM IAM blocks in AWS Academy)
AMI_ID=$(aws ec2 describe-images \
  --owners amazon \
  --filters "Name=name,Values=al2023-ami-2023*-x86_64" "Name=state,Values=available" \
  --query 'sort_by(Images, &CreationDate)[-1].ImageId' \
  --output text)

echo "Using AL2023 AMI: $AMI_ID"

# 2. Choose ONE subnet for both instances, so they share an Availability Zone
#    (Task 6 moves srv01's disk to helper, which only works within one zone).
EXISTING_SUBNET=$(aws ec2 describe-instances \
  --filters "Name=tag:Lab,Values=$LAB_TAG" \
            "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query 'Reservations[].Instances[] | [0].SubnetId' \
  --output text)

if [ -n "$EXISTING_SUBNET" ] && [ "$EXISTING_SUBNET" != "None" ]; then
  # Script run again: keep any missing computer beside the one that exists
  SUBNET_ID="$EXISTING_SUBNET"
  echo "Using the lab's existing subnet: $SUBNET_ID"
elif [ -n "${SUBNET_ID:-}" ]; then
  echo "Using subnet from SUBNET_ID: $SUBNET_ID"
else
  # The first zone (alphabetically) that offers the instance type, then the default subnet there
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
    echo "  SUBNET_ID=subnet-0123456789abcdef0 ./launch-by2-lab.sh" >&2
    exit 1
  fi
  echo "Using subnet $SUBNET_ID in $AZ"
fi

# 3. Find the security group, or create it in the same VPC as the subnet
VPC_ID=$(aws ec2 describe-subnets \
  --subnet-ids "$SUBNET_ID" \
  --query 'Subnets[0].VpcId' \
  --output text)

SG_ID=$(aws ec2 describe-security-groups \
  --filters "Name=group-name,Values=$SG_NAME" "Name=vpc-id,Values=$VPC_ID" \
  --query 'SecurityGroups[0].GroupId' \
  --output text)

if [ -z "$SG_ID" ] || [ "$SG_ID" = "None" ]; then
  SG_ID=$(aws ec2 create-security-group \
    --group-name "$SG_NAME" \
    --description "Allow ports 22, 53 (TCP/UDP), 80, and 443 inbound and outbound" \
    --vpc-id "$VPC_ID" \
    --tag-specifications "ResourceType=security-group,Tags=[{Key=Lab,Value=$LAB_TAG}]" \
    --query 'GroupId' \
    --output text)
  echo "Created Security Group: $SG_ID"
else
  echo "Reusing existing Security Group: $SG_ID"
fi

SG_LAB=$(aws ec2 describe-security-groups \
  --group-ids "$SG_ID" \
  --query "SecurityGroups[0].Tags[?Key=='Lab'].Value | [0]" \
  --output text)

if [ "$SG_LAB" = "$LAB_TAG" ]; then
  # Set the rules on every run, which also repairs a group left incomplete by an interrupted run
  # Allow TCP ports 22, 53, 80, and 443, and UDP port 53, INBOUND and OUTBOUND
  for ACTION in authorize-security-group-ingress authorize-security-group-egress; do
    for PORT in 22 53 80 443; do
      change_rule "$ACTION" --protocol tcp --port "$PORT" --cidr 0.0.0.0/0
    done
    change_rule "$ACTION" --protocol udp --port 53 --cidr 0.0.0.0/0
  done

  # Remove the default "allow all outbound" rule
  change_rule revoke-security-group-egress --protocol all --cidr 0.0.0.0/0

  echo "Rules in place: ports 22, 53 (TCP/UDP), 80, and 443, inbound and outbound"
else
  echo "This group was not created by this lab, so its rules were left as they are."
fi

# 4. Launch each computer, or reuse it (starting it if it is stopped)
IDS=()
READY=()
for NAME in "${NAMES[@]}"; do
  INSTANCE_ID=$(find_instance "$NAME")

  if [ -n "$INSTANCE_ID" ]; then
    STATE=$(aws ec2 describe-instances \
      --instance-ids "$INSTANCE_ID" \
      --query 'Reservations[0].Instances[0].State.Name' \
      --output text)
    if [ "$STATE" = "stopping" ]; then
      echo "Waiting for $NAME to finish stopping..."
      aws ec2 wait instance-stopped --instance-ids "$INSTANCE_ID"
      STATE="stopped"
    fi
    DISKS=$(aws ec2 describe-instances \
      --instance-ids "$INSTANCE_ID" \
      --query 'length(Reservations[0].Instances[0].BlockDeviceMappings)' \
      --output text)
    if [ "$STATE" = "stopped" ] && [ "$DISKS" = "0" ]; then
      # Part-way through Task 6: the disk is not attached, so the instance cannot start
      echo "Not starting $NAME: its disk is detached. Attach the disk again, then run this script again."
      continue
    elif [ "$STATE" = "stopped" ]; then
      aws ec2 start-instances --instance-ids "$INSTANCE_ID" > /dev/null
      echo "Started existing instance $NAME: $INSTANCE_ID"
    else
      echo "Reusing existing instance $NAME: $INSTANCE_ID"
    fi
  else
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
  fi
  IDS+=("$INSTANCE_ID")
  READY+=("$NAME")
done

# 5. Wait until they are running, then print their addresses and how to connect
if [ "${#IDS[@]}" -eq 0 ]; then
  echo "No instances to connect to."
  exit 0
fi

echo "Waiting for the instances to run..."
aws ec2 wait instance-running --instance-ids "${IDS[@]}"

echo
for i in "${!READY[@]}"; do
  read -r PRIVATE_IP PUBLIC_IP < <(aws ec2 describe-instances \
    --instance-ids "${IDS[$i]}" \
    --query 'Reservations[0].Instances[0].[PrivateIpAddress, PublicIpAddress]' \
    --output text)
  echo "${READY[$i]}"
  echo "  Private IP (as shown by hostname -I): $PRIVATE_IP"
  echo "  Connect: ssh -i labsuser.pem ec2-user@$PUBLIC_IP"
done

echo
echo "If SSH is refused, wait a minute for the computer to finish starting, then try again."
