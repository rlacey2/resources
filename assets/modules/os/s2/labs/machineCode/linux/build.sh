#!/bin/bash
# build.sh - makes a Linux program from machine code
# Use:  bash build.sh hw      (reads hw.hex and makes the program hw)

name=$1

# Turns hex text into real bytes
bytes() { printf "$(tr -d ' \r\n' | sed 's/../\\x&/g')"; }

if [ ! -f "$name.hex" ]; then echo "I can't find $name.hex"; exit 1; fi
if grep -q '[^0-9A-Fa-f ]' "$name.hex"; then echo "$name.hex has something that isn't hex"; exit 1; fi

# The ELF header: it tells Linux how to load the program.
# You don't need to learn this part.
header="7F 45 4C 46 02 01 01 00 00 00 00 00 00 00 00 00
02 00 3E 00 01 00 00 00 00 10 40 00 00 00 00 00
40 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00
00 00 00 00 40 00 38 00 01 00 00 00 00 00 00 00
01 00 00 00 05 00 00 00 00 10 00 00 00 00 00 00
00 10 40 00 00 00 00 00 00 10 40 00 00 00 00 00
00 10 00 00 00 00 00 00 00 10 00 00 00 00 00 00
00 10 00 00 00 00 00 00"

echo "$header" | bytes > "$name"        # first the header
truncate -s 4096 "$name"                # fill up the first block
bytes < "$name.hex" >> "$name"          # then your machine code
truncate -s 8192 "$name"                # fill up the second block
chmod +x "$name"                        # allow it to run
echo "Made the program $name"
