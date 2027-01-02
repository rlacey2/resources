#!/bin/bash
# Live pipe demo: TERMINAL 1
#
# Runs a real five-stage pipe slowly, for about 1 minute:
#   grep 'ERROR' app.log | tee raw_errors.log | awk (slow) | sort | uniq -c
#
# How to run it:
#   Terminal 2 first:   bash pipe_live_watch.sh
#   Then terminal 1:    bash pipe_live_run.sh
#
# It works only inside the folder pipe_live in your home folder.
# Press Ctrl+C to stop early.

mkdir -p ~/pipe_live && cd ~/pipe_live || exit 1
: > pids.txt                      # empty: no pipe is running yet

NAMES=(grep tee awk sort uniq)
PIDS=()
trap 'kill "${PIDS[@]}" 2>/dev/null; wait 2>/dev/null; : > pids.txt; echo; echo "Stopped."; exit 1' INT TERM

title() { echo; echo "=== $1"; }

# Say in plain words what one process is doing now.
doing() {
    local state where
    state=$(ps -o stat= -p "$1" 2>/dev/null)
    where=$(cat "/proc/$1/wchan" 2>/dev/null)
    case "$state" in
        ""|Z*) echo "-  finished" ;;
        R*)    echo "R  RUNNING on a CPU core" ;;
        *)  case "$where" in
                *pipe*write*) echo "S  sleeping: the next pipe is FULL" ;;
                *pipe*read*)  echo "S  sleeping: waiting for input" ;;
                *)            echo "${state:0:1}  sleeping" ;;
            esac ;;
    esac
}

# Draw how full each pipe is. The number after each | is in KB.
show_pipes() {
    command -v python3 >/dev/null || return
    python3 - "${PIDS[@]}" <<'PY'
import array, fcntl, os, sys, termios
names = ["grep", "tee", "awk", "sort", "uniq"]
pids = sys.argv[1:]
for i in range(1, 5):
    label = f"  Pipe {i}  {names[i-1]:>4} -> {names[i]:<4}"
    try:
        fd = os.open(f"/proc/{pids[i]}/fd/0", os.O_RDONLY | os.O_NONBLOCK)
        n = array.array("i", [0])
        fcntl.ioctl(fd, termios.FIONREAD, n)
        size = fcntl.fcntl(fd, 1032)          # the size of this pipe
        os.close(fd)
    except OSError:
        print(label, "closed")
        continue
    bar = round(20 * n[0] / size)
    note = "FULL" if n[0] > 0.9 * size else "empty" if n[0] == 0 else ""
    print(f"{label} [{'#' * bar}{'.' * (20 - bar)}] {n[0] / 1024:3.0f} of {size // 1024} KB {note}")
PY
}

snapshot() {
    title "$SECONDS seconds: $1"
    for i in 0 1 2 3 4; do
        printf '  %-5s PID %-8s %s\n' "${NAMES[$i]}" "${PIDS[$i]}" "$(doing "${PIDS[$i]}")"
    done
    show_pipes
}

# --- Make a log with 90,000 ERROR lines and 30,000 INFO lines ----------
awk 'BEGIN {
    split("10:14:02 10:14:03 10:14:02 10:14:05 10:14:02 10:14:03", t, " ")
    for (i = 0; i < 90000; i++) {
        print "web01 app 2026-12-24", t[i % 6 + 1], "ERROR disk"
        if (i % 3 == 0) print "web01 app 2026-12-24", t[i % 6 + 1], "INFO ok"
    }
}' > app.log

# --- 1. Before ---------------------------------------------------------
title "BEFORE: your processes now"
ps -u "$(id -un)" -o pid,stat,comm
echo
echo "There is no grep, tee, awk, sort or uniq in the list."
echo "The pipe starts in 8 seconds. Look at terminal 2."
sleep 8

# --- 2. Start the pipe in the background -------------------------------
# awk is slow on purpose: after every 2,000 lines, it keeps a CPU core busy
# until the clock reaches the next second.
SECONDS=0
grep 'ERROR' app.log \
  | tee raw_errors.log \
  | awk '{ print $4 } NR % 2000 == 0 { t = systime(); while (systime() == t) {} }' \
  | sort \
  | uniq -c > result.txt &
sleep 0.5

for n in "${NAMES[@]}"; do PIDS+=("$(pgrep -P $$ -x "$n" | head -1)"); done
echo "${PIDS[*]}" > pids.txt      # terminal 2 is waiting for this

title "DURING: five new processes"
ps -o pid,ppid,stat,comm -p "$(IFS=,; echo "${PIDS[*]}")"
echo "All five have the same parent (PPID): this script, PID $$."

title "The pipes that join them"
for i in 0 1 2 3 4; do
    from=$(basename "$(readlink "/proc/${PIDS[$i]}/fd/0")")
    if [ "$i" -eq 0 ]; then from="app.log"; fi      # grep opens this file itself
    printf '  %-5s reads from %-16s writes to %s\n' "${NAMES[$i]}" "$from" \
        "$(basename "$(readlink "/proc/${PIDS[$i]}/fd/1")")"
done
echo "Find the matching numbers: one stage writes to a pipe, the next reads it."

# --- 3. Watch it work --------------------------------------------------
sleep 4;  snapshot "awk is slow, so the pipes before it fill up"
sleep 10; snapshot "grep and tee must wait for awk"
sleep 10; snapshot "sort is collecting lines, and uniq has had nothing to do yet"
sleep 10; snapshot "still the same: awk sets the speed of the whole pipe"

told=""
while kill -0 "${PIDS[2]}" 2>/dev/null; do
    for i in 0 1; do
        if [[ $told != *$i* ]] && ! kill -0 "${PIDS[$i]}" 2>/dev/null; then
            told+=$i
            snapshot "${NAMES[$i]} has finished and its PID is gone"
        fi
    done
    sleep 1
done
wait

# --- 4. After ----------------------------------------------------------
title "$SECONDS seconds. AFTER: the pipe has finished"
alive=0
for p in "${PIDS[@]}"; do kill -0 "$p" 2>/dev/null && alive=$((alive + 1)); done
echo "Processes from the pipe that are still running: $alive of 5"
echo
echo "sort could only start its output when awk had finished. The answer:"
cat result.txt
: > pids.txt
echo
echo "Press q in terminal 2 to leave top."
