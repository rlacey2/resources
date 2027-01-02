#!/bin/bash
# Mystery Disks: set-up and check for the practical assessment.
# Made by make_version.sh. To make a repeat version, run that script again.
#
# Run it straight from the web, without sudo:
#   curl -fsS LINK | bash -s start              set up (once, before the clock starts)
#   curl -fsS LINK | bash -s answer RX-123456   give the rescue code, with the archive still mounted
#   curl -fsS LINK | bash -s check              show the result screen
#   curl -fsS LINK | bash -s again              start again with fresh disks
#
# This file does not contain the rescue code, only a one-way fingerprint of it.

BASE="https://raw.githubusercontent.com/rlacey2/resources/main/assets/modules/os/s2/labs/images"
# One line for each pack: file name, SHA-256 of disk_a and disk_b, salt, fingerprint of the code
packs() { cat << 'END'
mystery_disks_class_9f0175b81eab.tar.gz 7de05a676f23d23af7be623c3fdcb3747ca59480db008f67a66a91b22927b511 995f75176e503cac1e374f098f36afcf086bc7e6162536e47772fb0137891601 290c3cf70d7644b2 691bc756279637cf0f55d4be432ff5b951b6c464d49788c81558543257eafdd5
END
}

TASK=$HOME/mystery
PLACE=/mnt/mystery
SAFE=/var/lib/mystery-task
CARD=$SAFE/card
export LC_ALL=C.UTF-8

card() { sudo sed -n "s/^$1=//p" "$CARD" 2>/dev/null | tail -n 1; }
put() { sudo sed -i "/^$1=/d" "$CARD"; echo "$1=$2" | sudo tee -a "$CARD" > /dev/null; }
need_card() {
  sudo test -f "$CARD" || { echo "The task is not set up yet. Run the start command first."; exit 1; }
  read -r PACK SUM_A SUM_B SALT KEY < <(packs | awk -v p="$(card pack)" '$1 == p')
  [ -n "$KEY" ] || { echo "This link is for a different version of the assessment. Check the link."; exit 1; }
}
sum_of() { sha256sum "$1" 2>/dev/null | cut -d' ' -f1; }
fingerprint() { python3 -c 'import hashlib,sys; print(hashlib.pbkdf2_hmac("sha256", sys.argv[1].encode(), sys.argv[2].encode(), 300000).hex())' "$1" "$SALT"; }

# Loop devices that hold one of the two disks, and the folders where they are mounted
our_loops() { sudo losetup -l -n -O NAME,BACK-FILE | awk -v d="$TASK/disk_" 'index($2, d) == 1 {print $1}'; }
our_mounts() { local l; for l in $(our_loops); do findmnt -rn -o TARGET -S "$l"; done; }

unpack() {
  sudo cat "$SAFE/pack.tar.gz" | tar -xzf - -C "$TASK" disk_a.img disk_b.img
  [ "$(sum_of "$TASK/disk_a.img")" = "$SUM_A" ] && [ "$(sum_of "$TASK/disk_b.img")" = "$SUM_B" ]
}

start() {
  if sudo test -f "$CARD" && [ -z "$(packs | awk -v p="$(card pack)" '$1 == p')" ]; then
    echo "An earlier version of this task is set up here. Use a fresh instance, or run these two commands and then start again:"
    echo "  mv ~/mystery ~/mystery_old"; echo "  sudo rm $CARD"; exit 1
  fi
  if sudo test -f "$CARD"; then echo "Already set up, in the folder $TASK. To begin again with fresh disks, use: again"; exit 1; fi
  if [ -e "$TASK" ]; then echo "There is already something called $TASK. Rename it first, then run start again."; exit 1; fi
  local id="" name="" tool package
  while [[ ! $id =~ ^[A-Za-z0-9-]{3,20}$ ]]; do read -rp "Your student ID (letters and numbers only): " id < /dev/tty || exit 1; done
  while [ -z "$name" ]; do read -rp "Your name: " name < /dev/tty || exit 1; name=$(tr -d '\000-\037\177' <<< "$name" | cut -c1-50); done
  echo "Getting ready. This can take a minute..."
  for tool in lsof tar python3 mkfs.ext4; do
    if [ $tool = mkfs.ext4 ]; then package=e2fsprogs; else package=$tool; fi
    sudo which $tool > /dev/null 2>&1 || sudo dnf install -y -q $package > /dev/null 2>&1 < /dev/null
    sudo which $tool > /dev/null 2>&1 || { echo "Could not install $tool. Tell your lecturer."; exit 1; }
  done
  # With several packs, each student gets one at random
  read -r PACK SUM_A SUM_B SALT KEY < <(packs | shuf -n 1)
  sudo mkdir -p "$SAFE"; sudo chmod 700 "$SAFE"
  curl -fsS "$BASE/$PACK" < /dev/null | sudo tee "$SAFE/pack.tar.gz" > /dev/null
  mkdir -p "$TASK"
  if ! unpack; then
    rm -f "${TASK:?}/disk_a.img" "${TASK:?}/disk_b.img"; rmdir "$TASK"
    echo "The disks could not be downloaded from $BASE/$PACK"; echo "Tell your lecturer."; exit 1
  fi
  printf 'id=%s\nname=%s\npack=%s\ntried=0\n' "$id" "$name" "$PACK" | sudo tee "$CARD" > /dev/null
  echo; echo "Ready, $name. Your two disks are in $TASK. Wait for the clock to start."
}

answer() {
  need_card
  local code=${1^^} source options file safe=no
  [[ $code =~ ^[0-9]{6}$ ]] && code=RX-$code
  [[ $code =~ ^RX-[0-9]{6}$ ]] || { echo "A rescue code looks like RX-123456. Type it after the word answer."; exit 1; }
  read -r source options < <(findmnt -rn -o SOURCE,OPTIONS -M "$PLACE" | tail -n 1)
  file=$(sudo losetup -n -O BACK-FILE "$source" 2>/dev/null)
  case "$file" in
    "$TASK/disk_a.img"|"$TASK/disk_b.img") ;;
    *) echo "Neither of your disks is mounted at $PLACE. Keep the archive mounted there, then give the code again."; exit 1 ;;
  esac
  if [ "$(sudo blkid -s LABEL -o value "$source")" != ARCHIVE ]; then
    echo "The disk that is mounted at $PLACE is not the archive."; exit 1
  fi
  [[ ",$options," == *,ro,* ]] && safe=yes
  if [ "$(fingerprint "$code")" != "$KEY" ]; then
    put tried $(( $(card tried) + 1 ))
    echo "$code is not the genuine rescue code. Look again at how the genuine receipt is named."; exit 1
  fi
  put code "$code"; put safe $safe
  echo "$code is the genuine rescue code."
  [ $safe = yes ] || echo "But the archive is mounted so that it can be changed."
  # The Records Office now reads the archive, so it is busy and can't be unmounted yet
  if [ -z "$(card busy)" ]; then
    file=$(sudo find "$PLACE" -type f -name '*.txt' -not -path '*/.*' 2>/dev/null | shuf -n 1)
    sudo systemd-run --quiet --collect --unit="records-office-$RANDOM" --description="Records Office reader" \
      -p User=nobody "$(command -v tail)" -n 0 -f "$file" && put busy yes
    echo; echo "The Records Office has just opened a file on the archive. Now finish the job:"
    echo "unmount the archive, and detach both disks."
  fi
}

again() {
  need_card
  local u m l
  for u in $(systemctl list-units 'records-office-*' --no-legend --plain | awk '{print $1}'); do sudo systemctl stop "$u"; done
  for m in $(our_mounts | sort -ru); do
    sudo umount "$m" || { echo "Something is still using $m. Close it (sudo lsof $m shows what it is), then try again."; exit 1; }
  done
  for l in $(our_loops); do sudo losetup -d "$l"; done
  mkdir -p "$TASK"
  rm -f "${TASK:?}/disk_a.img" "${TASK:?}/disk_b.img"
  unpack || { echo "The disks could not be unpacked. Tell your lecturer."; exit 1; }
  sudo sed -i -e '/^code=/d' -e '/^safe=/d' -e '/^busy=/d' -e '/^green=/d' -e '/^amber=/d' "$CARD"
  echo "You have two fresh disks in $TASK. Nothing is mounted or attached. Begin again at Step 1."
}

ec2_address() {
  local token
  token=$(curl -s -f --noproxy '*' --max-time 2 -X PUT http://169.254.169.254/latest/api/token \
    -H "X-aws-ec2-metadata-token-ttl-seconds: 60" 2>/dev/null) || return 0
  curl -s -f --noproxy '*' --max-time 2 -H "X-aws-ec2-metadata-token: $token" \
    "http://169.254.169.254/latest/meta-data/$1" 2>/dev/null | grep -Eox '[0-9]{1,3}(\.[0-9]{1,3}){3}'
}

check() {
  need_card
  local one=no two=no three=no four=no done=0 i result private public n1="" n3="" n4="" a b loops mounts
  echo "Checking the disks. This takes a few seconds..."
  a=$(sum_of "$TASK/disk_a.img"); b=$(sum_of "$TASK/disk_b.img")
  loops=$(our_loops | wc -l); mounts=$(our_mounts | wc -l)
  if [ -n "$(card code)" ] && [ "$(fingerprint "$(card code)")" = "$KEY" ]; then
    two=yes
    if [ "$(card safe)" = yes ]; then one=yes; else n1="it was mounted so that it could be changed"; fi
    if [ "$a" = "$SUM_A" ] && [ "$b" = "$SUM_B" ]; then three=yes
    elif [ "$a" = "$SUM_A" ]; then n3="disk_b is not as you received it"
    elif [ "$b" = "$SUM_B" ]; then n3="disk_a is not as you received it"
    else n3="neither disk is as you received it"; fi
    if [ "$mounts" != 0 ]; then n4="a disk is still mounted"
    elif [ "$loops" != 0 ]; then n4="nothing is mounted, but a disk is still attached"
    else four=yes; fi
  fi
  for i in $one $two $three $four; do if [ "$i" = yes ]; then done=$((done + 1)); fi; done
  if [ $done = 4 ]; then result=green
  elif [ $two = yes ] && [ $done -ge 2 ]; then result=amber
  else result=red; fi
  if [ $result != red ] && [ -z "$(card amber)" ]; then put amber "$(date '+%H:%M:%S')"; fi
  if [ $result = green ] && [ -z "$(card green)" ]; then put green "$(date '+%H:%M:%S')"; fi
  private=$(ec2_address local-ipv4); public=$(ec2_address public-ipv4)
  [ -n "$private" ] || private=$(hostname -I 2>/dev/null | awk '{print $1}')

  case $result in
    green) colour='\033[1;97;42m' ;;
    amber) colour='\033[1;38;5;16;48;5;214m' ;;     # black on amber
    red)   colour='\033[1;97;41m' ;;
  esac
  band() { printf "${colour}%-68s\033[0m\n" "$1"; }
  echo; band ""
  if [ $result = green ]; then
    band "      ########     ###      ######    ######  "
    band "      ##     ##   ## ##    ##    ##  ##    ## "
    band "      ##     ##  ##   ##   ##        ##       "
    band "      ########  ##     ##   ######    ######  "
    band "      ##        #########        ##        ## "
    band "      ##        ##     ##  ##    ##  ##    ## "
    band "      ##        ##     ##   ######    ######  "
  elif [ $result = amber ]; then
    band "      ######     ###    ######   #######  ####    ###    ##      "
    band "      ##   ##   ## ##   ##   ##    ##      ##    ## ##   ##      "
    band "      ##   ##  ##   ##  ##   ##    ##      ##   ##   ##  ##      "
    band "      ######   ##   ##  ######     ##      ##   ##   ##  ##      "
    band "      ##       #######  ## ##      ##      ##   #######  ##      "
    band "      ##       ##   ##  ##  ##     ##      ##   ##   ##  ##      "
    band "      ##       ##   ##  ##   ##    ##     ####  ##   ##  ####### "
  else
    band "      ##    ##  #######  ########    ##    ## ######## ######## "
    band "      ###   ## ##     ##    ##        ##  ##  ##          ##    "
    band "      ####  ## ##     ##    ##         ####   ##          ##    "
    band "      ## ## ## ##     ##    ##          ##    ######      ##    "
    band "      ##  #### ##     ##    ##          ##    ##          ##    "
    band "      ##   ### ##     ##    ##          ##    ##          ##    "
    band "      ##    ##  #######     ##          ##    ########    ##    "
  fi
  band ""; echo
  line() { if [ "$1" = yes ]; then printf '  \033[1;32m[ DONE  ]\033[0m %s\n' "$2"; else printf '  \033[1;31m[ TO DO ]\033[0m %s\n' "$2"; fi; }
  note() { [ -n "$1" ] && echo "              ($1)"; }
  line $one   "1. The archive was mounted safely, read-only";   note "$n1"
  line $two   "2. The rescue code is right"
  line $three "3. Both disks are unchanged";                    note "$n3"
  line $four  "4. Everything is unmounted and detached";        note "$n4"
  [ $two = no ] && echo "              (every step needs the rescue code first)"
  echo
  echo "  Steps done:   $done of 4"
  echo "  Student:      $(card id)  $(card name)"
  echo "  Wrong codes:  $(card tried)"
  echo "  Date:         $(date '+%Y-%m-%d %H:%M:%S %Z')"
  [ -n "$(card amber)" ] && echo "  Amber at:     $(card amber)"
  [ -n "$(card green)" ] && echo "  Green at:     $(card green)"
  echo "  Private IP:   ${private:-not available}"
  echo "  Public IP:    ${public:-not available}"
  echo "  Disks:        $PACK"
  echo
}

main() {
  if [ "$(id -u)" = 0 ] && [ -n "$SUDO_USER" ]; then echo "Run this command without sudo."; exit 1; fi
  case "$1" in
    start) start ;;
    answer) answer "$2" ;;
    check) check ;;
    again) again ;;
    *) echo "Use: start, answer RX-123456, check, or again"; exit 1 ;;
  esac
}
main "$@"
