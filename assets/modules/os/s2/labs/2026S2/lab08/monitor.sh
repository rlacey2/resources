 #!/bin/bash
# monitor.sh: helper for the Operating System Monitoring lab.
# It makes srv01 busy in safe ways. Everything stops by itself or with "clean".
DIR=/var/tmp/monlab
APP=/var/log/labapp
 
make() {   # make NAME: save a small Python program called NAME
  { echo '#!/usr/bin/python3'; cat; } > "$DIR/$1"; chmod 755 "$DIR/$1"
}
run() {    # run SECONDS NAME: start it in the background, with a time limit
  ( cd "$DIR" && setsid -f timeout "$1" "./$2" > /dev/null 2>&1 < /dev/null )
}
 
start() {
  mkdir -p "$DIR"
  printf 'while True: pass\n' | make busyloop
  make memhog <<'END'
import time
data = bytearray(300 * 1024 * 1024)
for i in range(0, len(data), 4096): data[i] = 1
time.sleep(60)
END
  make diskwriter <<'END'
import os, time
f = os.open("copy.img", os.O_WRONLY | os.O_CREAT | os.O_SYNC)
block = b"x" * 1024 * 1024
stop = time.time() + 45
while time.time() < stop:
    os.lseek(f, 0, 0)
    for i in range(200): os.write(f, block)
os.close(f); os.remove("copy.img")
END
  make holder <<'END'
import os, time
f = open("/var/labdata/old.log", "rb")
os.remove("/var/labdata/old.log")
time.sleep(1200)
END
  make photoserver <<'END'
from http.server import HTTPServer, SimpleHTTPRequestHandler
class Quiet(SimpleHTTPRequestHandler):
    def log_message(self, *args): pass
HTTPServer(("", 8080), Quiet).serve_forever()
END
  cp "$DIR/busyloop" "$DIR/reportgen"
  sed 's/300 \*/400 */; s/sleep(60)/sleep(900)/' "$DIR/memhog" > "$DIR/cachefill"; chmod 755 "$DIR/cachefill"
  sed 's/old.log/debug.log/g' "$DIR/holder" > "$DIR/logkeeper"; chmod 755 "$DIR/logkeeper"
  # record activity every 2 minutes, for the history task
  sudo mkdir -p /etc/systemd/system/sysstat-collect.timer.d
  printf '[Timer]\nOnCalendar=\nOnCalendar=*:00/2\n' | sudo tee /etc/systemd/system/sysstat-collect.timer.d/lab.conf > /dev/null
  sudo systemctl daemon-reload
  sudo systemctl enable --now sysstat sysstat-collect.timer 2> /dev/null
  sudo systemctl restart sysstat-collect.timer
  echo "Ready: the practice programs are installed and recording has started."
}
 
busy() {
  pkill busyloop; for i in $(seq "${1:-1}"); do run 240 busyloop; done
  echo "Started ${1:-1} busy process(es), called busyloop. They stop after 4 minutes."
}
quiet() { pkill busyloop; pkill memhog; echo "The busy processes have stopped."; }
file()  { dd if=/dev/zero of="$DIR/big.file" bs=1M count=300 status=none; echo "Wrote a 300 MB file."; }
hold()  { run 90 memhog; sleep 3; echo "A program called memhog is holding 300 MB for one minute."; }
fill() {
  sudo mkdir -p /var/labdata; sudo chown "$(id -u)" /var/labdata
  fallocate -l 1G /var/labdata/old.log; echo "Something has just used 1 GB of the disk."
}
vanish() { run 1200 holder; sleep 1; echo "The file has been deleted."; }
write()  { run 120 diskwriter; echo "A program is writing to the disk for 45 seconds."; }
web() {
  fallocate -l 300M "$DIR/photos.zip"; run 1200 photoserver; sleep 1
  echo "A web server called photoserver has started."
}
download() {
  ( curl -s --limit-rate 5M -o /dev/null http://localhost:8080/photos.zip & )
  echo "Somebody is downloading photos.zip. It takes about a minute."
}
greedy() {
  sudo systemctl reset-failed greedy 2> /dev/null
  sudo systemd-run --wait --unit=greedy -p MemoryMax=100M -p MemorySwapMax=0 "$DIR/memhog" 2>&1 | grep -i result
}
slow() {
  sudo systemctl reset-failed slow 2> /dev/null
  sudo systemd-run --quiet --unit=slow -p CPUQuota=20% timeout 60 "$DIR/busyloop"
  echo "busyloop is running for a minute, but it may use only 20% of one CPU."
}
applog() {
  sudo mkdir -p $APP; sudo chmod 755 $APP
  for i in $(seq 200); do echo "request $i answered"; done | sudo tee $APP/app.log > /dev/null
  printf '%s/app.log {\n  rotate 3\n  compress\n  create\n}\n' $APP | sudo tee /etc/logrotate.d/labapp > /dev/null
  echo "Made $APP/app.log, with a rule to keep three old copies."
}
rotate() {
  sudo logrotate -f /etc/logrotate.d/labapp; echo "a new line" | sudo tee -a $APP/app.log > /dev/null
  ls $APP
}
mystery() {
  quiet > /dev/null; pkill -f "reportgen|cachefill|logkeeper"
  case ${1:-$((RANDOM % 3 + 1))} in
    1) run 900 reportgen ;;
    2) run 900 cachefill ;;
    3) sudo mkdir -p /var/labdata; sudo chown "$(id -u)" /var/labdata
       fallocate -l 1500M /var/labdata/debug.log; run 1200 logkeeper ;;
  esac
  sleep 2; echo "srv01 has started to act strangely. Find out what is wrong."
}
clean() {
  pkill -f "$DIR|busyloop|memhog|diskwriter|holder|photoserver|reportgen|cachefill|logkeeper"
  sudo rm -f /etc/logrotate.d/labapp /etc/systemd/system/sysstat-collect.timer.d/lab.conf
  sudo rm -rf /var/tmp/monlab /var/labdata /var/log/labapp
  sudo systemctl daemon-reload
  echo "Clean: the practice programs are gone."
}
 
case "$1" in
  start|busy|quiet|file|hold|fill|vanish|write|web|download|greedy|slow|applog|rotate|mystery|clean) "$@" ;;
  *) echo "Use: bash monitor.sh start, then the word that the worksheet gives you." ;;
esac
