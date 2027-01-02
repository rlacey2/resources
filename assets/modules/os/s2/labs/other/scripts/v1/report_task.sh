#!/bin/bash
# report_task.sh: sets up and checks the "Fill the Gaps" scripting.
#
# Run it straight from the web, so that there is no copy to edit:
#   curl -fsS LINK | bash -s start      set up (once, before the clock starts)
#   curl -fsS LINK | bash -s check      show the result screen
#   curl -fsS LINK | bash -s again 3    put gap 3 back to how it began (or 1, 2, 4, 5 or all)
#
# The check runs the student's script on new folders with new numbers each time.
# It does not compare answers, so any line that really works is accepted.

TASK=$HOME/report
CARD=$HOME/.report-task
SCRIPT=$TASK/report.sh
export LC_ALL=C.UTF-8

card() { sed -n "s/^$1=//p" "$CARD/card" 2>/dev/null | tail -n 1; }
need_card() { [ -f "$CARD/card" ] || { echo "The task is not set up yet. Run the start command first."; exit 1; }; }

# The lines of the script that do the work, without comments and empty lines
cat_code() { grep -vE '^[[:space:]]*(#|$)' "$1" | tr -d '\r'; }
GAP_LINE=(0 1 3 4 7 10)             # where each gap is among those lines

working() { cat << 'END'
folder="$1"
if [ ! -d "$folder" ]; then
  echo "No such folder: $folder" >&2
  exit 2
fi
total=0
for file in "$folder"/*.log; do
  count=$(grep -c ERROR "$file")
  echo "$count errors in $file"
  total=$((total + count))
done
echo "Total errors: $total"
END
}

# options RIGHT BEST WRONG...   five options in random order: the right one, the most
# convincing wrong one (always there), and three of the other wrong ones
options() {
  local right=$1 best=$2 letters=(A B C D E) n=0 text; shift 2
  while IFS= read -r text; do
    printf '#     %s)  %s\n' "${letters[n]}" "$text"; n=$((n + 1))
  done < <({ printf '%s\n' "$right" "$best"; printf '%s\n' "$@" | shuf -n 3; } | shuf)
}

new_script() {
  echo '#!/bin/bash'
  echo '# report.sh: counts the errors in every log in a folder'
  echo
  echo "# GAP1: the first word that you type after the script's name"
  options '"$1"' '"$2"' '"$0"' '"$#"' '"$?"' '"folder"' '"$folder"'
  echo 'folder=GAP1'
  echo
  echo '# Is the folder missing?'
  echo 'if [ ! -d "$folder" ]; then'
  echo '# GAP2: send this message to stderr, the stream for problems'
  options '>&2' '2>&1' '2> /dev/null' '> /dev/null' '>> errors.txt' '> stderr' '| sort'
  echo '  echo "No such folder: $folder" GAP2'
  echo '# GAP3: the exit status that means "not there", as in logcheck.sh'
  options '2' '1' '0' '3' '127' '$?'
  echo '  exit GAP3'
  echo 'fi'
  echo
  echo 'total=0'
  echo '# GAP4: every file with a name that ends in .log'
  options '*.log' '"*.log"' '*' '.log' '*.txt' 'log' 'webapp.log'
  echo 'for file in "$folder"/GAP4; do'
  echo '  count=$(grep -c ERROR "$file")'
  echo '  echo "$count errors in $file"'
  echo '# GAP5: the old total plus the new count'
  options '$((total + count))' '$((total + 1))' 'total+count' '"$total + $count"' '$(total + count)' '$count' '"$total$count"'
  echo '  total=GAP5'
  echo 'done'
  echo
  echo 'echo "Total errors: $total"'
}

# make_log FILE ERRORS   a log with that many ERROR lines
make_log() {
  local i what=("request timeout" "database connection lost" "disk nearly full")
  { echo "2027-01-15 07:00:01 INFO service started"
    for ((i = 1; i <= $2; i++)); do printf '2027-01-15 07:%02d:12 ERROR %s\n' "$i" "${what[RANDOM % 3]}"; done
    echo "2027-01-15 07:59:58 INFO all is well"; } > "$1"
}

start() {
  if [ -f "$CARD/card" ]; then echo "Already set up, in the folder $TASK. To begin again, use: again all"; exit 1; fi
  if [ -e "$TASK" ]; then echo "There is already something called $TASK. Rename it first, then run start again."; exit 1; fi
  local id="" name=""
  while [[ ! $id =~ ^[A-Za-z0-9-]{3,20}$ ]]; do read -rp "Your student ID (letters and numbers only): " id < /dev/tty || exit 1; done
  while [ -z "$name" ]; do read -rp "Your name: " name < /dev/tty || exit 1; name=$(tr -d '\000-\037\177' <<< "$name" | cut -c1-50); done
  mkdir -p "$CARD" "$TASK/logs" "$TASK/goodlogs" || exit 1
  make_log "$TASK/logs/api.log" $((RANDOM % 4 + 2)); make_log "$TASK/logs/clean.log" 0; make_log "$TASK/logs/webapp.log" $((RANDOM % 4 + 6))
  echo "ERROR is the word to look for. This file is not a log." > "$TASK/logs/notes.txt"
  make_log "$TASK/goodlogs/clean.log" 0
  new_script > "$CARD/original"; cp "$CARD/original" "$SCRIPT"; chmod 644 "$SCRIPT"
  printf 'id=%s\nname=%s\n' "$id" "$name" > "$CARD/card"
  echo; echo "Ready, $name. Your files are in $TASK. Wait for the clock to start."
}

again() {
  need_card; mkdir -p "$TASK"
  [ -f "$SCRIPT" ] && cp "$SCRIPT" "$TASK/report.old"
  case "$1" in
    1|2|3|4|5)
      if [ ! -f "$SCRIPT" ] || [ "$(cat_code "$SCRIPT" | wc -l)" != 12 ]; then
        echo "report.sh has lines missing or added, so one gap can't be put back by itself."
        echo "Use: again all"; exit 1
      fi
      local first
      first=$(cat_code "$CARD/original" | sed -n "${GAP_LINE[$1]}p")
      first="$first" awk -v n="${GAP_LINE[$1]}" '/^[[:space:]]*(#|$)/ {print; next} {k++; if (k == n) print ENVIRON["first"]; else print}' \
        "$TASK/report.old" > "$SCRIPT"
      echo "Gap $1 is back to how it began. Your other gaps have not been changed." ;;
    all) cp "$CARD/original" "$SCRIPT"; chmod 644 "$SCRIPT"; echo "report.sh is back to how it began." ;;
    *) echo "Use: again 1, 2, 3, 4, 5 or all"; exit 1 ;;
  esac
  echo "Your last version is saved as report.old"
  sed -i -e '/^green=/d' -e '/^amber=/d' "$CARD/card"
}

ec2_address() {
  local token
  token=$(curl -s -f --noproxy '*' --max-time 2 -X PUT http://169.254.169.254/latest/api/token \
    -H "X-aws-ec2-metadata-token-ttl-seconds: 60" 2>/dev/null) || return 0
  curl -s -f --noproxy '*' --max-time 2 -H "X-aws-ec2-metadata-token: $token" \
    "http://169.254.169.254/latest/meta-data/$1" 2>/dev/null | grep -Eox '[0-9]{1,3}(\.[0-9]{1,3}){3}'
}

# works COMMAND...   does this script do everything that it should?
works() {
  local out err status want
  out=$(cd "$T/here" && timeout 5 "$@" "$T/my logs" extra 2> "$T/err" < /dev/null)
  want="$N1 errors in $T/my logs/api.log
0 errors in $T/my logs/quiet.log
$N2 errors in $T/my logs/webapp.log
Total errors: $((N1 + N2))"
  [ "$out" = "$want" ] && [ ! -s "$T/err" ] || return 1
  out=$(cd "$T/here" && timeout 5 "$@" "$T/nofolder" 2> "$T/err" < /dev/null); status=$?
  # The message must be the only one. "exit" with a word also gives 2, but bash complains.
  [ $status = 2 ] && [ -z "$out" ] && [ "$(cat "$T/err")" = "No such folder: $T/nofolder" ]
}

check() {
  need_card
  local done=0 result whole=no i n ok=(x no no no no no) why="" private public lines
  echo "Testing report.sh. This takes a few seconds..."
  T=$(mktemp -d /tmp/report-check.XXXXXX) || exit 1
  trap 'rm -rf "${T:?}"' EXIT
  N1=$((RANDOM % 7 + 2)); N2=$((RANDOM % 7 + 10))
  mkdir "$T/here" "$T/my logs"
  make_log "$T/my logs/api.log" $N1; make_log "$T/my logs/quiet.log" 0; make_log "$T/my logs/webapp.log" $N2
  echo "ERROR in a file that is not a log" > "$T/my logs/notes.txt"

  if [ ! -f "$SCRIPT" ]; then why="report.sh is missing from $TASK, so use: again all"
  else
    works bash "$SCRIPT" && whole=yes
    if [ $whole = yes ]; then ok=(x yes yes yes yes yes)
    else
      # Try each of the student's lines in a working script, so that one mistake
      # does not hide the gaps that are right
      cat_code "$SCRIPT" > "$T/student"; lines=$(wc -l < "$T/student")
      if [ "$lines" = 12 ]; then
        for i in 1 2 3 4 5; do
          n=${GAP_LINE[$i]}
          { working | head -n $((n - 1)); sed -n "${n}p" "$T/student"; working | tail -n +$((n + 1)); } > "$T/try.sh"
          works bash "$T/try.sh" && ok[i]=yes
        done
      else why="report.sh has lines missing or added, so use: again all"; fi
    fi
  fi
  for i in 1 2 3 4 5; do if [ "${ok[i]}" = yes ]; then done=$((done + 1)); fi; done
  result=red
  if [ $whole = yes ] && [ -x "$SCRIPT" ]; then result=green
  elif [ $done -ge 3 ] && [ "${ok[2]}${ok[5]}" != nono ]; then result=amber; fi
  if [ $done = 5 ] && [ $whole = no ]; then why="all gaps are right, but another line was changed by mistake"
  elif [ $whole = yes ] && [ $result != green ]; then why="green also needs report.sh to run as ./report.sh"
  elif [ $done -ge 3 ] && [ $result = red ]; then why="amber also needs gap 2 or gap 5"; fi
  if [ $result != red ] && [ -z "$(card amber)" ]; then echo "amber=$(date '+%H:%M:%S')" >> "$CARD/card"; fi
  if [ $result = green ] && [ -z "$(card green)" ]; then echo "green=$(date '+%H:%M:%S')" >> "$CARD/card"; fi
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
  line "${ok[1]}" "GAP1. It uses the folder that you type"
  line "${ok[2]}" "GAP2. The problem message goes to stderr"
  line "${ok[3]}" "GAP3. A missing folder gives the right exit status"
  line "${ok[4]}" "GAP4. It reads every log, and only the logs"
  line "${ok[5]}" "GAP5. The total is right"
  [ -n "$why" ] && echo "              ($why)"
  echo
  echo "  Gaps filled:  $done of 5"
  echo "  Student:      $(card id)  $(card name)"
  echo "  Date:         $(date '+%Y-%m-%d %H:%M:%S %Z')"
  [ -n "$(card amber)" ] && echo "  Amber at:     $(card amber)"
  [ -n "$(card green)" ] && echo "  Green at:     $(card green)"
  echo "  Private IP:   ${private:-not available}"
  echo "  Public IP:    ${public:-not available}"
  echo
}

main() {
  case "$1" in
    start) start ;;
    check) check ;;
    again) again "$2" ;;
    *) echo "Use: start, check, or again followed by 1, 2, 3, 4, 5 or all"; exit 1 ;;
  esac
}
main "$@"
