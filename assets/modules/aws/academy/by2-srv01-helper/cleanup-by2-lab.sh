#!/usr/bin/env bash

# Removes everything launch-startup-lab.sh created: srv01, helper, their volumes,
# and the security group if this lab created it and nothing else uses it.
# chmod 744 teardown-startup-lab.sh     may be needed
# Run with -y to skip the confirmation question.

set -euo pipefail

REGION="us-east-1"
SG_NAME="al2023-min-sg"
LAB_TAG="startup-recovery"

export AWS_DEFAULT_REGION="$REGION"

# 1. Find the lab's instances (any state except terminated)
IDS=$(aws ec2 describe-instances \
  --filters "Name=tag:Lab,Values=$LAB_TAG" \
            "Name=instance-state-name,Values=pending,running,stopping,stopped,shutting-down" \
  --query 'Reservations[].Instances[].InstanceId' \
  --output text)

# 2. Find the lab's volumes, including one left unattached by an interrupted Task 6
VOLS=$(aws ec2 describe-volumes \
  --filters "Name=tag:Lab,Values=$LAB_TAG" \
  --query 'Volumes[].VolumeId' \
  --output text)

echo "Instances to terminate: ${IDS:-none}"
echo "Volumes to delete:      ${VOLS:-none}"

if [ -z "$IDS" ] && [ -z "$VOLS" ]; then
  echo "Nothing to remove for the $LAB_TAG lab."
else
  if [ "${1:-}" != "-y" ]; then
    read -r -p "Type yes to delete these permanently: " ANSWER
    if [ "$ANSWER" != "yes" ]; then
      echo "Cancelled. Nothing was changed."
      exit 0
    fi
  fi

  # 3. Terminate the instances and wait until they are gone
  if [ -n "$IDS" ]; then
    # shellcheck disable=SC2086   # space-separated list on purpose
    aws ec2 terminate-instances --instance-ids $IDS > /dev/null
    echo "Terminating instances..."
    # shellcheck disable=SC2086
    aws ec2 wait instance-terminated --instance-ids $IDS
    echo "Instances terminated."
  fi

  # 4. Delete any lab volume still left. A root volume moved in Task 6 is no longer
  #    deleted with its instance, because attaching it again resets "delete on termination".
  for VOL in $(aws ec2 describe-volumes \
      --filters "Name=tag:Lab,Values=$LAB_TAG" \
      --query 'Volumes[].VolumeId' --output text); do
    STATE=$(aws ec2 describe-volumes --volume-ids "$VOL" --query 'Volumes[0].State' --output text 2>/dev/null || echo "gone")
    if [ "$STATE" = "in-use" ]; then
      echo "Volume $VOL is attached to an instance outside this lab; detach it, then run this script again."
    elif [ "$STATE" = "available" ]; then
      aws ec2 delete-volume --volume-id "$VOL"
      echo "Deleted volume: $VOL"
    fi
  done
fi

# 5. Delete the security group only if this lab created it and nothing else still uses it
SG_ID=$(aws ec2 describe-security-groups \
  --group-names "$SG_NAME" \
  --query 'SecurityGroups[0].GroupId' \
  --output text 2>/dev/null || true)

if [ -z "$SG_ID" ] || [ "$SG_ID" = "None" ]; then
  echo "Security Group $SG_NAME not found; nothing to delete."
else
  SG_LAB=$(aws ec2 describe-security-groups \
    --group-ids "$SG_ID" \
    --query "SecurityGroups[0].Tags[?Key=='Lab'].Value | [0]" \
    --output text)
  IN_USE=$(aws ec2 describe-network-interfaces \
    --filters "Name=group-id,Values=$SG_ID" \
    --query 'length(NetworkInterfaces)' \
    --output text)

  if [ "$SG_LAB" != "$LAB_TAG" ]; then
    echo "Keeping Security Group $SG_ID: it was not created by this lab."
  elif [ "$IN_USE" != "0" ]; then
    echo "Keeping Security Group $SG_ID: $IN_USE network interface(s) still use it."
  else
    aws ec2 delete-security-group --group-id "$SG_ID"
    echo "Deleted Security Group: $SG_ID"
  fi
fi

echo "Teardown complete."
