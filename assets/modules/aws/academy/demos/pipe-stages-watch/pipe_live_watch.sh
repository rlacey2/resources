#!/bin/bash
# Live pipe demo: TERMINAL 2
#
# Waits for the pipe to start in terminal 1, and then opens top
# showing only the five processes of the pipe.
#
# How to run it:   bash pipe_live_watch.sh
# Start this one first. Press q to leave top, or Ctrl+C to stop waiting.

mkdir -p ~/pipe_live && cd ~/pipe_live || exit 1

echo "BEFORE: waiting for the pipe to start in terminal 1..."
echo
echo "When top opens, look at these columns:"
echo "  PID      the number of the process"
echo "  S        R = running on a core, S = sleeping"
echo "  %CPU     how much of one core it is using"
echo "  COMMAND  the name of the stage"

# Wait until terminal 1 writes the five PIDs and the pipe is alive.
while true; do
    PIDS=()
    if [ -s pids.txt ]; then read -r -a PIDS < pids.txt; fi
    if [ "${#PIDS[@]}" -eq 5 ] && kill -0 "${PIDS[2]}" 2>/dev/null; then break; fi
    sleep 0.5
done

# -d 1 updates every second, -p shows only these processes.
top -d 1 -p "$(IFS=,; echo "${PIDS[*]}")"
