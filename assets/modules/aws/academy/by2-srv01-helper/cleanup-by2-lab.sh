#!/usr/bin/env bash

# Removes everything launch-by2-lab.sh created: srv01, helper, their disks,
# and the lab's security group.
# chmod 744 cleanup-by2-lab.sh     may be needed
# Run with -y to skip the confirmation question.

set -euo pipefail

REGION="us-east-1"
LAB_TAG="startup-recovery"          # must match launch-by2-lab.sh

export AWS_DEFAULT_REGION="$REGION"
export AWS_PAGER=""

# Find the lab's disks, including one left unattached by an interrupted Task 6
find_volumes() {
  aws ec2 describe-volumes \
    --filters "Name=tag:Lab,Values=$LAB_TAG" \
    --query 'Volumes[].VolumeId' \
    --output text
}

# 1. Find the lab's instances (any state except terminated), disks and security group
IDS=$(aws ec2 describe-instances \
  --filters "Name=tag:Lab,Values=$LAB_TAG" \
            "Name=instance-state-name,Values=pending,running,stopping,stopped,shutting-down" \
  --query 'Reservations[].Instances[].InstanceId' \
  --output text)

VOLS=$(find_volumes)

SG_IDS=$(aws ec2 describe-security-groups \
  --filters "Name=tag:Lab,Values=$LAB_TAG" \
  --query 'SecurityGroups[].GroupId' \
  --output text)

if [ -z "$IDS" ] && [ -z "$VOLS" ] && [ -z "$SG_IDS" ]; then
  echo "Nothing to remove for the $LAB_TAG lab."
  exit 0
fi

echo "Instances to terminate:   ${IDS:-none}"
echo "Volumes to delete:        ${VOLS:-none}"
echo "Security group to delete: ${SG_IDS:-none}"

if [ "${1:-}" != "-y" ]; then
  read -r -p "Type yes to delete these permanently: " ANSWER
  if [ "$ANSWER" != "yes" ]; then
    echo "Cancelled. Nothing was changed."
    exit 0
  fi
fi

# 2. Terminate the instances and wait until they are gone
if [ -n "$IDS" ]; then
  # shellcheck disable=SC2086   # space-separated list on purpose
  aws ec2 terminate-instances --instance-ids $IDS > /dev/null
  echo "Terminating instances..."
  # shellcheck disable=SC2086
  aws ec2 wait instance-terminated --instance-ids $IDS
  echo "Instances terminated."
fi

# 3. Delete any lab disk still left. A root volume moved in Task 6 is no longer
#    deleted with its instance, because attaching it again resets "delete on termination".
for VOL in $(find_volumes); do
  STATE=$(aws ec2 describe-volumes --volume-ids "$VOL" --query 'Volumes[0].State' --output text 2>/dev/null || echo "gone")
  if [ "$STATE" = "in-use" ]; then
    echo "Keeping volume $VOL: it is attached to an instance outside this lab. Detach it, then run this script again."
  elif [ "$STATE" = "available" ]; then
    aws ec2 delete-volume --volume-id "$VOL"
    echo "Deleted volume: $VOL"
  fi
done

# 4. Delete the security group, unless something outside this lab still uses it
for SG_ID in $SG_IDS; do
  IN_USE=$(aws ec2 describe-network-interfaces \
    --filters "Name=group-id,Values=$SG_ID" \
    --query 'length(NetworkInterfaces)' \
    --output text)

  if [ "$IN_USE" != "0" ]; then
    echo "Keeping Security Group $SG_ID: $IN_USE network interface(s) still use it. Run this script again when they are gone."
  else
    aws ec2 delete-security-group --group-id "$SG_ID"
    echo "Deleted Security Group: $SG_ID"
  fi
done

echo "Cleanup complete."
