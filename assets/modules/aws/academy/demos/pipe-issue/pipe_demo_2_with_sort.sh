#!/bin/bash
# Pipe demo, version 2: WITH sort
#
# This version gives the CORRECT answer. Compare it with version 1.
#
# How to run it:   bash pipe_demo_2_with_sort.sh
# It makes a folder called pipe_demo and works only inside it.

mkdir -p pipe_demo
cd pipe_demo || exit 1

# Show a heading, and wait for the Enter key before each new step.
step() {
    echo
    if [ -t 0 ]; then read -r -p "Press Enter to continue..."; fi
    echo
    echo "=== $1"
}

# ---------------------------------------------------------------
# Make a small sample log. Some lines arrive late, so the times
# are not in order. Field 4 is the time.
# ---------------------------------------------------------------
cat > app.log <<'END'
web01 app 2026-12-24 10:14:02 ERROR disk
web01 app 2026-12-24 10:14:02 INFO  ok
web01 app 2026-12-24 10:14:03 ERROR net
web01 app 2026-12-24 10:14:02 ERROR disk
web01 app 2026-12-24 10:14:03 INFO  ok
web01 app 2026-12-24 10:14:02 ERROR disk
web01 app 2026-12-24 10:14:05 ERROR disk
web01 app 2026-12-24 10:14:03 ERROR net
web01 app 2026-12-24 10:14:02 ERROR net
web01 app 2026-12-24 10:14:05 INFO  ok
END

echo "Question: how many errors happened at each time?"
echo
echo "=== The sample log, app.log"
cat app.log

step "Stage 1: grep keeps only the ERROR lines"
grep 'ERROR' app.log

step "Stage 2: tee saves a copy in raw_errors.log and passes the lines on"
grep 'ERROR' app.log | tee raw_errors.log
echo "(The same lines are now also in raw_errors.log)"

step "Stage 3: awk keeps only field 4, the time"
grep 'ERROR' app.log | tee raw_errors.log | awk '{print $4}'

step "Stage 4: sort puts equal times next to each other"
grep 'ERROR' app.log | tee raw_errors.log | awk '{print $4}' | sort

step "Stage 5: uniq -c counts the repeats (the full pipe)"
grep 'ERROR' app.log | tee raw_errors.log | awk '{print $4}' | sort | uniq -c
echo
echo "Now each time is listed once, with the correct count."

# ---------------------------------------------------------------
# Extra: send the times slowly, one each second.
# The "sending" messages go to the screen (>&2), not into the pipe.
# ---------------------------------------------------------------
send_slowly() {
    awk '{print $4}' raw_errors.log | while read -r time; do
        echo "  sending $time" >&2
        echo "$time"
        sleep 1
    done
    echo "  finished: sort now gets end of file (EOF)" >&2
}

step "Extra: watch sort wait for all its input"
send_slowly | sort | uniq -c
echo
echo "No counts appeared until the last line had been sent."
