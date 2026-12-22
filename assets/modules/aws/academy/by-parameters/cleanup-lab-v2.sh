#!/usr/bin/env bash

# Removes instances created by launch-startup-lab-v2.sh, with their volumes,
# and the security group if this lab created it and nothing else uses it.
# chmod 744 teardown-startup-lab-v2.sh     may be needed
#
# Usage:
#   ./teardown-startup-lab-v2.sh                   remove srv01 only (default)
#   ./teardown-startup-lab-v2.sh --helper          remove helper only
#   ./teardown-startup-lab-v2.sh --both            remove srv01 and helper
#
# Options (combine with any of the above):
#   --name NAME          server name               (default: srv01)
#   --helper-name NAME   helper name               (default: helper)
#   --sg NAME            security group name       (default: al2023-min-sg)
#   -y                   do not ask for confirmation
#   -h, --help           show this help

set -euo pipefail

REGION="us-east-1"
LAB_TAG="startup-recovery"

MODE="server"
SERVER_NAME="srv01"
HELPER_NAME="helper"
SG_NAME="al2023-min-sg"
ASSUME_YES="no"

usage() { sed -n '3,18p' "$0" | sed 's/^# \{0,1\}//'; }

die() { echo "Error: $*" >&2; echo "Run with --help for usage." >&2; exit 1; }

# 1. Read the parameters
while [ $# -gt 0 ]; do
  case "$1" in
    --helper)      [ "$MODE" = "both" ] && die "use --helper or --both, not both"; MODE="helper" ;;
    --both)        [ "$MODE" = "helper" ] && die "use --helper or --both, not both"; MODE="both" ;;
    --name)        [ -n "${2:-}" ] || die "--name needs a value"; SERVER_NAME="$2"; shift ;;
    --helper-name) [ -n "${2:-}" ] || die "--helper-name needs a value"; HELPER_NAME="$2"; shift ;;
    --sg)          [ -n "${2:-}" ] || die "--sg needs a value"; SG_NAME="$2"; shift ;;
    -y)            ASSUME_YES="yes" ;;
    -h|--help)     usage; exit 0 ;;
    *)             die "unknown parameter: $1" ;;
  esac
  shift
done

case "$MODE" in
  server) NAMES=("$SERVER_NAME") ;;
  helper) NAMES=("$HELPER_NAME") ;;
  both)   NAMES=("$SERVER_NAME" "$HELPER_NAME") ;;
esac

export AWS_DEFAULT_REGION="$REGION"

# 2. Find the chosen instances (any state except terminated) and their volumes,
#    including a root volume left unattached by an interrupted Task 6
IDS=()
VOLS=()
for NAME in "${NAMES[@]}"; do
  for ID in $(aws ec2 describe-instances \
      --filters "Name=tag:Name,Values=$NAME" "Name=tag:Lab,Values=$LAB_TAG" \
                "Name=instance-state-name,Values=pending,running,stopping,stopped,shutting-down" \
      --query 'Reservations[].Instances[].InstanceId' --output text); do
    IDS+=("$ID")
  done
  for VOL in $(aws ec2 describe-volumes \
      --filters "Name=tag:Name,Values=$NAME-root" "Name=tag:Lab,Values=$LAB_TAG" \
      --query 'Volumes[].VolumeId' --output text); do
    VOLS+=("$VOL")
  done
done

echo "Removing: ${NAMES[*]}"
echo "Instances to terminate: ${IDS[*]:-none}"
echo "Volumes to delete:      ${VOLS[*]:-none}"

if [ ${#IDS[@]} -eq 0 ] && [ ${#VOLS[@]} -eq 0 ]; then
  echo "Nothing to remove."
else
  if [ "$ASSUME_YES" != "yes" ]; then
    read -r -p "Type yes to delete these permanently: " ANSWER
    if [ "$ANSWER" != "yes" ]; then
      echo "Cancelled. Nothing was changed."
      exit 0
    fi
  fi

  # 3. Terminate the instances and wait until they are gone
  if [ ${#IDS[@]} -gt 0 ]; then
    aws ec2 terminate-instances --instance-ids "${IDS[@]}" > /dev/null
    echo "Terminating instances..."
    aws ec2 wait instance-terminated --instance-ids "${IDS[@]}"
    echo "Instances terminated."
  fi

  # 4. Delete any of their volumes still left. A root volume moved in Task 6 is no longer
  #    deleted with its instance, because attaching it again resets "delete on termination".
  for VOL in "${VOLS[@]}"; do
    STATE=$(aws ec2 describe-volumes --volume-ids "$VOL" --query 'Volumes[0].State' --output text 2>/dev/null || echo "gone")
    if [ "$STATE" = "in-use" ]; then
      echo "Volume $VOL is still attached to another instance (Task 6?); detach it, then run this again."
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
    echo "Keeping Security Group $SG_ID ($SG_NAME): it was not created by this lab."
  elif [ "$IN_USE" != "0" ]; then
    echo "Keeping Security Group $SG_ID ($SG_NAME): $IN_USE network interface(s) still use it."
  else
    aws ec2 delete-security-group --group-id "$SG_ID"
    echo "Deleted Security Group: $SG_ID ($SG_NAME)"
  fi
fi

echo "Teardown complete."
