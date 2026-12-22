#!/usr/bin/env bash

# Launches the instances for the System Start-up and Recovery lab.
# chmod 744 launch-startup-lab-v2.sh     may be needed
#
# Usage:
#   ./launch-startup-lab-v2.sh                     launch srv01 only (default)
#   ./launch-startup-lab-v2.sh --helper            launch helper only, in srv01's subnet
#   ./launch-startup-lab-v2.sh --both              launch srv01 and helper in one subnet
#
# Options (combine with any of the above):
#   --name NAME          server name               (default: srv01)
#   --helper-name NAME   helper name               (default: helper)
#   --sg NAME            security group name       (default: al2023-min-sg)
#   -h, --help           show this help
#
# Example: ./launch-startup-lab-v2.sh --both --name web01 --sg lab-sg

set -euo pipefail

REGION="us-east-1"
KEY_NAME="vockey"
INSTANCE_TYPE="t3.micro"
LAB_TAG="startup-recovery"          # marks everything this script creates, for the teardown script

# Defaults, changed by the options below
MODE="server"                       # server | helper | both
SERVER_NAME="srv01"
HELPER_NAME="helper"
SG_NAME="al2023-min-sg"

usage() { sed -n '3,17p' "$0" | sed 's/^# \{0,1\}//'; }

die() { echo "Error: $*" >&2; echo "Run with --help for usage." >&2; exit 1; }

# 1. Read the parameters
while [ $# -gt 0 ]; do
  case "$1" in
    --helper)      [ "$MODE" = "both" ] && die "use --helper or --both, not both"; MODE="helper" ;;
    --both)        [ "$MODE" = "helper" ] && die "use --helper or --both, not both"; MODE="both" ;;
    --name)        [ -n "${2:-}" ] || die "--name needs a value"; SERVER_NAME="$2"; shift ;;
    --helper-name) [ -n "${2:-}" ] || die "--helper-name needs a value"; HELPER_NAME="$2"; shift ;;
    --sg)          [ -n "${2:-}" ] || die "--sg needs a value"; SG_NAME="$2"; shift ;;
    -h|--help)     usage; exit 0 ;;
    *)             die "unknown parameter: $1" ;;
  esac
  shift
done

[ "$SERVER_NAME" != "$HELPER_NAME" ] || die "the server and helper need different names"

case "$MODE" in
  server) NAMES=("$SERVER_NAME") ;;
  helper) NAMES=("$HELPER_NAME") ;;
  both)   NAMES=("$SERVER_NAME" "$HELPER_NAME") ;;
esac

export AWS_DEFAULT_REGION="$REGION"
echo "Launching: ${NAMES[*]}   (security group: $SG_NAME)"

# Find a lab instance that is running or stopped, by name; prints its ID, or nothing
find_instance() {
  aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=$1" "Name=tag:Lab,Values=$LAB_TAG" \
              "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[].Instances[].InstanceId' \
    --output text
}

# 2. Choose ONE subnet, so the server and helper share an Availability Zone
#    (Task 6 moves the server's disk to helper, which only works within one zone).
EXISTING_SERVER=$(find_instance "$SERVER_NAME")

if [ "$MODE" = "helper" ] && [ -z "$EXISTING_SERVER" ]; then
  die "no instance named $SERVER_NAME was found. Launch it first, or pass --name with the server's name."
fi

if [ -n "$EXISTING_SERVER" ]; then
  # The server already exists: launch beside it
  SUBNET_ID=$(aws ec2 describe-instances \
    --instance-ids "${EXISTING_SERVER%%[[:space:]]*}" \
    --query 'Reservations[0].Instances[0].SubnetId' \
    --output text)
  echo "Using $SERVER_NAME's subnet: $SUBNET_ID"
elif [ -n "${SUBNET_ID:-}" ]; then
  echo "Using subnet from SUBNET_ID: $SUBNET_ID"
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
    echo "  SUBNET_ID=subnet-0123456789abcdef0 $0" >&2
    exit 1
  fi
  echo "Using subnet $SUBNET_ID in $AZ"
fi

# 3. Look up the latest Amazon Linux 2023 AMI directly via EC2 (avoids SSM IAM blocks in AWS Academy)
AMI_ID=$(aws ec2 describe-images \
  --owners amazon \
  --filters "Name=name,Values=al2023-ami-2023*-x86_64" "Name=state,Values=available" \
  --query 'sort_by(Images, &CreationDate)[-1].ImageId' \
  --output text)

echo "Using AL2023 AMI: $AMI_ID"

# 4. Check if Security Group already exists; create it only if missing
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

# 5. Launch each instance (skipping any that already exist), naming it and its root volume
LAUNCHED=()
for NAME in "${NAMES[@]}"; do
  if [ -n "$(find_instance "$NAME")" ]; then
    echo "Reusing existing instance: $NAME"
    continue
  fi

  # User data sets the hostname at first boot, so the prompt shows the instance's name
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
  LAUNCHED+=("$INSTANCE_ID")
done

# 6. Wait until the new instances are running, then print how to connect
if [ ${#LAUNCHED[@]} -gt 0 ]; then
  echo "Waiting for ${#LAUNCHED[@]} instance(s) to start..."
  aws ec2 wait instance-running --instance-ids "${LAUNCHED[@]}"
fi

echo
for NAME in "${NAMES[@]}"; do
  read -r ID AZONE IP < <(aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=$NAME" "Name=tag:Lab,Values=$LAB_TAG" \
              "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[0].Instances[0].[InstanceId, Placement.AvailabilityZone, PublicIpAddress]' \
    --output text)
  echo "$NAME  $ID  $AZONE"
  if [ "$IP" = "None" ]; then
    echo "  No public IP (the instance may be stopped)."
  else
    echo "  Connect via: ssh -i labsuser.pem ec2-user@${IP}"
  fi
done
