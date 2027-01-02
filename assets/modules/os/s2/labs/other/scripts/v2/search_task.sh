#!/bin/bash
# search_task.sh: sets up and checks "Fill the Gaps", version 2.
#
# Run it straight from the web, so that there is no copy to edit:
#   curl -fsS LINK | bash -s start      set up (once, before the clock starts)
#   curl -fsS LINK | bash -s check      show the result screen
#   curl -fsS LINK | bash -s again 3    put gap 3 back to how it began (or 1, 2, 4, 5 or all)
#
# The check runs the student's script on new folders with new numbers each time.
# It does not compare answers, so any line that really works is accepted.

TASK=$HOME/search
CARD=$HOME/.search-task
SCRIPT=$TASK/search.sh
export LC_ALL=C.UTF-8

card() { sed -n "s/^$1=//p" "$CARD/card" 2>/dev/null | tail -n 1; }
need_card() { [ -f "$CARD/card" ] || { echo "The task is not set up yet. Run the start command first."; exit 1; }; }

# The lines of the script that do the work, without comments and empty lines
cat_code() { grep -vE '^[[:space:]]*(#|$)' "$1" | tr -d '\r'; }
GAP_LINE=(0 1 2 6 10 15)             # where each gap is among those lines

working() { cat << 'END'
folder="$2"
if ! ls "$folder" >> history.txt 2>&1; then
  exit 2
fi
found=0
for file in "$folder"/*.txt; do
  count=$(grep -c "$1" "$file")
  echo "$count in $file"
  if [ "$count" -gt 0 ]; then
    found=$((found + 1))
  fi
done
echo "Files with $1: $found"
if [ "$found" -gt 0 ]; then
  exit 1
fi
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
  echo '# search.sh: looks for a word in every text file in a folder'
  echo
  echo "# GAP1: the second word that you type after the script's name"
  options '"$2"' '"$1"' '"$0"' '"$#"' '"$?"' '"folder"' '"$folder"'
  echo 'folder=GAP1'
  echo
  echo '# Is the folder there? Everything that ls says is kept in history.txt, so that'
  echo '# bob can read it later. Nothing from ls should reach the screen.'
  echo '# GAP2: send its problems to the same place as its results'
  options '2>&1' '>&2' '2> /dev/null' '2> errors.txt' '2>' '| sort' '&& echo'
  echo 'if ! ls "$folder" >> history.txt GAP2; then'
  echo '  exit 2'
  echo 'fi'
  echo
  echo 'found=0'
  echo '# GAP3: every file with a name that ends in .txt'
  options '*.txt' '"*.txt"' '*' '.txt' '*.log' 'txt' 'monday.txt'
  echo 'for file in "$folder"/GAP3; do'
  echo '  count=$(grep -c "$1" "$file")'
  echo '  echo "$count in $file"'
  echo '  if [ "$count" -gt 0 ]; then'
  echo '# GAP4: one more than before'
  options '$((found + 1))' '$((found + count))' 'found+1' '"$found + 1"' '$(found + 1)' '$count' '1'
  echo '    found=GAP4'
  echo '  fi'
  echo 'done'
  echo
  echo 'echo "Files with $1: $found"'
  echo 'if [ "$found" -gt 0 ]; then'
  echo '# GAP5: the exit status that means "something was found", as in logcheck.sh'
  options '1' '2' '0' '3' '127' '$?'
  echo '  exit GAP5'
  echo 'fi'
}

# make_file FILE TIMES WORD   a day's file with the word on that many lines
make_file() {
  local i who=(alice bob carol)
  { echo "07:00 OPEN help desk"
    for ((i = 1; i <= $2; i++)); do printf '08:%02d %s login by %s\n' "$i" "$3" "${who[RANDOM % 3]}"; done
    echo "17:30 CLOSED help desk"; } > "$1"
}

start() {
  if [ -f "$CARD/card" ]; then echo "Already set up, in the folder $TASK. To begin again, use: again all"; exit 1; fi
  if [ -e "$TASK" ]; then echo "There is already something called $TASK. Rename it first, then run start again."; exit 1; fi
  local id="" name=""
  while [[ ! $id =~ ^[A-Za-z0-9-]{3,20}$ ]]; do read -rp "Your student ID (letters and numbers only): " id < /dev/tty || exit 1; done
  while [ -z "$name" ]; do read -rp "Your name: " name < /dev/tty || exit 1; name=$(tr -d '\000-\037\177' <<< "$name" | cut -c1-50); done
  mkdir -p "$CARD" "$TASK/logins" "$TASK/quiet" || exit 1
  make_file "$TASK/logins/monday.txt" $((RANDOM % 4 + 2)) FAILED
  make_file "$TASK/logins/tuesday.txt" 0 FAILED
  make_file "$TASK/logins/wednesday.txt" $((RANDOM % 4 + 6)) FAILED
  echo "FAILED is the word to look for. This is not a text file for the search." > "$TASK/logins/notes.log"
  make_file "$TASK/quiet/sunday.txt" 0 FAILED
  new_script > "$CARD/original"; cp "$CARD/original" "$SCRIPT"; chmod 644 "$SCRIPT"
  printf 'id=%s\nname=%s\n' "$id" "$name" > "$CARD/card"
  echo; echo "Ready, $name. Your files are in $TASK. Wait for the clock to start."
}

again() {
  need_card; mkdir -p "$TASK"
  [ -f "$SCRIPT" ] && cp "$SCRIPT" "$TASK/search.old"
  case "$1" in
    1|2|3|4|5)
      if [ ! -f "$SCRIPT" ] || [ "$(cat_code "$SCRIPT" | wc -l)" != 16 ]; then
        echo "search.sh has lines missing or added, so one gap can't be put back by itself."
        echo "Use: again all"; exit 1
      fi
      local first
      first=$(cat_code "$CARD/original" | sed -n "${GAP_LINE[$1]}p")
      first="$first" awk -v n="${GAP_LINE[$1]}" '/^[[:space:]]*(#|$)/ {print; next} {k++; if (k == n) print ENVIRON["first"]; else print}' \
        "$TASK/search.old" > "$SCRIPT"
      echo "Gap $1 is back to how it began. Your other gaps have not been changed." ;;
    all) cp "$CARD/original" "$SCRIPT"; chmod 644 "$SCRIPT"; echo "search.sh is back to how it began." ;;
    *) echo "Use: again 1, 2, 3, 4, 5 or all"; exit 1 ;;
  esac
  echo "Your last version is saved as search.old"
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
  local out status want
  rm -f "${T:?}/here/history.txt"
  out=$(cd "$T/here" && timeout 5 "$@" "$WORD" "$T/my files" extra 2> "$T/err" < /dev/null); status=$?
  want="$N1 in $T/my files/a.txt
0 in $T/my files/b.txt
$N2 in $T/my files/c.txt
Files with $WORD: 2"
  [ "$out" = "$want" ] && [ ! -s "$T/err" ] && [ $status = 1 ] || return 1
  out=$(cd "$T/here" && timeout 5 "$@" "$WORD" "$T/none here" 2> "$T/err" < /dev/null); status=$?
  [ "$out" = "0 in $T/none here/d.txt
Files with $WORD: 0" ] && [ ! -s "$T/err" ] && [ $status = 0 ] || return 1
  out=$(cd "$T/here" && timeout 5 "$@" "$WORD" "$T/nofolder" 2> "$T/err" < /dev/null); status=$?
  # Nothing on the screen, and the reason from ls is kept in history.txt
  [ $status = 2 ] && [ -z "$out" ] && [ ! -s "$T/err" ] && grep -q nofolder "$T/here/history.txt"
}

check() {
  need_card
  local done=0 result whole=no i n ok=(x no no no no no) why="" private public lines
  echo "Testing search.sh. This takes a few seconds..."
  T=$(mktemp -d /tmp/search-check.XXXXXX) || exit 1
  trap 'rm -rf "${T:?}"' EXIT
  N1=$((RANDOM % 7 + 2)); N2=$((RANDOM % 7 + 10))
  WORD=$(shuf -n 1 -e FAILED LOCKED EXPIRED REFUSED)
  mkdir "$T/here" "$T/my files" "$T/none here"
  make_file "$T/my files/a.txt" $N1 "$WORD"; make_file "$T/my files/b.txt" 0 "$WORD"; make_file "$T/my files/c.txt" $N2 "$WORD"
  make_file "$T/none here/d.txt" 0 "$WORD"
  echo "$WORD in a file that is not a .txt file" > "$T/my files/notes.log"

  if [ ! -f "$SCRIPT" ]; then why="search.sh is missing from $TASK, so use: again all"
  else
    works bash "$SCRIPT" && whole=yes
    if [ $whole = yes ]; then ok=(x yes yes yes yes yes)
    else
      # Try each of the student's lines in a working script, so that one mistake
      # does not hide the gaps that are right
      cat_code "$SCRIPT" > "$T/student"; lines=$(wc -l < "$T/student")
      if [ "$lines" = 16 ]; then
        for i in 1 2 3 4 5; do
          n=${GAP_LINE[$i]}
          { working | head -n $((n - 1)); sed -n "${n}p" "$T/student"; working | tail -n +$((n + 1)); } > "$T/try.sh"
          works bash "$T/try.sh" && ok[i]=yes
        done
      else why="search.sh has lines missing or added, so use: again all"; fi
    fi
  fi
  for i in 1 2 3 4 5; do if [ "${ok[i]}" = yes ]; then done=$((done + 1)); fi; done
  result=red
  if [ $whole = yes ] && [ -x "$SCRIPT" ]; then result=green
  elif [ $done -ge 3 ] && [ "${ok[2]}${ok[4]}" != nono ]; then result=amber; fi
  if [ $done = 5 ] && [ $whole = no ]; then why="all gaps are right, but another line was changed by mistake"
  elif [ $whole = yes ] && [ $result != green ]; then why="green also needs search.sh to run as ./search.sh"
  elif [ $done -ge 3 ] && [ $result = red ]; then why="amber also needs gap 2 or gap 4"; fi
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
  line "${ok[1]}" "GAP1. It searches the folder that you type"
  line "${ok[2]}" "GAP2. Problems are kept in history.txt too"
  line "${ok[3]}" "GAP3. It reads every .txt file, and nothing else"
  line "${ok[4]}" "GAP4. The number of files is right"
  line "${ok[5]}" "GAP5. Finding the word gives the right exit status"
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
