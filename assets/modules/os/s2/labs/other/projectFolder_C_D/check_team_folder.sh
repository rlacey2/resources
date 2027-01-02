#!/bin/bash
# LECTURER ONLY: this file shows the answers to Parts C and D.
# Runs the 8 tests from "Build the Team Folder" on a student's instance.
#
#   bash check_team_folder.sh
#
# It uses its own temporary files and removes them at the end. It does not
# change the student's files, users or permissions.

# For a repeat sitting, change the names here.
GROUP=designers
MEMBER1=maria
MEMBER2=liam
OUTSIDER=noah
FOLDER=/mnt/studio/website

export LC_ALL=C
passed_c=0; passed_d=0; message="hello.txt not found"

clean() { tr -cd '\n\t -~' | head -n 6 | cut -c1-200; }

# try USER COMMAND...  runs a command as that user; sets $out and $status
try() {
  local user=$1; shift
  echo "  Command: sudo -u $user $*" | sed "s/$tag/check/g"
  out=$(sudo -n -u "$user" "$@" </dev/null 2>&1); status=$?
  show
}
show() { [ -z "$out" ] && echo "  Output:  (none)" || printf '%s\n' "$out" | clean | sed "s/$tag/check/g; s/^/  Output:  /"; }

# result PART yes|no REASON
result() {
  if [ "$2" = yes ]; then
    echo "  Result:  PASS"
    if [ "$1" = C ]; then passed_c=$((passed_c + 1)); else passed_d=$((passed_d + 1)); fi
  else echo "  Result:  FAIL - $3"; fi
  echo
}
have_user() { id "$1" >/dev/null 2>&1; }
refused() { [ $status -ne 0 ] && [[ $out == *"Permission denied"* ]]; }
cleanup() { sudo -n rm -f -- "$FOLDER/$tag-hello.txt" "$FOLDER/$tag-member.txt" "$FOLDER/$tag-outsider.txt" </dev/null; }


# Ask EC2 for one of this instance's addresses; prints nothing if there is none.
ec2_address() {
  local token
  token=$(curl -s -f --noproxy '*' --max-time 2 -X PUT http://169.254.169.254/latest/api/token \
    -H "X-aws-ec2-metadata-token-ttl-seconds: 60" </dev/null 2>/dev/null) || return 0
  curl -s -f --noproxy '*' --max-time 2 -H "X-aws-ec2-metadata-token: $token" \
    "http://169.254.169.254/latest/meta-data/$1" </dev/null 2>/dev/null | grep -Eox '[0-9]{1,3}(\.[0-9]{1,3}){3}'
}

summary() {
  local private public
  private=$(ec2_address local-ipv4); public=$(ec2_address public-ipv4)
  [ -n "$private" ] || private=$(hostname -I 2>/dev/null | awk '{print $1}')
  echo "=============================================================="
  echo " SUMMARY"
  echo " Date:        $(date '+%Y-%m-%d %H:%M:%S %Z')"
  echo " Private IP:  ${private:-not available}"
  echo " Public IP:   ${public:-not available}"
  echo " Message:     $message"
  echo " Part C:      $passed_c of 5"
  echo " Part D:      $passed_d of 3"
  echo " TOTAL:       $((passed_c + passed_d)) of 8"
  echo "=============================================================="
}

main() {
  sudo -n true 2>/dev/null || { echo "Run this as ec2-user, or another user who can use sudo."; exit 2; }
  cd / || exit 2
  tag="check$$-$RANDOM"
  local hello="$FOLDER/$tag-hello.txt" mine="$FOLDER/$tag-member.txt" theirs="$FOLDER/$tag-outsider.txt"

  echo "=============================================================="
  echo " Team Folder check"
  echo "=============================================================="
  if ! sudo -n test -d "$FOLDER" || sudo -n test -L "$FOLDER"; then
    echo "The folder $FOLDER does not exist, so no tests were run."; summary; exit 1
  fi
  trap cleanup EXIT

  echo "Folder:            $(sudo -n ls -ld "$FOLDER" | clean)"
  for u in $MEMBER1 $MEMBER2 $OUTSIDER; do
    if have_user "$u"; then printf '%-18s %s\n' "$u:" "$(id -nG "$u")"; else printf '%-18s %s\n' "$u:" "USER DOES NOT EXIST"; fi
  done
  if sudo -n test -f "$FOLDER/hello.txt"; then
    echo "Student's file:    $(sudo -n ls -l "$FOLDER/hello.txt" | clean)"
    message=$(sudo -n head -c 200 "$FOLDER/hello.txt" | clean | head -n 1)
    echo "Student's message: $message"
  else echo "Student's file:    hello.txt NOT FOUND"; fi
  echo

  echo "--- PART C: group members ------------------------------------"
  echo "Test 1: $MEMBER1 creates a file (should be allowed)"
  echo "  Command: echo \"hello from the check\" | sudo -u $MEMBER1 tee $FOLDER/check-hello.txt"
  out=$(echo "hello from the check" | sudo -n -u "$MEMBER1" tee "$hello" 2>&1); show
  # tee prints the message even when saving fails, so look for the file itself
  if [ "$(sudo -n cat "$hello" 2>/dev/null)" = "hello from the check" ]; then made=yes; else made=no; fi
  result C $made "the file was not saved"

  echo "Test 2: $MEMBER2 reads the file (should be allowed)"
  if [ $made = yes ]; then
    try "$MEMBER2" cat "$hello"
    [ "$status" = 0 ] && [ "$out" = "hello from the check" ] && ok=yes || ok=no
    result C $ok "$MEMBER2 could not read it"
  else result C no "there is no file to read, because Test 1 failed"; fi

  echo "Test 3: $MEMBER2 creates a file (should be allowed)"
  try "$MEMBER2" touch "$mine"
  sudo -n test -f "$mine" && made2=yes || made2=no
  result C $made2 "the file was not created"

  echo "Test 4: both new files belong to $GROUP (should be yes)"
  if [ $made = yes ] && [ $made2 = yes ]; then
    echo "  Command: sudo ls -l $FOLDER"
    out=$(sudo -n ls -l "$hello" "$mine" 2>&1); show
    [ "$(sudo -n stat -c %G "$hello" "$mine" | sort -u)" = "$GROUP" ] && ok=yes || ok=no
    result C $ok "wrong group: is SGID missing?"
  else result C no "Test 1 or Test 3 did not make a file"; fi

  echo "Test 5: $MEMBER2 deletes ${MEMBER1}'s file (should be refused)"
  if [ $made = yes ]; then
    try "$MEMBER2" rm -f "$hello"
    if ! sudo -n test -f "$hello"; then result C no "the file was deleted: is the sticky bit missing?"
    elif [[ $out == *"Operation not permitted"* ]]; then result C yes
    else result C no "refused for the wrong reason: $MEMBER2 cannot use the folder"; fi
  else result C no "there is no file to delete, because Test 1 failed"; fi

  echo "--- PART D: non-member ---------------------------------------"
  # Test 7 needs a readable file, even if Test 1 failed or Test 5 deleted it
  sudo -n test -f "$hello" || { echo "hello from the check" | sudo -n tee "$hello" >/dev/null; sudo -n chmod 644 "$hello"; }
  if have_user "$OUTSIDER"; then
    echo "Test 6: $OUTSIDER lists the folder (should be refused)"
    try "$OUTSIDER" ls "$FOLDER"
    refused && ok=yes || ok=no; result D $ok "$OUTSIDER can see inside"

    echo "Test 7: $OUTSIDER reads the file (should be refused)"
    try "$OUTSIDER" cat "$hello"
    refused && ok=yes || ok=no; result D $ok "$OUTSIDER can read it"

    echo "Test 8: $OUTSIDER creates a file (should be refused)"
    try "$OUTSIDER" touch "$theirs"
    refused && ! sudo -n test -e "$theirs" && ok=yes || ok=no; result D $ok "$OUTSIDER can create files"
  else
    for t in 6 7 8; do echo "Test $t"; result D no "the user $OUTSIDER does not exist"; done
  fi

  summary
}
main
