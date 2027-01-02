# Pipe demo: why `sort` must come before `uniq`

These two scripts answer the same question from the same small log: **how many errors happened at each time?**

One of them leaves out `sort` and gives a misleading answer. There is no error message, so the mistake is easy to miss.

## Files

| File | Uses `sort`? | Result |
|---|---|---|
| `pipe_demo_1_without_sort.sh` | No | Misleading counts |
| `pipe_demo_2_with_sort.sh` | Yes | Correct counts |

## What you need

- A Linux machine with Bash
- One terminal

You do not need `sudo`, and there is nothing to install.

## How to run it

1. Put both scripts in the same folder, and open a terminal there.
2. Run version 1, and look carefully at the last result:

   ```bash
   bash pipe_demo_1_without_sort.sh
   ```

3. Run version 2, and compare:

   ```bash
   bash pipe_demo_2_with_sort.sh
   ```

Press `Enter` to move to each new step.

## Do I need `chmod`?

No, not if you type `bash` before the name of the script, as shown above. Bash then reads the file for you.

If you want to run a script by its own name, give it execute permission first. You need to do this only once:

```bash
chmod +x pipe_demo_1_without_sort.sh pipe_demo_2_with_sort.sh
./pipe_demo_1_without_sort.sh
```

The `./` means "in this folder". Without execute permission, the second command gives the message "Permission denied".

## What the scripts do

Each script makes a small file called `app.log`. A line looks like this, and field 4 is the time:

```text
web01 app 2026-12-24 10:14:02 ERROR disk
```

The scripts then build the pipe one stage at a time, and show what comes out:

| Stage | What it does |
|---|---|
| `grep 'ERROR' app.log` | Keeps only the ERROR lines |
| `tee raw_errors.log` | Saves a copy, and passes the lines on |
| `awk '{print $4}'` | Keeps only field 4, the time |
| `sort` | Puts equal times next to each other (version 2 only) |
| `uniq -c` | Counts repeats that are next to each other |

## The two results

**Version 1, without `sort`:**

```text
      1 10:14:02
      1 10:14:03
      2 10:14:02
      1 10:14:05
      1 10:14:03
      1 10:14:02
```

The time 10:14:02 is listed three times. Someone who reads only the first line would think that there was one error at that time.

**Version 2, with `sort`:**

```text
      4 10:14:02
      2 10:14:03
      1 10:14:05
```

Now each time is listed once, with the correct count.

## Why does this happen?

`uniq` compares each line only with the line just before it. In a real log, lines can arrive late, so equal times are not always together. `sort` brings them together first, and then `uniq` can count them all.

**The rule to remember:** use `sort` before `uniq`, unless you are sure that the lines are already in order.

## The extra step in version 2

At the end, version 2 sends the lines slowly, one each second. No counts appear until the last line has been sent. `sort` cannot know which line comes first until it has seen them all, so it waits for the end of its input (EOF).

## Questions to try

1. In version 1, how many times is 10:14:02 listed? What do its counts add up to?
2. Why does Linux not show an error message in version 1?
3. Would version 1 give the right answer if the log were already in order of time?

<details>
<summary>Answers</summary>

1. It is listed three times, and 1 + 2 + 1 = 4. This is the correct total, but it is split up.
2. Every program did its job correctly. The command was valid, but it did not answer the question that we asked.
3. Yes. Equal times would already be next to each other.

</details>

## If something goes wrong

| Problem | What to do |
|---|---|
| "Permission denied" | Type `bash` before the name of the script, or use `chmod +x` as shown above. |
| "No such file or directory" | Use `ls` to check that you are in the folder that holds the scripts. |
| You see an error with `\r` in it | Windows has changed the line endings. Run `sed -i 's/\r$//' pipe_demo_*.sh` |

## Cleaning up

The scripts work in a folder called `pipe_demo`, inside the folder where you run them. If it already holds files called `app.log` or `raw_errors.log`, they are replaced. You can delete the folder when you have finished:

```bash
rm -r pipe_demo
```
