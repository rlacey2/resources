#!/usr/bin/env bash
set -euo pipefail

INSTANCE_NAME="al2023-minimal"
SG_NAME="al2023-min-sg"

# 1. Find all non-terminated instances with the lab Name tag
INSTANCE_IDS=$(aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=$INSTANCE_NAME" \
            "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query 'Reservations[].Instances[].InstanceId' \
  --output text)

# 2. Terminate instances and wait until fully terminated
if [ -n "$INSTANCE_IDS" ] && [ "$INSTANCE_IDS" != "None" ]; then
  echo "Terminating instance(s): $INSTANCE_IDS"
  aws ec2 terminate-instances --instance-ids $INSTANCE_IDS > /dev/null
  echo "Waiting for instance(s) to terminate so security group detaches..."
  aws ec2 wait instance-terminated --instance-ids $INSTANCE_IDS
  echo "Instance(s) terminated."
else
  echo "No active instances found with Name=$INSTANCE_NAME."
fi

# 3. Delete the Security Group if it exists
SG_ID=$(aws ec2 describe-security-groups \
  --group-names "$SG_NAME" \
  --query 'SecurityGroups[0].GroupId' \
  --output text 2>/dev/null || true)

if [ -n "$SG_ID" ] && [ "$SG_ID" != "None" ]; then
  aws ec2 delete-security-group --group-id "$SG_ID"
  echo "Deleted Security Group: $SG_NAME ($SG_ID)"
else
  echo "Security Group $SG_NAME not found (already deleted)."
fi
