#!/bin/bash
# srv01.sh: launcher and check for the Operating System Monitoring assessment.
#
# All the load comes from public programs: stress, tail and the Python web server.
# Which program misbehaves is chosen at random every time, so reading this file
# does not show the answer. The check stores no answers either: it measures the
# server as it is now.
#
# Run it straight from the web, so that there is no copy to edit:
#   curl -fsS LINK | bash -s start      set up (once, before the clock starts)
#   curl -fsS LINK | bash -s check      show the result screen
#   curl -fsS LINK | bash -s again 1    launch problem 1 again (or 2, 3, 4 or all)

CARD=/var/lib/srv01-task/card
export LC_ALL=C.UTF-8

card() { sudo sed -n "s/^$1=//p" "$CARD" 2>/dev/null | tail -n 1; }
need_card() { sudo test -f "$CARD" || { echo "The task is not set up yet. Run the start command first."; exit 1; }; }

# launch KIND PROPERTY COMMAND...  start one background job with a meaningless name
launch() {
  local kind=$1 extra=$2; shift 2
  sudo systemd-run --quiet --collect --description="srv01 job" \
    --unit="job-$kind-$(od -An -N4 -tx4 /dev/urandom | tr -d ' ')" \
    -p User=nobody -p WorkingDirectory=/ -p RuntimeMaxSec=3h -p "$extra" "$@"
}
units() { systemctl list-units "job-$1-*" --state=active --no-legend --plain 2>/dev/null | awk '{print $1}'; }
end_jobs() { local u; for u in $(units "$1"); do sudo systemctl stop "$u"; done; }
mixed() { printf '%s\n' "$@" | shuf; }          # the same jobs, in random order

problem_1() { # three CPU jobs: two may use only a little, one has no limit
  local q; end_jobs a
  for q in $(mixed 4% 6% none); do
    if [ $q = none ]; then launch a Nice=0 "$(command -v stress)" --cpu 1
    else launch a CPUQuota=$q "$(command -v stress)" --cpu 1; fi
  done
}
problem_2() { # three memory jobs: one holds far more than the others
  local m; end_jobs b
  for m in $(mixed 15M 20M 260M); do launch b Nice=0 "$(command -v stress)" --vm 1 --vm-bytes "$m" --vm-hang 0; done
}
problem_3() { # three programs follow a log; the biggest log is then deleted
  local n big; end_jobs c
  sudo mkdir -p /var/labdata; sudo chmod 755 /var/labdata
  big=$(shuf -n 1 -e orders visits search)
  for n in $(mixed orders visits search); do
    if [ "$n" = "$big" ]; then sudo fallocate -l 1G "/var/labdata/$n.log"
    else echo "all is well" | sudo tee "/var/labdata/$n.log" > /dev/null; fi
    sudo chmod 644 "/var/labdata/$n.log"
    launch c Nice=0 "$(command -v tail)" -n 0 -f "/var/labdata/$n.log"
  done
  sleep 1
  case $big in
    orders) sudo rm -f /var/labdata/orders.log ;;
    visits) sudo rm -f /var/labdata/visits.log ;;
    search) sudo rm -f /var/labdata/search.log ;;
  esac
}
problem_4() { # three web servers: 8080 is approved, one is private, one is not approved
  local p port; end_jobs d
  sudo mkdir -p /var/labdata/web; sudo chmod 755 /var/labdata /var/labdata/web
  port=$(shuf -i 8100-8199 -n 1)
  for p in $(mixed "8080:0.0.0.0" "8090:127.0.0.1" "$port:0.0.0.0"); do
    launch d Nice=0 /usr/bin/python3 -m http.server "${p%%:*}" --bind "${p#*:}" --directory /var/labdata/web
  done
}

start() {
  if sudo test -f "$CARD"; then echo "Already set up. To launch every problem again, use: again all"; exit 1; fi
  local id="" name="" free tool package
  while [[ ! $id =~ ^[A-Za-z0-9-]{3,20}$ ]]; do read -rp "Your student ID (letters and numbers only): " id < /dev/tty || exit 1; done
  while [ -z "$name" ]; do read -rp "Your name: " name < /dev/tty || exit 1; name=$(tr -d '\000-\037\177' <<< "$name" | cut -c1-50); done
  for tool in stress lsof ss python3; do
    if [ $tool = ss ]; then package=iproute; else package=$tool; fi
    sudo which $tool > /dev/null 2>&1 || sudo dnf install -y -q $package > /dev/null 2>&1 < /dev/null
    sudo which $tool > /dev/null 2>&1 || { echo "Could not install $tool. Tell your lecturer."; exit 1; }
  done
  free=$(free -m | awk '/^Mem/{print $7}')
  [ "$free" -ge 400 ] || { echo "Only $free MB of memory is available. This task needs 400 MB. Tell your lecturer."; exit 1; }
  free=$(df --output=avail -m /var | tail -n 1)
  [ "$free" -ge 1500 ] || { echo "Only $free MB of disk is free. This task needs 1500 MB. Tell your lecturer."; exit 1; }
  problem_1; problem_2; problem_3; problem_4; sleep 1
  sudo mkdir -p "$(dirname "$CARD")"
  printf 'id=%s\nname=%s\n' "$id" "$name" | sudo tee "$CARD" > /dev/null
  echo; echo "Ready, $name. srv01 now has four problems. Wait for the clock to start."
}

again() {
  need_card
  case "$1" in
    1|2|3|4) "problem_$1"; echo "Problem $1 has been launched again, with new PIDs. The others have not been changed." ;;
    all) problem_1; problem_2; problem_3; problem_4; echo "All four problems have been launched again, with new PIDs." ;;
    *) echo "Use: again 1, 2, 3, 4 or all"; exit 1 ;;
  esac
  sudo sed -i -e '/^green=/d' -e '/^amber=/d' "$CARD"
}

ec2_address() {
  local token
  token=$(curl -s -f --noproxy '*' --max-time 2 -X PUT http://169.254.169.254/latest/api/token \
    -H "X-aws-ec2-metadata-token-ttl-seconds: 60" 2>/dev/null) || return 0
  curl -s -f --noproxy '*' --max-time 2 -H "X-aws-ec2-metadata-token: $token" \
    "http://169.254.169.254/latest/meta-data/$1" 2>/dev/null | grep -Eox '[0-9]{1,3}(\.[0-9]{1,3}){3}'
}

# Processes that belong to one job
pids() { local g; g=$(systemctl show -p ControlGroup --value "$1"); sudo find "/sys/fs/cgroup$g" -name cgroup.procs -exec cat {} + 2>/dev/null; }
ticks() { local p t=0 x; for p in $(pids "$1"); do x=$(sed 's/.*) //' "/proc/$p/stat" 2>/dev/null | awk '{print $12+$13}'); t=$((t + ${x:-0})); done; echo $t; }
held() { local p t=0 x; for p in $(pids "$1"); do x=$(awk '/^VmRSS/{print $2}' "/proc/$p/status" 2>/dev/null); t=$((t + ${x:-0})); done; echo $((t / 1024)); }

check() {
  need_card
  local one=no two=no three=no four=no u hog good i done=0 result private public open
  local n1="" n2="" n3="" n4="" lost="a healthy job was stopped, so launch this problem again"
  declare -A first
  echo "Measuring srv01. This takes a few seconds..."

  # 1. No job uses more than 40% of a core, and both healthy jobs still run
  for u in $(units a); do first[$u]=$(ticks "$u"); done
  sleep 3; hog=0; good=0
  for u in "${!first[@]}"; do
    if [ $(( $(ticks "$u") - first[$u] )) -gt $((3 * $(getconf CLK_TCK) * 40 / 100)) ]; then hog=$((hog + 1)); else good=$((good + 1)); fi
  done
  if [ $good -lt 2 ]; then n1=$lost; elif [ $hog = 0 ]; then one=yes; fi

  # 2. No job holds more than 100 MB
  hog=0; good=0
  for u in $(units b); do if [ "$(held "$u")" -gt 100 ]; then hog=$((hog + 1)); else good=$((good + 1)); fi; done
  if [ $good -lt 2 ]; then n2=$lost; elif [ $hog = 0 ]; then two=yes; fi

  # 3. No job keeps a deleted file open
  hog=0; good=0
  for u in $(units c); do
    if for i in $(pids "$u"); do sudo ls -l "/proc/$i/fd" 2>/dev/null; done | grep -q '/var/labdata/.*(deleted)'; then hog=$((hog + 1)); else good=$((good + 1)); fi
  done
  if [ $good -lt 2 ]; then n3=$lost; elif [ $hog = 0 ]; then three=yes; fi

  # 4. Only the approved web server is open to everyone
  open=$(sudo ss -tlnH | awk '{print $4}')
  hog=$(grep -v '^127\.' <<< "$open" | grep -cE ':81[0-9][0-9]$')
  good=0
  grep -qE '^(0\.0\.0\.0|\*):8080$' <<< "$open" && good=$((good + 1))
  grep -q '^127\.0\.0\.1:8090$' <<< "$open" && good=$((good + 1))
  if [ $good -lt 2 ]; then n4=$lost; elif [ "$hog" = 0 ]; then four=yes; fi

  for i in $one $two $three $four; do if [ "$i" = yes ]; then done=$((done + 1)); fi; done
  if [ $done = 4 ]; then result=green
  elif [ $done -ge 2 ] && [ "$three$four" != nono ]; then result=amber
  else result=red; fi
  if [ $result != red ] && [ -z "$(card amber)" ]; then echo "amber=$(date '+%H:%M:%S')" | sudo tee -a "$CARD" > /dev/null; fi
  if [ $result = green ] && [ -z "$(card green)" ]; then echo "green=$(date '+%H:%M:%S')" | sudo tee -a "$CARD" > /dev/null; fi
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
  line $one   "1. No job is using a whole CPU core";        note "$n1"
  line $two   "2. No job is holding far too much memory";   note "$n2"
  line $three "3. The missing disk space has come back";    note "$n3"
  line $four  "4. Only the approved ports are open";        note "$n4"
  [ $result = red ] && [ $done -ge 2 ] && echo "              (amber also needs problem 3 or problem 4)"
  echo
  echo "  Problems solved:  $done of 4"
  echo "  Student:          $(card id)  $(card name)"
  echo "  Date:             $(date '+%Y-%m-%d %H:%M:%S %Z')"
  [ -n "$(card amber)" ] && echo "  Amber at:         $(card amber)"
  [ -n "$(card green)" ] && echo "  Green at:         $(card green)"
  echo "  Private IP:       ${private:-not available}"
  echo "  Public IP:        ${public:-not available}"
  echo
}

main() {
  case "$1" in
    start) start ;;
    check) check ;;
    again) again "$2" ;;
    *) echo "Use: start, check, or again followed by 1, 2, 3, 4 or all"; exit 1 ;;
  esac
}
main "$@"
