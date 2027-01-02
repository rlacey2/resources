#!/usr/bin/env bash

# Launches fileserver and linux-pc for the file server lab (steps 1 to 3):
#   1. two Amazon Linux 2023 instances in the same security group
#   2. a rule that lets the two computers talk to each other
#   3. each computer's hostname set to its own name
# Safe to run again: it reuses what exists and starts any instance that is stopped.
# chmod 744 launch-fileserver-lab.sh     may be needed

set -euo pipefail

REGION="us-east-1"
SG_NAME="fileserver-lab-sg"
KEY_NAME="vockey"
INSTANCE_TYPE="t3.micro"
LAB_TAG="fileserver-lab"            # marks everything this script creates, for the cleanup script
NAMES=("fileserver" "linux-pc")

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

# Add an inbound rule to the security group; a rule that is already there is not an error
allow_inbound() {
  local MESSAGE
  if ! MESSAGE=$(aws ec2 authorize-security-group-ingress --group-id "$SG_ID" "$@" 2>&1); then
    if [[ "$MESSAGE" != *InvalidPermission.Duplicate* ]]; then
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

# 2. Choose ONE subnet for both instances, so they are on the same private network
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
    echo "  SUBNET_ID=subnet-0123456789abcdef0 ./launch-fileserver-lab.sh" >&2
    exit 1
  fi
  echo "Using subnet $SUBNET_ID in $AZ"
fi

# 3. Find the security group, or create it in the same VPC as the subnet.
#    A new group allows all OUTBOUND traffic by default, and this lab keeps that.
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
    --description "SSH from anywhere, all traffic between the lab computers" \
    --vpc-id "$VPC_ID" \
    --tag-specifications "ResourceType=security-group,Tags=[{Key=Lab,Value=$LAB_TAG}]" \
    --query 'GroupId' \
    --output text)
  echo "Created Security Group: $SG_ID"
else
  echo "Reusing existing Security Group: $SG_ID"
fi

# SSH from anywhere, so you can connect
allow_inbound --protocol tcp --port 22 --cidr 0.0.0.0/0

# All traffic, but only from computers in this same group; nobody from the internet
allow_inbound --protocol all --source-group "$SG_ID"

echo "Inbound rules in place: SSH from anywhere, all traffic within the group"

# 4. Launch each computer, or reuse it (starting it if it is stopped)
IDS=()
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
    if [ "$STATE" = "stopped" ]; then
      aws ec2 start-instances --instance-ids "$INSTANCE_ID" > /dev/null
      echo "Started existing instance $NAME: $INSTANCE_ID"
    else
      echo "Reusing existing instance $NAME: $INSTANCE_ID"
    fi
  else
    # User data sets the hostname at first boot, so the prompt shows fileserver or linux-pc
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
done

# 5. Wait until both are running, then print their addresses and how to connect
echo "Waiting for both instances to run..."
aws ec2 wait instance-running --instance-ids "${IDS[@]}"

echo
for i in "${!NAMES[@]}"; do
  read -r PRIVATE_IP PUBLIC_IP < <(aws ec2 describe-instances \
    --instance-ids "${IDS[$i]}" \
    --query 'Reservations[0].Instances[0].[PrivateIpAddress, PublicIpAddress]' \
    --output text)
  echo "${NAMES[$i]}"
  echo "  Private IP (as shown by hostname -I): $PRIVATE_IP"
  echo "  Connect: ssh -i labsuser.pem ec2-user@$PUBLIC_IP"
done

echo
echo "If SSH is refused, wait a minute for the computer to finish starting, then try again."
