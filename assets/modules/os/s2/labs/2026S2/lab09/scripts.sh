#!/bin/bash
# scripts.sh: helper for the Shell Scripting lab.
# It makes the practice logs, and checks the final challenge.
DIR=~/scripts
 
start() {
  mkdir -p "$DIR/goodlogs"; cd "$DIR" || exit 1
  cat > webapp.log <<'END'
2026-12-12 09:00:01 INFO  listening on port 8080
2026-12-12 09:14:02 ERROR database connection lost
2026-12-12 09:14:07 INFO  reconnected to database
2026-12-12 10:41:17 ERROR request timeout
2026-12-12 10:58:30 ERROR request timeout
END
  cat > api.log <<'END'
2026-12-12 09:30:12 ERROR request timeout
2026-12-12 09:31:40 INFO  second try worked
2026-12-12 11:02:05 ERROR database connection lost
2026-12-12 11:20:44 ERROR request timeout
END
  cat > clean.log <<'END'
2026-12-12 09:00:00 INFO  backup started
2026-12-12 09:05:00 INFO  backup finished
END
  cp clean.log goodlogs/
  cat > wait.sh <<'END'
#!/bin/bash
# wait.sh: wait until a file called ready.txt appears
until [ -f ready.txt ]; do
  echo "waiting..."
  sleep 2
done
echo "It is here!"
END
  echo "Ready: the practice logs are in $DIR"
}
 
challenge() {
  cat > "$DIR/report.sh" <<'END'
#!/bin/bash
# report.sh: count the errors in every log in a folder
dir=GAP1
 
if [ ! -d "$dir" ]; then
  echo "No such folder: $dir" GAP2
  exit GAP3
fi
 
total=0
for f in "$dir"/GAP4; do
  count=$(grep -c ERROR "$f")
  echo "$f: $count"
  total=GAP5
done
 
echo "Total errors: $total"
if [ "$total" -gt 0 ]; then
  exit 1
fi
END
  chmod +x "$DIR/report.sh"; echo "Made report.sh. It has five gaps, GAP1 to GAP5."
}
 
say() { if [ "$1" = yes ]; then echo "DONE      $2"; else echo "NOT YET   $2"; fi; }
check() {
  cd "$DIR" || exit 1; a=no; b=no; c=no
  out=$(./report.sh "$DIR" 2> /dev/null); code=$?
  [ $code -eq 1 ] && echo "$out" | grep -q "Total errors: 6$" && a=yes
  out=$(./report.sh "$DIR/goodlogs" 2> /dev/null); code=$?
  [ $code -eq 0 ] && echo "$out" | grep -q "Total errors: 0$" && b=yes
  out=$(./report.sh /nope 2> /dev/null); code=$?
  err=$(./report.sh /nope 2>&1 > /dev/null)
  [ $code -eq 2 ] && [ -z "$out" ] && [ "$err" = "No such folder: /nope" ] && c=yes
  say $a "1. It finds 6 errors in your scripts folder, and exits with 1."
  say $b "2. It finds 0 errors in goodlogs, and exits with 0."
  say $c "3. A wrong folder gives an error message, and exits with 2."
}
 
case "$1" in
  start|challenge|check) "$1" ;;
  *) echo "Use: bash scripts.sh start, challenge or check." ;;
esac
