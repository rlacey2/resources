#!/bin/bash
# lab.sh: helper for the Start-Up and Recovery lab.
# Use: bash lab.sh start | diary | break | check | clean
LAB=$HOME/lab
DISK=$LAB/practice.disk
TAB=$LAB/practice.fstab

start() {
  mkdir -p "$LAB"
  # 1. A practice daemon called mayad. It writes the time to a file every 2 seconds.
  sudo tee /usr/local/bin/mayad > /dev/null <<'END'
#!/bin/bash
while true; do date +%T > /run/mayad.time; sleep 2; done
END
  sudo chmod 755 /usr/local/bin/mayad
  sudo tee /etc/systemd/system/mayad.service > /dev/null <<'END'
[Unit]
Description=Maya's practice daemon
StartLimitIntervalSec=0
[Service]
ExecStart=/usr/local/bin/mayad
Restart=always
RestartSec=2
END
  sudo systemctl daemon-reload
  sudo systemctl restart mayad
  # 2. A practice disk: a 50 MB file that behaves like a disk.
  sudo mkdir -p /maya
  if ! mountpoint -q /maya; then
    rm -f "$DISK"; truncate -s 50M "$DISK"
    mkfs.ext4 -q -F "$DISK"
    sudo mount "$DISK" /maya
    sudo chown "$(id -u)" /maya
    echo "Shopping list" > /maya/list.txt
    sudo umount /maya
  fi
  # 3. A practice copy of fstab, with a mistake in it. The real one is not touched.
  echo "$LAB/practice.dsik /maya ext4 loop,nofail 0 0" > "$TAB"
  echo "Ready: practice daemon, practice disk and practice fstab."
}

line() {   # line "plain English" "text to look for" first|last
  if [ "$3" = last ]; then pick="tail -n 1"; else pick="head -n 1"; fi
  t=$(grep -E "$2" "$LAB/log.txt" | $pick | sed -E 's/^\[ *([0-9]+\.[0-9]{2}).*/\1/')
  printf '%8s sec   %s\n' "${t:-?}" "$1"
}

diary() {  # five important moments from the kernel's log, in plain English
  sudo dmesg > "$LAB/log.txt"
  { line "The kernel started" "Linux version" first
    line "The starter kit was unpacked" "unpack rootfs image as initramfs" first
    line "The disk was found" "(nvme0n1|xvda|sda|vda): [a-z]*p?1" first
    line "The root file system was mounted" "XFS .*Ending clean mount|EXT4-fs .*mounted filesystem" first
    line "PID 1 took over from the kit" "systemd\[1\]: systemd .*running in system mode" last
  } | sort -n
}

break_it() {
  sudo systemctl stop mayad
  mountpoint -q /maya || sudo mount "$DISK" /maya
  sudo mount -o remount,ro /maya
  echo "$DISK /mya ext4 loop,nofail 0 0" > "$TAB"
  echo "Maya says:"
  echo "  1. The clock file /run/mayad.time has stopped changing."
  echo "  2. I can't add anything to /maya/list.txt."
  echo "  3. Someone edited practice.fstab. Is it safe to use?"
}

result() { if [ "$1" = 0 ]; then echo "[FIXED]  $2"; else echo "[TO DO]  $2"; fi; }

check() {
  systemctl is-active -q mayad;                          result $? "1. The daemon is running"
  findmnt -n -o OPTIONS /maya | grep -qw rw;             result $? "2. The disk can be changed"
  grep -q "^$DISK /maya " "$TAB";                        result $? "3. The practice fstab is correct"
}

clean() {
  sudo systemctl stop mayad 2> /dev/null
  mountpoint -q /maya && sudo umount /maya
  sudo rm -f /etc/systemd/system/mayad.service /usr/local/bin/mayad /run/mayad.time
  sudo systemctl daemon-reload
  sudo rmdir /maya 2> /dev/null
  rm -f "$DISK" "$TAB" "$LAB/log.txt"
  echo "Clean: the practice daemon, disk and fstab are gone."
}

case "$1" in
  start|diary|check|clean) "$1" ;;
  break) break_it ;;
  *) echo "Use: bash lab.sh start | diary | break | check | clean" ;;
esac
