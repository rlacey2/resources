#!/bin/bash
# services.sh: helper for the System Services lab.
# Use: bash services.sh start | break | check | clean
 
start() {
  # 1. The team's web page: a small program called webapp.
  sudo tee /usr/local/bin/webapp > /dev/null <<'END'
#!/usr/bin/python3
import os, signal, sys, time
from http.server import HTTPServer, BaseHTTPRequestHandler
FILE = "/etc/webapp/webapp.env"
STARTED = time.strftime("%H:%M:%S")
 
def say(text): print(text, flush=True)
def fail(text):
    print("<3>ERROR: " + text, flush=True)
    os._exit(1)
 
greeting = os.environ.get("GREETING", "Hello")
stubborn = os.environ.get("STUBBORN", "no")
port = os.environ.get("PORT", "8080")
 
class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/crash": fail("I crashed on purpose")
        if self.path == "/finish":
            say("My work is finished")
            os._exit(0)
        self.send_response(200)
        self.end_headers()
        text = f"{greeting}  (PID {os.getpid()}, started at {STARTED})\n"
        self.wfile.write(text.encode())
    def log_message(self, *args): pass
 
def asked_to_stop(number, frame):
    if stubborn == "yes": say("Asked to stop, but I am ignoring it")
    else:
        say("Asked to stop. Tidying up and finishing")
        os._exit(0)
 
def asked_to_reload(number, frame):
    global greeting
    for line in open(FILE):
        if line.startswith("GREETING="): greeting = line[9:].strip()
    say("Read my settings again")
 
signal.signal(signal.SIGTERM, asked_to_stop)
signal.signal(signal.SIGHUP, asked_to_reload)
if not port.isdigit(): fail("PORT is not a number: " + port)
server = HTTPServer(("", int(port)), Page)
say("Ready on port " + port)
server.serve_forever()
END
  sudo chmod 755 /usr/local/bin/webapp
  id webapp > /dev/null 2>&1 || sudo useradd --system --shell /sbin/nologin webapp
  sudo mkdir -p /etc/webapp
  printf 'PORT=8080\nGREETING=Hello team\nSTUBBORN=no\n' | sudo tee /etc/webapp/webapp.env > /dev/null
  # 2. A pretend database called teamdb. It only waits.
  sudo tee /usr/lib/systemd/system/teamdb.service > /dev/null <<'END'
[Unit]
Description=The team's practice database
[Service]
ExecStart=/usr/bin/sleep infinity
[Install]
WantedBy=multi-user.target
END
  # 3. A small backup job. It copies the settings, then ends.
  sudo tee /etc/systemd/system/backup.service > /dev/null <<'END'
[Unit]
Description=Back up the web page settings
[Service]
Type=oneshot
ExecStart=/bin/bash -c 'mkdir -p /var/webapp-backups && cp /etc/webapp/webapp.env /var/webapp-backups/$$(date +%%H%%M%%S).env && echo "Backup saved"'
END
  sudo systemctl daemon-reload
  echo "Ready: webapp, teamdb and the backup job are installed."
}
 
break_it() {
  sudo sed -i 's/^PORT=.*/PORT=80x8/' /etc/webapp/webapp.env
  sudo systemctl disable webapp 2> /dev/null
  sudo systemctl restart webapp
  sudo systemctl stop teamdb
  sudo systemctl mask teamdb 2> /dev/null
  echo "The team says:"
  echo "  1. Our web page has gone."
  echo "  2. Last week it didn't come back after the server restarted."
  echo "  3. The database teamdb refuses to start."
}
 
result() { if [ "$1" = 0 ]; then echo "[FIXED]  $2"; else echo "[TO DO]  $2"; fi; }
 
check() {
  curl -s localhost:8080 > /dev/null;        result $? "1. The web page answers"
  systemctl is-enabled -q webapp;            result $? "2. It starts with the server"
  systemctl is-active -q teamdb;             result $? "3. The database is running"
}
 
clean() {
  sudo systemctl unmask teamdb 2> /dev/null
  sudo systemctl disable --now backup.timer webapp teamdb 2> /dev/null
  sudo rm -f /etc/systemd/system/webapp.service /etc/systemd/system/backup.service /etc/systemd/system/backup.timer
  sudo rm -f /usr/lib/systemd/system/teamdb.service /usr/local/bin/webapp /etc/webapp/webapp.env
  sudo systemctl daemon-reload
  sudo systemctl reset-failed 2> /dev/null
  sudo userdel webapp 2> /dev/null
  echo "Clean: the practice services are gone."
}
 
case "$1" in
  start|check|clean) "$1" ;;
  break) break_it ;;
  *) echo "Use: bash services.sh start | break | check | clean" ;;
esac
 
