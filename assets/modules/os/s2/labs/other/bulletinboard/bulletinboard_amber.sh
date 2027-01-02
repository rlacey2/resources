#!/bin/bash
# bulletinboard.sh: helper for the System Services assessment (green, amber, red).
#   green = all 4 steps done
#   amber = 2 or 3 steps done, including step 1 or step 2
#   red   = anything less
#
#   bash bulletinboard.sh start       set up the task (once, before the clock starts)
#   bash bulletinboard.sh card        show your         ID and port number
#   bash bulletinboard.sh check       show the result screen, as often as you like
#   bash bulletinboard.sh reset 1     put step 1 back to how it began (or 2, 3 or 4)
#   bash bulletinboard.sh reset all   put every step back to how it began

UNIT=/etc/systemd/system/bulletinboard.service
SETTINGS=/etc/bulletinboard/bulletinboard.env
CARD=/var/lib/bulletinboard-task/card

card() { sudo sed -n "s/^$1=//p" "$CARD" 2>/dev/null | tail -n 1; }
need_card() { sudo test -f "$CARD" || { echo "The task is not set up yet. Run: bash bulletinboard.sh start"; exit 1; }; }

install_programs() {
sudo tee /usr/local/bin/bulletinboard > /dev/null <<'END'
#!/usr/bin/python3
import os, signal
from http.server import HTTPServer, BaseHTTPRequestHandler
def say(text): print(text, flush=True)
def fail(text):
    print("<3>ERROR: " + text, flush=True)
    os._exit(1)
message = os.environ.get("MESSAGE", "")
port = os.environ.get("PORT", "")
refresh = os.environ.get("REFRESH", "")
class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/crash": fail("I crashed during a test")
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.end_headers()
        self.wfile.write(f"BULLETINBOARD: {message} (PID {os.getpid()})\n".encode("utf-8", "replace"))
    def log_message(self, *args): pass
def stop(number, frame):
    say("Asked to stop. Finishing")
    os._exit(0)
signal.signal(signal.SIGTERM, stop)
if not port.isdigit(): fail("PORT must be a number, but it says: " + (port or "nothing"))
if not refresh.isdigit(): fail("REFRESH must be a number, but it says: " + (refresh or "nothing"))
server = HTTPServer(("", int(port)), Page)
say("Ready on port " + port)
server.serve_forever()
END
sudo chmod 755 /usr/local/bin/bulletinboard
id bulletinboard > /dev/null 2>&1 || sudo useradd --system --shell /sbin/nologin bulletinboard
sudo mkdir -p /etc/bulletinboard
sudo tee /usr/lib/systemd/system/bookings.service > /dev/null <<'END'
[Unit]
Description=The practice bookings database

[Service]
ExecStart=/usr/bin/sleep infinity

[Install]
WantedBy=multi-user.target
END
}

quiet() { sudo systemctl "$@" > /dev/null 2>&1; }

reset_1() {
quiet stop bulletinboard
sudo tee "$UNIT" > /dev/null <<'END'
[Unit]
Description=The college bulletinboard

[Service]
User=
EnvironmentFile=
ExecStart=
Restart=
RestartSec=1
TimeoutStopSec=10

[Install]
WantedBy=multi-user.target
END
quiet daemon-reload; quiet reset-failed bulletinboard
}
reset_2() {
quiet stop bulletinboard; quiet reset-failed bulletinboard
printf 'PORT=8080\nMESSAGE=Change me\nREFRESH=%s\n' "$(card word)" | sudo tee "$SETTINGS" > /dev/null
}
reset_3() { quiet disable bulletinboard; }
reset_4() { quiet stop bookings; quiet mask bookings; }

start() {
  if sudo test -f "$CARD"; then
    echo "The task is already set up. To begin again, run: bash bulletinboard.sh reset all"; exit 1
  fi
  local id="" name="" words=(five ten twenty thirty)
  while [[ ! $id =~ ^[A-Za-z0-9-]{3,20}$ ]]; do read -rp "Your         ID (letters and numbers only): " id || exit 1; done
  while [ -z "$name" ]; do read -rp "Your name: " name || exit 1; name=$(tr -d '\000-\037\177' <<< "$name" | cut -c1-50); done
  sudo mkdir -p "$(dirname "$CARD")"
  printf 'id=%s\nname=%s\nport=%s\nword=%s\n' "$id" "$name" $((8081 + RANDOM % 19)) "${words[RANDOM % 4]}" | sudo tee "$CARD" > /dev/null
  install_programs; reset_1; reset_2; reset_3; reset_4
  echo; echo "Ready."; show_card
}

show_card() {
  need_card
  echo "          ID:        $(card id)"
  echo "  Name:              $(card name)"
  echo "  Your port number:  $(card port)"
}

reset() {
  need_card
  case "$1" in
    1|2|3|4) "reset_$1"; echo "Step $1 is back to how it began. Your other steps have not been changed." ;;
    all) install_programs; reset_1; reset_2; reset_3; reset_4; echo "Every step is back to how it began." ;;
    *) echo "Use: bash bulletinboard.sh reset 1 | 2 | 3 | 4 | all"; exit 1 ;;
  esac
  sudo sed -i -e '/^finished=/d' -e '/^amber=/d' "$CARD"
}

ec2_address() {
  local token
  token=$(curl -s -f --noproxy '*' --max-time 2 -X PUT http://169.254.169.254/latest/api/token \
    -H "X-aws-ec2-metadata-token-ttl-seconds: 60" 2>/dev/null) || return 0
  curl -s -f --noproxy '*' --max-time 2 -H "X-aws-ec2-metadata-token: $token" \
    "http://169.254.169.254/latest/meta-data/$1" 2>/dev/null | grep -Eox '[0-9]{1,3}(\.[0-9]{1,3}){3}'
}

prop() { systemctl show -p "$1" --value bulletinboard 2>/dev/null; }
page() { curl -s --noproxy '*' --max-time 3 "localhost:$port$1" 2>/dev/null | tr -d '\000-\010\013-\037\177' | head -c 400; }

check() {
  need_card
  local port id one=no two=no three=no four=no text="" before private public colour i
  port=$(card port); id=$(card id)
  echo "Checking. This takes a few seconds..."

  # 2. The real service answers on the right port, with the        's ID
  text=$(page /); before=$(prop MainPID)
  if [ "${before:-0}" != 0 ] && [[ $text == BULLETINBOARD:*"(PID $before)"* ]] && grep -qiF -- "$id" <<< "$text"; then two=yes; fi

  # 1. Own user, and it really comes back after a crash
  if [ "${before:-0}" != 0 ] && [ "$(prop NeedDaemonReload)" = no ] && [ "$(prop Restart)" = on-failure ] \
     && [ "$(stat -c %U "/proc/$before" 2>/dev/null)" = bulletinboard ] && [[ $text == BULLETINBOARD:* ]]; then
    quiet reset-failed bulletinboard
    page /crash > /dev/null
    for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
      sleep 0.5
      now=$(page /)
      if [[ $now == BULLETINBOARD:* ]] && [[ $now != *"(PID $before)"* ]]; then one=yes; text=$now; break; fi
    done
  fi

  [ "$(systemctl is-enabled bulletinboard 2>/dev/null)" = enabled ] && three=yes
  systemctl is-active -q bookings && [ "$(systemctl is-enabled bookings 2>/dev/null)" != masked ] && four=yes

  local done=0 result
  for i in $one $two $three $four; do if [ "$i" = yes ]; then done=$((done + 1)); fi; done
  if [ $done = 4 ]; then result=green; 
  elif [ $done -ge 2 ] && [ "$one$two" != nono ]; then result=amber
  else result=red; fi
  # Remember when each level was first reached
  if [ $result != red ] && [ -z "$(card amber)" ]; then echo "amber=$(date '+%H:%M:%S')" | sudo tee -a "$CARD" > /dev/null; fi
  if [ $done = 4 ] && [ -z "$(card finished)" ]; then echo "finished=$(date '+%H:%M:%S')" | sudo tee -a "$CARD" > /dev/null; fi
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
  line $one   "1. The service runs as described on the worksheet"
  line $two   "2. The page answers on port $port and shows your         ID"
  line $three "3. The bulletinboard will start with the server"
  line $four  "4. The bookings database is running"
  [ "$(prop NeedDaemonReload)" = yes ] && echo "              (systemd has not read your latest changes to the unit file)"
  [ $result = red ] && [ $done -ge 2 ] && echo "              (amber also needs step 1 or step 2)"
  echo
  echo "  Steps done:  $done of 4"
  echo "         :     $(card id)  $(card name)"
  echo "  Page:        ${text:-no answer}"
  echo "  Date:        $(date '+%Y-%m-%d %H:%M:%S %Z')"
  [ -n "$(card amber)" ] && echo "  Amber at:    $(card amber)"
  [ -n "$(card finished)" ] && echo "  Green at:    $(card finished)"
  echo "  Private IP:  ${private:-not available}"
  echo "  Public IP:   ${public:-not available}"
  echo
}

case "$1" in
  start) start ;;
  card) show_card ;;
  check) check ;;
  reset) reset "$2" ;;
  *) echo "Use: bash bulletinboard.sh start | card | check | reset 1, 2, 3, 4 or all"; exit 1 ;;
esac
