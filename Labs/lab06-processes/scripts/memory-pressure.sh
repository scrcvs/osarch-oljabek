#!/usr/bin/env bash
# Lab 6 — memory pressure on the LINUX GUEST (never on the host).
# Take a VM snapshot first. Run from Labs/lab06-processes/scripts:
#     sudo bash memory-pressure.sh
# Writes ../evidence/memory-pressure.txt and ../evidence/kernel-log-extract.txt
set -u
OUT="$(cd "$(dirname "$0")/.." && pwd)/evidence"
mkdir -p "$OUT"
MP="$OUT/memory-pressure.txt"
KL="$OUT/kernel-log-extract.txt"
START="$(date '+%Y-%m-%d %H:%M:%S')"

{
  echo "Host: $(hostname)   Kernel: $(uname -r)"
  echo "vm.swappiness = $(cat /proc/sys/vm/swappiness)"
  echo
  echo "=== BEFORE  $(date '+%F %T') ==="
  free -h
  echo
  swapon --show || echo "(no swap configured)"
  echo
} > "$MP"

# Memory hog: grabs 100 MiB per step and writes to every byte so the pages are really resident.
python3 -u - <<'EOF' > "$OUT/.hog.log" 2>&1 &
import time
blocks = []
while True:
    blocks.append(bytearray(b'\x01') * (100 * 1024 * 1024))
    print(f"{time.strftime('%H:%M:%S')} allocated {len(blocks) * 100} MiB", flush=True)
    time.sleep(0.5)
EOF
HOG=$!
echo "Memory hog started: python3 PID $HOG" | tee -a "$MP"
echo >> "$MP"

echo "=== DURING (sampled every 3 s until the hog dies) ===" >> "$MP"
T0=$(date +%s)
while kill -0 "$HOG" 2>/dev/null; do
  {
    echo "--- $(date '+%T')  (+$(( $(date +%s) - T0 )) s)  hog: $(tail -n1 "$OUT/.hog.log" 2>/dev/null)"
    free -h | sed -n '2,3p'
    grep -E '^(pswpin|pswpout) ' /proc/vmstat | tr '\n' ' '; echo
  } >> "$MP"
  sleep 3
done
wait "$HOG"; RC=$?
{
  echo
  echo "Hog exited with status $RC  (137 = killed by SIGKILL, i.e. the OOM killer)"
  echo "Last allocation line: $(tail -n1 "$OUT/.hog.log")"
  echo
  sleep 5
  echo "=== AFTER  $(date '+%F %T') ==="
  free -h
  echo
  swapon --show || true
} >> "$MP"
rm -f "$OUT/.hog.log"

{
  echo "Kernel log since $START — filtered for OOM events (hog PID was $HOG)"
  echo
  if command -v journalctl >/dev/null; then
    journalctl -k --since "$START" --no-pager | grep -iE 'oom|out of memory|killed process|invoked oom-killer'
  else
    dmesg -T | grep -iE 'oom|out of memory|killed process'
  fi
} > "$KL"

echo
echo "Done. See $MP and $KL"
