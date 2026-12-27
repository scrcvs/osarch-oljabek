#!/usr/bin/env bash
# Runs every command the brief asks for on this machine and records the real output:
# evidence/session-linux.txt, evidence/shellcheck.txt and the Linux half of evidence/scheduled.txt.
# Run as a normal user with sudo rights: bash scripts/record-linux.sh
set -euo pipefail
cd "$(dirname "$0")"
readonly NEW_USER="dabenova"
readonly EVIDENCE="../evidence"

run() {   # show the command, run it, show its exit code
    local code=0
    printf '\n$ %s\n' "$*"
    "$@" || code=$?
    echo "exit $code"
}

if [[ "${1:-}" == "--session" ]]; then
    echo "(type 1 in the menu)"
    run ./tool.sh
    run ./tool.sh disk
    run ./tool.sh users
    run ./tool.sh check "$USER"
    run ./tool.sh -h
    run ./tool.sh dsk
    run ./tool.sh check
    run ./tool.sh check "Dana Abenova"
    run ./tool.sh check 1x
    run ./tool.sh newuser "$NEW_USER"
    run ./tool.sh check "$NEW_USER"
    run sudo ./tool.sh newuser "$NEW_USER"
    run ./tool.sh check "$NEW_USER"
    run sudo ./tool.sh newuser "$NEW_USER"
    exit 0
fi

if [[ "$EUID" -eq 0 ]]; then
    echo "Run this as your normal user, not with sudo." >&2; exit 1
fi
if id "$NEW_USER" &>/dev/null; then
    echo "$NEW_USER already exists. Go back to the snapshot or run: sudo userdel -r $NEW_USER" >&2; exit 1
fi
mkdir -p "$EVIDENCE"
chmod +x tool.sh
sudo -v
command -v shellcheck >/dev/null || { sudo apt-get update; sudo apt-get install -y shellcheck; }

code=0
shellcheck tool.sh > "$EVIDENCE/shellcheck.txt" 2>&1 || code=$?
echo "exit $code" >> "$EVIDENCE/shellcheck.txt"

script -q -c "bash ./record-linux.sh --session" "$EVIDENCE/session-linux.txt"

# Schedule entry 1, wait for two runs, then remove only our own line.
cp tool.sh "$HOME/tool.sh"
chmod +x "$HOME/tool.sh"
rm -f "$HOME/disk.log"
line="* * * * * $HOME/tool.sh disk >> $HOME/disk.log 2>&1"
other_jobs="$(crontab -l 2>/dev/null | grep -vF "$HOME/tool.sh disk" || true)"
restore_crontab() {
    if [[ -n "$other_jobs" ]]; then echo "$other_jobs" | crontab -; else crontab -r 2>/dev/null || true; fi
}
trap restore_crontab EXIT
{ [[ -z "$other_jobs" ]] || echo "$other_jobs"; echo "$line"; } | crontab -
echo "Cron line added. Waiting for two runs (2-3 minutes)..."
runs=0
for _ in {1..50}; do
    runs="$(grep -c '^Disk usage' "$HOME/disk.log" 2>/dev/null || true)"
    [[ "${runs:-0}" -ge 2 ]] && break
    sleep 5
done
sleep 1
if [[ "${runs:-0}" -lt 2 ]]; then
    echo "Cron did not run twice. Is it running? systemctl status cron" >&2; exit 1
fi
{
    echo "=== Linux ==="
    echo "\$ crontab -l"
    crontab -l
    echo "\$ cat ~/disk.log"
    cat "$HOME/disk.log"
} > "$EVIDENCE/scheduled.txt"
restore_crontab
trap - EXIT
{ echo "\$ crontab -l   # after removing the line"; crontab -l 2>&1 || true; echo; } >> "$EVIDENCE/scheduled.txt"
echo "Done. ShellCheck: $(tail -n 1 "$EVIDENCE/shellcheck.txt"). Files are in the evidence folder."
