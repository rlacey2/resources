# Live pipe demo: watch five processes work together

This demo runs a real five-stage pipe slowly, so that you can watch it with `top`. It takes about one minute.

```text
grep 'ERROR' app.log | tee raw_errors.log | awk (slow) | sort | uniq -c
```

This line shows the stages only. The script holds the full command.

You will see:

- five new processes appear, and later disappear
- which processes run and which ones sleep
- the pipes that join them
- a pipe that fills up, so that the program before it must wait

## Files

| File | Where to run it | What it does |
|---|---|---|
| `pipe_live_run.sh` | Terminal 1 | Runs the pipe and explains each phase |
| `pipe_live_watch.sh` | Terminal 2 | Waits for the pipe, then opens `top` for its five processes |

## What you need

- A Linux machine, such as Amazon Linux 2023 on EC2
- Two terminals, both signed in as the **same user**
- `python3`, only for the bars that show how full each pipe is

You do not need `sudo`.

## How to run it

1. Copy both scripts to the Linux machine and open two terminals in that folder.
2. In **terminal 2**, start the watcher first:

   ```bash
   bash pipe_live_watch.sh
   ```

3. In **terminal 1**, start the pipe:

   ```bash
   bash pipe_live_run.sh
   ```

4. Watch both terminals. When it has finished, press `q` in terminal 2 to leave `top`.

To stop early, press `Ctrl+C` in terminal 1.

## Do I need `chmod`?

No, not if you type `bash` before the name of the script, as shown above. Bash then reads the file for you.

If you want to run a script by its own name, give it execute permission first. You need to do this only once:

```bash
chmod +x pipe_live_run.sh pipe_live_watch.sh
./pipe_live_watch.sh
```

The `./` means "in this folder". Without execute permission, the second command gives the message "Permission denied".

## What happens, and when

The clock starts when the pipe starts. Your times may differ a little.

| Time | What you see |
|---|---|
| Before | A list of your processes. None of the five programs is in it. |
| 0 s | Five new PIDs. The pipe numbers match: one stage writes to a pipe, and the next stage reads it. |
| 4 to 34 s | Pipes 1 and 2 are full. `grep` and `tee` sleep, `awk` runs, and `uniq` waits. |
| About 43 s | `grep` finishes and its PID disappears. `tee` follows soon after. |
| About 45 s | `awk` finishes. Then `sort` and `uniq` give the answer, and all five are gone. |

The final answer should be:

```text
  45000 10:14:02
  30000 10:14:03
  15000 10:14:05
```

## How to read it

In `top` (terminal 2):

| Column | Meaning |
|---|---|
| `PID` | The number of the process |
| `S` | `R` means running on a core. `S` means sleeping. |
| `%CPU` | How much of one core it is using |
| `COMMAND` | The name of the stage |

In terminal 1, a part of the output looks like this:

```text
  grep  PID 13413    S  sleeping: the next pipe is FULL
  awk   PID 13415    R  RUNNING on a CPU core
  Pipe 1  grep -> tee  [####################]  64 of 64 KB FULL
  Pipe 4  sort -> uniq [....................]   0 of 64 KB empty
```

## What to notice

- **The slowest stage sets the speed.** `grep` could finish almost at once, but it must wait for `awk`.
- **Sleeping is not a fault.** A sleeping process is waiting, and it uses no CPU time.
- **`sort` must have all its input first.** It collects the lines, and prints nothing until `awk` has finished.

## What is simulated?

Only the delay. After every 2,000 lines, `awk` keeps a core busy until the clock reaches the next second. The processes, the pipes and the waiting are real.

## Questions to try

1. Which process has the highest `%CPU`, and why?
2. Why does `grep` finish before `awk`?
3. Why is Pipe 4 empty for most of the time?

<details>
<summary>Answers</summary>

1. `awk`, because it is the slow stage and it keeps a core busy. The others are mostly waiting.
2. `grep` is finished when it has written its last line into the pipe. `awk` still has to work through the lines that are waiting.
3. `sort` cannot write anything until it has read all its input.

</details>

## If something goes wrong

| Problem | What to do |
|---|---|
| "Permission denied" | Type `bash` before the name of the script, or use `chmod +x` as shown above. |
| `top` does not open in terminal 2 | Check that both terminals use the same user, and that `pipe_live_run.sh` is running. |
| There are no bars for the pipes | `python3` is not installed. The rest of the demo still works. |
| The list says only "sleeping", with no reason | Your system hides this detail. Look at the bars for the pipes instead. |
| You see an error with `\r` in it | Windows has changed the line endings. Run `sed -i 's/\r$//' pipe_live_*.sh` |

## Cleaning up

The scripts keep their files in the folder `pipe_live` in your home folder. You can delete it when you have finished:

```bash
rm -r ~/pipe_live
```
